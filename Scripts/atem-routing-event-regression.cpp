// Pure queue/callback lifetime harness: no runtime SDK loading or network calls.
#include "../Sources/CATEM/ATEMBridge.cpp"
#include <cassert>
#include <iostream>
#include <thread>

static size_t eventCount(const std::string &json) {
    size_t count = 0, cursor = 0;
    while ((cursor = json.find("\"inputID\":", cursor)) != std::string::npos) { ++count; cursor += 10; }
    return count;
}
static uint64_t droppedCount(const std::string &json) {
    const auto marker = json.find("\"droppedCount\":");
    assert(marker != std::string::npos);
    return std::stoull(json.substr(marker + 15));
}
int main() {
    RoutingEventQueue queue;
    for (uint64_t index = 0; index < 4100; ++index) queue.push(0, 0, index);
    const auto first = queue.drain();
    assert(eventCount(first) == 4096 && droppedCount(first) == 4);
    assert(first.find("\"inputID\":4,") != std::string::npos);
    assert(first.find("\"inputID\":4099,") != std::string::npos);
    assert(first.find("\"inputID\":3,") == std::string::npos);
    assert(eventCount(queue.drain()) == 0 && droppedCount(queue.drain()) == 0);
    std::atomic<int> finished{0};
    std::vector<std::thread> producers;
    for (int worker = 0; worker < 4; ++worker) producers.emplace_back([&queue, &finished, worker] {
        for (uint64_t index = 0; index < 16000; ++index) queue.push(uint32_t(worker % 3), uint32_t(worker), uint64_t(worker) * 16000 + index);
        ++finished;
    });
    uint64_t observed = 0, dropped = 0;
    while (finished.load() != 4) {
        const auto batch = queue.drain(); observed += eventCount(batch); dropped += droppedCount(batch);
        std::this_thread::yield();
    }
    for (auto &producer : producers) producer.join();
    const auto last = queue.drain(); observed += eventCount(last); dropped += droppedCount(last);
    assert(observed + dropped == 64000);
    assert(queue.count == 0);
    std::cout << "ATEM routing event queue: bounded retention, oldest eviction, drain reset, concurrent producer accounting passed (64000 events).\n";
}
