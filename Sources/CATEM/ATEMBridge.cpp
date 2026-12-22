#include "include/CATEM.h"
#include "../../Vendor/ATEM/BMDSwitcherAPI.h"

#include <atomic>
#include <array>
#include <mach/mach_time.h>
#include <cstdlib>
#include <cstring>
#include <memory>
#include <mutex>
#include <sstream>
#include <stdexcept>
#include <string>
#include <utility>
#include <unordered_map>
#include <vector>

namespace {
template<class T> class Ref {
public:
    Ref() = default;
    explicit Ref(T *value) : value_(value) {} // adopts the SDK's returned reference
    Ref(const Ref &) = delete;
    Ref &operator=(const Ref &) = delete;
    Ref(Ref &&other) noexcept : value_(std::exchange(other.value_, nullptr)) {}
    Ref &operator=(Ref &&other) noexcept {
        if (this != &other) { reset(); value_ = std::exchange(other.value_, nullptr); }
        return *this;
    }
    ~Ref() { reset(); }
    void reset() { if (value_) { value_->Release(); value_ = nullptr; } }
    T *get() const { return value_; }
    T *operator->() const { return value_; }
    explicit operator bool() const { return value_ != nullptr; }
private:
    T *value_ = nullptr;
};

void check(HRESULT result, const char *operation) {
    if (result != S_OK) {
        std::ostringstream message;
        message << operation << " (ATEM SDK 0x" << std::hex << uint32_t(result) << ").";
        throw std::runtime_error(message.str());
    }
}

template<class T, class U> Ref<T> query(U *object, REFIID iid) {
    T *value = nullptr;
    if (!object || object->QueryInterface(iid, reinterpret_cast<void **>(&value)) != S_OK)
        return Ref<T>();
    return Ref<T>(value);
}

std::string utf8(CFStringRef value) {
    if (!value) return "";
    const CFIndex size = CFStringGetMaximumSizeForEncoding(CFStringGetLength(value), kCFStringEncodingUTF8) + 1;
    std::vector<char> buffer(static_cast<size_t>(size));
    const bool ok = CFStringGetCString(value, buffer.data(), size, kCFStringEncodingUTF8);
    CFRelease(value); // SDK GetName/GetProductName return owned CFStrings
    return ok ? std::string(buffer.data()) : "";
}

std::string quoted(const std::string &value) {
    std::ostringstream out;
    out << '"';
    constexpr char hex[] = "0123456789abcdef";
    for (const unsigned char c : value) {
        switch (c) {
            case '"': out << "\\\""; break;
            case '\\': out << "\\\\"; break;
            case '\n': out << "\\n"; break;
            case '\r': out << "\\r"; break;
            case '\t': out << "\\t"; break;
            default:
                if (c < 32) out << "\\u00" << hex[c >> 4] << hex[c & 15];
                else out << static_cast<char>(c);
        }
    }
    out << '"';
    return out.str();
}

const char *portName(BMDSwitcherPortType type) {
    switch (type) {
        case bmdSwitcherPortTypeExternal: return "external";
        case bmdSwitcherPortTypeExternalDirect: return "externalDirect";
        case bmdSwitcherPortTypeBlack: return "black";
        case bmdSwitcherPortTypeColorBars: return "colorBars";
        case bmdSwitcherPortTypeColorGenerator: return "color";
        case bmdSwitcherPortTypeMediaPlayerFill: return "mediaPlayerFill";
        case bmdSwitcherPortTypeMediaPlayerCut: return "mediaPlayerKey";
        case bmdSwitcherPortTypeSuperSource: return "superSource";
        case bmdSwitcherPortTypeMixEffectBlockOutput: return "meOutput";
        case bmdSwitcherPortTypeAuxOutput: return "auxOutput";
        case bmdSwitcherPortTypeMultiview: return "multiview";
        default: return "other";
    }
}

// Metadata changes are rare; tally/transport events deliberately do not
// invalidate it. SDK callbacks only touch an atomic counter and never acquire
// the session mutex or perform SDK/UI work.
template<class Interface> class MetadataMonitorBase : public Interface {
public:
    MetadataMonitorBase(REFIID id, std::shared_ptr<std::atomic<uint64_t>> revision)
        : id_(id), revision_(std::move(revision)) {}
    HRESULT QueryInterface(REFIID iid, LPVOID *out) override {
        if (!out) return E_POINTER;
        *out = nullptr;
        const auto unknown = CFUUIDGetUUIDBytes(IUnknownUUID);
        if (!std::memcmp(&iid, &id_, sizeof(REFIID)) || !std::memcmp(&iid, &unknown, sizeof(REFIID))) {
            *out = static_cast<Interface *>(this); AddRef(); return S_OK;
        }
        return E_NOINTERFACE;
    }
    ULONG AddRef() override { return ++references_; }
    ULONG Release() override { const auto count = --references_; if (count == 0) delete this; return count; }
protected:
    void changed() { revision_->fetch_add(1); }
    virtual ~MetadataMonitorBase() = default;
private:
    REFIID id_;
    std::atomic<ULONG> references_{1};
    std::shared_ptr<std::atomic<uint64_t>> revision_;
};
class InputMetadataMonitor final : public MetadataMonitorBase<IBMDSwitcherInputCallback> {
public:
    explicit InputMetadataMonitor(std::shared_ptr<std::atomic<uint64_t>> revision)
        : MetadataMonitorBase(IID_IBMDSwitcherInputCallback, std::move(revision)) {}
    HRESULT Notify(BMDSwitcherInputEventType event) override {
        switch (event) {
            case bmdSwitcherInputEventTypeShortNameChanged:
            case bmdSwitcherInputEventTypeLongNameChanged:
            case bmdSwitcherInputEventTypeAreNamesDefaultChanged:
            case bmdSwitcherInputEventTypeAvailableExternalPortTypesChanged:
            case bmdSwitcherInputEventTypeCurrentExternalPortTypeChanged: changed(); break;
            default: break;
        }
        return S_OK;
    }
};
class MacroMetadataMonitor final : public MetadataMonitorBase<IBMDSwitcherMacroPoolCallback> {
public:
    explicit MacroMetadataMonitor(std::shared_ptr<std::atomic<uint64_t>> revision)
        : MetadataMonitorBase(IID_IBMDSwitcherMacroPoolCallback, std::move(revision)) {}
    HRESULT Notify(BMDSwitcherMacroPoolEventType event, uint32_t, IBMDSwitcherTransferMacro*) override {
        switch (event) {
            case bmdSwitcherMacroPoolEventTypeValidChanged:
            case bmdSwitcherMacroPoolEventTypeHasUnsupportedOpsChanged:
            case bmdSwitcherMacroPoolEventTypeNameChanged: changed(); break;
            default: break;
        }
        return S_OK;
    }
};
// Capture SDK-local source values at notification reception. No session mutex,
// application work, file I/O or UI callback is allowed on the SDK callback path.
// Shared queue ownership isolates late notifications from session destruction.
struct RoutingEvent { uint32_t kind, index; uint64_t input; double uptime; };
struct RoutingEventQueue {
    std::mutex lock;
    std::array<RoutingEvent, 4096> events;
    size_t cursor = 0, count = 0;
    uint64_t dropped = 0;
    std::atomic<bool> enabled{true};
    void push(uint32_t kind, uint32_t index, uint64_t input) {
        static const mach_timebase_info_data_t timebase = [] { mach_timebase_info_data_t value; mach_timebase_info(&value); return value; }();
        const double uptime = double(mach_absolute_time()) * double(timebase.numer) / double(timebase.denom) / 1e9;
        std::lock_guard<std::mutex> guard(lock);
        if (count == events.size()) { ++dropped; } else { ++count; }
        events[cursor] = {kind, index, input, uptime}; cursor = (cursor + 1) % events.size();
    }
    std::string drain() {
        std::vector<RoutingEvent> batch;
        uint64_t droppedCount;
        {
            std::lock_guard<std::mutex> guard(lock);
            batch.reserve(count);
            const size_t start = (cursor + events.size() - count) % events.size();
            for (size_t offset = 0; offset < count; ++offset) batch.push_back(events[(start + offset) % events.size()]);
            droppedCount = dropped; count = 0; dropped = 0;
        }
        // JSON formatting must never hold up an SDK notification producer.
        std::ostringstream out; out.precision(17);
        out << "{\"supported\":" << (enabled.load() ? "true" : "false") << ",\"droppedCount\":" << droppedCount << ",\"events\":[";
        for (size_t offset = 0; offset < batch.size(); ++offset) {
            const auto &event = batch[offset];
            if (offset) out << ',';
            out << "{\"kind\":" << event.kind << ",\"index\":" << event.index << ",\"inputID\":" << event.input << ",\"uptime\":" << event.uptime << '}';
        }
        out << "]}"; return out.str();
    }
};
class MixEffectMetadataMonitor final : public MetadataMonitorBase<IBMDSwitcherMixEffectBlockCallback> {
public:
    MixEffectMetadataMonitor(std::shared_ptr<std::atomic<uint64_t>> revision, std::shared_ptr<RoutingEventQueue> events,
                             IBMDSwitcherMixEffectBlock *block, uint32_t index)
        : MetadataMonitorBase(IID_IBMDSwitcherMixEffectBlockCallback, std::move(revision)), events_(std::move(events)), block_(block), index_(index) {}
    HRESULT Notify(BMDSwitcherMixEffectBlockEventType event) override {
        if (event == bmdSwitcherMixEffectBlockEventTypeInputAvailabilityMaskChanged) changed();
        BMDSwitcherInputId input;
        if (event == bmdSwitcherMixEffectBlockEventTypeProgramInputChanged && block_->GetProgramInput(&input) == S_OK)
            events_->push(0, index_, uint64_t(input));
        else if (event == bmdSwitcherMixEffectBlockEventTypePreviewInputChanged && block_->GetPreviewInput(&input) == S_OK)
            events_->push(1, index_, uint64_t(input));
        return S_OK;
    }
private:
    std::shared_ptr<RoutingEventQueue> events_;
    IBMDSwitcherMixEffectBlock *block_;
    uint32_t index_;
};
class AuxRoutingMonitor final : public MetadataMonitorBase<IBMDSwitcherInputAuxCallback> {
public:
    AuxRoutingMonitor(std::shared_ptr<std::atomic<uint64_t>> revision, std::shared_ptr<RoutingEventQueue> events,
                      IBMDSwitcherInputAux *aux, uint32_t index)
        : MetadataMonitorBase(IID_IBMDSwitcherInputAuxCallback, std::move(revision)), events_(std::move(events)), aux_(aux), index_(index) {}
    HRESULT Notify(BMDSwitcherInputAuxEventType event) override {
        BMDSwitcherInputId input;
        if (event == bmdSwitcherInputAuxEventTypeInputSourceChanged && aux_->GetInputSource(&input) == S_OK)
            events_->push(2, index_, uint64_t(input));
        return S_OK;
    }
private:
    std::shared_ptr<RoutingEventQueue> events_;
    IBMDSwitcherInputAux *aux_;
    uint32_t index_;
};

class DisconnectMonitor final : public IBMDSwitcherCallback {
public:
    DisconnectMonitor(std::shared_ptr<std::atomic<bool>> disconnected, std::shared_ptr<std::atomic<uint64_t>> revision)
        : disconnected_(std::move(disconnected)), revision_(std::move(revision)) {}
    HRESULT QueryInterface(REFIID iid, LPVOID *out) override {
        if (!out) return E_POINTER;
        *out = nullptr;
        const auto unknown = CFUUIDGetUUIDBytes(IUnknownUUID);
        if (!std::memcmp(&iid, &IID_IBMDSwitcherCallback, sizeof(REFIID)) ||
            !std::memcmp(&iid, &unknown, sizeof(REFIID))) {
            *out = static_cast<IBMDSwitcherCallback *>(this); AddRef(); return S_OK;
        }
        return E_NOINTERFACE;
    }
    ULONG AddRef() override { return ++references_; }
    ULONG Release() override { const auto count = --references_; if (count == 0) delete this; return count; }
    HRESULT Notify(BMDSwitcherEventType event, BMDSwitcherVideoMode) override {
        if (event == bmdSwitcherEventTypeDisconnected) disconnected_->store(true);
        else if (event == bmdSwitcherEventTypeVideoModeChanged || event == bmdSwitcherEventTypeAutoVideoModeChanged || event == bmdSwitcherEventTypeAutoVideoModeDetectedChanged)
            revision_->fetch_add(1);
        return S_OK;
    }
private:
    std::atomic<ULONG> references_{1};
    std::shared_ptr<std::atomic<bool>> disconnected_;
    std::shared_ptr<std::atomic<uint64_t>> revision_;
};

using DiscoveryFactory = IBMDSwitcherDiscovery *(*)(void);
DiscoveryFactory loadFactory() {
    // Keep the bundle loaded for the process lifetime; every SDK object has code in it.
    static std::mutex lock;
    static CFBundleRef bundle = nullptr;
    static DiscoveryFactory factory = nullptr;
    std::lock_guard<std::mutex> guard(lock);
    if (factory) return factory;
    CFURLRef url = CFURLCreateWithFileSystemPath(kCFAllocatorDefault,
        CFSTR("/Library/Application Support/Blackmagic Design/Switchers/BMDSwitcherAPI.bundle"), kCFURLPOSIXPathStyle, true);
    if (url) { bundle = CFBundleCreate(kCFAllocatorDefault, url); CFRelease(url); }
    if (!bundle) throw std::runtime_error("Brak runtime Blackmagic ATEM Switchers. Zainstaluj ATEM Switchers ze strony Blackmagic Design, aby połączyć prawdziwy mikser.");
    CFErrorRef loadError = nullptr;
    if (!CFBundleLoadExecutableAndReturnError(bundle, &loadError)) {
        std::string detail;
        if (loadError) { detail = utf8(CFErrorCopyDescription(loadError)); CFRelease(loadError); }
        CFRelease(bundle); bundle = nullptr;
        throw std::runtime_error("Nie można załadować runtime Blackmagic ATEM Switchers. Zainstaluj wersję zgodną z macOS i architekturą komputera. " + detail);
    }
    factory = reinterpret_cast<DiscoveryFactory>(CFBundleGetFunctionPointerForName(bundle, CFSTR("GetBMDSwitcherDiscoveryInstance_0013")));
    if (!factory) {
        CFRelease(bundle); bundle = nullptr;
        throw std::runtime_error("Runtime ATEM jest niezgodny z dołączonym SDK. Zaktualizuj ATEM Switchers; wymagany interfejs discovery 0013.");
    }
    return factory;
}

char *copyString(const std::string &value) {
    auto *copy = static_cast<char *>(std::malloc(value.size() + 1));
    if (copy) std::memcpy(copy, value.c_str(), value.size() + 1);
    return copy;
}
void report(char **error, const std::string &message) { if (error) *error = copyString(message); }

struct AuxEntry {
    uint64_t id;
    std::string name;
    Ref<IBMDSwitcherInputAux> value;
};
struct SourceInfo {
    uint64_t id;
    std::string name;
    std::string shortName;
    BMDSwitcherPortType port;
    BMDSwitcherInputAvailability availability;
};

std::string failureMessage(BMDSwitcherConnectToFailure reason) {
    switch (reason) {
        case bmdSwitcherConnectToFailureNoResponse: return "ATEM nie odpowiada. Sprawdź adres IP, zasilanie, Ethernet i podsieć komputera.";
        case bmdSwitcherConnectToFailureIncompatibleFirmware: return "Firmware ATEM jest niezgodny z zainstalowanym SDK. Zainstaluj zgodną wersję ATEM Switchers i firmware miksera.";
        case bmdSwitcherConnectToFailureCorruptData: return "Połączenie ATEM zwróciło uszkodzone dane.";
        case bmdSwitcherConnectToFailureStateSync: return "Nie udało się zsynchronizować stanu ATEM.";
        case bmdSwitcherConnectToFailureStateSyncTimedOut: return "Przekroczono czas synchronizacji stanu ATEM. Sprawdź połączenie Ethernet.";
        default: return "Nie udało się nawiązać połączenia z ATEM.";
    }
}
} // namespace

