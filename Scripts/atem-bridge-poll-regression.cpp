// The production bridge is compiled into a private process with in-memory SDK
// interfaces. No discovery runtime, host, socket or physical hardware is used.
#include "../Sources/CATEM/ATEMBridge.cpp"
#include <iostream>
#include <chrono>
#include <condition_variable>
#include <future>
struct GetterCounters { unsigned names=0, availability=0, inputIDs=0, macros=0, program=0, preview=0, transition=0, videoMode=0, dispatches=0; } calls;
static BMDSwitcherInputId fakeProgram=1, fakePreview=2;
static bool fakeTransition=false;
static BMDSwitcherInputAvailability fakeAvailability=static_cast<BMDSwitcherInputAvailability>(~uint32_t(0));
static std::string fakeName="Private camera";
static std::mutex gateLock;
static std::condition_variable gateCondition;
static bool gateEnabled=false,gateEntered=false,gateOpen=false;
static void metadataReadGate(){std::unique_lock<std::mutex>lock(gateLock);if(!gateEnabled)return;gateEntered=true;gateCondition.notify_all();gateCondition.wait(lock,[]{return gateOpen;});}
#include "ATEMFakeInterfaces.hpp"
int main() {
    unsigned checks=0;
    auto verify=[&](bool value,const char* name){++checks;if(!value){std::cerr<<"FAIL "<<name<<'\n';std::exit(1);}std::cout<<"PASS "<<name<<'\n';};
    CATEMSession session;
    session.switcher=Ref<IBMDSwitcher>(new FakeSwitcher());
    session.disconnected->store(false);
    for(unsigned i=0;i<152;++i){ const auto id=i<128?i:8000+i-128;auto input=new FakeInput(id);session.inputs.emplace_back(input);session.inputByID[id]=input; }
    for(unsigned i=0;i<4;++i)session.blocks.emplace_back(new FakeMixEffectBlock());
    for(unsigned i=0;i<24;++i)session.auxiliaries.push_back({8000+i,"Private AUX",Ref<IBMDSwitcherInputAux>(new FakeInputAux())});
    session.macroPool=Ref<IBMDSwitcherMacroPool>(new FakeMacroPool());
    session.macroControl=Ref<IBMDSwitcherMacroControl>(new FakeMacroControl());
    const auto full=snapshot(session);
    verify(calls.names==304&&calls.availability==152&&calls.inputIDs==152&&calls.macros==301,"full SDK metadata snapshot retains every name availability source ID and macro query");
    verify(full.find("\"sdkID\":8000,\"name\":\"Private camera\"")!=std::string::npos,"AUX descriptor uses the current input name rather than its connection-time name");
    fakeName="Renamed AUX";const auto renamed=snapshot(session);
    verify(renamed.find("\"sdkID\":8000,\"name\":\"Renamed AUX\"")!=std::string::npos,"a later full snapshot reflects live AUX name changes without reconnecting");
    calls={}; const auto light=outputState(session);
    verify(calls.names==0&&calls.availability==0&&calls.inputIDs==0&&calls.macros==0,"routing poll makes no static input macro or CFString getter calls");
    verify(calls.program==4&&calls.preview==4&&calls.transition==4&&calls.videoMode==1,"routing poll reads every current Program Preview transition and video mode");
    verify(light.find("\"program\":[1,1,1,1]")!=std::string::npos&&light.find("\"preview\":[2,2,2,2]")!=std::string::npos,"dynamic JSON contains exact live Program and Preview IDs");
    fakeProgram=6;fakePreview=7;fakeTransition=true;
    const auto changed=outputState(session);
    verify(changed.find("\"program\":[6,6,6,6]")!=std::string::npos&&changed.find("\"inTransition\":[true,true,true,true]")!=std::string::npos,"next routing poll observes cuts and AUTO transition changes");
    fakeTransition=false;calls={};char* error=nullptr;
    verify(CATEMExecute(&session,CATEMCommandProgram,0,5,CATEMTransitionCut,0,&error)==1,"exact production command bridge still dispatches a valid camera CUT");
    verify(calls.availability==1&&calls.inputIDs==0&&calls.dispatches==1,"CUT checks live source availability without linearly requesting all source IDs");
    fakeAvailability=static_cast<BMDSwitcherInputAvailability>(0);calls={};
    verify(CATEMExecute(&session,CATEMCommandProgram,0,5,CATEMTransitionCut,0,&error)==0&&calls.dispatches==0,"changed live availability rejects CUT despite cached UI metadata");
    CATEMFreeString(error);error=nullptr;fakeAvailability=static_cast<BMDSwitcherInputAvailability>(~uint32_t(0));
    fakeTransition=true;calls={};
    verify(CATEMExecute(&session,CATEMCommandProgram,0,5,CATEMTransitionCut,0,&error)==0&&calls.dispatches==0,"an in-progress transition still rejects the next Program camera command");
    CATEMFreeString(error);error=nullptr;fakeTransition=false;
    auto measure=[&](bool all){auto begin=std::chrono::steady_clock::now();std::size_t bytes=0;for(unsigned i=0;i<1000;++i)bytes+=(all?snapshot(session):outputState(session)).size();auto duration=std::chrono::duration<double,std::milli>(std::chrono::steady_clock::now()-begin).count()/1000;std::cout<<"BENCH bridge "<<(all?"full":"dynamic")<<" ms_per_poll="<<duration<<" bytes="<<bytes/1000<<'\n';return duration;};
    const auto before=measure(true),after=measure(false);
    verify(after<before,"actual bridge serialization and SDK getter path is faster for dynamic polling");
    // A full SDK metadata read can be slow. Commands must retain serialized
    // ordering and live permission checks rather than racing that read.
    calls={};gateEnabled=true;
    auto metadata=std::async(std::launch::async,[&]{char*error=nullptr;auto json=CATEMCopySnapshotJSON(&session,&error);const bool ok=json!=nullptr;CATEMFreeString(json);CATEMFreeString(error);return ok;});
    {std::unique_lock<std::mutex>lock(gateLock);verify(gateCondition.wait_for(lock,std::chrono::seconds(2),[]{return gateEntered;}),"fake full metadata read enters its private gate");}
    auto command=std::async(std::launch::async,[&]{char*error=nullptr;const auto ok=CATEMExecute(&session,CATEMCommandProgram,0,6,CATEMTransitionCut,0,&error);CATEMFreeString(error);return ok;});
    verify(command.wait_for(std::chrono::milliseconds(20))==std::future_status::timeout,"concurrent CUT waits for serialized snapshot rather than calling SDK from a second thread");
    {std::lock_guard<std::mutex>lock(gateLock);gateOpen=true;gateCondition.notify_all();}
    verify(metadata.get()&&command.get()==1&&calls.dispatches==1&&fakeProgram==6,"queued CUT executes exactly once after slow metadata read without losing live routing state");
    gateEnabled=false;
    session.disconnected->store(true);
    bool failed=false;try{outputState(session);}catch(...){failed=true;}
    verify(failed,"dynamic output state rejects a disconnected SDK session");
    std::cout<<"ATEM bridge routing: "<<checks<<" passed, 0 failed\n";
}
