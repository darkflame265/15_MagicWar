#include "../../native/army_workers.hpp"
#include <cassert>
#include <iostream>
int main() {
 for(int pass=0;pass<3;++pass) {
  for(int iteration=0;iteration<2000;++iteration) {
   const int n=iteration%257+1, lanes=iteration%6+1;
   std::vector<int> result(n,0);
   ArmyWorkers::instance().parallel(n,lanes,[&](int begin,int end) {
    for(int i=begin;i<end;++i) result[i]+=i+1;
   });
   for(int i=0;i<n;++i) assert(result[i]==i+1);
  }
  ArmyWorkers::shutdown();
 }
 std::cout<<"PASS: 6000 worker batches, 3 shutdown/restart cycles\n";
}
