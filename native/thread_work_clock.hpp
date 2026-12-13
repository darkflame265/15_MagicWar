#pragma once
#include <cstdint>
namespace ThreadWork {
enum : unsigned { CPU=1, CYCLES=2 };
struct Stamp {uint64_t cpu_ns=0,cycles=0;unsigned valid=0;};
// Current thread only. No wall-clock fallback for unavailable clocks.
Stamp now();
struct Totals {
 uint64_t samples=0,cpu_samples=0,cycle_samples=0,cpu_ns=0,cycles=0;
 void add(Stamp a,Stamp b){
  ++samples;
  if((a.valid&b.valid&CPU)&&b.cpu_ns>=a.cpu_ns){++cpu_samples;cpu_ns+=b.cpu_ns-a.cpu_ns;}
  if((a.valid&b.valid&CYCLES)&&b.cycles>=a.cycles){++cycle_samples;cycles+=b.cycles-a.cycles;}
 }
};
struct Scope {
 Totals* total;Stamp start;
 explicit Scope(Totals* t):total(t),start(t?now():Stamp{}){}
 ~Scope(){if(total)total->add(start,now());}
 Scope(const Scope&)=delete;Scope& operator=(const Scope&)=delete;
};
}
