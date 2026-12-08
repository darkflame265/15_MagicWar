#pragma once
#include <algorithm>
#include <vector>
#include <thread>
#include <mutex>
#include <condition_variable>
#include <functional>
#include <memory>

// Persistent workers operate exclusively on immutable numeric snapshots.
// Main thread participates, and all workers join the phase before any gameplay writes.
class ArmyWorkers {
 std::mutex mutex, dispatch_mutex;
 std::condition_variable wake, done;
 std::vector<std::thread> workers;
 std::function<void(int,int)> job;
 int generation=0, pending=0, count=0, lanes=1;
 bool stopping=false;
 void run(int index) {
  int seen=0;
  std::unique_lock<std::mutex> lock(mutex);
  for (;;) {
   wake.wait(lock,[&]{return stopping || generation!=seen;});
   if(stopping) return;
   seen=generation;
   if(index>=lanes) continue;
   auto task=job; const int n=count, l=lanes;
   lock.unlock();
   task(n*index/l,n*(index+1)/l);
   lock.lock();
   if(--pending==0) done.notify_one();
  }
 }
public:
 ArmyWorkers() {
  for(int i=1;i<6;++i) workers.emplace_back([this,i]{run(i);});
 }
 ~ArmyWorkers() {
  { std::lock_guard<std::mutex> lock(mutex); stopping=true; }
  wake.notify_all();
  for(auto &w:workers) if(w.joinable()) w.join();
 }
 void parallel(int n,int requested,const std::function<void(int,int)> &task) {
  const int l=std::min({6,requested,n});
  if(l<=1) {task(0,n);return;}
  std::lock_guard<std::mutex> serial(dispatch_mutex);
  {std::lock_guard<std::mutex> lock(mutex); job=task; count=n; lanes=l; pending=l-1; ++generation;}
  wake.notify_all();
  task(0,n/l);
  std::unique_lock<std::mutex> lock(mutex);
  done.wait(lock,[&]{return pending==0;});
  job={};
 }
 static std::unique_ptr<ArmyWorkers> &storage() {
  static std::unique_ptr<ArmyWorkers> pool;
  return pool;
 }
 static ArmyWorkers &instance() {
  auto &pool=storage();if(!pool)pool=std::make_unique<ArmyWorkers>();return *pool;
 }
 static void shutdown() {storage().reset();}
};
