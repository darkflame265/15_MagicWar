#include "thread_work_clock.hpp"
#ifdef _WIN32
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#elif defined(__unix__) || defined(__APPLE__)
#include <time.h>
#endif
namespace ThreadWork {
Stamp now(){
 Stamp out;
#ifdef _WIN32
 HANDLE thread=GetCurrentThread();
 FILETIME creation,exit,kernel,user;
 if(GetThreadTimes(thread,&creation,&exit,&kernel,&user)){
  const auto ticks=[](FILETIME t){return (uint64_t(t.dwHighDateTime)<<32)|t.dwLowDateTime;};
  out.cpu_ns=(ticks(kernel)+ticks(user))*100;out.valid|=CPU;
 }
 ULONG64 cycles=0;
 if(QueryThreadCycleTime(thread,&cycles)){out.cycles=cycles;out.valid|=CYCLES;}
#elif defined(CLOCK_THREAD_CPUTIME_ID)
 timespec ts{};
 if(clock_gettime(CLOCK_THREAD_CPUTIME_ID,&ts)==0){out.cpu_ns=uint64_t(ts.tv_sec)*1000000000ull+ts.tv_nsec;out.valid|=CPU;}
#endif
 return out;
}
}
