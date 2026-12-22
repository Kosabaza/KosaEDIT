#include "include/CDeckLink.h"
#include "../../Vendor/DeckLink/DeckLinkAPI.h"

#include <atomic>
#include <condition_variable>
#include <cstdlib>
#include <cstring>
#include <memory>
#include <mutex>
#include <optional>
#include <sstream>
#include <stdexcept>
#include <string>
#include <thread>
#include <utility>
#include <vector>

namespace {
template<class T> class Ref {
public:
    Ref() = default;
    explicit Ref(T *p) : value_(p) {}
    Ref(const Ref &) = delete;
    Ref &operator=(const Ref &) = delete;
    Ref(Ref &&other) noexcept : value_(std::exchange(other.value_, nullptr)) {}
    Ref &operator=(Ref &&other) noexcept { if (this != &other) { reset(); value_ = std::exchange(other.value_, nullptr); } return *this; }
    ~Ref() { reset(); }
    void reset() { if (value_) { value_->Release(); value_ = nullptr; } }
    T *get() const { return value_; }
    T *operator->() const { return value_; }
    explicit operator bool() const { return value_ != nullptr; }
private: T *value_ = nullptr;
};
template<class T, class U> Ref<T> query(U *object, REFIID iid) {
    T *value = nullptr;
    if (!object || object->QueryInterface(iid, reinterpret_cast<void **>(&value)) != S_OK) return Ref<T>();
    return Ref<T>(value);
}
void check(HRESULT result, const char *operation) {
    if (result != S_OK) {
        std::ostringstream text; text << operation << " (DeckLink SDK 0x" << std::hex << uint32_t(result) << ").";
        throw std::runtime_error(text.str());
    }
}
std::string takeString(CFStringRef value) {
    if (!value) return "";
    CFIndex size = CFStringGetMaximumSizeForEncoding(CFStringGetLength(value), kCFStringEncodingUTF8) + 1;
    std::vector<char> data(size);
    bool ok = CFStringGetCString(value, data.data(), size, kCFStringEncodingUTF8);
    CFRelease(value);
    return ok ? std::string(data.data()) : "";
}
char *copyString(const std::string &value) {
    auto *copy = static_cast<char *>(std::malloc(value.size() + 1));
    if (copy) std::memcpy(copy, value.c_str(), value.size() + 1);
    return copy;
}
void report(char **error, const std::string &value) { if (error) *error = copyString(value); }
std::string quoted(const std::string &value) {
    std::ostringstream out; out << '"'; constexpr char hex[] = "0123456789abcdef";
    for (const unsigned char c : value) {
        if (c == '"') out << "\\\"";
        else if (c == '\\') out << "\\\\";
        else if (c < 32) out << "\\u00" << hex[c >> 4] << hex[c & 15];
        else out << static_cast<char>(c);
    }
    out << '"'; return out.str();
}
bool equalID(REFIID a, REFIID b) { return !std::memcmp(&a, &b, sizeof(REFIID)); }

struct Factories {
    using Iterator = IDeckLinkIterator *(*)(void);
    using Converter = IDeckLinkVideoConversion *(*)(void);
    Iterator iterator = nullptr;
    Converter converter = nullptr;
};
Factories loadFactories() {
    static std::mutex lock; static CFBundleRef bundle = nullptr; static Factories factories;
    std::lock_guard<std::mutex> guard(lock);
    if (factories.iterator) return factories;
    const char *paths[] = {"/Library/Frameworks/DeckLinkAPI.framework", "/Library/Application Support/Blackmagic Design/Blackmagic DeckLink/DeckLinkAPI.bundle"};
    for (const char *path : paths) {
        CFStringRef text = CFStringCreateWithCString(kCFAllocatorDefault, path, kCFStringEncodingUTF8);
        CFURLRef url = CFURLCreateWithFileSystemPath(kCFAllocatorDefault, text, kCFURLPOSIXPathStyle, true);
        CFRelease(text);
        CFBundleRef candidate = CFBundleCreate(kCFAllocatorDefault, url); CFRelease(url);
        if (!candidate) continue;
        if (!CFBundleLoadExecutable(candidate)) { CFRelease(candidate); continue; }
        auto iterator = reinterpret_cast<Factories::Iterator>(CFBundleGetFunctionPointerForName(candidate, CFSTR("CreateDeckLinkIteratorInstance_0004")));
        auto converter = reinterpret_cast<Factories::Converter>(CFBundleGetFunctionPointerForName(candidate, CFSTR("CreateVideoConversionInstance_0001")));
        if (iterator && converter) { bundle = candidate; factories = {iterator, converter}; return factories; }
        CFRelease(candidate);
    }
    throw std::runtime_error("Brak zgodnego runtime Blackmagic Desktop Video. Zainstaluj Desktop Video i podłącz UltraStudio/DeckLink przez Thunderbolt.");
}
Ref<IDeckLink> deviceAt(uint32_t requested) {
    Ref<IDeckLinkIterator> iterator(loadFactories().iterator());
    if (!iterator) throw std::runtime_error("Nie można utworzyć iteratora DeckLink. Sprawdź sterownik Desktop Video.");
    uint32_t index = 0; IDeckLink *device = nullptr;
    while (iterator->Next(&device) == S_OK) {
        Ref<IDeckLink> value(device);
        if (index++ == requested) return value;
        device = nullptr;
    }
    throw std::runtime_error("Wybrane UltraStudio/DeckLink nie jest dostępne. Odśwież listę urządzeń.");
}

class BGRAFrame final : public IDeckLinkMutableVideoFrame {
public:
    BGRAFrame(long width, long height) : width_(width), height_(height), data_(static_cast<size_t>(width * height * 4)) {}
    HRESULT QueryInterface(REFIID iid, LPVOID *out) override {
        if (!out) return E_POINTER; *out = nullptr;
        if (equalID(iid, IID_IDeckLinkVideoFrame) || equalID(iid, IID_IDeckLinkMutableVideoFrame) || equalID(iid, CFUUIDGetUUIDBytes(IUnknownUUID))) {
            *out = static_cast<IDeckLinkMutableVideoFrame *>(this); AddRef(); return S_OK;
        }
        return E_NOINTERFACE;
    }
    ULONG AddRef() override { return ++references_; }
    ULONG Release() override { auto count = --references_; if (!count) delete this; return count; }
    long GetWidth() override { return width_; }
    long GetHeight() override { return height_; }
    long GetRowBytes() override { return width_ * 4; }
    BMDPixelFormat GetPixelFormat() override { return bmdFormat8BitBGRA; }
    BMDFrameFlags GetFlags() override { return bmdFrameFlagDefault; }
    HRESULT GetBytes(void **out) override { if (!out) return E_POINTER; *out = data_.data(); return S_OK; }
    HRESULT GetTimecode(BMDTimecodeFormat, IDeckLinkTimecode **out) override { if (out) *out = nullptr; return E_NOTIMPL; }
    HRESULT GetAncillaryData(IDeckLinkVideoFrameAncillary **out) override { if (out) *out = nullptr; return E_NOTIMPL; }
    HRESULT SetFlags(BMDFrameFlags) override { return S_OK; }
    HRESULT SetTimecode(BMDTimecodeFormat, IDeckLinkTimecode *) override { return E_NOTIMPL; }
    HRESULT SetTimecodeFromComponents(BMDTimecodeFormat, uint8_t, uint8_t, uint8_t, uint8_t, BMDTimecodeFlags) override { return E_NOTIMPL; }
    HRESULT SetAncillaryData(IDeckLinkVideoFrameAncillary *) override { return E_NOTIMPL; }
    HRESULT SetTimecodeUserBits(BMDTimecodeFormat, BMDTimecodeUserBits) override { return E_NOTIMPL; }
    const uint8_t *bytes() const { return data_.data(); }
private:
    std::atomic<ULONG> references_{1}; long width_, height_; std::vector<uint8_t> data_;
};

class CaptureCallback final : public IDeckLinkInputCallback {
public:
    CaptureCallback(IDeckLinkInput *input, BMDVideoConnection connection, BMDVideoInputFlags flags, BMDDisplayMode initialMode,
                    CDeckLinkFrameCallback onFrame, CDeckLinkAudioCallback onAudio, CDeckLinkErrorCallback onError, void *context)
        : input_(input), converter_(loadFactories().converter()), connection_(connection), flags_(flags),
          frame_(onFrame), audio_(onAudio), error_(onError), context_(context), currentMode_(initialMode), currentPixels_(bmdFormat8BitYUV) {
        if (!converter_) throw std::runtime_error("Nie można utworzyć konwertera obrazu DeckLink.");
        input_->AddRef();
        try { worker_ = std::thread([this] { reconfigurationLoop(); }); }
        catch (...) { input_->Release(); throw; }
    }
    ~CaptureCallback() override { shutdown(); input_->Release(); }
    HRESULT QueryInterface(REFIID iid, LPVOID *out) override {
        if (!out) return E_POINTER; *out = nullptr;
        if (equalID(iid, IID_IDeckLinkInputCallback) || equalID(iid, CFUUIDGetUUIDBytes(IUnknownUUID))) {
            *out = static_cast<IDeckLinkInputCallback *>(this); AddRef(); return S_OK;
        }
        return E_NOINTERFACE;
    }
    ULONG AddRef() override { return ++references_; }
    ULONG Release() override { auto count = --references_; if (!count) delete this; return count; }
    bool active() const { return active_.load(); }
    void shutdown() {
        active_.store(false);
        { std::lock_guard<std::mutex> guard(requestLock_); quitting_ = true; pending_.reset(); }
        requestReady_.notify_all();
        if (worker_.joinable()) worker_.join();
    }
    HRESULT VideoInputFormatChanged(BMDVideoInputFormatChangedEvents, IDeckLinkDisplayMode *mode, BMDDetectedVideoInputFormatFlags detected) override {
        if (!active() || !mode) return S_OK;
        if (detected & bmdDetectedVideoInputDualStream3D) { notify("Podgląd DeckLink nie obsługuje sygnału stereoskopowego 3D."); return S_OK; }
        const BMDPixelFormat pixels = detected & bmdDetectedVideoInputRGB444 ? bmdFormat10BitRGB : bmdFormat8BitYUV;
        // SDK callbacks never block on StopStreams. A worker serializes format changes.
        {
            std::lock_guard<std::mutex> guard(requestLock_);
            if (!quitting_ && (currentMode_ != mode->GetDisplayMode() || currentPixels_ != pixels))
                pending_ = Format{mode->GetDisplayMode(), pixels};
        }
        requestReady_.notify_one(); return S_OK;
    }
    HRESULT VideoInputFrameArrived(IDeckLinkVideoInputFrame *video, IDeckLinkAudioInputPacket *audio) override {
        if (!active()) return S_OK;
        if (audio && audio_) {
            void *bytes = nullptr; BMDTimeValue time = 0;
            if (audio->GetBytes(&bytes) == S_OK && bytes && audio->GetPacketTime(&time, 1000000000) == S_OK)
                audio_(context_, static_cast<const uint8_t *>(bytes), static_cast<int32_t>(audio->GetSampleFrameCount()), time);
            else notify("Nie można odczytać pakietu audio lub jego znacznika czasu DeckLink.");
        }
        if (!active() || !video) return S_OK;
        if (video->GetFlags() & bmdFrameHasNoInputSource) {
            if (!noSignal_.exchange(true)) notify("Brak sygnału obrazu UltraStudio/DeckLink. Sprawdź wejście SDI/HDMI i format sygnału.");
            return S_OK;
        }
        noSignal_.store(false);
        try {
            const long width = video->GetWidth(), height = video->GetHeight();
            if (width <= 0 || height <= 0 || width > 8192 || height > 4320) throw std::runtime_error("Nieobsługiwany rozmiar klatki DeckLink.");
            std::lock_guard<std::mutex> guard(frameLock_);
            if (!converted_ || converted_->GetWidth() != width || converted_->GetHeight() != height)
                converted_ = Ref<BGRAFrame>(new BGRAFrame(width, height));
            check(converter_->ConvertFrame(video, converted_.get()), "Nie można przekonwertować klatki DeckLink do BGRA");
            BMDTimeValue time = 0, duration = 0;
            check(video->GetStreamTime(&time, &duration, 1000000000), "Nie można odczytać znacznika czasu klatki DeckLink");
            if (active() && frame_) frame_(context_, converted_->bytes(), static_cast<int32_t>(width), static_cast<int32_t>(height), static_cast<int32_t>(width * 4), time, duration);
        } catch (const std::exception &e) { if (!conversionError_.exchange(true)) notify(e.what()); }
        catch (...) { if (!conversionError_.exchange(true)) notify("Nieznany błąd konwersji obrazu DeckLink."); }
        return S_OK;
    }
private:
    struct Format { BMDDisplayMode mode; BMDPixelFormat pixels; };
    void notify(const std::string &text) { if (active() && error_) error_(context_, text.c_str()); }
    void reconfigurationLoop() {
        for (;;) {
            Format format;
            {
                std::unique_lock<std::mutex> guard(requestLock_);
                requestReady_.wait(guard, [this] { return quitting_ || pending_.has_value(); });
                if (quitting_) return;
                format = *pending_; pending_.reset();
                if (format.mode == currentMode_ && format.pixels == currentPixels_) continue;
            }
            try {
                bool supported = false; BMDDisplayMode actual{};
                check(input_->DoesSupportVideoMode(connection_, format.mode, format.pixels, bmdNoVideoInputConversion, bmdSupportedVideoModeDefault, &actual, &supported), "Nie można sprawdzić wykrytego formatu DeckLink");
                if (!supported) throw std::runtime_error("UltraStudio/DeckLink nie obsługuje wykrytego formatu sygnału lub przestrzeni RGB/YUV.");
                if (!active()) return;
                check(input_->StopStreams(), "Nie można zatrzymać capture przed zmianą formatu");
                if (!active()) return;
                check(input_->EnableVideoInput(format.mode, format.pixels, flags_), "Nie można ustawić wykrytego formatu DeckLink");
                check(input_->FlushStreams(), "Nie można wyczyścić bufora DeckLink");
                if (!active()) return;
                check(input_->StartStreams(), "Nie można wznowić capture DeckLink");
                { std::lock_guard<std::mutex> guard(requestLock_); currentMode_ = format.mode; currentPixels_ = format.pixels; }
                conversionError_.store(false);
            } catch (const std::exception &e) { notify(e.what()); }
              catch (...) { notify("Nieznany błąd zmiany formatu DeckLink."); }
        }
    }
    std::atomic<ULONG> references_{1};
    IDeckLinkInput *input_;
    Ref<IDeckLinkVideoConversion> converter_;
    BMDVideoConnection connection_; BMDVideoInputFlags flags_;
    CDeckLinkFrameCallback frame_; CDeckLinkAudioCallback audio_; CDeckLinkErrorCallback error_; void *context_;
    std::atomic<bool> active_{true}, noSignal_{false}, conversionError_{false};
    std::mutex frameLock_; Ref<BGRAFrame> converted_;
    std::mutex requestLock_; std::condition_variable requestReady_; std::optional<Format> pending_;
    BMDDisplayMode currentMode_; BMDPixelFormat currentPixels_;
    bool quitting_ = false; std::thread worker_;
};
} // namespace