struct CATEMSession {
    std::mutex lock;
    Ref<IBMDSwitcherDiscovery> discovery;
    Ref<IBMDSwitcher> switcher;
    Ref<DisconnectMonitor> monitor;
    std::shared_ptr<std::atomic<bool>> disconnected = std::make_shared<std::atomic<bool>>(true);
    std::shared_ptr<std::atomic<uint64_t>> metadataRevision = std::make_shared<std::atomic<uint64_t>>(1);
    bool metadataEvents = true;
    std::shared_ptr<RoutingEventQueue> routingEvents = std::make_shared<RoutingEventQueue>();
    std::vector<Ref<IBMDSwitcherInputAuxCallback>> auxMonitors;
    std::vector<Ref<IBMDSwitcherInput>> inputs;
    std::vector<Ref<IBMDSwitcherInputCallback>> inputMonitors;
    Ref<IBMDSwitcherMacroPoolCallback> macroMonitor;
    std::unordered_map<uint64_t, IBMDSwitcherInput*> inputByID;
    std::vector<Ref<IBMDSwitcherMixEffectBlock>> blocks;
    std::vector<Ref<IBMDSwitcherMixEffectBlockCallback>> blockMonitors;
    std::vector<AuxEntry> auxiliaries;
    Ref<IBMDSwitcherMacroPool> macroPool;
    Ref<IBMDSwitcherMacroControl> macroControl;

