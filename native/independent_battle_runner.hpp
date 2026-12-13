#pragma once
#include "independent_battle_core.hpp"
#include "thread_work_clock.hpp"
#include <thread>
#include <mutex>
#include <condition_variable>
#include <memory>
#include <deque>
#include <chrono>
#include <atomic>

namespace IndependentBattle {
// One owner thread for the entire Core. The main thread sees immutable
// published snapshots. Readers retain shared ownership even after a new
// publication. No render or Godot call is made by this worker.
class Runner {
 Core core;
 std::mutex lock;
 std::condition_variable wake,finished;
 std::thread worker;
 std::deque<std::vector<Command>> queue;
 std::vector<Event> pending_events;
 std::shared_ptr<const Snapshot> published;
 // Two reusable snapshot buffers, with copy-on-write allocation only if
 // a renderer still holds the buffer scheduled for writing.
 std::shared_ptr<Snapshot> buffers[2];
 int write_index=0;
 uint64_t buffer_reallocations=0;
 bool stop=false,async=false;
 uint64_t accepted=0,completed=0,rejected=0,max_backlog=0;
 uint64_t compute_us=0,compute_max_us=0,publish_us=0;
 std::atomic<bool> work_profiling{false};
 ThreadWork::Totals compute_work,publish_work;
 void run(std::vector<Command> commands){
  using C=std::chrono::steady_clock;
  const bool profile=work_profiling.load(std::memory_order_relaxed);
  auto cpu_start=profile?ThreadWork::now():ThreadWork::Stamp{};
  auto start=C::now();core.step(commands);
  auto mid=C::now();
  auto cpu_mid=profile?ThreadWork::now():ThreadWork::Stamp{};
  auto &next= buffers[write_index];
  bool allocated=false;
  if(!next||next.use_count()!=1){next=std::make_shared<Snapshot>();allocated=true;}
  core.snapshot_into(*next);
  auto end=C::now();
  auto cpu_end=profile?ThreadWork::now():ThreadWork::Stamp{};
  uint64_t elapsed=std::chrono::duration_cast<std::chrono::microseconds>(mid-start).count();
  std::lock_guard<std::mutex> guard(lock);
  if(profile){compute_work.add(cpu_start,cpu_mid);publish_work.add(cpu_mid,cpu_end);}
  compute_us+=elapsed;compute_max_us=std::max(compute_max_us,elapsed);
  publish_us+=std::chrono::duration_cast<std::chrono::microseconds>(end-mid).count();
  // Consumers drain ordered gameplay events independently of rendering.
  pending_events.insert(pending_events.end(),next->events.begin(),next->events.end());
  published=next;write_index=1-write_index;if(allocated)++buffer_reallocations;++completed;finished.notify_all();
 }
 void loop(){
  for(;;){
   std::vector<Command> commands;
   {std::unique_lock<std::mutex> guard(lock);wake.wait(guard,[&]{return stop||!queue.empty();});
    if(stop&&queue.empty())return;commands=std::move(queue.front());queue.pop_front();}
   run(std::move(commands));
  }
 }
public:
 struct Stats{uint64_t accepted,completed,rejected,max_backlog,compute_us,compute_max_us,publish_us,buffer_reallocations;ThreadWork::Totals compute_work,publish_work;};
 ~Runner(){shutdown();}
 bool setup(const std::vector<UnitInit>&units,Vec lo,Vec hi,bool refill,bool threaded,bool director=false,bool campaign=false){
  shutdown();if(!core.setup(units,lo,hi,refill,director,campaign))return false;
  {std::lock_guard<std::mutex> guard(lock);stop=false;async=threaded;accepted=completed=rejected=max_backlog=compute_us=compute_max_us=publish_us=0;work_profiling=false;compute_work={};publish_work={};pending_events.clear();buffers[0]=std::make_shared<Snapshot>();buffers[1]=std::make_shared<Snapshot>();core.snapshot_into(*buffers[0]);published=buffers[0];write_index=1;buffer_reallocations=0;}
  if(async)worker=std::thread([this]{loop();});return true;
 }
 bool configure_director_recovery(bool enabled){
  std::lock_guard<std::mutex> guard(lock);
  if(stop||!published||accepted!=0)return false;
  core.set_director_recovery(enabled);return true;
 }
 bool configure_terrain(const std::vector<Vec>& endpoints,bool enable_detours,bool block_attacks,bool improve_motion){
  std::lock_guard<std::mutex> guard(lock);
  if(stop||!published||accepted!=0)return false;
  core.set_terrain(endpoints,enable_detours,block_attacks,improve_motion);
  return true;
 }
 bool configure_landing_footprints(const std::vector<std::vector<Vec>>& polygons){
  std::lock_guard<std::mutex> guard(lock);
  if(stop||!published||accepted!=0)return false;
  core.set_landing_footprints(polygons);return true;
 }
 // Backpressure is explicit. Callers must retry a rejected tick, never
 // silently drop it. Queued commands remain with the caller until accepted.
 bool submit(const std::vector<Command>&commands={}){
  {std::lock_guard<std::mutex> guard(lock);
   if(stop||!published)return false;
   if(accepted-completed>=3){++rejected;return false;}
   ++accepted;max_backlog=std::max(max_backlog,accepted-completed);
   if(async){queue.push_back(commands);wake.notify_one();return true;}
  }
  run(commands);return true;
 }
 void drain(){std::unique_lock<std::mutex> guard(lock);finished.wait(guard,[&]{return completed==accepted;});}
 void shutdown(){
  {std::lock_guard<std::mutex> guard(lock);stop=true;wake.notify_all();}
  if(worker.joinable())worker.join();
  std::lock_guard<std::mutex> guard(lock);queue.clear();published.reset();buffers[0].reset();buffers[1].reset();pending_events.clear();
 }
 std::shared_ptr<const Snapshot> read(){std::lock_guard<std::mutex> guard(lock);return published;}
 std::vector<Event> take_events(){std::lock_guard<std::mutex> guard(lock);std::vector<Event> result;result.swap(pending_events);return result;}
 void set_work_profiling(bool enabled){drain();work_profiling=enabled;}
 Stats stats(){std::lock_guard<std::mutex> guard(lock);return {accepted,completed,rejected,max_backlog,compute_us,compute_max_us,publish_us,buffer_reallocations,compute_work,publish_work};}
};
}
