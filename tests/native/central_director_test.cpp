#define main legacy_independent_main
#include "independent_battle_test.cpp"
#undef main

static void director_commands(){
 Core c;
 std::vector<UnitInit> units={
  {1,0,Cleric,0,0,false,{120,100},{1,0},20,16},
  {2,0,Shield,1,0,false,{160,100},{1,0},20,17},
  {3,0,Cleric,2,0,true,{120,180},{1,0},20,16},
  {4,0,Skeleton,3,0,true,{160,180},{1,0},10,16},
  {5,1,Archer,4,0,false,{900,900},{-1,0},20,16}
 };
 assert(c.setup(units,{0,0},{1200,1200},false,true));
 c.step({{Hit,2,5,{1,0}},{Hit,4,20,{1,0}}});
 auto a=c.snapshot();assert(a.centralized&&a.director_updates==1&&a.units[3].hp==0);
 for(int i=0;i<240;++i)c.step();
 auto b=c.snapshot();
 assert(b.event_counts[Heal]>0&&b.event_counts[Revive]>0&&b.units[3].hp>0);
 assert(b.director_updates==41&&b.director_commands>0);
 // External player shot continues to resolve on a real individual body.
 Core player;assert(player.setup({units[4]},{0,0},{1200,1200},false,true));
 player.step({{PlayerShot,0,30,{1,0},{875,900}}});
 assert(player.snapshot().event_counts[Death]==1);
 // Geometry is still authoritative, even with central flow directions.
 Core wall;
 const std::vector<UnitInit> pair={
  {1,0,Skeleton,0,0,true,{100,200},{1,0},30,16},
  {2,1,Skeleton,1,0,true,{300,200},{-1,0},30,16}
 };
 assert(wall.setup(pair,{0,0},{600,600},false,true));
 wall.set_terrain({{200,0},{200,600}},true,true,true);
 for(int i=0;i<180;++i)wall.step();
 auto w=wall.snapshot();
 assert(w.units[0].position.x<=184.1f&&w.units[1].position.x>=215.9f&&w.event_counts[Damage]==0);
 std::cout<<"PASS director heal, raise, player shot, obstacle, 10Hz orders\n";
}
static void director_thread(){
 auto units=roster(200);
 Runner a,b;assert(a.setup(units,{0,0},{2600,1080},true,false,true));assert(b.setup(units,{0,0},{2600,1080},true,true,true));
 for(int i=0;i<360;++i){
  std::vector<Command> commands;
  if(i%47==0)commands.push_back({Hit,units[i%units.size()].id,3,{1,0}});
  assert(a.submit(commands));
  while(!b.submit(commands))std::this_thread::yield();
 }
 b.drain();auto x=a.read(),y=b.read();
 assert(x->hash==y->hash&&x->tick==360&&y->tick==360);
 assert(x->event_counts[Damage]>0&&x->event_counts[Shot]>0&&x->event_counts[Death]>0);
 std::cout<<"PASS director serial/worker deterministic checksum "<<x->hash<<"\n";
}
int main(){
 director_commands();director_thread();
 for(int n:{200,500,1000,2000})for(int rep=0;rep<3;++rep)for(int variant=0;variant<2;++variant){
  bool director=(variant+rep)%2!=0;
  auto units=roster(n);Core c;assert(c.setup(units,{0,0},{2400.f+float(n/100)*100,1080},true,director));
  for(int i=0;i<120;++i)c.step();
  auto a=c.snapshot();auto start=std::chrono::steady_clock::now();
  std::vector<double> ms;ms.reserve(600);
  for(int i=0;i<600;++i){
   auto t=std::chrono::steady_clock::now();c.step();
   ms.push_back(std::chrono::duration<double,std::milli>(std::chrono::steady_clock::now()-t).count());
  }
  const auto elapsed=std::chrono::duration<double,std::milli>(std::chrono::steady_clock::now()-start).count();
  auto b=c.snapshot();std::sort(ms.begin(),ms.end());
  assert(b.event_counts[Damage]>a.event_counts[Damage]&&b.event_counts[Shot]>a.event_counts[Shot]);
  assert(b.tick==720&&b.allies+b.enemies>n*9/10);
  std::cout<<std::fixed<<std::setprecision(5)<<"DIRECTOR_AB n="<<n<<" rep="<<rep<<" director="<<director
   <<" mean_ms="<<elapsed/600<<" p95_ms="<<ms[569]<<" p99_ms="<<ms[593]
   <<" shots="<<b.event_counts[Shot]-a.event_counts[Shot]<<" damage_events="<<b.event_counts[Damage]-a.event_counts[Damage]
   <<" deaths="<<b.event_counts[Death]-a.event_counts[Death]<<" checks="<<b.checks-a.checks
   <<" plan_ms="<<double(b.director_us-a.director_us)/600/1000
   <<" commands="<<b.director_commands-a.director_commands<<"\n";
 }
}