    ~CATEMSession() { clear(); }
    bool connected() const { return switcher && !disconnected->load(); }
    void ensureConnected() const {
        if (!connected()) throw std::runtime_error("Brak połączenia z ATEM. Automatyka nie wysłała polecenia do miksera.");
    }
    void clear() {
        disconnected->store(true);
        if (switcher && monitor) switcher->RemoveCallback(monitor.get());
        monitor.reset();
        for (size_t index = 0; index < inputMonitors.size(); ++index)
            if (inputMonitors[index]) inputs[index]->RemoveCallback(inputMonitors[index].get());
        inputMonitors.clear(); inputByID.clear();
        for (size_t index = 0; index < blockMonitors.size(); ++index)
            if (blockMonitors[index]) blocks[index]->RemoveCallback(blockMonitors[index].get());
        blockMonitors.clear();
        if (macroPool && macroMonitor) macroPool->RemoveCallback(macroMonitor.get());
        macroMonitor.reset();
        macroPool.reset(); macroControl.reset();
        for (size_t index = 0; index < auxMonitors.size(); ++index)
            if (auxMonitors[index]) auxiliaries[index].value->RemoveCallback(auxMonitors[index].get());
        auxMonitors.clear();
        std::atomic_store(&routingEvents, std::make_shared<RoutingEventQueue>());
        auxiliaries.clear(); blocks.clear(); inputs.clear();
        switcher.reset(); discovery.reset();
    }
    void discover() {
        IBMDSwitcherInputIterator *iterator = nullptr;
        check(switcher->CreateIterator(IID_IBMDSwitcherInputIterator, reinterpret_cast<void **>(&iterator)), "Nie można odczytać źródeł ATEM");
        Ref<IBMDSwitcherInputIterator> inputIterator(iterator);
        IBMDSwitcherInput *rawInput = nullptr;
        HRESULT result;
        while ((result = iterator->Next(&rawInput)) == S_OK) {
            Ref<IBMDSwitcherInput> input(rawInput);
            auto aux = query<IBMDSwitcherInputAux>(input.get(), IID_IBMDSwitcherInputAux);
            if (aux) {
                BMDSwitcherInputId id; CFStringRef name = nullptr;
                check(input->GetInputId(&id), "Nie można odczytać ID AUX");
                check(input->GetLongName(&name), "Nie można odczytać nazwy AUX");
                auxiliaries.push_back({static_cast<uint64_t>(id), utf8(name), std::move(aux)});
            }
            inputs.push_back(std::move(input)); rawInput = nullptr;
        }
        if (result < 0) check(result, "Nie można dokończyć odczytu źródeł ATEM");
        IBMDSwitcherMixEffectBlockIterator *rawBlocks = nullptr;
        check(switcher->CreateIterator(IID_IBMDSwitcherMixEffectBlockIterator, reinterpret_cast<void **>(&rawBlocks)), "Nie można odczytać bloków M/E");
        Ref<IBMDSwitcherMixEffectBlockIterator> blockIterator(rawBlocks);
        IBMDSwitcherMixEffectBlock *rawBlock = nullptr;
        while ((result = rawBlocks->Next(&rawBlock)) == S_OK) { blocks.emplace_back(rawBlock); rawBlock = nullptr; }
        if (result < 0) check(result, "Nie można dokończyć odczytu bloków M/E");
        if (blocks.empty()) throw std::runtime_error("ATEM nie udostępnił żadnego bloku M/E.");
        macroPool = query<IBMDSwitcherMacroPool>(switcher.get(), IID_IBMDSwitcherMacroPool);
        macroControl = query<IBMDSwitcherMacroControl>(switcher.get(), IID_IBMDSwitcherMacroControl);
        metadataEvents = true;
        for (auto &input : inputs) {
            BMDSwitcherInputId id;
            check(input->GetInputId(&id), "Nie można odczytać ID źródła");
            inputByID[static_cast<uint64_t>(id)] = input.get();
            Ref<IBMDSwitcherInputCallback> callback(new InputMetadataMonitor(metadataRevision));
            if (input->AddCallback(callback.get()) == S_OK) inputMonitors.push_back(std::move(callback));
            else { inputMonitors.emplace_back(); metadataEvents = false; }
        }
        for (auto &block : blocks) {
            Ref<IBMDSwitcherMixEffectBlockCallback> callback(new MixEffectMetadataMonitor(metadataRevision, routingEvents, block.get(), uint32_t(blockMonitors.size())));
            if (block->AddCallback(callback.get()) == S_OK) blockMonitors.push_back(std::move(callback));
            else { blockMonitors.emplace_back(); metadataEvents = false; routingEvents->enabled.store(false); }
        }
        for (size_t index = 0; index < auxiliaries.size(); ++index) {
            auto &aux = auxiliaries[index];
            Ref<IBMDSwitcherInputAuxCallback> callback(new AuxRoutingMonitor(metadataRevision, routingEvents, aux.value.get(), uint32_t(index)));
            if (aux.value->AddCallback(callback.get()) == S_OK) auxMonitors.push_back(std::move(callback));
            else { auxMonitors.emplace_back(); routingEvents->enabled.store(false); }
        }
        if (macroPool) {
            Ref<IBMDSwitcherMacroPoolCallback> callback(new MacroMetadataMonitor(metadataRevision));
            if (macroPool->AddCallback(callback.get()) == S_OK) macroMonitor = std::move(callback);
            else metadataEvents = false;
        }
    }
    std::vector<SourceInfo> sourceInfo() {
        std::vector<SourceInfo> sources;
        for (auto &input : inputs) {
            BMDSwitcherInputId id; BMDSwitcherPortType port; BMDSwitcherInputAvailability availability;
            CFStringRef name = nullptr, shortName = nullptr;
            check(input->GetInputId(&id), "Nie można odczytać ID źródła");
            check(input->GetPortType(&port), "Nie można odczytać typu źródła");
            check(input->GetInputAvailability(&availability), "Nie można odczytać dostępności źródła");
            check(input->GetLongName(&name), "Nie można odczytać nazwy źródła");
            auto longText = utf8(name);
            check(input->GetShortName(&shortName), "Nie można odczytać krótkiej nazwy źródła");
            sources.push_back({static_cast<uint64_t>(id), std::move(longText), utf8(shortName), port, availability});
        }
        return sources;
    }
    void ensureSource(uint64_t id, BMDSwitcherInputAvailability mask) {
        const auto entry = inputByID.find(id);
        if (entry == inputByID.end()) throw std::runtime_error("Wybrane źródło nie istnieje w podłączonym ATEM. Sprawdź mapowanie kamer.");
        BMDSwitcherInputAvailability availability;
        // Availability remains a live SDK check at the moment of dispatch.
        check(entry->second->GetInputAvailability(&availability), "Nie można sprawdzić dostępności źródła");
        if ((availability & mask) == 0) throw std::runtime_error("Wybrane źródło nie jest dostępne na tym wyjściu ATEM.");
    }
};