struct CDeckLinkSession {
    std::mutex lock;
    Ref<IDeckLink> device;
    Ref<IDeckLinkInput> input;
    Ref<CaptureCallback> callback;
    bool started = false;
    ~CDeckLinkSession() { stop(); }
    void stop() {
        // Do not hold callback locks while the SDK waits for callback completion.
        if (callback) callback->shutdown();
        if (input) { input->StopStreams(); input->SetCallback(nullptr); input->DisableVideoInput(); input->DisableAudioInput(); }
        callback.reset(); input.reset(); device.reset(); started = false;
    }
};

extern "C" {
void CDeckLinkFreeString(char *value) { std::free(value); }
CDeckLinkSession *CDeckLinkCreate() { try { return new CDeckLinkSession(); } catch (...) { return nullptr; } }
void CDeckLinkDestroy(CDeckLinkSession *session) { delete session; }
char *CDeckLinkCopyDevicesJSON(char **error) {
    if (error) *error = nullptr;
    try {
        Ref<IDeckLinkIterator> iterator(loadFactories().iterator());
        if (!iterator) throw std::runtime_error("DeckLink SDK nie może odczytać listy urządzeń. Sprawdź Desktop Video i podłączenie Thunderbolt.");
        std::ostringstream json; json << '['; bool first = true; uint32_t index = 0; IDeckLink *raw = nullptr;
        while (iterator->Next(&raw) == S_OK) {
            Ref<IDeckLink> device(raw); raw = nullptr;
            auto input = query<IDeckLinkInput>(device.get(), IID_IDeckLinkInput);
            if (input) {
                CFStringRef name = nullptr; check(device->GetDisplayName(&name), "Nie można odczytać nazwy urządzenia DeckLink");
                bool detection = false;
                auto attributes = query<IDeckLinkProfileAttributes>(device.get(), IID_IDeckLinkProfileAttributes);
                if (attributes) attributes->GetFlag(BMDDeckLinkSupportsInputFormatDetection, &detection);
                if (!first) json << ','; first = false;
                json << "{\"id\":" << index << ",\"name\":" << quoted(takeString(name)) << ",\"supportsFormatDetection\":" << (detection ? "true" : "false") << '}';
            }
            ++index;
        }
        json << ']'; char *value = copyString(json.str());
        if (!value) throw std::runtime_error("Brak pamięci podczas odczytu DeckLink.");
        return value;
    } catch (const std::exception &e) { report(error, e.what()); return nullptr; }
      catch (...) { report(error, "Nieznany błąd odczytu DeckLink."); return nullptr; }
}

int32_t CDeckLinkStart(CDeckLinkSession *session, uint32_t deviceIndex, uint32_t connection, uint32_t initialMode,
                     CDeckLinkFrameCallback onFrame, CDeckLinkAudioCallback onAudio, CDeckLinkErrorCallback onError, void *context, char **error) {
    if (error) *error = nullptr;
    if (!session) { report(error, "Brak sesji capture DeckLink."); return 0; }
    std::lock_guard<std::mutex> guard(session->lock);
    try {
        session->stop();
        if (!onFrame) throw std::runtime_error("Brak odbiorcy obrazu DeckLink.");
        if (connection != bmdVideoConnectionSDI && connection != bmdVideoConnectionHDMI) throw std::runtime_error("Wybierz wejście SDI lub HDMI.");
        session->device = deviceAt(deviceIndex);
        session->input = query<IDeckLinkInput>(session->device.get(), IID_IDeckLinkInput);
        if (!session->input) throw std::runtime_error("To urządzenie Blackmagic nie udostępnia capture.");
        auto config = query<IDeckLinkConfiguration>(session->device.get(), IID_IDeckLinkConfiguration);
        if (!config) throw std::runtime_error("DeckLink nie udostępnia wyboru wejścia SDI/HDMI.");
        check(config->SetInt(bmdDeckLinkConfigVideoInputConnection, connection), "Nie można wybrać wejścia SDI/HDMI");
        bool detection = false;
        auto attributes = query<IDeckLinkProfileAttributes>(session->device.get(), IID_IDeckLinkProfileAttributes);
        if (attributes) attributes->GetFlag(BMDDeckLinkSupportsInputFormatDetection, &detection);
        const BMDVideoInputFlags flags = detection ? bmdVideoInputEnableFormatDetection : bmdVideoInputFlagDefault;
        bool supported = false; BMDDisplayMode actual{};
        check(session->input->DoesSupportVideoMode(connection, initialMode, bmdFormat8BitYUV, bmdNoVideoInputConversion, bmdSupportedVideoModeDefault, &actual, &supported), "Nie można sprawdzić początkowego formatu capture");
        if (!supported) throw std::runtime_error("UltraStudio/DeckLink nie obsługuje wybranego początkowego trybu obrazu.");
        session->callback = Ref<CaptureCallback>(new CaptureCallback(session->input.get(), connection, flags, initialMode, onFrame, onAudio, onError, context));
        check(session->input->SetCallback(session->callback.get()), "Nie można ustawić odbioru klatek DeckLink");
        check(session->input->EnableVideoInput(initialMode, bmdFormat8BitYUV, flags), "Nie można uruchomić wejścia DeckLink (urządzenie może być używane przez inny program)");
        if (onAudio) {
            check(config->SetInt(bmdDeckLinkConfigAudioInputConnection, bmdAudioConnectionEmbedded), "Nie można wybrać embedded audio SDI/HDMI");
            check(session->input->EnableAudioInput(bmdAudioSampleRate48kHz, bmdAudioSampleType16bitInteger, 2), "Nie można uruchomić stereo audio DeckLink");
        }
        check(session->input->StartStreams(), "Nie można rozpocząć capture DeckLink");
        session->started = true; return 1;
    } catch (const std::exception &e) { session->stop(); report(error, e.what()); return 0; }
      catch (...) { session->stop(); report(error, "Nieznany błąd uruchamiania DeckLink."); return 0; }
}
void CDeckLinkStop(CDeckLinkSession *session) {
    if (!session) return; std::lock_guard<std::mutex> guard(session->lock); session->stop();
}
int32_t CDeckLinkIsRunning(CDeckLinkSession *session) {
    if (!session) return 0; std::lock_guard<std::mutex> guard(session->lock);
    return session->started && session->callback && session->callback->active();
}
} // extern C
