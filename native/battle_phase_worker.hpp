#pragma once
#include <thread>
#include <mutex>
#include <condition_variable>
#include <functional>
#include <utility>
// Single persistent native simulation phase worker. It never touches
// SceneTree, rendering, Variant arrays or mutable gameplay state.
// Start/finish are main-thread operations; one immutable job is in flight.
class BattlePhaseWorker {
 std::mutex mutex;
 std::condition_variable wake,done;
 std::function<void()> job;
 bool ready=false,busy=false,stopping=false;
 std::thread thread;
 void loop(){
  std::unique_lock<std::mutex> lock(mutex);
  for(;;){
   wake.wait(lock,[&]{return stopping||ready;});
   if(stopping)return;
   auto task=std::move(job);ready=false;
   lock.unlock();task();lock.lock();
   busy=false;done.notify_all();
  }
 }
public:
 BattlePhaseWorker():thread([this]{loop();}){}
 ~BattlePhaseWorker(){
  finish();
  {std::lock_guard<std::mutex> lock(mutex);stopping=true;}
  wake.notify_one();thread.join();
 }
 BattlePhaseWorker(const BattlePhaseWorker&)=delete;
 BattlePhaseWorker& operator=(const BattlePhaseWorker&)=delete;
 void start(std::function<void()> task){
  finish();
  {std::lock_guard<std::mutex> lock(mutex);job=std::move(task);ready=busy=true;}
  wake.notify_one();
 }
 void finish(){
  std::unique_lock<std::mutex> lock(mutex);done.wait(lock,[&]{return !busy;});
 }
};