namespace {
void appendIDs(std::ostringstream &out, const std::vector<SourceInfo> &sources, BMDSwitcherInputAvailability mask) {
    out << '['; bool first = true;
    for (const auto &source : sources) if (source.availability & mask) {
        if (!first) out << ','; first = false; out << source.id;
    }
    out << ']';
}

template<class T> bool supports(IBMDSwitcherMixEffectBlock *block, REFIID iid) {
    auto value = query<T>(block, iid);
    return bool(value);
}

std::string snapshot(CATEMSession &session) {
    session.ensureConnected();
    const auto metadataRevision = session.metadataRevision->load();
    CFStringRef name = nullptr;
    check(session.switcher->GetProductName(&name), "Nie można odczytać modelu ATEM");
    const auto modelName = utf8(name);
    BMDSwitcherVideoMode mode;
    check(session.switcher->GetVideoMode(&mode), "Nie można odczytać trybu obrazu ATEM");
    const auto sources = session.sourceInfo();
    // AUX names belong to their input descriptor. Reuse the current names from
    // this full read rather than retaining the name observed at connection.
    std::unordered_map<uint64_t, const std::string*> sourceNames;
    for (const auto &source : sources) sourceNames.emplace(source.id, &source.name);
    std::ostringstream out;
    out << "{\"metadataRevision\":" << metadataRevision << ",\"metadataEvents\":" << (session.metadataEvents ? "true" : "false") << ",\"model\":" << quoted(modelName) << ",\"videoModeCode\":" << uint32_t(mode) << ",\"connected\":true,\"inputs\":[";
    bool first = true;
    for (const auto &source : sources) {
        if (!first) out << ','; first = false;
        out << "{\"id\":" << source.id << ",\"name\":" << quoted(source.name)
            << ",\"shortName\":" << quoted(source.shortName) << ",\"type\":" << quoted(portName(source.port))
            << ",\"availabilityMask\":" << uint32_t(source.availability) << '}';
    }
    out << "],\"meBlocks\":["; first = true;
    for (size_t index = 0; index < session.blocks.size(); ++index) {
        auto *block = session.blocks[index].get();
        BMDSwitcherInputId program, preview;
        BMDSwitcherInputAvailability mask; bool transitioning;
        check(block->GetProgramInput(&program), "Nie można odczytać Program");
        check(block->GetPreviewInput(&preview), "Nie można odczytać Preview");
        check(block->GetInTransition(&transitioning), "Nie można odczytać stanu przejścia");
        check(block->GetInputAvailabilityMask(&mask), "Nie można odczytać dostępności M/E");
        if (!first) out << ','; first = false;
        out << "{\"index\":" << index << ",\"program\":" << uint64_t(program) << ",\"preview\":" << uint64_t(preview)
            << ",\"inTransition\":" << (transitioning ? "true" : "false") << ",\"inputIDs\":";
        appendIDs(out, sources, mask);
        out << ",\"transitions\":[\"CUT\"";
        if (supports<IBMDSwitcherTransitionMixParameters>(block, IID_IBMDSwitcherTransitionMixParameters)) out << ",\"MIX\"";
        if (supports<IBMDSwitcherTransitionDipParameters>(block, IID_IBMDSwitcherTransitionDipParameters)) out << ",\"DIP\"";
        if (supports<IBMDSwitcherTransitionWipeParameters>(block, IID_IBMDSwitcherTransitionWipeParameters)) out << ",\"WIPE\"";
        if (supports<IBMDSwitcherTransitionDVEParameters>(block, IID_IBMDSwitcherTransitionDVEParameters)) out << ",\"DVE\"";
        if (supports<IBMDSwitcherTransitionStingerParameters>(block, IID_IBMDSwitcherTransitionStingerParameters)) out << ",\"STINGER\"";
        out << "]}";
    }
    out << "],\"auxiliaries\":["; first = true;
    for (size_t index = 0; index < session.auxiliaries.size(); ++index) {
        auto &aux = session.auxiliaries[index];
        const auto currentName = sourceNames.find(aux.id);
        if (currentName != sourceNames.end()) aux.name = *currentName->second;
        BMDSwitcherInputId source; BMDSwitcherInputAvailability mask;
        check(aux.value->GetInputSource(&source), "Nie można odczytać źródła AUX");
        check(aux.value->GetInputAvailabilityMask(&mask), "Nie można odczytać dostępności AUX");
        if (!first) out << ','; first = false;
        out << "{\"index\":" << index << ",\"sdkID\":" << aux.id << ",\"name\":" << quoted(aux.name)
            << ",\"source\":" << uint64_t(source) << ",\"inputIDs\":";
        appendIDs(out, sources, mask); out << '}';
    }
    out << "],\"macros\":["; first = true;
    if (session.macroPool && session.macroControl) {
        uint32_t count; check(session.macroPool->GetMaxCount(&count), "Nie można odczytać liczby makr");
        for (uint32_t index = 0; index < count; ++index) {
            bool valid = false; check(session.macroPool->IsValid(index, &valid), "Nie można odczytać makra");
            if (!valid) continue;
            bool unsupported = false; CFStringRef macroName = nullptr;
            check(session.macroPool->HasUnsupportedOps(index, &unsupported), "Nie można sprawdzić operacji makra");
            check(session.macroPool->GetName(index, &macroName), "Nie można odczytać nazwy makra");
            if (!first) out << ','; first = false;
            out << "{\"index\":" << index << ",\"name\":" << quoted(utf8(macroName))
                << ",\"valid\":true,\"hasUnsupportedOps\":" << (unsupported ? "true" : "false") << '}';
        }
    }
    out << "]}";
    session.ensureConnected(); // reject a snapshot taken across a disconnect
    return out.str();
}

// The high-frequency poll reads only changing routing/transition state.
// Names, availability matrices and macros are refreshed after SDK metadata
// callbacks, explicit operator refresh, or a fallback for unsupported callbacks.
std::string outputState(CATEMSession &session) {
    session.ensureConnected();
    const auto revision = session.metadataRevision->load();
    BMDSwitcherVideoMode mode;
    check(session.switcher->GetVideoMode(&mode), "Nie można odczytać trybu obrazu ATEM");
    struct MEState { BMDSwitcherInputId program, preview; bool inTransition; };
    std::vector<MEState> blocks; blocks.reserve(session.blocks.size());
    for (auto &block : session.blocks) {
        MEState value;
        // Preserve the original per-M/E getter order, minimizing the time
        // between Program/Preview/transition observations during a real AUTO.
        check(block->GetProgramInput(&value.program), "Nie można odczytać Program");
        check(block->GetPreviewInput(&value.preview), "Nie można odczytać Preview");
        check(block->GetInTransition(&value.inTransition), "Nie można odczytać stanu przejścia");
        blocks.push_back(value);
    }
    std::ostringstream out;
    out << "{\"connected\":true,\"videoModeCode\":" << uint32_t(mode)
        << ",\"metadataRevision\":" << revision << ",\"metadataEvents\":" << (session.metadataEvents ? "true" : "false") << ",\"program\":[";
    bool first = true;
    for (const auto &block : blocks) { if (!first) out << ','; first = false; out << uint64_t(block.program); }
    out << "],\"preview\":["; first = true;
    for (const auto &block : blocks) { if (!first) out << ','; first = false; out << uint64_t(block.preview); }
    out << "],\"inTransition\":["; first = true;
    for (const auto &block : blocks) { if (!first) out << ','; first = false; out << (block.inTransition ? "true" : "false"); }
    out << "],\"aux\":["; first = true;
    for (auto &aux : session.auxiliaries) {
        BMDSwitcherInputId value;
        check(aux.value->GetInputSource(&value), "Nie można odczytać źródła AUX");
        if (!first) out << ','; first = false; out << uint64_t(value);
    }
    out << "]}";
    session.ensureConnected();
    return out.str();
}

template<class T> void setRate(IBMDSwitcherMixEffectBlock *block, REFIID iid, uint32_t frames) {
    auto params = query<T>(block, iid);
    if (!params) throw std::runtime_error("Wybrany typ przejścia nie jest dostępny na tym M/E ATEM.");
    check(params->SetRate(frames), "ATEM odrzucił długość przejścia");
}

void configureTransition(IBMDSwitcherMixEffectBlock *block, CATEMTransition transition, uint32_t frames) {
    auto parameters = query<IBMDSwitcherTransitionParameters>(block, IID_IBMDSwitcherTransitionParameters);
    if (!parameters) throw std::runtime_error("ATEM nie udostępnia parametrów przejścia dla tego M/E.");
    if (transition != CATEMTransitionCut) {
        if (frames < 1 || frames > 250) throw std::runtime_error("Długość przejścia ATEM musi mieścić się w zakresie 1–250 klatek.");
        BMDSwitcherTransitionStyle style;
        switch (transition) {
            case CATEMTransitionMix:
                style = bmdSwitcherTransitionStyleMix;
                setRate<IBMDSwitcherTransitionMixParameters>(block, IID_IBMDSwitcherTransitionMixParameters, frames); break;
            case CATEMTransitionDip:
                style = bmdSwitcherTransitionStyleDip;
                setRate<IBMDSwitcherTransitionDipParameters>(block, IID_IBMDSwitcherTransitionDipParameters, frames); break;
            case CATEMTransitionWipe:
                style = bmdSwitcherTransitionStyleWipe;
                setRate<IBMDSwitcherTransitionWipeParameters>(block, IID_IBMDSwitcherTransitionWipeParameters, frames); break;
            case CATEMTransitionDVE:
                style = bmdSwitcherTransitionStyleDVE;
                setRate<IBMDSwitcherTransitionDVEParameters>(block, IID_IBMDSwitcherTransitionDVEParameters, frames); break;
            case CATEMTransitionStinger: {
                style = bmdSwitcherTransitionStyleStinger;
                auto stinger = query<IBMDSwitcherTransitionStingerParameters>(block, IID_IBMDSwitcherTransitionStingerParameters);
                if (!stinger) throw std::runtime_error("STINGER nie jest dostępny na tym M/E ATEM.");
                // Media-player source, clip duration, trigger point and preroll stay configured on the ATEM.
                check(stinger->SetMixRate(frames), "ATEM odrzucił długość miksowania STINGER"); break;
            }
            default: throw std::runtime_error("Nieznany typ przejścia ATEM.");
        }
        check(parameters->SetNextTransitionStyle(style), "ATEM odrzucił typ przejścia");
    }
    // A camera cue transitions the background only, without toggling armed keyers.
    check(parameters->SetNextTransitionSelection(bmdSwitcherTransitionSelectionBackground), "Nie można ustawić przejścia tła ATEM");
}
} // namespace

