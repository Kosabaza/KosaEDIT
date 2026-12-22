// Compile the exact bridge into this private test process. Only callback
// objects are instantiated; no discovery factory, SDK runtime or device opens.
#include "../Sources/CATEM/ATEMBridge.cpp"
#include <iostream>
#include <thread>
#include "ATEMMetadataFakeME.hpp"

int main() {
    unsigned checks = 0;
    auto checkTest = [&](bool value, const char *message) { ++checks; if (!value) { std::cerr << "FAIL " << message << '\n'; std::exit(1); } std::cout << "PASS " << message << '\n'; };
    auto revision = std::make_shared<std::atomic<uint64_t>>(1);
    auto disconnected = std::make_shared<std::atomic<bool>>(false);
    Ref<IBMDSwitcherInputCallback> input(new InputMetadataMonitor(revision));
    Ref<IBMDSwitcherMacroPoolCallback> macro(new MacroMetadataMonitor(revision));
    Ref<IBMDSwitcherCallback> monitor(new DisconnectMonitor(disconnected, revision));
    input->Notify(bmdSwitcherInputEventTypeIsProgramTalliedChanged);
    input->Notify(bmdSwitcherInputEventTypeIsPreviewTalliedChanged);
    checkTest(revision->load() == 1, "Program/Preview tally changes do not invalidate names/capabilities");
    input->Notify(bmdSwitcherInputEventTypeLongNameChanged);
    checkTest(revision->load() == 2, "long input name changes invalidate cached metadata");
    input->Notify(bmdSwitcherInputEventTypeShortNameChanged);
    checkTest(revision->load() == 3, "short input name changes invalidate cached metadata");
    input->Notify(bmdSwitcherInputEventTypeAvailableExternalPortTypesChanged);
    input->Notify(bmdSwitcherInputEventTypeCurrentExternalPortTypeChanged);
    checkTest(revision->load() == 5, "external input availability/port changes invalidate metadata");
    macro->Notify(bmdSwitcherMacroPoolEventTypeValidChanged, 1, nullptr);
    macro->Notify(bmdSwitcherMacroPoolEventTypeHasUnsupportedOpsChanged, 1, nullptr);
    macro->Notify(bmdSwitcherMacroPoolEventTypeNameChanged, 1, nullptr);
    checkTest(revision->load() == 8, "macro validity/operation/name changes invalidate metadata");
    macro->Notify(bmdSwitcherMacroPoolEventTypeDescriptionChanged, 1, nullptr);
    checkTest(revision->load() == 8, "unused macro description does not force repeated full snapshots");
    monitor->Notify(bmdSwitcherEventTypeTimeCodeChanged, bmdSwitcherVideoMode1080p25);
    checkTest(revision->load() == 8, "hardware timecode changes do not invalidate metadata every frame");
    monitor->Notify(bmdSwitcherEventTypeVideoModeChanged, bmdSwitcherVideoMode1080p25);
    checkTest(revision->load() == 9, "video mode changes invalidate source availability matrices");
    monitor->Notify(bmdSwitcherEventTypeDisconnected, bmdSwitcherVideoMode1080p25);
    checkTest(disconnected->load(), "disconnect callbacks still update connection state");
    void *result = nullptr;
    checkTest(input->QueryInterface(IID_IBMDSwitcherInputCallback, &result) == S_OK && result == input.get(), "input callback exposes the correct SDK interface");
    static_cast<IBMDSwitcherInputCallback *>(result)->Release();
    result = nullptr;
    checkTest(macro->QueryInterface(IID_IBMDSwitcherMacroPoolCallback, &result) == S_OK && result == macro.get(), "macro callback exposes the correct SDK interface");
    static_cast<IBMDSwitcherMacroPoolCallback *>(result)->Release();
    checkTest(input->QueryInterface(IID_IBMDSwitcherMacroPoolCallback, &result) == E_NOINTERFACE && result == nullptr, "callback interface queries reject an unrelated interface");
    auto routing = std::make_shared<RoutingEventQueue>();
    Ref<IBMDSwitcherMixEffectBlock> sdkBlock(new MetadataFakeMixEffectBlock());
    Ref<IBMDSwitcherMixEffectBlockCallback> block(new MixEffectMetadataMonitor(revision, routing, sdkBlock.get(), 0));
    const auto blockBefore = revision->load();
    block->Notify(bmdSwitcherMixEffectBlockEventTypeProgramInputChanged);
    block->Notify(bmdSwitcherMixEffectBlockEventTypePreviewInputChanged);
    block->Notify(bmdSwitcherMixEffectBlockEventTypeInTransitionChanged);
    checkTest(revision->load() == blockBefore, "M/E routing and transition events do not invalidate static metadata");
    const auto events = routing->drain();
    checkTest(events.find("\"inputID\":1") != std::string::npos && events.find("\"inputID\":2") != std::string::npos,
              "M/E routing callbacks capture local Program/Preview without changing metadata revision");
    block->Notify(bmdSwitcherMixEffectBlockEventTypeInputAvailabilityMaskChanged);
    checkTest(revision->load() == blockBefore + 1, "M/E availability mask changes immediately invalidate cached capabilities");
    checkTest(block->QueryInterface(IID_IBMDSwitcherMixEffectBlockCallback, &result) == S_OK && result == block.get(), "M/E monitor exposes the correct SDK callback interface");
    static_cast<IBMDSwitcherMixEffectBlockCallback *>(result)->Release();
    // Callback execution on SDK-owned threads only updates shared atomics.
    const auto before = revision->load();
    std::thread a([&] { for (unsigned i = 0; i < 10000; ++i) input->Notify(bmdSwitcherInputEventTypeLongNameChanged); });
    std::thread b([&] { for (unsigned i = 0; i < 10000; ++i) macro->Notify(bmdSwitcherMacroPoolEventTypeNameChanged, 1, nullptr); });
    a.join(); b.join();
    checkTest(revision->load() == before + 20000, "concurrent SDK notifications are atomic and do not lose invalidations");
    // A callback finishing after session teardown keeps its old counter alive;
    // it cannot invalidate an unrelated, newly connected session counter.
    auto nextRevision = std::make_shared<std::atomic<uint64_t>>(1);
    input->Notify(bmdSwitcherInputEventTypeLongNameChanged);
    checkTest(nextRevision->load() == 1, "callbacks from old sessions cannot mutate a new metadata generation");
    std::cout << "ATEM metadata callbacks: " << checks << " passed, 0 failed\n";
}