extern "C" {
CATEMSession *CATEMCreate(void) { try { return new CATEMSession(); } catch (...) { return nullptr; } }
void CATEMDestroy(CATEMSession *session) { delete session; }
void CATEMFreeString(char *string) { std::free(string); }

int32_t CATEMConnect(CATEMSession *session, const char *host, char **error) {
    if (error) *error = nullptr;
    if (!session) { report(error, "Nie można utworzyć sesji ATEM."); return 0; }
    std::lock_guard<std::mutex> guard(session->lock);
    try {
        if (!host || !*host) throw std::runtime_error("Podaj adres IP lub nazwę hosta ATEM.");
        session->clear();
        session->disconnected = std::make_shared<std::atomic<bool>>(false);
        session->metadataRevision = std::make_shared<std::atomic<uint64_t>>(1);
        session->discovery = Ref<IBMDSwitcherDiscovery>(loadFactory()());
        if (!session->discovery) throw std::runtime_error("Nie można utworzyć discovery ATEM. Sprawdź instalację ATEM Switchers.");
        CFStringRef address = CFStringCreateWithCString(kCFAllocatorDefault, host, kCFStringEncodingUTF8);
        if (!address) throw std::runtime_error("Nieprawidłowy adres ATEM.");
        IBMDSwitcher *switcher = nullptr; BMDSwitcherConnectToFailure reason{};
        const HRESULT result = session->discovery->ConnectTo(address, &switcher, &reason);
        CFRelease(address);
        session->switcher = Ref<IBMDSwitcher>(switcher);
        if (result != S_OK || !session->switcher) throw std::runtime_error(failureMessage(reason));
        session->monitor = Ref<DisconnectMonitor>(new DisconnectMonitor(session->disconnected, session->metadataRevision));
        check(session->switcher->AddCallback(session->monitor.get()), "Nie można monitorować połączenia ATEM");
        session->discover(); session->ensureConnected();
        return 1;
    } catch (const std::exception &e) { session->clear(); report(error, e.what()); return 0; }
      catch (...) { session->clear(); report(error, "Nieznany błąd połączenia ATEM."); return 0; }
}

void CATEMDisconnect(CATEMSession *session) {
    if (!session) return;
    std::lock_guard<std::mutex> guard(session->lock); session->clear();
}
int32_t CATEMIsConnected(CATEMSession *session) {
    if (!session) return 0;
    std::lock_guard<std::mutex> guard(session->lock); return session->connected() ? 1 : 0;
}
char *CATEMCopySnapshotJSON(CATEMSession *session, char **error) {
    if (error) *error = nullptr;
    if (!session) { report(error, "Brak sesji ATEM."); return nullptr; }
    std::lock_guard<std::mutex> guard(session->lock);
    try {
        char *json = copyString(snapshot(*session));
        if (!json) throw std::runtime_error("Brak pamięci podczas odczytu stanu ATEM.");
        return json;
    } catch (const std::exception &e) { report(error, e.what()); return nullptr; }
      catch (...) { report(error, "Nieznany błąd odczytu ATEM."); return nullptr; }
}

char *CATEMCopyOutputStateJSON(CATEMSession *session, char **error) {
    if (error) *error = nullptr;
    if (!session) { report(error, "Brak sesji ATEM."); return nullptr; }
    std::lock_guard<std::mutex> guard(session->lock);
    try {
        char *json = copyString(outputState(*session));
        if (!json) throw std::runtime_error("Brak pamięci podczas odczytu stanu ATEM.");
        return json;
    } catch (const std::exception &e) { report(error, e.what()); return nullptr; }
      catch (...) { report(error, "Nieznany błąd odczytu ATEM."); return nullptr; }
}

char *CATEMCopyRoutingEventsJSON(CATEMSession *session, char **error) {
    if (error) *error = nullptr;
    if (!session) { report(error, "Brak sesji ATEM."); return nullptr; }
    try {
        char *json = copyString(std::atomic_load(&session->routingEvents)->drain());
        if (!json) throw std::runtime_error("Brak pamięci podczas odczytu zdarzeń ATEM.");
        return json;
    } catch (const std::exception &e) { report(error, e.what()); return nullptr; }
      catch (...) { report(error, "Nieznany błąd odczytu zdarzeń ATEM."); return nullptr; }
}

int32_t CATEMExecute(CATEMSession *session, CATEMCommandKind kind, uint32_t routeIndex,
                     uint64_t inputID, CATEMTransition transition, uint32_t frames, char **error) {
    if (error) *error = nullptr;
    if (!session) { report(error, "Brak sesji ATEM."); return 0; }
    std::lock_guard<std::mutex> guard(session->lock);
    try {
        session->ensureConnected();
        if (kind == CATEMCommandMacro) {
            if (!session->macroPool || !session->macroControl) throw std::runtime_error("Ten ATEM nie udostępnia makr.");
            uint32_t count; check(session->macroPool->GetMaxCount(&count), "Nie można odczytać makr ATEM");
            if (routeIndex >= count) throw std::runtime_error("Indeks makra jest poza zakresem ATEM.");
            bool valid = false, unsupported = false;
            check(session->macroPool->IsValid(routeIndex, &valid), "Nie można sprawdzić makra");
            if (!valid) throw std::runtime_error("Wybrane makro nie istnieje w ATEM.");
            check(session->macroPool->HasUnsupportedOps(routeIndex, &unsupported), "Nie można sprawdzić operacji makra");
            if (unsupported) throw std::runtime_error("Makro ATEM zawiera nieobsługiwane operacje.");
            check(session->macroControl->Run(routeIndex), "ATEM odrzucił uruchomienie makra");
        } else if (kind == CATEMCommandAux) {
            if (routeIndex >= session->auxiliaries.size()) throw std::runtime_error("Ten ATEM nie udostępnia wybranego AUX.");
            if (transition != CATEMTransitionCut) throw std::runtime_error("Wyjścia AUX obsługują bezpośrednie przełączenie CUT.");
            auto &aux = session->auxiliaries[routeIndex];
            BMDSwitcherInputAvailability mask;
            check(aux.value->GetInputAvailabilityMask(&mask), "Nie można odczytać dostępności AUX");
            session->ensureSource(inputID, mask);
            check(aux.value->SetInputSource(static_cast<BMDSwitcherInputId>(inputID)), "ATEM odrzucił źródło AUX");
        } else {
            if (routeIndex >= session->blocks.size()) throw std::runtime_error("Ten ATEM nie udostępnia wybranego M/E.");
            auto *block = session->blocks[routeIndex].get();
            if (kind == CATEMCommandCut) check(block->PerformCut(), "ATEM odrzucił CUT");
            else if (kind == CATEMCommandAuto) check(block->PerformAutoTransition(), "ATEM odrzucił AUTO");
            else if (kind == CATEMCommandProgram || kind == CATEMCommandPreview) {
                BMDSwitcherInputAvailability mask;
                check(block->GetInputAvailabilityMask(&mask), "Nie można sprawdzić dostępności M/E");
                session->ensureSource(inputID, mask);
                if (kind == CATEMCommandPreview) {
                    if (transition != CATEMTransitionCut) throw std::runtime_error("Wybór Preview nie wykonuje przejścia; użyj CUT.");
                    check(block->SetPreviewInput(static_cast<BMDSwitcherInputId>(inputID)), "ATEM odrzucił źródło Preview");
                } else {
                    bool transitioning = false;
                    check(block->GetInTransition(&transitioning), "Nie można sprawdzić stanu przejścia");
                    if (transitioning) throw std::runtime_error("Na wybranym M/E trwa przejście. ATEM nie otrzymał następnego polecenia kamery.");
                    if (transition == CATEMTransitionCut) {
                        // Direct background source selection preserves Preview and keyer selections.
                        check(block->SetProgramInput(static_cast<BMDSwitcherInputId>(inputID)), "ATEM odrzucił źródło Program");
                    } else {
                        configureTransition(block, transition, frames);
                        check(block->SetPreviewInput(static_cast<BMDSwitcherInputId>(inputID)), "ATEM odrzucił źródło przejścia");
                        session->ensureConnected();
                        check(block->PerformAutoTransition(), "ATEM odrzucił AUTO");
                    }
                }
            } else throw std::runtime_error("Nieznane polecenie ATEM.");
        }
        session->ensureConnected(); return 1;
    } catch (const std::exception &e) { report(error, e.what()); return 0; }
      catch (...) { report(error, "Nieznany błąd polecenia ATEM."); return 0; }
}
} // extern C
