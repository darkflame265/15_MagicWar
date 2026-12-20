#pragma once
#include <map>
#include "projectile_contact_kernel.hpp"
#include "campaign_player_pressure.hpp"
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <limits>
#include <vector>
#include <array>
#include <unordered_map>
#include <cstring>
#include <chrono>
#if defined(_MSC_VER) && defined(_M_X64)
#include <intrin.h>
#endif

// Engine 5 experimental open-field fixture, NOT a parity port of campaign
// tactics. Pure C++ ownership, stable IDs and deterministic sequential ticks.
// No Godot objects, callbacks, clocks or rendering calls in this module.
namespace IndependentBattle {
constexpr float INF=std::numeric_limits<float>::infinity();
constexpr float DT=1.f/60.f;
constexpr float SWORD_CHARGE_COOLDOWN=4.f;
constexpr float KNIGHT_COMBO_RANGE=300.f,KNIGHT_FOLLOW_RANGE=720.f,KNIGHT_COMBO_SPEED=1200.f;
constexpr uint64_t KNIGHT_FIRST_PREP=36,KNIGHT_NEXT_PREP=27,KNIGHT_LOCK=9,KNIGHT_TRAVEL=18,KNIGHT_REST=150,KNIGHT_COOLDOWN=600,KNIGHT_REPATH=6,KNIGHT_ROUTE_BUDGET=120;
constexpr float ARCHER_DODGE_DANGER=110.f,ARCHER_DODGE_CLEAR=180.f,ARCHER_DODGE_SPEED=800.f;
constexpr uint64_t ARCHER_DODGE_PREP=6,ARCHER_DODGE_RECOVER=18,ARCHER_DODGE_COOLDOWN=420,ARCHER_DODGE_REARM=30;
constexpr float PRIEST_RESURRECTION_COOLDOWN=1.f, PRIEST_SELF_REVIVE_DELAY=3.f;
constexpr float PRIEST_ESCAPE_COOLDOWN=10.f,PRIEST_ESCAPE_RECOVERY=.35f;
constexpr float PRIEST_ESCAPE_MIN=180.f,PRIEST_ESCAPE_MAX=360.f,PRIEST_ESCAPE_SAFE=110.f;
struct Vec {
 float x=0,y=0;
 Vec operator+(Vec b)const{return {x+b.x,y+b.y};}
 Vec operator-(Vec b)const{return {x-b.x,y-b.y};}
 Vec operator*(float s)const{return {x*s,y*s};}
 Vec operator/(float s)const{return {x/s,y/s};}
 Vec orthogonal()const{return {y,-x};}
 float dot(Vec b)const{return x*b.x+y*b.y;}
 float length_squared()const{return dot(*this);}
 float length()const{return std::sqrt(length_squared());}
 Vec normalized()const{float l=length();return l>0?*this*(1/l):Vec{};}
 Vec limit(float m)const{float l=length();return l>m?*this*(m/l):*this;}
};
// Shared launch/preview geometry: preserve the existing five exact directions.
inline Vec ranged_muzzle(Vec position,Vec aim,bool mage){return position+(aim-position).normalized()*std::min(mage?29.f:20.f,(aim-position).length()*.5f);}
inline Vec mage_barrage_direction(Vec axis,int k){
 constexpr float cosines[]={.93969262f,.98480775f,1.f,.98480775f,.93969262f};
 constexpr float sines[]={-.34202014f,-.17364818f,0.f,.17364818f,.34202014f};
 return axis*cosines[k]+axis.orthogonal()*sines[k];
}
enum Role { Shield=0, Archer=1, Mage=2, Cleric=3, Knight=4, RetiredSlot5=5, Skeleton=6, Giant=7, Traveler=8, BossProxy=9, Warrior=10 };
enum EventKind { Damage=1, Death=2, Heal=3, Revive=4, Shot=5, Ward=6, Replenish=7, ShellFlash=8, BeamSample=9, RelayLaunch=10, RelayArrival=11, RaiseComplete=12, LightningContact=13, LightningImpact=14, ShieldContact=15, RelayTrail=16, PlayerSupportContact=17, DuelBossHit=18, DuelShot=19, RetiredEvent20=20, ArrowTerrainImpact=21 };
enum CommandKind { Hit=1, Restore=2, Raise=3, PlayerShot=4, PlayerBody=5, PlayerInit=6, UnitStats=7, PlayerWeapon=8, PlayerShield=9, PlayerBlink=10, PlayerRaise=11, LightningField=12, PursuitEnabled=13, ArcaneBeamCast=14, ClearArcaneBeams=15, PlayerView=16, PlayerSupport=17, TroopSupport=18, ExternalPose=19, ExternalHit=20, DuelState=21, DuelEscape=22, PortalRelease=23, PortalClearance=24, MageProjectilesEnabled=25, InspectNavigation=26 };
enum class Specialty : uint8_t { Regular, Tracker, Weaver, Lancer };
struct UnitInit { int64_t id; int team,role,squad,formation;bool undead;Vec position,facing;float hp,radius;float current_hp=-1.f;bool initially_active=true;float attack_scale=1.f;int guard_squad=-1;Vec guard_offset{};int rank=0;float attack_rate=1.f;int escort=-1;float rear_depth=100.f;bool deployment_pending=false;Specialty specialty=Specialty::Regular; };
constexpr float PLAYER_RAISE_RADIUS=360.f;
constexpr float PLAYER_RAISE_WAVE_DURATION=.70f;
struct Command {CommandKind kind;int64_t id;float amount;Vec direction;Vec origin{};float speed=0,life=0,width=0;bool guided=false;Vec view_min{},view_max{};int64_t cast_group=0;bool sigil=false;float relay_power=0;int64_t lock_id=-1;Vec priest_escape_status{};};
struct Event {uint64_t tick;EventKind kind;int64_t source,target;float value;Vec point;Vec axis{};float length=0;bool hidden=false;Vec outgoing{};int16_t impact_style=0;};
struct Bullet { Vec previous,position,velocity;float damage,life;int team,role;int64_t source;uint64_t serial=0;int shell_rank=0,target=-1;bool retarget=false;Vec view_min{},view_max{};bool sigil=false;float relay_power=0;int relay_source=-1;Vec relay_origin{}; uint8_t mage_kind=0,mage_hits=0;bool mage_undead=false;std::array<int,3> mage_hit_ids{{-1,-1,-1}}; };
struct TroopSupportState {float shield=0,shield_until=0,power_until=0,heal_completed=-INF;};
struct HitReaction {float at=-INF;Vec axis{};bool guarded=false,heavy=false;};
struct Pose {int64_t id;int team,role,squad,formation;bool undead,active;Vec previous,position,velocity,facing,aim,hit_direction;float hp,max_hp,swing,strike,fire,ready,flash,heal,ward,hit;bool guarded;float radius;int64_t melee_target=-1;Vec melee_goal{};bool melee_reserved=false,melee_lunging=false,melee_intercept=false;bool pursuing=false,retreating=false;int volley_group=-1;TroopSupportState support{};float stun_until=-INF,slow_until=-INF;float rise_until=-INF;bool raise_reserved=false,healing_active=false,player_raised=false;int special_action=0;Vec special_axis{},special_origin{},special_end{};float special_progress=0;bool special_locked=false,sword_charge_recover=false;bool deployment_pending=false;int visual_patient=-1;bool heal_reconnecting=false;float walk_distance=0,last_loss=-INF,danger_until=-INF;bool mage_barrage=false,mage_locked=false;float mage_ready=-INF,mage_cooldown_span=10.f;float sword_charge_ready=-INF;float priest_escape_ready=-INF,priest_escape_at=-INF,priest_recover_until=-INF;Vec priest_escape_origin{},priest_escape_end{};bool targeting_player=false,player_threat=false,player_threat_committed=false;uint8_t aim_ray_count=0;Vec aim_origin{};std::array<Vec,5> aim_ends{};float aim_arrival=INF;int archer_dodge_phase=0;float archer_dodge_ready=0;int knight_combo_count=0;float knight_combo_ready=0;int knight_combo_completed=0,knight_combo_reason=0;int64_t knight_combo_target=-1;float knight_combo_distance=INF;HitReaction reaction{};Specialty specialty=Specialty::Regular;};
struct WeaponTrace {Vec start,end;float until,width;int type;};
struct WardPose {std::array<Vec,9> points;float hp,expires;int team;int64_t target;bool pending;};
// One opt-in presentation record, never a per-unit debug buffer.
struct NavigationInspection {int64_t id=0;Vec goal{},next{},contact{};float moved_at=-INF,contact_at=-INF;};
struct Snapshot {
 NavigationInspection navigation{};
 uint64_t tick=0,hash=0;float clock=0;int allies=0,enemies=0;
 std::vector<Pose> units;std::vector<Bullet> bullets;std::vector<Event> events;
 std::array<uint64_t,22> event_counts{};uint64_t checks=0;
 uint64_t detour_requests=0,detour_found=0,detour_us=0;
 bool centralized=false;
 uint64_t director_updates=0,director_cells=0,director_commands=0,director_us=0;
 uint64_t terrain_projectile_blocks=0,terrain_melee_blocks=0;
 float player_hp=-1.f,shield_mana=0.f;bool auto_shield_active=false;
 Vec raise_player_position{};
 std::vector<WeaponTrace> traces;
 std::vector<WardPose> wards;uint64_t ward_blocks=0,ward_breaks=0;
 std::array<uint64_t,12> recovery_work{};
 bool campaign=false;uint64_t projectile_candidates=0,melee_plans=0,melee_reuses=0,melee_intercepts=0,melee_lunges=0;
 uint64_t volley_cycles=0,volley_shots=0,pursuit_shots=0,rear_retreats=0;int pursuing=0;bool raising=false;int pressure_level=0,pressure_local=0;
};
struct Store {
 std::vector<Specialty> specialty;
 std::vector<int64_t> id;std::vector<int> team,role,squad,formation,target,patient,rank;
 std::vector<uint8_t> undead,active,guarded,deployment_pending,player_raised;
 std::vector<Vec> position,previous,velocity,facing,home,goal,aim,hit_direction;
 std::vector<float> hp,max_hp,radius,attack_scale,attack_rate,swing,strike,ready,plan,fire,flash,heal,ward,ward_ready,rise,hit,stun;
 std::unordered_map<int64_t,int> index;
 size_t size()const{return id.size();}
 void add(const UnitInit&u){
  specialty.push_back(u.specialty);
  index[u.id]=int(size());id.push_back(u.id);team.push_back(u.team);role.push_back(u.role);squad.push_back(u.squad);formation.push_back(u.formation);rank.push_back(u.rank);target.push_back(-1);patient.push_back(-1);
  undead.push_back(u.undead);deployment_pending.push_back(u.deployment_pending);active.push_back(!u.deployment_pending&&u.initially_active&&(u.current_hp<0.f||u.current_hp>0.f));guarded.push_back(0);player_raised.push_back(0);
  position.push_back(u.position);previous.push_back(u.position);velocity.push_back({});facing.push_back(u.facing);home.push_back(u.position);goal.push_back(u.position);aim.push_back({});hit_direction.push_back({});
  hp.push_back(u.current_hp<0.f?u.hp:u.current_hp);max_hp.push_back(u.hp);radius.push_back(u.radius);attack_scale.push_back(u.attack_scale);attack_rate.push_back(u.attack_rate);
  swing.push_back(-INF);strike.push_back(-INF);ready.push_back(0);plan.push_back(float(size()%13)*.015f);fire.push_back(-INF);flash.push_back(-INF);heal.push_back(-INF);ward.push_back(-INF);ward_ready.push_back(0);rise.push_back(-INF);hit.push_back(-INF);stun.push_back(-INF);
 }
};
class Core {
 struct TerrainEdge { Vec a,b,axis;float length; };
 std::vector<TerrainEdge> terrain;
 // Static conservative broad phase. Each axis stores the union of edge
 // AABBs for every inclusive cell interval; intersect the two bitsets.
 // The original edge order is recovered by lowest-set-bit iteration.
 static constexpr float terrain_cell=128.f;
 static constexpr float terrain_index_limit=1000000.f;
 static constexpr size_t terrain_max_edges=512;
 int terrain_columns=0,terrain_rows=0;
 size_t terrain_words=0;
 std::vector<uint64_t> terrain_x_ranges,terrain_y_ranges;
 int terrain_axis_cell(float v,float origin,int count)const{
  return int(std::clamp((v-origin)/terrain_cell,0.f,float(count-1)));
 }
 void rebuild_terrain_index(){
  terrain_x_ranges.clear();terrain_y_ranges.clear();
  terrain_columns=terrain_rows=0;terrain_words=0;
  // Small sets are cheaper to scan; large/exceptional maps keep the
  // original exact path instead of silently truncating the edge mask.
  if(terrain.size()<8||terrain.size()>terrain_max_edges)return;
  auto supported=[](Vec p){return std::abs(p.x)<=terrain_index_limit&&std::abs(p.y)<=terrain_index_limit;};
  if(!supported(low)||!supported(high))return;
  for(const auto&e:terrain)if(!supported(e.a)||!supported(e.b))return;
  terrain_columns=std::clamp(int((high.x-low.x)/terrain_cell)+1,1,128);
  terrain_rows=std::clamp(int((high.y-low.y)/terrain_cell)+1,1,128);
  terrain_words=(terrain.size()+63)/64;
  std::vector<uint64_t> xs(size_t(terrain_columns)*terrain_words),ys(size_t(terrain_rows)*terrain_words);
  for(size_t i=0;i<terrain.size();++i){
   const auto&e=terrain[i];const uint64_t bit=uint64_t(1)<<(i%64);const size_t word=i/64;
   const int x0=terrain_axis_cell(std::min(e.a.x,e.b.x),low.x,terrain_columns);
   const int x1=terrain_axis_cell(std::max(e.a.x,e.b.x),low.x,terrain_columns);
   const int y0=terrain_axis_cell(std::min(e.a.y,e.b.y),low.y,terrain_rows);
   const int y1=terrain_axis_cell(std::max(e.a.y,e.b.y),low.y,terrain_rows);
   for(int x=x0;x<=x1;++x)xs[size_t(x)*terrain_words+word]|=bit;
   for(int y=y0;y<=y1;++y)ys[size_t(y)*terrain_words+word]|=bit;
  }
  auto intervals=[&](const std::vector<uint64_t>& cells,std::vector<uint64_t>& ranges){
   const size_t n=cells.size()/terrain_words;ranges.assign(n*n*terrain_words,0);
   for(size_t i=0;i<n;++i)for(size_t w=0;w<terrain_words;++w){
    uint64_t bits=0;
    for(size_t j=i;j<n;++j){bits|=cells[j*terrain_words+w];ranges[(i*n+j)*terrain_words+w]=bits;}
   }
  };
  intervals(xs,terrain_x_ranges);intervals(ys,terrain_y_ranges);
 }
 template<class F> void visit_terrain(Vec start,Vec travel,float radius,F&& f)const{
  const Vec end=start+travel;
  if(terrain_columns>0&&terrain_rows>0&&radius>=0.f&&radius<=terrain_index_limit&&
     std::abs(start.x)<=terrain_index_limit&&std::abs(start.y)<=terrain_index_limit&&
     std::abs(end.x)<=terrain_index_limit&&std::abs(end.y)<=terrain_index_limit){
   // One world unit is deliberately conservative for float rounding at
   // the supported coordinate limit. Exact capsule math is unchanged.
   const float pad=radius+1.f;
   const int x0=terrain_axis_cell(std::min(start.x,end.x)-pad,low.x,terrain_columns);
   const int x1=terrain_axis_cell(std::max(start.x,end.x)+pad,low.x,terrain_columns);
   const int y0=terrain_axis_cell(std::min(start.y,end.y)-pad,low.y,terrain_rows);
   const int y1=terrain_axis_cell(std::max(start.y,end.y)+pad,low.y,terrain_rows);
   const uint64_t* xs=terrain_x_ranges.data()+(size_t(x0)*terrain_columns+x1)*terrain_words;
   const uint64_t* ys=terrain_y_ranges.data()+(size_t(y0)*terrain_rows+y1)*terrain_words;
   // Ascending words and ascending bits preserve the authored edge tie order.
   for(size_t w=0;w<terrain_words;++w){
   uint64_t bits=xs[w]&ys[w];
   while(bits){
    unsigned long index=0;
#if defined(_MSC_VER) && defined(_M_X64)
    _BitScanForward64(&index,bits);
#elif defined(__GNUC__) || defined(__clang__)
    index=static_cast<unsigned long>(__builtin_ctzll(bits));
#else
    while(((bits>>index)&1u)==0)++index;
#endif
    if(f(terrain[w*64+index]))return;
    bits&=bits-1;
   }
   }
   return;
  }
  for(const auto& edge:terrain)if(f(edge))return;
 }
 struct SolidFootprint {std::vector<Vec> vertices;Vec lo,hi;};
 std::vector<SolidFootprint> landing_footprints;
 bool inside_landing_footprint(Vec p)const{
  for(const auto& f:landing_footprints){
   if(p.x<f.lo.x||p.x>f.hi.x||p.y<f.lo.y||p.y>f.hi.y)continue;
   bool inside=false;
   for(size_t i=0,j=f.vertices.size()-1;i<f.vertices.size();j=i++){
    Vec a=f.vertices[i],b=f.vertices[j];
    if((a.y>p.y)!=(b.y>p.y)&&p.x<(b.x-a.x)*(p.y-a.y)/(b.y-a.y)+a.x)inside=!inside;
   }
   if(inside)return true;
  }
  return false;
 }
 struct Detour { Vec point{};float retry_at=0.f,expires_at=0.f; };
 std::vector<Detour> detours;
 int navigation_unit=-1;NavigationInspection navigation{};
 uint64_t detour_requests=0,detour_found=0,detour_us=0;
 bool terrain_combat=false;
 bool tactical_motion=false;
 static constexpr float crowd_cell=64.f;
 int crowd_columns=0,crowd_rows=0;
 std::vector<int> crowd_heads,crowd_next;
 struct DirectorEnemyCandidate {int index;Vec position;};
 std::vector<int> director_enemy_start,director_enemy_count;
 std::vector<DirectorEnemyCandidate> director_enemy_candidates;
 std::vector<int> crowd_shield_heads,crowd_shield_next;
 std::vector<Vec> crowd_positions;
 // Cache only the capped occupancy of excluded cells, not candidate data.
 mutable std::vector<int8_t> crowd_skip_counts;
 bool crowd_skip_active=false;
#ifdef MAGICWAR_CROWD_TEST
 bool crowd_skip_enabled=true;
#else
 static constexpr bool crowd_skip_enabled=true;
#endif
#ifdef MAGICWAR_CROWD_TEST
 mutable bool count_crowd_work=false;
 mutable uint64_t crowd_count_builds=0,crowd_count_hits=0,crowd_candidate_links=0,crowd_reference_links=0,crowd_skipped_entries=0;
#endif

 struct FiringPost { Vec point{};float retry_at=0.f;bool valid=false; };
 std::vector<FiringPost> firing_posts;
 uint64_t terrain_projectile_blocks=0,terrain_melee_blocks=0;
 Vec player_position{},player_previous{};
 float player_hp=-1.f,player_radius=0.f,player_projectile_radius=0.f,player_immune_until=-INF;
 bool campaign=false,player_protected=false,external_duel=false;
 std::vector<Vec> duel_escape;
 std::vector<uint8_t> duel_escaping;
 float player_dash_time=0.f,player_support_shield=0.f;
 struct PlayerHit {float amount=0;int64_t source=0;Vec point{},axis{};};
 PlayerHit player_bullet_hit{},player_charge_hit{};
 std::vector<TroopSupportState> troop_support;
 struct UnitDamageBatch {float total=0,owned=0,sigil=0;int64_t source=0;Vec direction{};bool guarded=false,lightning=false;int16_t impact_style=0;};
 std::vector<UnitDamageBatch> damage_batches;
 struct DamageVisual {HitReaction reaction{};float last_loss=-INF,burst_start=-INF,burst_loss=0,danger_until=-INF;};
 std::vector<DamageVisual> damage_visual;
 // Actual HP loss only: shield absorption and non-damaging contacts do not
 // restart the health timer. This state is never consulted by combat AI.
 void record_damage_visual(int i,float before,float after,float at){
  if(!campaign||after>=before)return;
  auto& d=damage_visual[i];d.last_loss=at;
  if(u.team[i]!=0||u.max_hp[i]<=0)return;
  if(at-d.burst_start>.35f){d.burst_start=at;d.burst_loss=0;}
  d.burst_loss+=before-after;
  if(d.burst_loss>=u.max_hp[i]*.20f||(before>u.max_hp[i]*.25f&&after<=u.max_hp[i]*.25f))d.danger_until=at+.65f;
 }

 std::vector<int> damaged_units;
 float support_capacity(int i)const{
  return campaign&&clock<troop_support[i].shield_until?troop_support[i].shield:0.f;
 }


 float shield_radius=0,shield_mana=0;bool auto_shield_enabled=false,auto_shield_active=false;uint64_t auto_shield_min_until=0,auto_shield_safe_until=0;
 std::vector<WeaponTrace> traces;
 void player_weapon(const Command& c);
 void stun_unit(int i,float duration){
  if(!alive(i))return;
  u.stun[i]=std::max(u.stun[i],clock+duration);
  u.velocity[i]={};
  if(!campaign){const float ready=u.ready[i];reset_actions(i);u.ready[i]=std::max(ready,u.ready[i]);return;}
  // Interrupt current actions, not the entire unit's targeting/navigation state.
   u.fire[i]=-INF;
   if(u.role[i]==Archer)cancel_archer_dodge(i);
   if(u.role[i]==Cleric&&u.patient[i]>=0)clear_support(i);
  if(melee_role(i)){u.swing[i]=u.strike[i]=-INF;melee_actions[i].lunging=false;melee_actions[i].charge=0;melee_actions[i].charge_recover=false;melee_actions[i].charge_left=0;melee_actions[i].charge_hits.clear();melee_actions[i].charge_player_hit=false;}
  if(u.role[i]==Knight){
   auto& a=knights[i];
if(a.mode==2||a.mode==4||a.mode==9)pause_knight_combo(i,4);
     else if(a.mode!=8){
     if(a.mode==3)u.strike[i]=-INF;
     if(a.dash_left>0.f)a.dash_ready=std::max(a.dash_ready,clock+.8f);
     a.mode=0;a.dash_left=0;a.hits.clear();a.player_hit=false;u.swing[i]=-INF;
    }
  }

 }
 float projectile_margin=90.f;
 uint64_t projectile_candidates=0;
 Store u;
 struct KnightAction {int mode=0;float thrust_ready=0,until=0,dash_ready=0,dash_left=0;Vec axis{},origin{},dash_origin{};std::vector<int> hits,combo_hits;bool player_hit=false,combo_player_hit=false;
  int combo_count=0,combo_target=-1;uint64_t combo_until=0;bool combo_route=false;Vec combo_goal{};float combo_left=360.f,leg_distance=0.f;int completed=0,combo_reason=0;uint64_t retry_until=0,repath_at=0;};
 std::vector<KnightAction> knights;
 bool select_knight_followup(int i);
 bool knight_enemy_exists(int i)const{
  if(u.team[i]==1&&lone_player&&player_hp>0)return true;
  for(int k:teams[1-u.team[i]])if(alive(k)&&u.role[k]!=Traveler)return true;
  return false;
 }
 // Reasons: 1 normal leg, 2 wall/boundary, 3 shield, 4 stun,
 // 5 route unavailable, 6 target lost, 7 duel override, 8 timeout.
 void seek_knight_combo(int i,int reason){
  auto& a=knights[i];a.mode=9;a.combo_reason=reason;
  a.combo_count=a.completed;a.combo_route=false;a.combo_left=360.f;
  a.leg_distance=0;u.swing[i]=u.strike[i]=-INF;u.velocity[i]={};
  if(!a.retry_until)a.retry_until=tick_+KNIGHT_ROUTE_BUDGET;
  a.repath_at=tick_;
 }
 void end_knight_leg(int i,int reason){
  auto& a=knights[i];
  const bool used=a.leg_distance>=16.f||!a.hits.empty()||a.player_hit;
  if(used){++a.completed;a.retry_until=0;}
  a.combo_count=a.completed;a.combo_reason=reason;
  if(a.completed>=(u.specialty[i]==Specialty::Lancer?2:3)){finish_knight_combo(i);return;}
  if(!knight_enemy_exists(i)){a.combo_reason=6;abort_knight_route(i);return;}
  if(select_knight_followup(i)){
   a.mode=2;a.combo_until=tick_+1+KNIGHT_NEXT_PREP;
   u.swing[i]=float(a.combo_until)*DT;u.strike[i]=-INF;u.velocity[i]={};
   if(!a.retry_until)a.retry_until=tick_+KNIGHT_ROUTE_BUDGET;
  }else seek_knight_combo(i,reason);
 }
 void pause_knight_combo(int i,int reason){
  auto& a=knights[i];
  if(a.mode==4){
   if(a.leg_distance>=16.f||!a.hits.empty()||a.player_hit){++a.completed;a.retry_until=0;}
   a.combo_count=a.completed;
  }
  a.combo_reason=reason;
  if(a.completed>=(u.specialty[i]==Specialty::Lancer?2:3)){finish_knight_combo(i);return;}
  seek_knight_combo(i,reason);
  if(reason==4)a.retry_until=std::max(a.retry_until,uint64_t(std::ceil(u.stun[i]/DT))+KNIGHT_ROUTE_BUDGET);
 }
 void abort_knight_route(int i){
  auto& a=knights[i];a.mode=0;a.combo_count=0;a.combo_target=-1;a.combo_until=0;
  a.combo_route=false;a.combo_left=360.f;a.combo_hits.clear();a.hits.clear();a.completed=0;a.retry_until=a.repath_at=0;a.leg_distance=0;
  a.combo_player_hit=a.player_hit=false;a.dash_left=0;
  u.swing[i]=u.strike[i]=-INF;u.velocity[i]={};
 }
 void finish_knight_combo(int i){
  auto& a=knights[i];if(a.completed!=3){seek_knight_combo(i,5);return;}a.mode=8;a.combo_until=tick_+KNIGHT_REST+1;a.retry_until=a.repath_at=0;
  a.until=float(a.combo_until)*DT;a.combo_target=-1;a.combo_route=false;a.combo_left=360.f;a.hits.clear();a.combo_hits.clear();
  a.player_hit=a.combo_player_hit=false;a.dash_left=0;
  u.swing[i]=-INF;u.strike[i]=a.until;u.ready[i]=std::max(u.ready[i],a.until);u.velocity[i]={};
 }
 // Visual-only accumulated travel for the painted giant walk cycle.
 bool tracks_walk(int i)const{return u.role[i]==Giant||(u.role[i]==Warrior&&u.undead[i]);}
 struct ExitFan {Vec axis{};float until=-INF;};
 std::vector<ExitFan> exit_fans;
 std::vector<float> visual_walk;
 std::vector<int> walking_visual_ids;
  struct ArcherDodge {
   int phase=0;
   uint64_t until=0,ready=0,safe_since=0,travel_end=0;
   bool armed=true,danger=false,unsafe=false;
   Vec hazard{},axis{},end{};
  };
  struct RangedAction {ArcherDodge dodge{};float review=0,safe_after=0;Vec retreat{},hazard{};bool escaping=false,pursuit=false,imminent=false;float mage_ready=0;uint8_t mage_waves=0;bool mage_cast=false,mage_locked=false;Vec mage_axis{},mage_origin{};float mage_cooldown_span=10.f;};
 std::vector<RangedAction> ranged_actions;
 bool mage_projectiles=false;
 bool pursuit_enabled=false,lone_player=false;int pursuit_last_total=-1;
 bool dynamic_pursuit=false,pressure_review_now=false;
 float pressure_last_review=-INF;
 std::vector<uint8_t> local_player_aggro;
 std::vector<float> player_aggro_until,player_hit_until;
 // Only current individual responses, never a reserved roster.
 std::vector<int> pressure_members;
 bool hunts_player(int i)const{return u.team[i]==1&&u.role[i]!=Knight&&player_hp>0&&(lone_player||ranged_actions[i].pursuit||
  (dynamic_pursuit&&!external_duel&&local_player_aggro[i]));}
 bool pressure_committed(int i)const{
  return u.fire[i]!=-INF||u.swing[i]!=-INF||clock<u.strike[i]||
   (u.role[i]==Knight&&(knights[i].mode!=0||knights[i].dash_left>0));
 }
 void sync_dynamic_pursuit();
 void clear_dynamic_pursuit();
 uint64_t volley_cycles=0,volley_shots=0,pursuit_shots=0,rear_retreats=0;
 float ranged_speed(int i)const{return ranged_actions[i].pursuit?(u.role[i]==Mage?700.f:780.f):(u.role[i]==Mage?565.f:710.f);}
 float ranged_life(int i)const{return ranged_actions[i].pursuit?((u.role[i]==Mage?1940.f-29.f:1780.f-20.f)/ranged_speed(i)):(u.role[i]==Mage?1.6f:1.15f);}
 float ranged_fire_reach(int i)const{return ranged_actions[i].pursuit?(u.role[i]==Mage?780.f:840.f):690.f;}
 float ranged_aim_reach(int i)const{return ranged_actions[i].pursuit?(u.role[i]==Mage?1940.f:1780.f):690.f;}
 void sync_pursuit();
  bool rear_escape(int i);
  bool begin_archer_dodge(int i);
  bool advance_archer_dodge(int i);
  void cancel_archer_dodge(int i){
   auto& d=ranged_actions[i].dodge;
   if(d.phase==1||d.phase==2){d.phase=3;d.until=tick_+ARCHER_DODGE_RECOVER;u.velocity[i]={};}
  }
  bool dodge_path_safe(int i,Vec start,Vec end,bool landing=false);
 // Resident approach leases, keyed by 40 px team-specific cells.
 // No full-roster approach scans or bridge calls are needed.
 struct MeleeAction {int target=-1;Vec goal{},planned{};float review=0,lease=0;uint64_t key=0;bool reserved=false,lunging=false,cutoff=false;
  int charge=0;float charge_ready=0,charge_left=0;Vec charge_axis{},charge_origin{};
  std::vector<int> charge_hits;bool charge_player_hit=false,charge_recover=false;
 };
 std::vector<MeleeAction> melee_actions;
 std::unordered_map<uint64_t,int> melee_posts;
 uint64_t melee_plans=0,melee_reuses=0,melee_intercepts=0,melee_lunges=0;
 bool melee_role(int i)const{return u.role[i]==Skeleton||u.role[i]==Giant||u.role[i]==Warrior;}
 bool melee_valid(int i,int k)const{return k==-2?u.team[i]==1&&player_hp>0:alive(k)&&u.team[i]!=u.team[k];}
 Vec melee_point(int k)const{return k==-2?player_position:u.position[k];}
 Vec melee_motion(int k)const{return k==-2?player_motion:u.velocity[k];}
 float melee_radius(int k)const{return k==-2?player_radius:u.radius[k];}
 bool melee_inside(Vec p)const{return p.x>=low.x+24&&p.x<=high.x-24&&p.y>=low.y+24&&p.y<=high.y-24;}
 uint64_t melee_key(int team,Vec p)const{
  uint64_t x=uint32_t(std::floor((p.x-low.x)/40.f)),y=uint32_t(std::floor((p.y-low.y)/40.f));
  return (x<<33)|(y<<1)|uint64_t(team);
 }
 void release_melee_post(int i){
  auto& a=melee_actions[i];if(!a.reserved)return;
  auto it=melee_posts.find(a.key);if(it!=melee_posts.end()&&it->second==i)melee_posts.erase(it);
  a.reserved=false;
 }
 bool free_melee_post(int i,uint64_t key){
  auto it=melee_posts.find(key);if(it==melee_posts.end()||it->second==i)return true;
  int j=it->second;auto& a=melee_actions[j];
  if(!alive(j)||!melee_valid(j,a.target)||(clock>a.lease&&(u.position[j]-a.goal).length_squared()>24.f*24.f)){
   release_melee_post(j);return true;
  }
  return false;
 }
 void claim_melee_post(int i,Vec goal){
  auto& a=melee_actions[i];release_melee_post(i);a.goal=goal;a.key=melee_key(u.team[i],goal);
  melee_posts[a.key]=i;a.reserved=true;a.lease=clock+.55f;
 }
 bool melee_screened(int team,Vec from,Vec to){
  return line_blocked(from,to,4.f+ProjectileContact::bullet_radius);
 }
 void plan_melee(int i,int k,float hand,float reach,Vec axis,float flee);
 static constexpr float SWORD_CHARGE_TRIGGER=200.f,SWORD_CHARGE_RANGE=280.f,SWORD_CHARGE_SPEED=1000.f,SWORD_CHARGE_AIM=.30f,SWORD_CHARGE_LOCK=.20f,SWORD_CHARGE_WINDUP=SWORD_CHARGE_AIM+SWORD_CHARGE_LOCK,SWORD_CHARGE_WIDTH=28.f;
 bool warrior_charge(int i)const{return u.role[i]==Warrior&&((u.team[i]==1&&!u.undead[i])||(u.team[i]==0&&u.undead[i]));}
 Vec sword_charge_travel(int i,Vec axis,float length)const{
  const Vec start=u.position[i],end=start+axis*length;
  Vec step={std::clamp(end.x,low.x+24,high.x-24)-start.x,std::clamp(end.y,low.y+24,high.y-24)-start.y};
  // Clip distance along the locked axis, rather than sliding along a boundary.
  float limit=length;
  if(axis.x>0)limit=std::min(limit,(high.x-24-start.x)/axis.x);
  if(axis.x<0)limit=std::min(limit,(low.x+24-start.x)/axis.x);
  if(axis.y>0)limit=std::min(limit,(high.y-24-start.y)/axis.y);
  if(axis.y<0)limit=std::min(limit,(low.y+24-start.y)/axis.y);
  step=axis*std::max(0.f,limit);
  const float wall=terrain_contact(start,step,u.radius[i]);
  return step*std::max(0.f,std::min(1.f,wall-.005f));
 }
 void execute_melee(int i,int j);
 struct SupportAction {float approach_until=0,reconnect=-INF,failed_until=0;int failed=-1;bool treated=false,following=false;float escape_ready=-INF,escape_at=-INF,recover_until=-INF;Vec escape_origin{},escape_end{};};
 std::vector<SupportAction> support_actions;
 // Damage during a melee spatial query must not mutate its traversal links.
 bool priest_movement_phase=false;
 std::vector<int> priest_relocations;
 bool try_priest_escape(int i,Vec direction,int64_t source);
 void relocate_priest_crowd(int i);
 Vec player_motion{};
 Vec player_view_min{},player_view_max{};bool player_view_valid=false;
 bool grave_valid(int i)const{
  return i>=0&&size_t(i)<u.size()&&u.team[i]==0&&u.undead[i]&&!u.deployment_pending[i]&&u.hp[i]<=0&&std::isfinite(u.hit[i])&&clock>=u.hit[i]+.44f&&(player_raise_reserved.empty()||!player_raise_reserved[i]);
 }
 bool patient_valid(int i,int k)const{
  return k>=0&&k!=i&&u.team[k]==u.team[i]&&(u.undead[i]?grave_valid(k):alive(k)&&u.hp[k]<u.max_hp[k]);
 }
 void clear_support(int i,bool failed=false){
  auto& a=support_actions[i];
  if(failed){a.failed=u.patient[i];a.failed_until=clock+2.f;}
  a.treated=a.following=false;a.reconnect=-INF;u.heal[i]=-INF;
  u.patient[i]=-1;orders[i].patient=-1;
 }
 bool priest_landing(int k,Vec& landing);
 void execute_support(int i);
 void execute_ranged(int i);
 std::vector<Vec> shield_goals;
 std::vector<int> pursuit_escorts;
 struct PlayerRaiseTarget { int unit; float arrives_at; };
 std::vector<PlayerRaiseTarget> player_raise_queue;
 size_t player_raise_next=0;
 std::vector<uint8_t> player_raise_reserved;
 int player_raise_success=0;
 void plan_guards();
 void execute_guard(int i);
 bool escort_post(int i,Vec& post){
  int guard=-1;float best=225.f*225.f;Vec origin=u.position[i];
  nearby(origin,origin,225.f,[&](int k){
   if(!alive(k)||u.team[k]!=u.team[i]||u.role[k]!=Shield)return;
   Vec offset=u.position[k]-origin;float d=offset.length_squared();
   if(d<best&&offset.dot(u.facing[k])>=0){best=d;guard=k;}
  });
  if(guard<0)return false;
  post=u.position[guard]-u.facing[guard]*100.f;return true;
 }
 // Independent kingdom/undead bases. Preserve the original upgrade thresholds.
 float attack_power(int i,float kingdom,float undead,int rank_offset=0)const{
  float base=kingdom;
  if(campaign){
   const int rank=(u.role[i]==Skeleton||u.role[i]==Warrior||u.role[i]==Archer||u.role[i]==Mage)?u.rank[i]:0;
   if(u.team[i]==0&&u.undead[i])
    base=undead+std::max(0,rank+rank_offset)/2;
   else base+=rank;
  }
  const float bonus=campaign?(clock<troop_support[i].power_until?2.f:0.f):0.f;
  return (base+bonus)*u.attack_scale[i];
 }
 bool intercept(Vec from,Vec target,Vec velocity,float speed,float delay,float lifetime,Vec& result){
  Vec d=target+velocity*delay-from;
  float a=velocity.length_squared()-speed*speed,b=2*d.dot(velocity),c=d.length_squared(),t=INF;
  if(std::abs(a)<.001f){if(b<-.001f)t=-c/b;}
  else{float disc=b*b-4*a*c;if(disc>=0){float q=std::sqrt(disc);float t1=(-b-q)/(2*a),t2=(-b+q)/(2*a);if(t1>=0)t=t1;if(t2>=0)t=std::min(t,t2);}}
  if(!std::isfinite(t)||t>lifetime)return false;
  result=target+velocity*(delay+t);
  return result.x>=low.x&&result.x<=high.x&&result.y>=low.y&&result.y<=high.y;
 }
 void execute_knight(int i,int target);
 template<class F> void nearby(Vec a,Vec b,float margin,F f){
  int x0=crowd_x(std::min(a.x,b.x)-margin),x1=crowd_x(std::max(a.x,b.x)+margin);
  int y0=crowd_y(std::min(a.y,b.y)-margin),y1=crowd_y(std::max(a.y,b.y)+margin);
  for(int y=y0;y<=y1;++y)for(int x=x0;x<=x1;++x)
   for(int k=crowd_heads[y*crowd_columns+x];k>=0;k=crowd_next[k])f(k);
 }
 // Boolean occupancy queries do not need to visit the rest of a crowded
 // cell after one blocker is found. Keep the exact same spatial bounds.
 template<class F> bool nearby_any(Vec a,Vec b,float margin,F f)const{
  int x0=crowd_x(std::min(a.x,b.x)-margin),x1=crowd_x(std::max(a.x,b.x)+margin);
  int y0=crowd_y(std::min(a.y,b.y)-margin),y1=crowd_y(std::max(a.y,b.y)+margin);
  for(int y=y0;y<=y1;++y)for(int x=x0;x<=x1;++x)
   for(int k=crowd_heads[y*crowd_columns+x];k>=0;k=crowd_next[k])if(f(k))return true;
  return false;
 }
 // Director: one multi-source distance/target field per team and purpose.
 // The fields are shared by every role; commands are replaced in one pass.
 static constexpr float director_cell=96.f;
 enum FieldKind { Enemy=0,Rear=1,Wounded=2,Dead=3 };
 struct Field {std::vector<int> target,next;};
 struct Order {int target=-1,patient=-1,escort=-1;Vec waypoint{};bool route=false,ward=false;};
 bool centralized=false;
 int director_cols=0,director_rows=0;
 std::array<std::array<Field,4>,2> fields;
 std::vector<Order> orders;
 std::vector<int> frontier;
 std::vector<uint8_t> director_edges;
 // Explicit diagnostic rollback is limited to pre-tick configuration.
 // Production uses the same C++ owner with recovery enabled.
 bool director_recovery=true;
 std::vector<Vec> director_anchors;
 std::vector<uint8_t> director_repaired;
 std::vector<int> director_attachment;
 struct RecentThreat {int source=-1;float until=-INF;};
 struct MotionRecovery {int blocked=0;float last_move=-INF,until=-INF;Vec last{};};
 std::vector<RecentThreat> recent_threat;
 std::vector<MotionRecovery> motion_recovery;
 // anchors, attachments, projection rays, queries, candidates,
 // accepted local targets, hostile-source priority, stalled replans,
 // local LOS checks, static geometry checks.
 std::array<uint64_t,12> recovery_work{};
 bool recovery_enabled()const{return campaign&&director_recovery;}

 std::array<std::vector<uint8_t>,2> danger;
 uint64_t director_updates=0,director_cells=0,director_commands=0,director_us=0;
 Vec low{},high{};
 uint64_t tick_=0,checks=0;
 float clock=0;bool replenish=false;
 std::vector<Bullet> bullets;
 std::vector<Event> events;
 std::array<uint64_t,22> event_counts{};
 std::array<std::vector<int>,2> teams;
 bool alive(int i)const{return i>=0&&size_t(i)<u.size()&&u.hp[i]>0&&u.active[i];}
 void event(EventKind kind,int64_t source,int i,float value,Vec point){
  ++event_counts[kind];events.push_back({tick_,kind,source,u.id[i],value,point});
 }
 void reset_actions(int i){
  if(!detours.empty())detours[i]={};
  if(tactical_motion)firing_posts[i]={};
  u.swing[i]=u.strike[i]=u.fire[i]=u.flash[i]=u.heal[i]=u.ward[i]=-INF;
  u.target[i]=u.patient[i]=-1;u.ready[i]=clock;u.plan[i]=clock;u.velocity[i]={};

  if(campaign&&(u.role[i]==Archer||u.role[i]==Mage)){
   auto prior_dodge=ranged_actions[i].dodge;bool pursuit=ranged_actions[i].pursuit;float prior_ready=ranged_actions[i].mage_ready,prior_span=ranged_actions[i].mage_cooldown_span;ranged_actions[i]={};ranged_actions[i].pursuit=pursuit;ranged_actions[i].review=clock+float(uint64_t(u.id[i])%6)*DT;
    if(u.role[i]==Archer){auto& d=ranged_actions[i].dodge;d.ready=prior_dodge.ready;d.armed=prior_dodge.armed;d.safe_since=0;}
   if(mage_projectiles&&u.role[i]==Mage){
    auto& a=ranged_actions[i];const float span=2.f+float((uint64_t(u.id[i])*2654435761ULL)%481)/60.f;
    a.mage_ready=std::max(prior_ready,clock+span);a.mage_cooldown_span=prior_ready>clock+span?prior_span:span;
   }
  }
  if(campaign&&melee_role(i)){release_melee_post(i);melee_actions[i]={};}
  if(campaign&&u.role[i]==Knight){
   auto& a=knights[i];a.mode=0;a.hits.clear();a.combo_hits.clear();a.player_hit=a.combo_player_hit=false;a.dash_left=0;a.combo_count=0;a.combo_target=-1;a.combo_until=0;a.combo_route=false;a.combo_left=360.f;a.completed=0;a.combo_reason=0;a.retry_until=a.repath_at=0;a.leg_distance=0;
   }
  if(campaign&&u.role[i]==Cleric){auto& a=support_actions[i];a.treated=a.following=false;a.reconnect=-INF;}
  if(campaign){recent_threat[i]={};motion_recovery[i]={};local_player_aggro[i]=0;player_aggro_until[i]=player_hit_until[i]=-INF;}
  if(centralized)orders[i]={};
 }
 void restore(int i,bool raised,int64_t source=0){
  if(u.deployment_pending[i])return;
  u.hp[i]=u.max_hp[i];u.stun[i]=-INF;u.active[i]=!raised;u.rise[i]=raised?clock+.4f:-INF;reset_actions(i);
  if(campaign){arcane_slow_until[i]=-INF;u.hit[i]=-INF;troop_support[i]={};damage_visual[i]={};}
  if(campaign&&u.role[i]==Knight){auto& a=knights[i];const float ready=a.thrust_ready;a={};a.thrust_ready=ready;}
  if(campaign){exit_fans[i]={};if(tracks_walk(i))visual_walk[i]=0;}
  if(!raised)u.position[i]=u.previous[i]=u.home[i];
  u.player_raised[i]=0;
  event(raised?Revive:Replenish,source,i,u.hp[i],u.position[i]);
 }
 bool guard_contact(int i,Vec direction)const{
  return u.role[i]==Shield&&u.facing[i].dot(direction*(-1))>.58f;
 }
 float contact_amount(int i,float value,Vec direction,bool projectile)const{
  // Legacy spawn rounds projectiles; direct weapon/melee guard uses raw power.
  if(projectile)value=std::max(0.f,std::round(value));
  if(guard_contact(i,direction)&&value>0.f)value=std::max(1.f,std::round(value*(1.f-.82f)));
  return value;
 }
 void apply_unit_damage(int i,float amount,Vec direction,int64_t source,bool guarded,float owned,int16_t impact_style=0,bool allow_escape=true){
  if(!alive(i)||amount<=0.f)return;
  // A support shield that completely absorbs the contact needs no escape.
  if(campaign&&allow_escape&&amount>support_capacity(i)&&try_priest_escape(i,direction,source))return;
  const float before=u.hp[i];
  float remaining=amount;
  if(campaign){
   const float absorbed=std::min(remaining,support_capacity(i));
   troop_support[i].shield-=absorbed;remaining-=absorbed;
  }
  u.guarded[i]=guarded;u.hit[i]=clock;u.hit_direction[i]=direction;
  // Presentation only. Rapid damage still resolves and timestamps every hit.
  if(campaign&&!external_duel&&u.role[i]!=Giant&&u.role[i]!=BossProxy&&i<int(damage_visual.size())){
   auto& reaction=damage_visual[i].reaction;
   if(clock-reaction.at>=.16f)
    reaction={clock,direction,guarded,remaining>=u.max_hp[i]*.30f};
  }
  if(remaining<=0.f)return;
  u.hp[i]=std::max(0.f,(campaign?std::round(before):before)-std::round(remaining));
  const float lost=std::max(0.f,before-u.hp[i]);
  if(lost>0.f){
   if(dynamic_pursuit&&!external_duel&&u.team[i]==1&&owned>0.f){
    player_hit_until[i]=clock+2.f;
    if(clock>=pressure_last_review+.10f&&(u.position[i]-player_position).length_squared()<=PlayerPressure::Notice*PlayerPressure::Notice)pressure_review_now=true;
   }
   if(recovery_enabled()&&source>0&&u.hp[i]>0.f){
    const auto it=u.index.find(source);
    if(it!=u.index.end()&&alive(it->second)&&u.team[it->second]!=u.team[i])
     recent_threat[i]={it->second,clock+2.f};
   }
   record_damage_visual(i,before,u.hp[i],clock);
   event(Damage,source,i,lost,u.position[i]);
   events.back().length=std::round(lost*std::clamp(owned/amount,0.f,1.f));
    events.back().axis=direction;events.back().hidden=guarded;events.back().impact_style=impact_style; // Damage presentation metadata only.
  }
  if(u.hp[i]<=0){u.active[i]=0;reset_actions(i);event(Death,source,i,0,u.position[i]);}
 }
 void damage(int i,float value,Vec direction,int64_t source,int16_t impact_style=0){
  if(!alive(i)||value<=0||!std::isfinite(value))return;
  if(external_duel&&u.role[i]==BossProxy){event(DuelBossHit,source,i,value,u.position[i]);return;}
  const float amount=contact_amount(i,value,direction,!campaign);
  if(amount<=0.f)return;
  apply_unit_damage(i,amount,direction,source,guard_contact(i,direction),source==0?amount:0.f,impact_style);
 }
 float queue_unit_damage(int i,float value,Vec direction,int64_t source,bool projectile=false,bool sigil=false,bool lightning=false,int16_t impact_style=0){
  if(!campaign){damage(i,value,direction,source);return value;}
  if(!alive(i)||value<=0||!std::isfinite(value))return 0;
  const float amount=std::round(contact_amount(i,value,direction,projectile));
  if(amount<=0.f&&!lightning)return 0.f;
  auto& batch=damage_batches[i];
  if(batch.total<=0.f&&!batch.lightning)damaged_units.push_back(i);
  // Mixed damage in one tick keeps the neutral effect, never emits twice.
  batch.impact_style=batch.total<=0.f?impact_style:(batch.impact_style==impact_style?impact_style:0);
  batch.total+=amount;batch.owned+=source==0?amount:0.f;
  batch.sigil+=sigil?amount:0.f;batch.lightning|=lightning;
  batch.source=source;batch.direction=direction;batch.guarded=guard_contact(i,direction);
  return amount;
 }
 void resolve_unit_damage(){
  if(!campaign)return;
  std::sort(damaged_units.begin(),damaged_units.end());
  for(int i:damaged_units){
   const auto batch=damage_batches[i];damage_batches[i]={};
   if(!alive(i))continue;
   const bool slow=batch.sigil>support_capacity(i);
   const float escaped_before=support_actions[i].escape_at;
   // Lightning is the counter: a simultaneous lightning hit cannot be dodged.
   apply_unit_damage(i,batch.total,batch.direction,batch.owned>0.f?0:batch.source,batch.guarded,batch.owned,batch.impact_style,!batch.lightning);
   if(slow&&support_actions[i].escape_at==escaped_before)arcane_slow_until[i]=clock+.35f;
   if(batch.lightning&&alive(i))stun_unit(i,1.4f);
  }
  damaged_units.clear();
 }
 void hurt_player(float amount,int64_t source,Vec point,Vec axis={},bool charge=false){
  if(player_hp<=0.f||amount<=0.f||!std::isfinite(amount))return;
  if(campaign){
   auto& hit=charge?player_charge_hit:player_bullet_hit;
   if(amount>hit.amount)hit={amount,source,point,axis};
   return;
  }
  player_hp-=std::min(player_hp,std::round(amount));
 }
 void resolve_player_damage(){
  if(!campaign||player_hp<=0.f||player_protected||player_dash_time>0.f||clock<player_immune_until)return;
  // Largest melee contact and projectile compete, independent of roster order.
  const auto& hit=player_charge_hit.amount>player_bullet_hit.amount?player_charge_hit:player_bullet_hit;
  if(hit.amount<=0.f)return;
  float remaining=hit.amount;
  if(player_support_shield>0.f){
   const float absorbed=std::min(remaining,player_support_shield);
   remaining-=absorbed;player_support_shield-=absorbed;
   ++event_counts[PlayerSupportContact];events.push_back({tick_,PlayerSupportContact,hit.source,remaining<=0.f?1:0,absorbed,hit.point,hit.axis});
  }
  if(remaining<=0.f)return;
  const float before=player_hp;
  player_hp=std::max(0.f,std::round(player_hp)-std::max(0.f,std::round(remaining)));
  const float lost=before-player_hp;
  if(lost>0.f){
   player_immune_until=clock+.5f;++event_counts[Damage];events.push_back({tick_,Damage,hit.source,0,lost,hit.point,hit.axis});
  }
 }
 void heal(int i,float amount,int64_t source){
  if(!alive(i)||amount<=0||!std::isfinite(amount))return;
  float before=u.hp[i];u.hp[i]=std::min(u.max_hp[i],before+amount);
  if(u.hp[i]>before)event(Heal,source,i,u.hp[i]-before,u.position[i]);
 }
 int nearest(int i,bool allies,bool injured=false,bool dead=false){
  float best=INF;int chosen=-1;
  for(int j:teams[allies?u.team[i]:1-u.team[i]]){
   if(j==i||u.deployment_pending[j]||(!dead&&!alive(j))||(dead&&u.hp[j]>0)||(injured&&u.hp[j]>=u.max_hp[j]))continue;
   ++checks;
   float score=(u.position[j]-u.position[i]).length();
   if(!allies&&u.role[i]==Skeleton)score-=u.radius[j];
   if(score<best){best=score;chosen=j;}
  }
  return chosen;
 }
 Vec separation(int i){
  if(tactical_motion)return {};
  Vec push{};
  for(int j:teams[u.team[i]]){
   if(i==j||!alive(j)||u.squad[i]!=u.squad[j])continue;
   Vec offset=u.position[i]-u.position[j];float sq=offset.length_squared();
   if(sq>0&&sq<34*34){float gap=std::sqrt(sq);push=push+offset*((34-gap)*5/gap);}
  }
  return push.limit(62);
 }
 int crowd_x(float x)const{return std::clamp(int((x-low.x)/crowd_cell),0,crowd_columns-1);}
 int crowd_y(float y)const{return std::clamp(int((y-low.y)/crowd_cell),0,crowd_rows-1);}
 void insert_crowd(int i,Vec p){
  crowd_positions[i]=p;
  const int cell=crowd_y(p.y)*crowd_columns+crowd_x(p.x);
  crowd_next[i]=crowd_heads[cell];crowd_heads[cell]=i;
  if(crowd_skip_active)crowd_skip_counts[cell]=-1;
  // Identical insertion and traversal order, restricted to shield units.
  if(campaign&&u.role[i]==Shield){
   crowd_shield_next[i]=crowd_shield_heads[cell];crowd_shield_heads[cell]=i;
  }
 }
 void rebuild_crowd(bool for_movement=true){
  crowd_skip_active=for_movement&&campaign&&crowd_skip_enabled&&u.size()>=128&&crowd_heads.size()<=16384&&
   std::abs(low.x)<=1000000.f&&std::abs(low.y)<=1000000.f&&std::abs(high.x)<=1000000.f&&std::abs(high.y)<=1000000.f;
  if(crowd_skip_active&&crowd_skip_counts.size()!=crowd_heads.size())crowd_skip_counts.resize(crowd_heads.size());
  std::fill(crowd_heads.begin(),crowd_heads.end(),-1);
  if(campaign){
   crowd_shield_heads.resize(crowd_heads.size());
   crowd_shield_next.resize(u.size());
   std::fill(crowd_shield_heads.begin(),crowd_shield_heads.end(),-1);
  }
  for(int i=0;i<int(u.size());++i){
   if(u.deployment_pending[i]||(!alive(i)&&!(campaign&&u.hp[i]>0&&u.rise[i]>clock)))continue;
   insert_crowd(i,u.position[i]);
  }
 }
 // Exact for nonnegative finite movement limits: a strictly smaller
 // squared length cannot round to a sqrt greater than the original limit.
 // Boundary/equal/exceptional inputs still execute the original sqrt path.
 static Vec movement_limit(Vec v,float limit){
  const float squared=v.length_squared();
  if(limit>=0.f&&squared<limit*limit)return v;
  const float length=std::sqrt(squared);
  return length>limit?v*(limit/length):v;
 }
 Vec crowd_push(int i)const{
  if(crowd_skip_active)return crowd_push_skip(i);
  return crowd_push_reference(i);
 }
 Vec crowd_push_skip(int i)const{
  const Vec p=crowd_positions[i];
  // One-unit conservative margin protects the original 42-unit maximum
  // spacing at floating-point cell boundaries. Monotonic clamped cell
  // indexing also covers occupants outside the field.
  if(!(std::abs(p.x)<=1000000.f&&std::abs(p.y)<=1000000.f))return crowd_push_reference(i);
  const int cx=crowd_x(p.x),cy=crowd_y(p.y);
  const int left=crowd_x(p.x-43.f),right=crowd_x(p.x+43.f);
  const int top=crowd_y(p.y-43.f),bottom=crowd_y(p.y+43.f);
  const float radius=u.radius[i];
  Vec push{};int budget=48;
  for(int y=std::max(0,cy-1);y<=std::min(crowd_rows-1,cy+1)&&budget>0;++y)
   for(int x=std::max(0,cx-1);x<=std::min(crowd_columns-1,cx+1)&&budget>0;++x){
    const int cell=y*crowd_columns+x,head=crowd_heads[cell];
    if(head<0)continue;
    if(x<left||x>right||y<top||y>bottom){
     auto& count=crowd_skip_counts[cell];
     if(count<0){
      count=0;
      for(int j=head;j>=0&&count<16;j=crowd_next[j]){
       ++count;
#ifdef MAGICWAR_CROWD_TEST
       if(count_crowd_work)++crowd_candidate_links;
#endif
      }
#ifdef MAGICWAR_CROWD_TEST
      if(count_crowd_work)++crowd_count_builds;
#endif
     }else{
#ifdef MAGICWAR_CROWD_TEST
      if(count_crowd_work)++crowd_count_hits;
#endif
     }
     const int skipped=std::min(budget,int(count));budget-=skipped;
#ifdef MAGICWAR_CROWD_TEST
     if(count_crowd_work)crowd_skipped_entries+=skipped;
#endif
     continue;
    }
    for(int j=head,local=0;j!=-1&&budget>0&&local<16;j=crowd_next[j],++local,--budget){
#ifdef MAGICWAR_CROWD_TEST
     if(count_crowd_work)++crowd_candidate_links;
#endif
     if(i==j||!alive(j))continue;
     const float spacing=std::clamp(radius+u.radius[j],20.f,42.f);
     const Vec delta=p-crowd_positions[j];
     const float squared=delta.length_squared();
     if(squared>=spacing*spacing)continue;
     const float gap=std::sqrt(squared);
     const Vec normal=gap>0.001f?delta/gap:Vec{i<j?-1.f:1.f,0};
     push=push+normal*((spacing-gap)*5.f);
    }
   }
  return movement_limit(push,62.f);
 }
 Vec crowd_push_reference(int i)const{
  const Vec p=crowd_positions[i];
  Vec push{};
  const int cx=crowd_x(p.x),cy=crowd_y(p.y);
  int budget=campaign?48:std::numeric_limits<int>::max();
  for(int y=std::max(0,cy-1);y<=std::min(crowd_rows-1,cy+1);++y)
   for(int x=std::max(0,cx-1);x<=std::min(crowd_columns-1,cx+1);++x)
    for(int j=crowd_heads[y*crowd_columns+x],local=0;j!=-1&&budget>0&&(!campaign||local<16);j=crowd_next[j],++local,--budget){
#ifdef MAGICWAR_CROWD_TEST
     if(count_crowd_work)++crowd_reference_links;
#endif
     if(i==j||!alive(j))continue;
     const float spacing=std::clamp(u.radius[i]+u.radius[j],20.f,42.f);
     const Vec delta=p-crowd_positions[j];
     const float squared=delta.length_squared();
     if(squared>=spacing*spacing)continue;
     const float gap=std::sqrt(squared);
     const Vec normal=gap>0.001f?delta/gap:Vec{i<j?-1.f:1.f,0};
     push=push+normal*((spacing-gap)*5.f);
    }
  return push.limit(62.f);
 }
 float terrain_contact(Vec start,Vec travel,float radius,const TerrainEdge **obstacle=nullptr,bool allow_escape=true)const{
  float first=INF;
  visit_terrain(start,travel,radius,[&](const TerrainEdge& edge){
   const float hit=ProjectileContact::capsule(start,travel,edge.a,edge.b,edge.axis,edge.axis.orthogonal(),edge.length,radius);
   if(hit==0.f&&allow_escape){
    const Vec closest=edge.a+edge.axis*std::clamp((start-edge.a).dot(edge.axis),0.f,edge.length);
    if((start-closest).dot(travel)>0.f)return false;
   }
   if(hit<first){first=hit;if(obstacle)*obstacle=&edge;}
   return false;
  });
  return first;
 }
 void find_detour(int i,Vec goal,const TerrainEdge& edge){
  auto& detour=detours[i];
  if(clock<detour.retry_at)return;
  const auto started=std::chrono::steady_clock::now();
  ++detour_requests;
  detour.retry_at=clock+.35f;
  detour.expires_at=0.f;
  const Vec start=u.position[i];
  Vec normal=edge.axis.orthogonal();
  if((start-edge.a).dot(normal)<0.f)normal=normal*(-1.f);
  const float clearance=u.radius[i]+8.f;
  float best=INF;
  for(const auto candidate:{edge.a-edge.axis*(clearance+10.f)+normal*clearance,
                            edge.b+edge.axis*(clearance+10.f)+normal*clearance}){
   if(candidate.x<low.x+24||candidate.x>high.x-24||candidate.y<low.y+24||candidate.y>high.y-24)continue;
   if(terrain_contact(start,candidate-start,u.radius[i])<=1.f)continue;
   const float cost=(candidate-start).length()+(goal-candidate).length();
   if(cost<best){best=cost;detour.point=candidate;}
  }
  if(best<INF){detour.expires_at=clock+5.f;++detour_found;}
  detour_us+=std::chrono::duration_cast<std::chrono::microseconds>(std::chrono::steady_clock::now()-started).count();
 }
 void move(int i,Vec goal,float speed,Vec push={},bool melee_approach=false){
  if(campaign&&clock<arcane_slow_until[i])speed*=.85f;
  const Vec requested=goal;
  if(recovery_enabled()&&!terrain.empty()){
   auto& state=motion_recovery[i];
   if(clock-state.last_move>2.1f*DT)state.blocked=0;
   state.last_move=clock;
   // A support hold, attack windup, cooldown hold or reached goal is
   // not a failed movement request. Do not cancel committed actions.
   if((requested-u.position[i]).length_squared()<24.f*24.f||
      u.swing[i]!=-INF||u.fire[i]!=-INF||u.heal[i]!=-INF||
      (u.role[i]==Knight&&knights[i].mode!=0)){
    state.blocked=0;state.last=u.position[i];
   }else{
    if((u.position[i]-state.last).length_squared()>.25f*.25f)state.blocked=0;
    else ++state.blocked;
    state.last=u.position[i];
    if(state.blocked>=45&&clock>=state.until){
     state.blocked=0;state.until=clock+.75f;++recovery_work[7];
     if(!detours.empty())detours[i]={};
     if(melee_role(i)){release_melee_post(i);melee_actions[i].review=clock;}
     if(tactical_motion)firing_posts[i]={};
     // On a failed direct approach, prefer the existing field's
     // collision-checked waypoint; never move through geometry.
     if(orders[i].route&&safe_director_link(u.position[i],orders[i].waypoint,u.radius[i])&&
        (orders[i].waypoint-u.position[i]).length_squared()>24.f*24.f)
      goal=orders[i].waypoint;
    }
   }
  }
  if(!detours.empty()&&clock<detours[i].expires_at){
   if((detours[i].point-u.position[i]).length_squared()>36.f)goal=detours[i].point;
   else detours[i].expires_at=0.f;
  }
  if(tactical_motion||centralized)push=crowd_push(i);
  if(melee_approach){
   const int k=melee_actions[i].target;
   if(melee_valid(i,k)){
    float hand=u.role[i]==Giant?22.f:8.f;
    float reach=u.radius[i]+melee_radius(k)+hand;
    float gap=(melee_point(k)-u.position[i]).length_squared();
    float weight=gap>(reach+110)*(reach+110)?1.f:gap>(reach+60)*(reach+60)?.7f:.3f;
    push=push*weight;
    if(weight<1.f){Vec forward=(goal-u.position[i]).normalized();push=push-forward*std::min(0.f,push.dot(forward));}
   }
  }
  if(i==navigation_unit){navigation.goal=requested;navigation.next=goal;navigation.moved_at=clock;}
  Vec off=goal-u.position[i];Vec desired;
  if(crowd_skip_active){
   const float length=off.length();
   const Vec heading=length>0?off*(1/length):Vec{};
   desired=heading*(speed*std::clamp(length/21.f,0.f,1.f))+push;
  }else desired=off.normalized()*(speed*std::clamp(off.length()/21.f,0.f,1.f))+push;
  // Fan out only during forward travel. Preserve speed, steering and terrain checks.
  if(campaign&&clock<exit_fans[i].until&&off.length_squared()>80.f*80.f&&
     u.fire[i]==-INF&&u.swing[i]==-INF&&u.heal[i]==-INF){
   const auto& fan=exit_fans[i];
   const Vec heading=off.normalized();
   if(heading.dot(fan.axis)>.5f){
    const float blend=std::min(1.f,(fan.until-clock)/.16f);
    desired=(heading*(1-blend)+fan.axis*blend).normalized()*speed+push;
   }
  }
  if(crowd_skip_active){
   desired=movement_limit(desired,speed+25);
   u.velocity[i]=u.velocity[i]+movement_limit(desired-u.velocity[i],1150*DT);
  }else{
   desired=desired.limit(speed+25);u.velocity[i]=u.velocity[i]+(desired-u.velocity[i]).limit(1150*DT);
  }
  Vec p=u.position[i]+u.velocity[i]*DT;
  Vec clamped{std::clamp(p.x,low.x+24,high.x-24),std::clamp(p.y,low.y+24,high.y-24)};
  if(!terrain.empty()){
   const Vec start=u.position[i],travel=clamped-start;
   const TerrainEdge* obstacle=nullptr;
   const float first=terrain_contact(start,travel,u.radius[i],&obstacle);
   if(first<=1.f){
    u.position[i]=start+travel*std::max(0.f,first-.005f);u.velocity[i]={};
    if(i==navigation_unit){navigation.contact=u.position[i];navigation.contact_at=clock;}
    if(!detours.empty()&&obstacle)find_detour(i,requested,*obstacle);
    return;
   }
  }
  Vec normal=(clamped-p).normalized();u.velocity[i]=u.velocity[i]-normal*std::min(0.f,u.velocity[i].dot(normal));u.position[i]=clamped;
 }
 // Local portal right-of-way, not a marching/formation target. Existing
 // role decisions have already run. Only a stationary, uncommitted ally
 // that actually blocks the next mouth can take one collision-safe step.
 bool portal_idle(int i)const{
  return alive(i)&&u.team[i]==0&&u.role[i]!=Traveler&&clock>=u.stun[i]&&clock>=u.flash[i]&&
   (u.position[i]-u.previous[i]).length_squared()<=.000001f&&
   u.swing[i]==-INF&&clock>=u.strike[i]&&u.fire[i]==-INF&&u.heal[i]==-INF&&u.ward[i]==-INF&&
   (u.role[i]!=Knight||knights[i].mode==0)&&
   (u.role[i]!=Cleric||(!support_actions[i].treated&&clock>=support_actions[i].recover_until))&&
   ((u.role[i]!=Archer&&u.role[i]!=Mage)||(!ranged_actions[i].escaping&&!ranged_actions[i].dodge.phase));
 }
 bool portal_clear_step(int i,Vec mouth,Vec forward){
  const Vec start=u.position[i];
  Vec away=(start-mouth).normalized();
  if(away.length_squared()==0.f)away=forward;
  if(away.length_squared()==0.f)return false;
  const float radius=std::max(18.f,u.radius[i]);
  const float speed=u.role[i]==Giant?132.f:145.f;
  constexpr float angles[]={0.f,.785398163f,-.785398163f,1.570796327f,-1.570796327f};
  for(float angle:angles){
   const Vec axis=away*std::cos(angle)+away.orthogonal()*std::sin(angle);
   const Vec travel=axis*(speed*DT*(clock<arcane_slow_until[i]?.85f:1.f));
   const Vec end=start+travel;
   if(end.x<low.x+std::max(24.f,radius+3.f)||end.y<low.y+std::max(24.f,radius+3.f)||
      end.x>=high.x-std::max(24.f,radius+3.f)||end.y>=high.y-std::max(24.f,radius+3.f))continue;
   if((end-mouth).length_squared()<=(start-mouth).length_squared()+.001f||
      inside_landing_footprint(end)||terrain_contact(start,travel,radius)<=1.f)continue;
   auto obstructed=[&](Vec other,float other_radius){
    const Vec rel=start-other;
    const float sum=radius+other_radius;
    // Existing soft-crowd overlaps can separate, never deepen.
    if(rel.length_squared()<sum*sum)
     return rel.dot(travel)<0.f||(end-other).length_squared()<=rel.length_squared();
    const float t=std::clamp(-rel.dot(travel)/travel.length_squared(),0.f,1.f);
    return (rel+travel*t).length_squared()<sum*sum;
   };
   if(player_hp>0&&obstructed(player_position,player_radius))continue;
   bool blocked=false;
   for(int j=0;j<int(u.size());++j)
    if(j!=i&&!u.deployment_pending[j]&&u.hp[j]>0&&obstructed(u.position[j],u.radius[j])){blocked=true;break;}
   if(blocked)continue;
   u.position[i]=end;u.velocity[i]=travel/DT;
   return true;
  }
  return false;
 }
 void yield_portal_mouths(const std::vector<Command>& requests){
  // Choose a deterministic minimum-blocker mouth. Player, enemy, rising
  // or committed blockers are never moved. One allied sidestep per tick;
  // if a mouth cannot be cleared safely try the next candidate.
  struct Candidate{Vec point,forward;std::vector<int> blockers;};
  std::vector<Candidate> candidates;
  int head=-1;
  for(const auto& c:requests){
   const auto it=u.index.find(c.id);
   if(it==u.index.end()||!u.deployment_pending[it->second])continue;
   if(head<0)head=it->second;
   if(head!=it->second)continue;
   const float r=std::max(18.f,u.radius[head]);
   const Vec p=c.origin;
   if(p.x<low.x+r+3||p.y<low.y+r+3||p.x>=high.x-r-3||p.y>=high.y-r-3||inside_landing_footprint(p)||
      terrain_contact(p,Vec{},r,nullptr,false)<=1.f)continue;
   if(player_hp>0&&(p-player_position).length_squared()<std::pow(r+player_radius,2))continue;
   Candidate candidate{p,c.direction,{}};
   bool blocked=false;
   for(int i=0;i<int(u.size());++i){
    if(u.deployment_pending[i]||u.hp[i]<=0||(u.position[i]-p).length_squared()>=std::pow(r+u.radius[i],2))continue;
    if(!portal_idle(i)){blocked=true;break;}
    candidate.blockers.push_back(i);
   }
   if(blocked)continue;
   if(candidate.blockers.empty())return; // already free: next wave will use it
   candidates.push_back(std::move(candidate));
  }
  std::stable_sort(candidates.begin(),candidates.end(),[](const Candidate& a,const Candidate& b){return a.blockers.size()<b.blockers.size();});
  for(const auto& candidate:candidates){
   // Bounded to one blocker trial per mouth per tick. Rotate the trial
   // within a crowded mouth so one trapped ally cannot starve the rest.
   const int i=candidate.blockers[size_t(tick_-1)%candidate.blockers.size()];
   if(portal_clear_step(i,candidate.point,candidate.forward))return;
  }
 }
 bool line_blocked(Vec from,Vec to,float radius)const{
  if(!terrain_combat)return false;
  const Vec travel=to-from;
  bool blocked=false;
  visit_terrain(from,travel,radius,[&](const TerrainEdge& edge){
   blocked=ProjectileContact::capsule(from,travel,edge.a,edge.b,edge.axis,edge.axis.orthogonal(),edge.length,radius)<=1.f;
   return blocked;
  });
  return blocked;
 }
 Vec melee_post(int i,int target,float reach,Vec aim)const{
  Vec face=(u.home[i]-u.home[target]).normalized();
  if(face.length_squared()==0.f)face=aim*(-1.f);
  constexpr float offsets[]={0.f,-.42f,.42f,-.84f,.84f,-1.25f,1.25f};
  const float angle=offsets[uint64_t(u.id[i])%7];
  return u.position[target]+(face*std::cos(angle)+face.orthogonal()*std::sin(angle))*(reach-3.f);
 }
 void seek_firing_post_at(int i,Vec target,Vec aim,float speed){
  auto& post=firing_posts[i];
  const Vec start=u.position[i];
  if(clock>=post.retry_at){
   post.retry_at=clock+.32f+float(i%8)*.013f;
   post.valid=false;
   Vec side=aim.orthogonal();
   if(side.y<0.f||(side.y==0.f&&side.x<0.f))side=side*(-1.f);
   for(float distance:{85.f,155.f,240.f}){
    for(float sign:{-1.f,1.f}){
     const Vec candidate=start+side*(sign*distance)+aim*25.f;
     if(candidate.x<low.x+24||candidate.x>high.x-24||candidate.y<low.y+24||candidate.y>high.y-24)continue;
     if(terrain_contact(start,candidate-start,u.radius[i])<=1.f||line_blocked(candidate,target,ProjectileContact::bullet_radius))continue;
     post.point=candidate;post.valid=true;break;
    }
    if(post.valid)break;
   }
  }
  move(i,post.valid?post.point:target,speed);
 }
 void seek_firing_post(int i,int target,Vec aim){seek_firing_post_at(i,u.position[target],aim,145.f);}
 void shoot(int i,int j){
  const bool mage=u.role[i]==Mage;Vec dir=(u.position[j]-u.position[i]).normalized();
  if(dir.length_squared()==0)return;
  Vec origin=u.position[i]+dir*std::min(mage?29.f:20.f,(u.position[j]-u.position[i]).length()*.5f);
  if(terrain_combat&&terrain_contact(u.position[i],origin-u.position[i],ProjectileContact::bullet_radius,nullptr,false)<=1.f)
   origin=u.position[i];
  bullets.push_back({origin,origin,dir*(mage?565.f:710.f),(mage?2.f:1.f)*u.attack_scale[i],mage?1.6f:1.15f,u.team[i],u.role[i],u.id[i]});
  u.flash[i]=clock+.12f;u.ready[i]=clock+(mage?2.4f:1.35f)/u.attack_rate[i];event(Shot,u.id[i],j,0,origin);
 }
 int director_index(Vec p)const{
  const int x=std::clamp(int((p.x-low.x)/director_cell),0,director_cols-1);
  const int y=std::clamp(int((p.y-low.y)/director_cell),0,director_rows-1);
  return y*director_cols+x;
 }
 Vec director_raw_center(int cell)const{
  return {std::clamp(low.x+(cell%director_cols+.5f)*director_cell,low.x+24,high.x-24),
          std::clamp(low.y+(cell/director_cols+.5f)*director_cell,low.y+24,high.y-24)};
 }
 Vec director_center(int cell)const{
  return director_anchors.empty()?director_raw_center(cell):director_anchors[cell];
 }
 bool safe_director_link(Vec a,Vec b,float radius)const{
  return !inside_landing_footprint(b)&&terrain_contact(a,b-a,radius,nullptr,false)>1.f;
 }
 // Repair only orphan cells. Preserve existing clear center-to-center
 // edges and their deterministic ordering. Never connect through a wall.
 void repair_director_geometry(){
  director_anchors.clear();director_repaired.clear();
  if(!recovery_enabled()||terrain.empty())return;
  const int cells=director_cols*director_rows;
  director_anchors.resize(cells);director_repaired.assign(cells,0);
  for(int c=0;c<cells;++c)director_anchors[c]=director_raw_center(c);
  const auto original=director_edges;
  constexpr int dx[]={-1,1,0,0},dy[]={0,0,-1,1};
  constexpr int opposite[]={1,0,3,2};
  // One stable pass. A repaired anchor may connect only to an already
  // connected original cell; no invented transit through isolated rooms.
  for(int c=0;c<cells;++c){
   if(original[c])continue;
   const int x=c%director_cols,y=c/director_cols;
   const Vec center=director_raw_center(c);
   int best_count=0;float best_dist=INF;Vec best{};uint8_t best_edges=0;
   for(float oy:{0.f,-32.f,32.f,-16.f,16.f})for(float ox:{0.f,-32.f,32.f,-16.f,16.f}){
    const Vec p=center+Vec{ox,oy};
    if(!melee_inside(p)||director_index(p)!=c||inside_landing_footprint(p))continue;
    ++recovery_work[9];
    if(terrain_contact(p,{},20.f,nullptr,false)<=1.f)continue;
    int count=0;uint8_t edges=0;
    for(int k=0;k<4;++k){
     int nx=x+dx[k],ny=y+dy[k];
     if(nx<0||nx>=director_cols||ny<0||ny>=director_rows)continue;
     const int n=ny*director_cols+nx;
     if(!original[n])continue;
     ++recovery_work[9];
     if(!safe_director_link(p,director_anchors[n],20.f))continue;
     edges|=uint8_t(1<<k);++count;
    }
    const float d=(p-center).length_squared();
    if(count>best_count||(count>0&&count==best_count&&d<best_dist)){
     best_count=count;best_dist=d;best=p;best_edges=edges;
    }
   }
   if(!best_count)continue;
   director_anchors[c]=best;director_repaired[c]=1;director_edges[c]=best_edges;++recovery_work[0];
   for(int k=0;k<4;++k)if(best_edges&(1<<k))
    director_edges[(y+dy[k])*director_cols+x+dx[k]]|=uint8_t(1<<opposite[k]);
  }
 }
 // Attach real bodies only through an exact swept-clearance link. A
 // repaired cell is not evidence that every point in that cell is joined.
 // For orphaned centers try at most 25 neighboring nodes, not a roster scan.
 int attach_director(int i){
  const int raw=director_index(u.position[i]);
  if(director_anchors.empty())return raw;
  if(director_edges[raw]&&!director_repaired[raw])return raw;
  const Vec p=u.position[i];const float radius=u.radius[i];
  int best=-1;float dist=INF;
  const int cx=raw%director_cols,cy=raw/director_cols;
  for(int y=std::max(0,cy-2);y<=std::min(director_rows-1,cy+2);++y)
   for(int x=std::max(0,cx-2);x<=std::min(director_cols-1,cx+2);++x){
    const int c=y*director_cols+x;
    if(!director_edges[c])continue;
    const Vec point=director_center(c);const float d=(point-p).length_squared();
    if(d>dist||(d==dist&&best>=0&&c>best))continue;
    ++recovery_work[2];
    if(!safe_director_link(p,point,radius))continue;
    best=c;dist=d;
   }
  if(best>=0){++recovery_work[1];return best;}
  // Preserve genuine isolated components for local interactions. Never
  // seed a newly connected anchor the actual body cannot reach.
  return director_repaired[raw]?-1:raw;
 }
 int local_enemy(int i,int exclude=-1){
  const Vec p=u.position[i];const bool ranged=u.role[i]==Archer||u.role[i]==Mage;
  const float reach=ranged?std::min(690.f,ranged_fire_reach(i)):210.f;
  const float ray=ranged?ProjectileContact::bullet_radius:melee_role(i)?4.f+ProjectileContact::bullet_radius:0.f;
  auto valid=[&](int k){
   if(k==exclude||!alive(k)||u.team[k]==u.team[i])return false;
   const Vec offset=u.position[k]-p;const float gap=offset.length_squared();
   if(gap>reach*reach)return false;
   ++recovery_work[8];
   if(line_blocked(p,u.position[k],ray))return false;
   const float hand=melee_role(i)?(u.role[i]==Giant?22.f:8.f):u.role[i]==Knight?45.f:0.f;
   const float contact=u.radius[i]+u.radius[k]+hand;
   if(ranged||gap<=contact*contact)return true;
   return terrain_contact(p,offset,u.radius[i],nullptr,false)>1.f;
  };
  ++recovery_work[3];
  const auto& threat=recent_threat[i];
  if(clock<threat.until&&valid(threat.source)){++recovery_work[6];++recovery_work[5];return threat.source;}
  int best=-1;float dist=reach*reach;
  // Near-to-far cell rings on the existing grid. Lower bounds are
  // conservative at clamped border cells and roundoff/tie boundaries.
  const int cx=crowd_x(p.x),cy=crowd_y(p.y);
  const int x0=crowd_x(p.x-reach),x1=crowd_x(p.x+reach);
  const int y0=crowd_y(p.y-reach),y1=crowd_y(p.y+reach);
  const int max_ring=std::max({cx-x0,x1-cx,cy-y0,y1-cy});
  const float pad=8.f*std::numeric_limits<float>::epsilon()*
   std::max({1.f,std::abs(p.x),std::abs(p.y),std::abs(low.x),std::abs(low.y),std::abs(high.x),std::abs(high.y)});
  auto visit_cell=[&](int x,int y){
   ++recovery_work[10];
   float dx=0.f,dy=0.f;
   if(x>0)dx=std::max(dx,low.x+x*crowd_cell-p.x);
   if(x+1<crowd_columns)dx=std::max(dx,p.x-(low.x+(x+1)*crowd_cell));
   if(y>0)dy=std::max(dy,low.y+y*crowd_cell-p.y);
   if(y+1<crowd_rows)dy=std::max(dy,p.y-(low.y+(y+1)*crowd_cell));
   dx=std::max(0.f,dx-pad);dy=std::max(0.f,dy-pad);
   if(dx*dx+dy*dy>dist){++recovery_work[11];return;}
   for(int k=crowd_heads[y*crowd_columns+x];k>=0;k=crowd_next[k]){
    ++recovery_work[4];
    if(k==exclude||!alive(k)||u.team[k]==u.team[i])continue;
    const float d=(u.position[k]-p).length_squared();
    if(d>dist||(d==dist&&best>=0&&k>best))continue;
    if(valid(k)){best=k;dist=d;}
   }
  };
  for(int ring=0;ring<=max_ring;++ring){
   const int minx=std::max(x0,cx-ring),maxx=std::min(x1,cx+ring);
   const int miny=std::max(y0,cy-ring),maxy=std::min(y1,cy+ring);
   for(int y=miny;y<=maxy;++y){
    if(std::abs(y-cy)==ring){for(int x=minx;x<=maxx;++x)visit_cell(x,y);}
    else{
     if(cx-ring>=x0)visit_cell(cx-ring,y);
     if(ring>0&&cx+ring<=x1)visit_cell(cx+ring,y);
    }
   }
   float outside=INF;
   if(minx>x0)outside=std::min(outside,p.x-(low.x+minx*crowd_cell));
   if(maxx<x1)outside=std::min(outside,low.x+(maxx+1)*crowd_cell-p.x);
   if(miny>y0)outside=std::min(outside,p.y-(low.y+miny*crowd_cell));
   if(maxy<y1)outside=std::min(outside,low.y+(maxy+1)*crowd_cell-p.y);
   const float bound=std::max(0.f,outside-pad);
   if(bound*bound>dist)break;
  }
  if(best>=0)++recovery_work[5];
  return best;
 }
 void director_geometry(){
  director_cols=std::max(1,int(std::ceil((high.x-low.x)/director_cell)));
  director_rows=std::max(1,int(std::ceil((high.y-low.y)/director_cell)));
  const int cells=director_cols*director_rows;
  director_anchors.clear();director_repaired.clear();
  director_edges.assign(cells,0);
  for(int c=0;c<cells;++c){
   const int x=c%director_cols,y=c/director_cols;
   const int adjacent[]={x>0?c-1:-1,x+1<director_cols?c+1:-1,y>0?c-director_cols:-1,y+1<director_rows?c+director_cols:-1};
   for(int k=0;k<4;++k)if(adjacent[k]>=0){
    const Vec a=director_center(c),b=director_center(adjacent[k]);
    if(terrain.empty()||terrain_contact(a,b-a,20.f,nullptr,false)>1.f)director_edges[c]|=uint8_t(1<<k);
   }
  }
  repair_director_geometry();
  director_attachment.assign(u.size(),-1);
  for(auto&team:fields)for(auto&f:team){f.target.assign(cells,-1);f.next.assign(cells,-1);}
  for(auto&d:danger)d.assign(cells,0);
  frontier.reserve(cells);orders.assign(u.size(),{});
  // Local collision/separation remains a bounded neighborhood query.
  crowd_columns=std::max(1,int((high.x-low.x)/crowd_cell)+1);
  crowd_rows=std::max(1,int((high.y-low.y)/crowd_cell)+1);
  crowd_heads.resize(size_t(crowd_columns)*crowd_rows);
  crowd_next.resize(u.size());crowd_positions.resize(u.size());
 }
 void director_seed(Field&f,int i){
  const int cell=recovery_enabled()?director_attachment[i]:director_index(u.position[i]);
  if(cell<0)return;
  // Stable representative of this cell: nearest to its center.
  if(f.target[cell]<0||(u.position[i]-director_center(cell)).length_squared()<(u.position[f.target[cell]]-director_center(cell)).length_squared()){
   f.target[cell]=i;f.next[cell]=cell;
  }
 }
 void director_fill(Field&f){
  frontier.clear();
  for(int c=0;c<int(f.target.size());++c)if(f.target[c]>=0)frontier.push_back(c);
  for(size_t head=0;head<frontier.size();++head){
   const int c=frontier[head];++director_cells;
   const int adjacent[]={c-1,c+1,c-director_cols,c+director_cols};
   for(int k=0;k<4;++k)if(director_edges[c]&(1<<k)){
    const int n=adjacent[k];if(f.target[n]>=0)continue;
    f.target[n]=f.target[c];f.next[n]=c;frontier.push_back(n);
   }
  }
 }
 // Exact nearest living escort, with the original lowest-roster-index tie
 // break. The crowd grid was rebuilt before planning and no unit moves
 // during this phase. Sparse rosters keep the simple linear candidate scan.
 int closest_escort(int actor,const std::vector<int>& candidates)const{
  if(candidates.empty())return -1;
  const Vec origin=u.position[actor];
  int best=-1;float distance=INF;
  auto visit=[&](int k){
   const float gap=(origin-u.position[k]).length_squared();
   if(gap<distance||(gap==distance&&best>=0&&k<best)){distance=gap;best=k;}
  };
  if(candidates.size()<64){
   for(int k:candidates)visit(k);
   return best;
  }
  const int cx=crowd_x(origin.x),cy=crowd_y(origin.y);
  const int max_ring=std::max({cx,crowd_columns-1-cx,cy,crowd_rows-1-cy});
  // Conservative roundoff margin at cell boundaries; never prune a tie.
  const float pad=8.f*std::numeric_limits<float>::epsilon()*
   std::max({1.f,std::abs(origin.x),std::abs(origin.y),std::abs(low.x),std::abs(low.y),std::abs(high.x),std::abs(high.y)});
  for(int ring=0;ring<=max_ring;++ring){
   const int x0=std::max(0,cx-ring),x1=std::min(crowd_columns-1,cx+ring);
   const int y0=std::max(0,cy-ring),y1=std::min(crowd_rows-1,cy+ring);
   for(int y=y0;y<=y1;++y)for(int x=x0;x<=x1;++x){
    if(std::max(std::abs(x-cx),std::abs(y-cy))!=ring)continue;
    for(int k=crowd_heads[y*crowd_columns+x];k>=0;k=crowd_next[k]){
     if(alive(k)&&u.team[k]==u.team[actor]&&(u.role[k]<=Mage||u.role[k]==Knight))visit(k);
    }
   }
   if(best<0)continue;
   float outside=INF;
   if(x0>0)outside=std::min(outside,origin.x-(low.x+x0*crowd_cell));
   if(x1+1<crowd_columns)outside=std::min(outside,low.x+(x1+1)*crowd_cell-origin.x);
   if(y0>0)outside=std::min(outside,origin.y-(low.y+y0*crowd_cell));
   if(y1+1<crowd_rows)outside=std::min(outside,low.y+(y1+1)*crowd_cell-origin.y);
   const float bound=std::max(0.f,outside-pad);
   if(bound*bound>distance)break;
  }
  return best;
 }
 void plan_director(){
  const auto started=std::chrono::steady_clock::now();++director_updates;
  for(auto&team:fields)for(auto&f:team){std::fill(f.target.begin(),f.target.end(),-1);std::fill(f.next.begin(),f.next.end(),-1);}
  for(auto&d:danger)std::fill(d.begin(),d.end(),0);
  std::array<std::vector<int>,2> escorts;
  std::array<int,2> live_count{};
  for(int i=0;i<int(u.size());++i){
   const int team=u.team[i];
   if(alive(i)){
    if(recovery_enabled())director_attachment[i]=attach_director(i);
    ++live_count[team];
    if(campaign&&(u.role[i]<=Mage||u.role[i]==Knight))escorts[team].push_back(i);
    director_seed(fields[1-team][Enemy],i);
    if(u.role[i]==Archer||u.role[i]==Mage||u.role[i]==Cleric)director_seed(fields[team][Rear],i);
    if(u.hp[i]<u.max_hp[i])director_seed(fields[team][Wounded],i);
   }else if(campaign?grave_valid(i):u.hp[i]<=0){
    if(recovery_enabled())director_attachment[i]=attach_director(i);
    director_seed(fields[team][Dead],i);
   }else if(recovery_enabled())director_attachment[i]=-1;
  }
  // Conservative shared projectile danger cells; exact collision is still
  // handled by step_bullets. Ward response is approximate in this prototype.
  if(!campaign)for(const auto&b:bullets){
   const int cell=director_index(b.position+b.velocity*.15f);
   const int x=cell%director_cols,y=cell/director_cols;
   for(int dy=-1;dy<=1;++dy)for(int dx=-1;dx<=1;++dx)
    if(x+dx>=0&&x+dx<director_cols&&y+dy>=0&&y+dy<director_rows)
     danger[1-b.team][(y+dy)*director_cols+x+dx]=1;
  }
  for(auto&team:fields)for(auto&f:team)director_fill(f);
  std::vector<int> claimed;
  if(campaign){
   claimed.assign(u.size(),0);
   for(int i=0;i<int(u.size());++i)if(u.role[i]==Cleric&&alive(i)){
    int k=u.patient[i];auto& a=support_actions[i];
    if(clock<u.stun[i]||clock<u.ready[i]||clock<a.recover_until||!patient_valid(i,k)){if(k>=0)clear_support(i);continue;}
    if(u.heal[i]==-INF&&clock>=a.approach_until){clear_support(i,true);continue;}
    if(!claimed[k])claimed[k]=i+1;else clear_support(i);
   }
  }
  const bool reuse_enemy=campaign&&u.size()>=256&&crowd_heads.size()<=65536;
  if(reuse_enemy){
   director_enemy_start.assign(crowd_heads.size()*2,-1);
   director_enemy_count.resize(crowd_heads.size()*2);
   director_enemy_candidates.clear();
   director_enemy_candidates.reserve(std::min(u.size()*9,crowd_heads.size()*108));
  }
  auto select_near=[&](int actor,int representative,bool support,bool grave){
   if(representative<0)return -1;
   if(!campaign)return representative;
   int best=-1;float cost=INF;
   auto visit=[&](int k){
    if(k<0||k==actor)return;
    if(support){
     const auto& a=support_actions[actor];
     if(!patient_valid(actor,k)||claimed[k]||(a.failed==k&&clock<a.failed_until))return;
    }else if(!alive(k)||u.team[k]==u.team[actor])return;
    float score=(u.position[k]-u.position[actor]).length();
    if(support&&!grave){
     bool immediate=score<=405.f&&!line_blocked(u.position[actor],u.position[k],0);
     const float band=std::floor(u.hp[k]/u.max_hp[k]*10.f);
     const bool detached=ranged_actions[actor].pursuit&&ranged_actions[k].pursuit;
     score+=(immediate?0.f:100000.f)+(band-(detached?2.f:0.f))*1000.f;
    }
    if(score<cost){cost=score;best=k;}
   };
   visit(representative);
   // Wounded and living enemies share the rebuilt crowd grid. Graves
   // are represented by the precomputed dead field, not an all-body scan.
   if(!grave){
    const Vec p=u.position[representative];int cx=crowd_x(p.x),cy=crowd_y(p.y);
    auto enumerate=[&](auto&& consume){
     for(int y=std::max(0,cy-1);y<=std::min(crowd_rows-1,cy+1);++y)
      for(int x=std::max(0,cx-1);x<=std::min(crowd_columns-1,cx+1);++x)
       for(int k=crowd_heads[y*crowd_columns+x],limit=0;k>=0&&limit<12;k=crowd_next[k],++limit)consume(k);
    };
    if(reuse_enemy&&!support){
     const int team=u.team[actor],key=(cy*crowd_columns+cx)*2+team;
     int& begin=director_enemy_start[key];
     if(begin<0){
      begin=int(director_enemy_candidates.size());
      // The first twelve grid members are counted before filtering, as in
      // the original scan. No HP or position changes during plan_director.
      enumerate([&](int k){if(alive(k)&&u.team[k]!=team)director_enemy_candidates.push_back({k,u.position[k]});});
      director_enemy_count[key]=int(director_enemy_candidates.size())-begin;
     }
     const Vec origin=u.position[actor];
     const int end=begin+director_enemy_count[key];
     for(int n=begin;n<end;++n){
      const auto& entry=director_enemy_candidates[n];
      const float score=(entry.position-origin).length();
      if(score<cost){cost=score;best=entry.index;}
     }
    }else enumerate(visit);
   }
   return best;
  };
  for(int i=0;i<int(u.size());++i){
   if(!alive(i)){orders[i]={};continue;}
   const int team=u.team[i],raw_cell=director_index(u.position[i]);
   const int cell=recovery_enabled()?director_attachment[i]:raw_cell;
   const auto& enemy=fields[team][Enemy];
   Order next{};next.target=cell>=0?enemy.target[cell]:-1;next.escort=cell>=0?fields[team][Rear].target[cell]:-1;
   const auto& support=fields[team][u.undead[i]?Dead:Wounded];
   if(u.role[i]==Cleric){
    if(!campaign)next.patient=support.target[cell];
    else if(clock>=u.ready[i]&&clock>=u.stun[i]&&clock>=support_actions[i].recover_until){
     const int old=u.patient[i];
     if(patient_valid(i,old)&&claimed[old]==i+1)next.patient=old;
     else{
      next.patient=select_near(i,cell>=0?support.target[cell]:-1,true,u.undead[i]);
      if(cell>=0&&next.patient<0&&support.target[cell]>=0&&u.undead[i]){
       int cx=cell%director_cols,cy=cell/director_cols;
       for(int y=std::max(0,cy-2);y<=std::min(director_rows-1,cy+2)&&next.patient<0;++y)
        for(int x=std::max(0,cx-2);x<=std::min(director_cols-1,cx+2)&&next.patient<0;++x)
         next.patient=select_near(i,support.target[y*director_cols+x],true,u.undead[i]);
      }
      if(next.patient>=0)support_actions[i].approach_until=clock+std::max(5.f,(u.position[i]-u.position[next.patient]).length()/100.f+2.f);
     }
     if(next.patient>=0)claimed[next.patient]=i+1;
    }
   }
   if(campaign&&u.role[i]==Cleric&&(next.patient<0||clock<u.ready[i])){
    pursuit_escorts[i]=closest_escort(i,escorts[team]);
   }
   bool local_override=false;
   if(campaign){
    next.target=select_near(i,next.target,false,false);
    const bool stalled=recovery_enabled()&&clock<motion_recovery[i].until;
    if(recovery_enabled()&&live_count[1-team]>0&&u.role[i]!=Traveler&&u.role[i]!=BossProxy&&
       !hunts_player(i)&&u.swing[i]==-INF&&u.fire[i]==-INF&&
       (u.role[i]!=Knight||knights[i].mode==0)&&
       (!alive(next.target)||stalled)){
     // Only missing or demonstrably stalled orders get an independent
     // local search. Preserve a valid target if no alternative exists.
     const int alternate=local_enemy(i,stalled?next.target:-1);
     if(alternate>=0){next.target=alternate;local_override=true;}
    }
    // The default individual ranged planner tries the closest clear target
    // inside firing reach before walking around an obstacle. Only run the
    // bounded spatial search when the selected ray is actually blocked.
    if((u.role[i]==Archer||u.role[i]==Mage)&&!hunts_player(i)&&next.target>=0&&
       line_blocked(u.position[i],u.position[next.target],ProjectileContact::bullet_radius)){
     int alternate=-1;
     const float reach=ranged_fire_reach(i);
     float best=reach*reach;
     // Visit concentric grid rings. Once the distance to every
     // unvisited cell exceeds the best clear target, the exact result
     // is final. Preserve stable roster tie-breaking.
     const Vec origin=u.position[i];
     const int cx=crowd_x(origin.x),cy=crowd_y(origin.y);
     const int limit=int(std::ceil(reach/crowd_cell))+1;
     for(int ring=0;ring<=limit;++ring){
      for(int y=std::max(0,cy-ring);y<=std::min(crowd_rows-1,cy+ring);++y)
       for(int x=std::max(0,cx-ring);x<=std::min(crowd_columns-1,cx+ring);++x){
        if(std::max(std::abs(x-cx),std::abs(y-cy))!=ring)continue;
        const float dx=std::max({0.f,low.x+x*crowd_cell-origin.x,origin.x-(low.x+(x+1)*crowd_cell)});
        const float dy=std::max({0.f,low.y+y*crowd_cell-origin.y,origin.y-(low.y+(y+1)*crowd_cell)});
        if(dx*dx+dy*dy>best)continue;
        for(int k=crowd_heads[y*crowd_columns+x];k>=0;k=crowd_next[k]){
         if(!alive(k)||u.team[k]==team)continue;
         const float gap=(u.position[k]-origin).length_squared();
         if(gap>best||(gap==best&&alternate>=0&&k<alternate))continue;
         if(line_blocked(origin,u.position[k],ProjectileContact::bullet_radius))continue;
         best=gap;alternate=k;
        }
       }
      const float outside=std::min({origin.x-(low.x+(cx-ring)*crowd_cell),
       low.x+(cx+ring+1)*crowd_cell-origin.x,
       origin.y-(low.y+(cy-ring)*crowd_cell),
       low.y+(cy+ring+1)*crowd_cell-origin.y});
      if(outside>0.f&&outside*outside>best)break;
     }
     if(alternate>=0)next.target=alternate;
    }
   }
   const Field& route=next.patient>=0?support:enemy;
   if(cell>=0&&(!local_override||next.patient>=0)&&route.next[cell]>=0&&route.next[cell]!=cell){
    next.waypoint=director_center(route.next[cell]);next.route=true;
    if(recovery_enabled()&&!director_anchors.empty()&&(raw_cell!=cell||director_repaired[cell])&&
       !safe_director_link(u.position[i],next.waypoint,u.radius[i])&&
       safe_director_link(u.position[i],director_center(cell),u.radius[i]))
     next.waypoint=director_center(cell);
   }else if(recovery_enabled()&&!local_override&&cell>=0&&raw_cell!=cell&&next.target>=0&&
            safe_director_link(u.position[i],director_center(cell),u.radius[i])){
    next.waypoint=director_center(cell);next.route=true;
   }
   next.ward=cell>=0&&danger[team][cell]!=0;
   // Keep the windup's original target; a new order cannot retarget a strike.
   if(u.swing[i]!=-INF||(!campaign&&u.fire[i]!=-INF))next.target=orders[i].target;
   if(next.patient!=orders[i].patient)u.heal[i]=-INF;
   orders[i]=next;u.target[i]=next.target;u.patient[i]=next.patient;++director_commands;
  }
  director_us+=std::chrono::duration_cast<std::chrono::microseconds>(std::chrono::steady_clock::now()-started).count();
 }
 // Execute orders, not a private tactical brain. Range, timers, geometry,
 // damage and sprite pose remain per body. No nearest(), individual firing
 // post search, escort scan or projectile scan is performed here.
 void execute_order(int i){
  if(!alive(i))return;
  // Civilian movement/intent is supplied by the encounter adapter. Native
  // owns the body, health, status, collision and damage resolution.
  if(campaign&&(u.role[i]==Traveler||u.role[i]==BossProxy))return;
  u.previous[i]=u.position[i];
  if(campaign&&clock<u.stun[i]){u.velocity[i]={};return;}
  if(campaign&&u.role[i]==Cleric&&clock<support_actions[i].recover_until){u.velocity[i]={};return;}
   if(external_duel&&duel_escaping[i]){
    if(u.role[i]==Archer)cancel_archer_dodge(i);
    u.fire[i]=u.swing[i]=-INF;
   if(melee_role(i)){melee_actions[i].lunging=false;melee_actions[i].charge=0;melee_actions[i].charge_recover=false;melee_actions[i].charge_left=0;melee_actions[i].charge_hits.clear();melee_actions[i].charge_player_hit=false;release_melee_post(i);}
   if(u.role[i]==Knight){auto& a=knights[i];if(a.mode==2||a.mode==4||a.mode==9)pause_knight_combo(i,7);else if(a.mode!=8){a.mode=0;a.dash_left=0;a.hits.clear();}}
   move(i,duel_escape[i],u.role[i]==Giant?132.f:u.role[i]==Warrior?180.f:u.role[i]==Skeleton?150.f:145.f);
   return;
  }
  const auto& o=orders[i];const int j=o.target;
  const bool target=alive(j);
  const Vec aim=target?(u.position[j]-u.position[i]).normalized():u.facing[i];
  const float gap=target?(u.position[j]-u.position[i]).length():INF;
  auto travel=[&](Vec goal,float speed){
   if(o.route&&!terrain.empty()&&terrain_contact(u.position[i],goal-u.position[i],u.radius[i],nullptr,false)<=1.f)goal=o.waypoint;
   move(i,goal,speed);
  };
  if(campaign&&u.role[i]==Knight){execute_knight(i,j);return;}
  if(campaign&&u.role[i]==Shield){execute_guard(i);return;}
  if(campaign&&u.role[i]==Cleric){execute_support(i);return;}
  if(campaign&&(u.role[i]==Archer||u.role[i]==Mage)){execute_ranged(i);return;}
  if(campaign&&melee_role(i)){execute_melee(i,dynamic_pursuit&&hunts_player(i)?-1:j);return;}
  if(u.role[i]==Skeleton){
   if(u.swing[i]!=-INF){
    if(clock>=u.swing[i]){
     if(target&&gap<=u.radius[i]+u.radius[j]+8&&u.facing[i].dot(aim)>=.72f){
      if(line_blocked(u.position[i],u.position[j],0.f))++terrain_melee_blocks;
      else damage(j,2,aim,u.id[i]);
     }
     u.swing[i]=-INF;u.strike[i]=clock+.18f;
    }
    u.velocity[i]={};return;
   }
   if(clock<u.strike[i])return;
   if(!target){u.velocity[i]={};return;}
   const float reach=u.radius[i]+u.radius[j]+8;
   if(gap<=reach&&!line_blocked(u.position[i],u.position[j],0.f)){
    u.velocity[i]={};u.facing[i]=aim;
    if(clock>=u.ready[i]){u.swing[i]=clock+.23f;u.ready[i]=clock+1.25f;}
   }else{
    travel(u.position[j]-aim*(reach-3),150);
    if(u.velocity[i].length_squared()>900)u.facing[i]=u.velocity[i].normalized();
   }
   return;
  }
  if(u.role[i]==Shield){
   if(campaign&&!target&&u.team[i]==1&&player_hp>0){
    Vec axis=(player_position-u.position[i]).normalized();u.facing[i]=axis;
    Vec goal=alive(o.escort)?u.position[o.escort]+axis*100.f:u.home[i];
    travel(goal,145);return;
   }
   if(target)u.facing[i]=aim;
   Vec goal=target?u.position[i]+aim*std::clamp(gap-155.f,-75.f,105.f):u.home[i];
   if(alive(o.escort)&&target&&gap<155)goal=u.position[o.escort]+aim*100;
   travel(goal,145);return;
  }
  if(u.role[i]==Cleric){
   const int k=o.patient;
   const bool raising=u.undead[i];
   const bool valid=k>=0&&k!=i&&(raising?u.hp[k]<=0:alive(k)&&u.hp[k]<u.max_hp[k]);
   if(valid){
    const Vec d=u.position[k]-u.position[i];const float len=d.length();
    if(len<=405&&clock>=u.ready[i]&&!line_blocked(u.position[i],u.position[k],0.f)){
     if(u.heal[i]==-INF)u.heal[i]=clock+.6f;
     u.facing[i]=d.normalized();
     if(clock>=u.heal[i]){
      if(raising){restore(k,true);u.heal[i]=-INF;u.ready[i]=clock+PRIEST_RESURRECTION_COOLDOWN;}
      else{heal(k,3.6f*DT,u.id[i]);if(u.hp[k]>=u.max_hp[k]){u.heal[i]=-INF;u.ready[i]=clock+3;}}
     }
    }else u.heal[i]=-INF;
    travel(len>320?u.position[k]-d.normalized()*275:u.position[i],175);return;
   }
   u.heal[i]=-INF;travel(target?u.position[j]-aim*580:u.home[i],145);return;
  }
  if(!target){
   if(campaign&&u.team[i]==1&&player_hp>0.f){
    Vec d=player_position-u.position[i];float len=d.length();Vec axis=d.normalized();
    u.facing[i]=axis;u.aim[i]=player_position;
    if(len<=690.f&&!line_blocked(u.position[i],player_position,ProjectileContact::bullet_radius)){
     move(i,u.position[i],145);
     if(clock>=u.ready[i]){
      if(u.fire[i]==-INF)u.fire[i]=clock+(u.role[i]==Mage?.60f:.32f);
      if(clock>=u.fire[i]){bool mage=u.role[i]==Mage;Vec p=u.position[i]+axis*16.f;bullets.push_back({p,p,axis*(mage?565.f:710.f),(mage?2.f:1.f)*u.attack_scale[i],1.6f,1,u.role[i],u.id[i]});u.fire[i]=-INF;u.ready[i]=clock+(mage?2.4f:1.35f);u.flash[i]=clock+.12f;}
     }
    }else{u.fire[i]=-INF;travel(player_position-axis*455.f,145);}
   }else{u.fire[i]=-INF;move(i,u.position[i],145);}
   return;
  }
  u.facing[i]=aim;u.aim[i]=u.position[j];
  if(u.role[i]==Mage&&o.ward&&clock>=u.ward_ready[i]){
   u.ward[i]=clock+.65f;u.ward_ready[i]=clock+3.f;u.fire[i]=-INF;event(Ward,u.id[i],i,0,u.position[i]);
  }
  if(clock<u.ward[i]){u.velocity[i]={};return;}
  if(gap<=690&&!line_blocked(u.position[i],u.position[j],ProjectileContact::bullet_radius)){
   move(i,u.position[i],145);
   if(clock>=u.ready[i]){
    if(u.fire[i]==-INF)u.fire[i]=clock+(u.role[i]==Mage?.60f:.32f);
    if(clock>=u.fire[i]){shoot(i,j);u.fire[i]=-INF;}
   }
  }else{
   u.fire[i]=-INF;travel(u.position[i]+aim*std::clamp(gap-455.f,85.f,105.f),145);
  }
 }
 void step_unit(int i){
  if(!alive(i))return;
  u.previous[i]=u.position[i];
  if(clock>=u.plan[i]||!alive(u.target[i])){
   u.target[i]=nearest(i,false);u.plan[i]=clock+.2f+float(i%8)*.002f;
  }
  int j=u.target[i];
  const bool target=alive(j);
  Vec aim=target?(u.position[j]-u.position[i]).normalized():u.facing[i];
  float gap=target?(u.position[j]-u.position[i]).length():INF;
  if(u.role[i]==Skeleton){
   if(u.swing[i]!=-INF){
    if(clock>=u.swing[i]){
     if(target&&gap<=u.radius[i]+u.radius[j]+8&&u.facing[i].dot(aim)>=.72f){
      if(terrain_combat&&terrain_contact(u.position[i],u.position[j]-u.position[i],0.f,nullptr,false)<=1.f)
       ++terrain_melee_blocks;
      else damage(j,2,aim,u.id[i]);
     }
     u.swing[i]=-INF;u.strike[i]=clock+.18f;
    }u.velocity[i]={};return;
   }
   if(clock<u.strike[i])return;
   if(!target){u.velocity[i]={};return;}
   float reach=u.radius[i]+u.radius[j]+8;
   if(tactical_motion){
    const bool close=gap<=reach;
    if(!close||line_blocked(u.position[i],u.position[j],0.f)){
     move(i,close?u.position[j]:melee_post(i,j,reach,aim),150);
     if(u.velocity[i].length_squared()>900)u.facing[i]=u.velocity[i].normalized();
     return;
    }
    if(crowd_push(i).length_squared()>28.f*28.f){
     move(i,u.position[i],150);
     return;
    }
   }
   if(gap<=reach){u.velocity[i]={};u.facing[i]=aim;if(clock>=u.ready[i]){u.swing[i]=clock+.23f;u.ready[i]=clock+1.25f;}return;}
   move(i,u.position[j]-aim*(reach-3),150,separation(i));
   if(u.velocity[i].length_squared()>900)u.facing[i]=u.velocity[i].normalized();return;
  }
  if(u.role[i]==Shield){
   // Guard is an escort, not an invented melee attacker.
   if(target)u.facing[i]=aim;
   int escort=-1;float best=360*360;
   for(int k:teams[u.team[i]])if(alive(k)&&(u.role[k]==Archer||u.role[k]==Mage||u.role[k]==Cleric)){
    Vec d=u.position[k]-u.position[i];float s=d.length_squared();if(d.dot(aim)<=0&&s<best){best=s;escort=k;}
   }
   Vec goal=target?u.position[i]+aim*std::clamp(gap-155.f,-75.f,105.f):u.home[i];
   if(escort>=0&&target&&gap<155)goal=u.position[escort]+aim*100;
   move(i,goal,145,separation(i));return;
  }
  if(u.role[i]==Cleric){
   if(!u.undead[i]){
    if(!alive(u.patient[i])||u.hp[u.patient[i]]>=u.max_hp[u.patient[i]]){u.patient[i]=nearest(i,true,true);u.heal[i]=-INF;}
    int k=u.patient[i];
    if(alive(k)){
     Vec d=u.position[k]-u.position[i];float len=d.length();
     if(len<=405&&clock>=u.ready[i]){
      if(u.heal[i]==-INF)u.heal[i]=clock+.6f;
      if(clock>=u.heal[i]){heal(k,3.6f*DT,u.id[i]);if(u.hp[k]>=u.max_hp[k]){u.heal[i]=-INF;u.ready[i]=clock+3;}}
      u.facing[i]=d.normalized();
     }
     move(i,len>320?u.position[k]-d.normalized()*275:u.position[i],175,separation(i));return;
    }
   }else{
    int k=u.patient[i];
    if(k<0||u.hp[k]>0){u.patient[i]=nearest(i,true,false,true);u.heal[i]=-INF;}
    k=u.patient[i];
    if(k>=0){
     Vec d=u.position[k]-u.position[i];float len=d.length();
     if(len<=405&&clock>=u.ready[i]){
      if(u.heal[i]==-INF)u.heal[i]=clock+.6f;
      u.velocity[i]={};u.facing[i]=d.normalized();
      if(clock>=u.heal[i]){restore(k,true);u.heal[i]=-INF;u.ready[i]=clock+PRIEST_RESURRECTION_COOLDOWN;u.patient[i]=-1;}return;
     }
     move(i,u.position[k]-d.normalized()*320,175,separation(i));return;
    }
   }
   move(i,target?u.position[j]-aim*580:u.home[i],145,separation(i));return;
  }
  if(!target){u.fire[i]=-INF;move(i,u.position[i],145);return;}
  u.facing[i]=aim;u.aim[i]=u.position[j];
  if(u.role[i]==Mage&&clock>=u.ward_ready[i]){
   // Diagnostic approximation: reactive local ward, not the existing
   // multi-trajectory victim/candidate planner.
   for(const auto&b:bullets)if(b.team!=u.team[i]&&(b.position-u.position[i]).length_squared()<180*180&&b.velocity.dot(u.position[i]-b.position)>0){
    u.ward[i]=clock+.65f;u.ward_ready[i]=clock+3.f;u.fire[i]=-INF;event(Ward,u.id[i],i,0,u.position[i]);break;
   }
  }
  if(clock<u.ward[i]){u.velocity[i]={};return;}
  if(gap<=690){
   if(tactical_motion&&line_blocked(u.position[i],u.position[j],ProjectileContact::bullet_radius)){
    u.fire[i]=-INF;
    seek_firing_post(i,j,aim);
    return;
   }
   if(tactical_motion)firing_posts[i].valid=false;
   move(i,u.position[i],145);
   if(clock>=u.ready[i]){
    if(u.fire[i]==-INF)u.fire[i]=clock+(u.role[i]==Mage?.60f:.32f);
    if(clock>=u.fire[i]){shoot(i,j);u.fire[i]=-INF;}
   }
  }else{u.fire[i]=-INF;move(i,u.position[i]+aim*std::min(105.f,gap-690*.66f),145,separation(i));}
 }
 struct ShellEcho {Vec point;float due;int direct;};
 std::vector<ShellEcho> shell_echoes;
 struct ArcaneRay {
  int64_t serial,group;
  Vec origin,axis;
  float range,power,started,next;
  int rank,pulse=0;
  bool sigil=false,hidden=false;float relay_power=0;int relay_source=-1;bool chained=false;
 };
 std::vector<ArcaneRay> arcane_rays;
 std::map<int64_t,std::array<std::vector<int>,5>> arcane_cast_hits;
 std::vector<float> arcane_ready,arcane_slow_until;
 int64_t arcane_ray_serial=0;

 struct RelayRequest {int source,rank;Vec point,incoming;float speed,power,width;bool beam;};
 std::vector<RelayRequest> relay_requests;
 uint64_t relay_random=0x8ae27f431c5d9bULL;

 struct ArcaneContact {int unit=-1;float time=INF;bool shield=false;};
 ArcaneContact first_arcane_contact(Vec origin,Vec travel,float width,int excluded=-1){
  ArcaneContact first;
  first.time=terrain_combat?terrain_contact(origin,travel,width,nullptr,false):INF;
  nearby(origin,origin+travel,width+projectile_margin,[&](int k){
   if(k==excluded||!alive(k)||u.team[k]!=1)return;
   const float body=ProjectileContact::circle(origin,travel,u.position[k],u.radius[k]+width);
   const float shield=u.role[k]==Shield?ProjectileContact::shield(origin,origin+travel,u.position[k],u.facing[k]):INF;
   const float time=std::min(body,shield);
   if(time<=1.f&&(time<first.time||(time==first.time&&first.unit>=0&&k<first.unit)))
    first={k,time,shield<INF};
  });
  return first;
 }

 size_t relay_slot(size_t size){
  // Rejection sampling keeps eligible choices uniform.
  const uint64_t limit=uint64_t(0)-uint64_t(size),threshold=limit%size;
  uint64_t value;
  do {
   relay_random+=0x9e3779b97f4a7c15ULL;
   value=relay_random;value=(value^(value>>30))*0xbf58476d1ce4e5b9ULL;
   value=(value^(value>>27))*0x94d049bb133111ebULL;value^=value>>31;
  }while(value<threshold);
  return size_t(value%size);
 }

 void resolve_relays(){
  constexpr float reach=760.f;
  for(const auto& request:relay_requests){
   std::vector<int> candidates;
   nearby(request.point,request.point,reach,[&](int k){
    if(k==request.source||!alive(k)||u.team[k]!=1)return;
    const float distance=(u.position[k]-request.point).length_squared();
    if(distance>0.00001f&&distance<=reach*reach)candidates.push_back(k);
   });
   // Stable starting order makes the same seed independent of grid visitation order.
   std::sort(candidates.begin(),candidates.end());
   while(!candidates.empty()){
    const size_t slot=relay_slot(candidates.size());
    const int target=candidates[slot];candidates[slot]=candidates.back();candidates.pop_back();
    const Vec travel=u.position[target]-request.point;
    if(line_blocked(request.point,u.position[target],request.width)||
       first_arcane_contact(request.point,travel,request.width,request.source).unit!=target)continue;
    const Vec axis=travel.normalized();
    if(request.beam){
     const int64_t serial=++arcane_ray_serial;
     // Command group IDs are positive; relays have their own damage timing.
     arcane_rays.push_back({serial,-serial,request.point,axis,travel.length(),
      std::max(1.f,std::round(request.power)),clock,clock,request.rank,0,false,true,0,request.source});
     arcane_cast_hits.try_emplace(-serial);
    }else{
     const float life=request.rank>0?(travel.length()+u.radius[target])/request.speed:
      std::min(travel.length(),(high-low).length())/request.speed+.55f;
     Bullet relay{request.point,request.point,axis*request.speed,request.power,life,0,Archer,0};
     relay.shell_rank=request.rank;
     relay.target=target;relay.relay_source=request.source;relay.relay_origin=request.point;
     bullets.push_back(relay);
    }
    ++event_counts[RelayLaunch];
    events.push_back({tick_,RelayLaunch,0,int64_t(request.beam),0,request.point,request.incoming,0,false,axis});
    break;
   }
  }
  relay_requests.clear();
 }

 void start_arcane_ray(const Command& c){
  const Vec caster=player_position;
  const int target=arcane_cast_target(c);
  Vec axis=((target>=0?u.position[target]:c.direction)-c.origin).normalized();
  if(axis.length_squared()==0)axis={1,0};
  const Vec offset=c.origin-caster;
  const float projection=offset.dot(axis);
  const float reach=std::max(0.f,-projection+std::sqrt(std::max(0.f,projection*projection+c.speed*c.speed-offset.length_squared())));
  arcane_rays.push_back({++arcane_ray_serial,c.cast_group,c.origin,axis,reach,c.amount,clock,clock,int(c.id),0,c.sigil,offset.length_squared()<.00001f,c.relay_power});
  arcane_cast_hits.try_emplace(c.cast_group);
 }
 void step_arcane_rays(){
  constexpr float widths[]={0,6,11,15,23};
  constexpr int pulses[]={0,1,2,3,5};
  size_t out=0;
  for(auto ray:arcane_rays){
   if(clock+.00001f<ray.next||clock<=ray.started){arcane_rays[out++]=ray;continue;}
   const float extension=ray.pulse==0?std::clamp((clock-ray.started)/.05f,0.f,1.f):1.f;
   const float width=widths[ray.rank],length=ray.range*extension;
   const Vec travel=ray.axis*length;
   const auto contact=first_arcane_contact(ray.origin,travel,width,ray.relay_source);
   const int first=contact.unit;
   const float stop=contact.time;
   bool contact_damage=false;
   if(first>=0){
    auto& hits=arcane_cast_hits[ray.group][ray.pulse];
    if(std::find(hits.begin(),hits.end(),first)==hits.end()){
     hits.push_back(first);
     if(ray.relay_source>=0||clock+.00001f>=arcane_ready[first]){
      if(ray.relay_source<0)arcane_ready[first]=clock+.08f;
      contact_damage=queue_unit_damage(first,ray.power,ray.axis,0,false,ray.sigil,false,int16_t((100+ray.rank*10+ray.pulse)*(ray.relay_source>=0?-1:1)))>0.f;
     }
    }
   }
   if(first>=0&&ray.relay_source<0&&!ray.chained&&ray.relay_power>0){
    ray.chained=true;
    relay_requests.push_back({first,ray.rank,ray.origin+travel*stop,ray.axis,0,ray.relay_power,width,true});
   }
   if(contact_damage&&ray.relay_source>=0&&!ray.chained){
    ray.chained=true;
    ++event_counts[RelayArrival];
    events.push_back({tick_,RelayArrival,0,1,0,ray.origin+travel*stop});
   }
   const bool opening_miss=ray.pulse==0&&first<0&&stop==INF&&extension<1.f-.00001f;
   const int completed=opening_miss?0:ray.pulse+1;
   ++event_counts[BeamSample];
   events.push_back({tick_,BeamSample,ray.serial,first>=0?1:0,float((ray.rank*10+completed)*(ray.relay_source>=0?-1:1)),
    ray.origin,ray.axis,length*std::min(1.f,stop),ray.hidden});
   if(!opening_miss){
    ray.next=(ray.pulse==0||ray.relay_source>=0)?clock+.08f:ray.next+.08f;
    ++ray.pulse;
   }
   if(ray.pulse<pulses[ray.rank]&&!(ray.relay_source>=0&&first<0&&stop<INF))arcane_rays[out++]=ray;
  }
  arcane_rays.resize(out);
  for(auto it=arcane_cast_hits.begin();it!=arcane_cast_hits.end();){
   if(std::none_of(arcane_rays.begin(),arcane_rays.end(),[&](const ArcaneRay& ray){return ray.group==it->first;}))it=arcane_cast_hits.erase(it);
   else ++it;
  }
 }


 int arcane_target(Vec point,Vec view_min,Vec view_max,Vec origin,float reach,bool from_player){
  int best=-1;float best_edge=INF,best_center=INF;
  const Vec query=from_player?player_position:origin;
  nearby(query,query,from_player?1000.f:reach,[&](int k){
   if(!alive(k)||u.team[k]!=1)return;
   const Vec p=u.position[k];
   if(p.x<view_min.x||p.x>=view_max.x||p.y<view_min.y||p.y>=view_max.y)return;
   if((p-origin).length_squared()>reach*reach)return;
   if(from_player&&(p-player_position).length_squared()>1000.f*1000.f)return;
   const float center=(p-point).length_squared(),edge=std::max(0.f,std::sqrt(center)-u.radius[k]);
   const bool tie=std::abs(edge-best_edge)<=.00001f*std::max(1.f,edge);
   if((tie&&(center<best_center||(center==best_center&&k<best)))||(!tie&&edge<best_edge)){
    best=k;best_edge=edge;best_center=center;
   }
  });
  return best;
 }
 int arcane_cast_target(const Command& c){
  if(!c.guided)return -1;
  if(c.lock_id>=0){
   const auto it=u.index.find(c.lock_id);
   return it!=u.index.end()&&alive(it->second)&&u.team[it->second]==1?it->second:-1;
  }
  return arcane_target(c.direction,c.view_min,c.view_max,player_position,1000.f,false);
 }

 void shell_splash(Vec point,int direct,int rank,bool echo){
  constexpr float radius[]={0.f,44.f,58.f,72.f,84.f};
  const float reach=radius[rank];
  std::array<int,2> used={-1,-1};
  for(int slot=0;slot<(rank==1?1:2);++slot){
   int best=-1;float distance=reach*reach;
   nearby(point,point,reach,[&](int k){
    if(k==direct||k==used[0]||!alive(k)||u.team[k]!=1)return;
    const float gap=(u.position[k]-point).length_squared();
    if(gap<=distance&&(gap<distance||k>best)&&!line_blocked(point,u.position[k],0.f)){
     best=k;distance=gap;
    }
   });
   if(best<0)break;
   used[slot]=best;
   queue_unit_damage(best,1.f,(u.position[best]-point).normalized(),0);
  }
  ++event_counts[ShellFlash];
  events.push_back({tick_,ShellFlash,0,0,float(echo?-rank:rank),point});
 }

 void shell_impact(const Bullet& b,Vec point,int direct){
  if(b.shell_rank==0)return;
  shell_splash(point,direct,b.shell_rank,false);
  if(b.shell_rank==4)shell_echoes.push_back({point,clock+.18f,direct});
 }

 float projectile_player_contact(const Bullet& b,Vec travel,float duration)const{
  if(b.team!=1||player_hp<=0)return INF;
  const float radius=player_projectile_radius+ProjectileContact::bullet_radius;
  if(campaign&&player_dash_time>0.f){
   if(player_dash_time>=duration)return INF;
   const float fraction=player_dash_time/duration;
   const float tail=ProjectileContact::circle(b.position+travel*fraction,travel*(1.f-fraction),player_position,radius);
   return tail<=1.f?fraction+tail*(1.f-fraction):INF;
  }
  return ProjectileContact::circle(b.position,travel,player_position,radius);
 }
 // Hostile projectiles are straight in the current campaign. Reserve shield
 // absorption from the pre-damage body snapshot, in actual contact-time order.
 // Stable vector compaction preserves spawn order for equal-time contacts.
 struct MageContact {float time=INF;int unit=-1;bool stop=false;};
 struct MageContacts {
  std::array<MageContact,3> items{};int count=0;
  void add(MageContact c,int limit){
   if(c.time>1.f||limit<=0)return;
   int k=0;while(k<count&&(items[k].time<c.time||(items[k].time==c.time&&items[k].unit<c.unit)))++k;
   if(k>=limit)return;
   count=std::min(count+1,limit);
   for(int n=count-1;n>k;--n)items[n]=items[n-1];
   items[k]=c;
  }
 };
 bool mage_seen(const Bullet& b,int j)const{
  for(int k=0;k<b.mage_hits;++k)if(b.mage_hit_ids[k]==j)return true;
  return false;
 }
 MageContact mage_contact(const Bullet& b,Vec travel,int j)const{
  if(mage_seen(b,j))return {};
  const float body=ProjectileContact::circle(b.position,travel,u.position[j],u.radius[j]+ProjectileContact::bullet_radius);
  const float shield=u.role[j]==Shield?ProjectileContact::shield(b.position,b.position+travel,u.position[j],u.facing[j]):INF;
  return {std::min(body,shield),j,shield<=1.f||(body<=1.f&&guard_contact(j,b.velocity.normalized()))};
 }
 // The item predicts entry into the existing 96px barrier, but only
 // for trajectories that also intersect the player's body. Native owns
 // automatic upkeep/regeneration on item-enabled, non-manual ticks.
 bool auto_shield_threat(){
  constexpr float radius=96.f+ProjectileContact::bullet_radius;
  const float body_radius=player_projectile_radius+ProjectileContact::bullet_radius;
  const Vec motion=player_position-player_previous;
  // Predict from this tick's start, limiting extrapolation after a blink.
  const Vec pv=motion.limit(12.f)/DT;
  for(const auto& b:bullets){
   if(b.team!=1||b.life<=0.f)continue;
   const Vec start=b.position-player_previous,relative=b.velocity-pv;
   const float speed=relative.length();
   if(speed<.001f)continue;
   if(start.dot(relative)>=0.f&&start.length_squared()>body_radius*body_radius)continue;
   const float horizon=std::min(b.life,.15f+2.f*radius/speed);
   if(horizon<=0.f||start.length_squared()>std::pow(radius+speed*.15f,2))continue;
   const Vec rel=relative*horizon,travel=b.velocity*horizon;
   const float body=ProjectileContact::circle(start,rel,{},body_radius);
   if(body>1.f)continue;
   const float entry=start.length_squared()<=radius*radius?0.f:ProjectileContact::circle(start,rel,{},radius);
   if(entry>1.f||entry*horizon>.15f)continue;
   if(terrain_combat&&terrain_contact(b.position,travel,ProjectileContact::bullet_radius,nullptr,false)<=body)continue;
   bool stopped=false;MageContacts prior;
   nearby(b.position,b.position+travel*body,projectile_margin,[&](int j){
    if(stopped||!alive(j)||u.team[j]==b.team)return;
    if(b.mage_kind==1){auto c=mage_contact(b,travel,j);if(c.time<body)prior.add(c,3-b.mage_hits);return;}
    float t=ProjectileContact::circle(b.position,travel,u.position[j],u.radius[j]+ProjectileContact::bullet_radius);
    if(u.role[j]==Shield)t=std::min(t,ProjectileContact::shield(b.position,b.position+travel,u.position[j],u.facing[j]));
    if(t<body)stopped=true;
   });
   if(b.mage_kind==1){stopped=prior.count>=3-b.mage_hits;for(int k=0;k<prior.count;++k)stopped|=prior.items[k].stop;}
   if(!stopped&&shield_mana>=std::clamp(std::round(b.damage),1.f,3.f)+12.f*DT)return true;
  }
  return false;
 }
 void update_auto_shield(){
  // A positive command radius is always the manual shield. It already
  // paid upkeep in the existing script, so never charge it twice.
  if(!auto_shield_enabled||shield_radius>0.f||player_hp<=0.f){
   auto_shield_active=false;auto_shield_min_until=auto_shield_safe_until=0;return;
  }
  const bool threat=!player_protected&&player_dash_time<=0.f&&clock>=player_immune_until&&auto_shield_threat();
  if(threat){
   if(!auto_shield_active)auto_shield_min_until=tick_+7;
   auto_shield_safe_until=tick_+5;
  }
  const bool keep=auto_shield_active&&(tick_<auto_shield_min_until||tick_<auto_shield_safe_until);
  auto_shield_active=(threat||keep)&&shield_mana>=12.f*DT;
  if(auto_shield_active){shield_radius=96.f;shield_mana=std::max(0.f,shield_mana-12.f*DT);}
  else{auto_shield_min_until=auto_shield_safe_until=0;shield_mana=std::min(100.f,shield_mana+14.f*DT);}
 }
 void resolve_player_shield(std::vector<uint8_t>& absorbed,std::vector<float>& mage_shield_times){
  if(!campaign||player_hp<=0||shield_mana<=0||shield_radius<=0)return;
  struct Contact{float time;size_t index;Vec point,center;};
  std::vector<Contact> contacts;
  const float radius=shield_radius+ProjectileContact::bullet_radius;
  const Vec motion=player_position-player_previous;
  for(size_t n=0;n<bullets.size();++n){
   const auto& b=bullets[n];
   if(b.team!=1||b.life<=0)continue;
   const float duration=std::clamp(b.life,0.f,DT);
   const Vec travel=b.velocity*duration;
   const Vec start=b.position-player_previous,relative=travel-motion*(duration/DT);
   const bool inside=start.length_squared()<=radius*radius;
   const float t=inside?0.f:start.dot(relative)<0.f?ProjectileContact::circle(start,relative,{},radius):INF;
   if(t>1.f)continue;
   // Terrain contacts are ordered ahead of personal shield at an equal time.
   if(terrain_combat&&terrain_contact(b.position,travel,ProjectileContact::bullet_radius,nullptr,false)<=t)continue;
   if(!inside){
    float body=projectile_player_contact(b,travel,duration);
    MageContacts prior;
    nearby(b.position,b.position+travel,projectile_margin,[&](int j){
     if(!alive(j)||u.team[j]==b.team)return;
     if(b.mage_kind==1){
      auto c=mage_contact(b,travel,j);if(c.time<t)prior.add(c,3-b.mage_hits);
      return;
     }
     float hit=ProjectileContact::circle(b.position,travel,u.position[j],u.radius[j]+ProjectileContact::bullet_radius);
     if(u.role[j]==Shield)hit=std::min(hit,ProjectileContact::shield(b.position,b.position+travel,u.position[j],u.facing[j]));
     body=std::min(body,hit);
    });
    if(t>body+1e-6f)continue;
    if(b.mage_kind==1){
     bool stops=prior.count>=3-b.mage_hits;
     for(int k=0;k<prior.count;++k)stops|=prior.items[k].stop;
     if(stops)continue;
    }
   }
   contacts.push_back({t*duration,n,b.position+travel*t,player_previous+motion*(t*duration/DT)});
  }
  if(contacts.empty())return;
  absorbed.assign(bullets.size(),0);
  std::sort(contacts.begin(),contacts.end(),[](const Contact&a,const Contact&b){return a.time!=b.time?a.time<b.time:a.index<b.index;});
  for(const auto& contact:contacts){
   if(shield_mana<=0)break;
   const auto& b=bullets[contact.index];
   const float cost=std::clamp(std::round(b.damage),1.f,3.f);
   if(shield_mana<cost){shield_mana=0;break;}
   shield_mana-=cost;absorbed[contact.index]=1;
   if(b.mage_kind==1){
    if(mage_shield_times.empty())mage_shield_times.assign(bullets.size(),INF);
    mage_shield_times[contact.index]=contact.time/std::max(1e-9f,std::clamp(b.life,0.f,DT));
   }
   Vec outward=(contact.point-contact.center).normalized();
   if(outward.length_squared()<1e-6f)outward=b.velocity.length_squared()>1e-6f?b.velocity.normalized()*(-1.f):Vec{0,-1};
   const bool interior=contact.time==0.f&&(contact.point-contact.center).length_squared()<shield_radius*shield_radius;
   ++event_counts[ShieldContact];events.push_back({tick_,ShieldContact,b.source,0,interior?1.f:0.f,interior?contact.point:contact.center+outward*shield_radius,outward});
  }
 }
 void step_bullets(){
  for(size_t i=shell_echoes.size();i>0;--i){
   const auto echo=shell_echoes[i-1];
   if(clock<echo.due)continue;
   shell_splash(echo.point,echo.direct,4,true);
   shell_echoes.erase(shell_echoes.begin()+i-1);
  }
  std::vector<uint8_t> shield_absorbed;
  std::vector<float> mage_shield_times;
   update_auto_shield();
   resolve_player_shield(shield_absorbed,mage_shield_times);
   if(auto_shield_active)shield_radius=0.f; // temporary native radius, not a manual command
  size_t out=0;
  for(size_t n=0;n<bullets.size();++n){
   if(!shield_absorbed.empty()&&shield_absorbed[n]&&bullets[n].mage_kind!=1)continue;
   auto b=bullets[n];
   if(b.relay_source>=0&&!alive(b.target))continue;
   if(b.target>=0&&!alive(b.target)){
    b.target=b.retarget?arcane_target(b.position,player_view_valid?player_view_min:b.view_min,player_view_valid?player_view_max:b.view_max,b.position,b.velocity.length()*std::max(0.f,b.life),true):-1;
    b.retarget=false;
   }
   if(b.target>=0){
    const Vec off=u.position[b.target]-b.position;
    const float angle=std::atan2(b.velocity.orthogonal().dot(off),b.velocity.dot(off));
    const float limit=8.73f*std::min(DT,b.life);
    const float turn=std::clamp(angle,-limit,limit);
    b.velocity=b.velocity*std::cos(turn)+b.velocity.orthogonal()*std::sin(turn);
   }
   b.previous=b.position;const float duration=campaign?std::clamp(b.life,0.f,DT):DT;Vec travel=b.velocity*duration;float best=INF;int hit=-1;bool ward=false;
   bool at_relay_limit=false;
   if(b.relay_source>=0){
    const Vec offset=b.position-b.relay_origin,axis=travel.normalized();
    const float projection=offset.dot(axis);
    const float range=std::max(0.f,-projection+std::sqrt(std::max(0.f,projection*projection+760.f*760.f-offset.length_squared())));
    at_relay_limit=range<travel.length();
    if(at_relay_limit)travel=axis*range;
   }
   // The grid returns all units in the coarse swept cells. Reject only
   // candidates outside a conservative envelope before the exact contact
   // kernels. A shield is at most 13+17+5.5 world units from its owner;
   // keep extra clearance for floating-point and non-cardinal facings.
   const Vec end=b.position+travel;
   const Vec sweep_lo{std::min(b.position.x,end.x),std::min(b.position.y,end.y)};
   const Vec sweep_hi{std::max(b.position.x,end.x),std::max(b.position.y,end.y)};
   MageContacts mage_contacts;
   auto candidate=[&](int j){
    if(j==b.relay_source||!alive(j)||u.team[j]==b.team)return;
    ++checks;if(campaign)++projectile_candidates;
    bool blocked=!campaign&&u.role[j]==Mage&&clock<u.ward[j];
    const float radius=blocked?85.f:u.radius[j]+ProjectileContact::bullet_radius;
    if(campaign&&(u.role[j]!=Shield||u.facing[j].length_squared()<=1.0001f)){
     const float envelope=std::max(radius,u.role[j]==Shield?40.f:0.f)+1.f;
     const Vec p=u.position[j];
     if(p.x<sweep_lo.x-envelope||p.x>sweep_hi.x+envelope||
        p.y<sweep_lo.y-envelope||p.y>sweep_hi.y+envelope)return;
    }
    if(b.mage_kind==1){
     mage_contacts.add(mage_contact(b,travel,j),3-b.mage_hits);
     return;
    }
    float t=ProjectileContact::circle(b.position,travel,u.position[j],radius);
    if(u.role[j]==Shield)t=std::min(t,ProjectileContact::shield(b.position,b.position+travel,u.position[j],u.facing[j]));
    if(t<best||(campaign&&std::isfinite(t)&&t==best&&j<hit)){best=t;hit=j;ward=blocked;}
   };
   if(campaign){
    float m=projectile_margin;
    int x0=crowd_x(std::min(b.position.x,end.x)-m),x1=crowd_x(std::max(b.position.x,end.x)+m);
    int y0=crowd_y(std::min(b.position.y,end.y)-m),y1=crowd_y(std::max(b.position.y,end.y)+m);
    for(int y=y0;y<=y1;++y)for(int x=x0;x<=x1;++x)for(int j=crowd_heads[y*crowd_columns+x];j>=0;j=crowd_next[j])candidate(j);
   }else for(int j:teams[1-b.team])candidate(j);
   const float player_hit=projectile_player_contact(b,travel,duration);
   if(b.mage_kind==1){
    const float wall=terrain_combat?terrain_contact(b.position,travel,ProjectileContact::bullet_radius,nullptr,false):INF;
    const float shield=mage_shield_times.empty()?INF:mage_shield_times[n];
    const float cutoff=std::min({wall,shield,player_hit});
    bool stop=false;
    for(int k=0;k<mage_contacts.count;++k){
     const auto& c=mage_contacts.items[k];if(c.time>=cutoff)break;
     queue_unit_damage(c.unit,b.damage,b.velocity.normalized(),b.source,true,false,false,2);
     b.mage_hit_ids[b.mage_hits++]=c.unit;
     if(c.stop||b.mage_hits==3){stop=true;break;}
    }
    if(stop)continue;
    if(cutoff<=1.f){
     if(wall<=std::min(shield,player_hit))++terrain_projectile_blocks;
     else if(player_hit<shield)hurt_player(b.damage,b.source,player_position+(b.position+travel*player_hit-player_position).normalized()*player_projectile_radius,b.velocity.normalized());
     continue;
    }
    b.position=b.position+travel;b.life-=DT;
    if(b.life>0&&b.position.x>=low.x-180&&b.position.y>=low.y-180&&b.position.x<high.x+180&&b.position.y<high.y+180)bullets[out++]=b;
    continue;
   }
   if(terrain_combat){
    const TerrainEdge* edge=nullptr;
    const float wall=terrain_contact(b.position,travel,ProjectileContact::bullet_radius,&edge,false);
    if(wall<=1.f&&wall<=std::min(best,player_hit)){
     ++terrain_projectile_blocks;
     if(campaign&&b.role==8&&edge){
      const Vec center=b.position+travel*wall;
      const Vec point=edge->a+edge->axis*std::clamp((center-edge->a).dot(edge->axis),0.f,edge->length);
      ++event_counts[LightningImpact];events.push_back({tick_,LightningImpact,0,-1,0,point,edge->axis});
     }
     if(campaign&&b.source!=0&&b.role==Archer&&edge){
      const Vec center=b.position+travel*wall;
      const Vec point=edge->a+edge->axis*std::clamp((center-edge->a).dot(edge->axis),0.f,edge->length);
      ++event_counts[ArrowTerrainImpact];events.push_back({tick_,ArrowTerrainImpact,b.source,-1,0,point,edge->axis});
     }
     shell_impact(b,b.position+travel*wall,-1);continue;
    }
   }
   if(player_hit<=1.f&&(player_hit<best||(campaign&&player_hit==best))){hurt_player(b.damage,b.source,player_position+(b.position+travel*player_hit-player_position).normalized()*player_projectile_radius,b.velocity.normalized());continue;}
   auto relay_trail=[&](Vec tip){
    if(b.relay_source>=0&&b.shell_rank==0&&(tip-b.previous).length_squared()>.01f){
     ++event_counts[RelayTrail];events.push_back({tick_,RelayTrail,0,0,0,b.previous,tip});
    }
   };
   if(hit>=0){
    relay_trail(b.position+travel*best);
    float dealt=0.f;
    if(!ward){
     dealt=queue_unit_damage(hit,b.damage,b.velocity.normalized(),b.source,true,b.sigil,b.role==8,b.mage_kind?2:(b.source!=0&&b.role==Archer?3:0));
     if(campaign&&b.role==8){
      Vec point=b.position+travel*best;
      const bool guarded=u.role[hit]==Shield&&u.facing[hit].dot(b.velocity.normalized()*(-1.f))>.58f;
      if(!guarded)point=u.position[hit]+(point-u.position[hit]).normalized()*u.radius[hit];
      ++event_counts[LightningImpact];events.push_back({tick_,LightningImpact,0,u.id[hit],0,point,b.velocity.normalized()});
     }
    }
    Vec impact=b.position+travel*best;
    if(campaign&&b.team==0&&(b.shell_rank>0||b.relay_power>0||b.relay_source>=0)){
     const bool guarded=u.role[hit]==Shield&&u.facing[hit].dot(b.velocity.normalized()*(-1.f))>.58f;
     if(!guarded)impact=u.position[hit]+(impact-u.position[hit]).normalized()*u.radius[hit];
    }
    shell_impact(b,impact,hit);
    if(b.relay_power>0&&(b.shell_rank>0||dealt>0.f)){
     relay_requests.push_back({hit,b.shell_rank,impact,b.velocity.normalized(),b.velocity.length(),b.relay_power,ProjectileContact::bullet_radius,false});
    }
    if(b.relay_source>=0&&dealt>0.f){
     ++event_counts[RelayArrival];
     events.push_back({tick_,RelayArrival,0,0,0,impact});
    }
    continue;
   }
   b.position=b.position+travel;b.life-=DT;
   relay_trail(b.position);
   const float margin=campaign?(b.source!=0&&b.role==Archer?0.f:180.f):120.f;
   const bool upper=campaign?(b.position.x<high.x+margin&&b.position.y<high.y+margin):(b.position.x<=high.x+margin&&b.position.y<=high.y+margin);
   if(!at_relay_limit&&b.life>0&&b.position.x>=low.x-margin&&b.position.y>=low.y-margin&&upper)bullets[out++]=b;
  }bullets.resize(out);
 }
public:
#ifdef MAGICWAR_CROWD_TEST
 void test_crowd_policy(bool enabled){crowd_skip_enabled=enabled;}
 void test_crowd_counting(bool enabled){count_crowd_work=enabled;}
 bool test_crowd_active()const{return crowd_skip_active;}
 // Includes grid reconstruction and queries; used on an isolated test
 // Core, never a published production snapshot.
 uint64_t test_crowd_kernel(bool enabled){
  test_crowd_policy(enabled);rebuild_crowd();
  uint64_t hash=1469598103934665603ULL;
  for(int i=0;i<int(u.size());++i)if(alive(i)&&!u.deployment_pending[i]){
   const Vec push=crowd_push(i);uint32_t bits[2];std::memcpy(bits,&push,sizeof(bits));
   for(uint32_t v:bits){hash^=v;hash*=1099511628211ULL;}
  }
  return hash;
 }
 static bool test_movement_limit(Vec v,float m){
  const Vec a=v.limit(m),b=movement_limit(v,m);
  return std::memcmp(&a,&b,sizeof(Vec))==0;
 }

 std::array<uint64_t,5> test_crowd_counts()const{return {crowd_count_builds,crowd_count_hits,crowd_candidate_links,crowd_reference_links,crowd_skipped_entries};}
 bool test_crowd_oracle(){
  rebuild_crowd();
  if(!crowd_skip_active)return false;
  for(int i=0;i<int(u.size());++i)if(alive(i)&&!u.deployment_pending[i]){
   const Vec a=crowd_push_reference(i),b=crowd_push_skip(i);
   if(a.x!=b.x||a.y!=b.y)return false;
  }
  return true;
 }
#endif
#ifdef MAGICWAR_MAGE_TEST
 void test_mage_orb(Vec p,Vec velocity,int team,int kind=1){
  Bullet b{p,p,velocity,2.f,1.6f,team,Mage,999};
  b.mage_kind=uint8_t(kind);bullets.push_back(b);
 }
#endif
#ifdef MAGICWAR_TERRAIN_TEST
 // Test-only exact contact and original edge-index observation.
 struct TerrainProbe{float time;int edge;bool blocked;};
 TerrainProbe terrain_probe(Vec start,Vec travel,float radius,bool escape)const{
  const TerrainEdge* edge=nullptr;
  const float hit=terrain_contact(start,travel,radius,&edge,escape);
  return {hit,edge?int(edge-terrain.data()):-1,line_blocked(start,start+travel,radius)};
 }
#endif
 void set_terrain(const std::vector<Vec>& endpoints,bool enable_detours=false,bool block_attacks=false,bool improve_motion=false){
  terrain.clear();
  terrain_combat=block_attacks;
  tactical_motion=improve_motion;
  if(tactical_motion){
   crowd_columns=std::max(1,int((high.x-low.x)/crowd_cell)+1);
   crowd_rows=std::max(1,int((high.y-low.y)/crowd_cell)+1);
   crowd_heads.resize(size_t(crowd_columns)*crowd_rows);
   crowd_next.resize(u.size());crowd_positions.resize(u.size());
   firing_posts.assign(u.size(),{});
  }
  detours.clear();
  if(enable_detours)detours.resize(u.size());
  for(size_t i=1;i<endpoints.size();i+=2){
   const Vec a=endpoints[i-1],b=endpoints[i];
   const float length=(b-a).length();
   if(length>0.0001f)terrain.push_back({a,b,(b-a)/length,length});
  }
  rebuild_terrain_index();
  if(centralized)director_geometry();
 }
 void set_landing_footprints(const std::vector<std::vector<Vec>>& polygons){
  landing_footprints.clear();
  for(const auto& vertices:polygons){
   if(vertices.size()<3)continue;
   SolidFootprint f{vertices,vertices.front(),vertices.front()};
   for(Vec p:vertices){f.lo.x=std::min(f.lo.x,p.x);f.lo.y=std::min(f.lo.y,p.y);f.hi.x=std::max(f.hi.x,p.x);f.hi.y=std::max(f.hi.y,p.y);}
   landing_footprints.push_back(std::move(f));
  }
  if(recovery_enabled()&&centralized&&!terrain.empty()){
   recovery_work[0]=recovery_work[9]=0;
   director_geometry();
  }
 }
 void set_director_recovery(bool enabled){
  director_recovery=enabled;recovery_work={};
  if(centralized)director_geometry();
 }
 bool setup(const std::vector<UnitInit>&units,Vec lo,Vec hi,bool refill,bool director=false,bool campaign_mode=false){
  crowd_skip_active=false;crowd_skip_counts.clear();
  director_recovery=true;recovery_work={};
  terrain.clear();terrain_x_ranges.clear();terrain_y_ranges.clear();terrain_columns=terrain_rows=0;terrain_words=0;landing_footprints.clear();
  terrain_combat=false;tactical_motion=false;terrain_projectile_blocks=terrain_melee_blocks=0;
  player_raise_queue.clear();player_raise_next=0;player_raise_reserved.clear();player_raise_success=0;shell_echoes.clear();arcane_rays.clear();arcane_cast_hits.clear();arcane_ray_serial=0;relay_requests.clear();relay_random=0x8ae27f431c5d9bULL;
  player_hp=-1.f;player_radius=player_projectile_radius=0.f;player_position=player_previous={};player_view_valid=false;player_view_min=player_view_max={};player_immune_until=-INF;player_protected=false;player_dash_time=0.f;player_support_shield=0.f;player_bullet_hit={};player_charge_hit={};
  campaign=campaign_mode;projectile_margin=90.f;projectile_candidates=0;shield_radius=shield_mana=0;auto_shield_enabled=auto_shield_active=false;auto_shield_min_until=auto_shield_safe_until=0;traces.clear();
  detours.clear();detour_requests=detour_found=detour_us=0;
  if(units.empty()||!std::isfinite(lo.x)||!std::isfinite(lo.y)||!std::isfinite(hi.x)||!std::isfinite(hi.y)||hi.x-lo.x<=48||hi.y-lo.y<=48)return false;
  Store next;
  for(const auto&v:units){
   if(v.id<=0||next.index.count(v.id)||v.team<0||v.team>1||!(v.role==0||v.role==1||v.role==2||v.role==3||v.role==6||(campaign&&(v.role==4||v.role==7||v.role==Traveler||v.role==BossProxy||v.role==Warrior)))||!std::isfinite(v.hp)||v.hp<=0||!std::isfinite(v.radius)||v.radius<=0||!std::isfinite(v.position.x)||!std::isfinite(v.position.y))return false;
   if(v.specialty!=Specialty::Regular && (v.team!=1 || v.undead || !((v.specialty==Specialty::Tracker&&v.role==Archer)||(v.specialty==Specialty::Weaver&&v.role==Mage)||(v.specialty==Specialty::Lancer&&v.role==Knight))))return false;
   if(!std::isfinite(v.current_hp)||v.current_hp>v.hp||!std::isfinite(v.attack_scale)||v.attack_scale<=0.f||v.rank<0||!std::isfinite(v.attack_rate)||v.attack_rate<=0.f)return false;
   projectile_margin=std::max(projectile_margin,v.radius+ProjectileContact::bullet_radius+4.f);
   if(v.deployment_pending&&(!campaign||v.team!=0||!v.undead||v.current_hp<=0.f||v.initially_active||v.role==Traveler||v.role==BossProxy))return false;
   next.add(v);
  }
  u=std::move(next);navigation_unit=-1;navigation={};external_duel=campaign&&std::any_of(u.role.begin(),u.role.end(),[](int role){return role==BossProxy;});
  if(external_duel&&std::any_of(u.deployment_pending.begin(),u.deployment_pending.end(),[](uint8_t p){return p!=0;}))return false;
  duel_escape.assign(external_duel?u.size():0,{});duel_escaping.assign(external_duel?u.size():0,0);
  troop_support.assign(campaign?u.size():0,{});damage_batches.assign(campaign?u.size():0,{});damage_visual.assign(campaign?u.size():0,{});damaged_units.clear();damaged_units.reserve(campaign?u.size():0);if(campaign)player_raise_reserved.assign(u.size(),0);arcane_ready.assign(u.size(),-INF);arcane_slow_until.assign(u.size(),-INF);low=lo;high=hi;replenish=refill;tick_=0;clock=0;checks=0;bullets.clear();events.clear();event_counts={};teams={};
  for(int i=0;i<int(u.size());++i)teams[u.team[i]].push_back(i);
  if(campaign){
   recent_threat.assign(u.size(),{});motion_recovery.assign(u.size(),{});
   knights.assign(u.size(),{});exit_fans.assign(u.size(),{});visual_walk.assign(u.size(),0.f);walking_visual_ids.clear();
   for(int i=0;i<int(u.size());++i)if(tracks_walk(i))walking_visual_ids.push_back(i);
   support_actions.assign(u.size(),{});priest_relocations.clear();priest_movement_phase=false;player_motion={};
   ranged_actions.assign(u.size(),{});mage_projectiles=false;
   pursuit_enabled=false;dynamic_pursuit=false;pursuit_last_total=-1;volley_cycles=volley_shots=pursuit_shots=rear_retreats=0;
   pressure_review_now=false;pressure_last_review=-INF;pressure_members.clear();pressure_members.reserve(u.size());
   local_player_aggro.assign(u.size(),0);player_aggro_until.assign(u.size(),-INF);player_hit_until.assign(u.size(),-INF);
   for(int i=0;i<int(u.size());++i)if(u.role[i]==Archer||u.role[i]==Mage){
    ranged_actions[i].review=float(uint64_t(u.id[i])%6)*DT;
   }
   melee_actions.assign(u.size(),{});melee_posts.clear();melee_posts.reserve(u.size());melee_plans=melee_reuses=melee_intercepts=melee_lunges=0;
shield_goals.assign(u.size(),{});pursuit_escorts.assign(u.size(),-1);
  }
  centralized=director||campaign;director_updates=director_cells=director_commands=director_us=0;
  if(campaign)set_terrain({},true,true,true);
  else if(centralized)director_geometry();
  return true;
 }
 void step(const std::vector<Command>&commands={}){
  ++tick_;clock=float(tick_)/60.f;events.clear();
  if(external_duel)std::fill(duel_escaping.begin(),duel_escaping.end(),0);player_previous=player_position;player_dash_time=0.f;player_support_shield=0.f;player_bullet_hit={};player_charge_hit={};
  bool has_portal_releases=false;
  std::vector<Command> portal_clearance;
  for(const auto&c:commands){
   if(c.kind==PortalRelease){has_portal_releases=true;continue;}
   if(c.kind==PortalClearance){if(campaign&&!external_duel&&portal_clearance.size()<32)portal_clearance.push_back(c);continue;}
   if(c.kind==InspectNavigation){
    navigation_unit=-1;navigation={};
    if(campaign&&c.id>0){auto it=u.index.find(c.id);if(it!=u.index.end()){navigation_unit=it->second;navigation.id=c.id;}}
    continue;
   }
   if(c.kind==PlayerView&&campaign){player_view_min=c.view_min;player_view_max=c.view_max;player_view_valid=true;continue;}
   if(c.kind==MageProjectilesEnabled&&campaign){
    mage_projectiles=c.amount>0;
    for(int i=0;i<int(u.size());++i)if(u.role[i]==Mage){
     auto& a=ranged_actions[i];a.mage_waves=0;a.mage_cast=false;
     a.mage_cooldown_span=2.f+float((uint64_t(u.id[i])*2654435761ULL)%481)/60.f;
     a.mage_ready=clock+a.mage_cooldown_span;
    }
    continue;
   }
   if(c.kind==PursuitEnabled&&campaign){
    const bool next_dynamic=c.amount>=2.f&&!external_duel;
    if(next_dynamic!=dynamic_pursuit){clear_dynamic_pursuit();for(int i:teams[1])ranged_actions[i].pursuit=false;}
    dynamic_pursuit=next_dynamic;pursuit_enabled=c.amount>0;pursuit_last_total=-1;continue;
   }
   if(c.kind==PlayerInit&&campaign){player_position=player_previous=c.origin;player_hp=c.amount;player_radius=c.direction.x;player_projectile_radius=c.width>0.f?c.width:player_radius;player_protected=c.direction.y>0;continue;}
   if(c.kind==PlayerBlink&&campaign){
    if(dynamic_pursuit)pressure_review_now=true;
    player_position=player_previous=c.origin;
    // Current individual mobile fire recomputes its ray every tick.
    // Blink preserves unrelated committed melee, knight thrust and
    // individual ranged windups. Do not resurrect group aim.
    continue;
   }
   if(c.kind==PlayerRaise&&campaign){
    if(player_raise_queue.empty()){
     player_raise_success=0;
     for(int i:teams[0]){
      if(!grave_valid(i)||u.hit[i]+.44f>c.amount)continue;
      const float distance_squared=(u.position[i]-c.origin).length_squared();
      if(distance_squared>PLAYER_RAISE_RADIUS*PLAYER_RAISE_RADIUS)continue;
      const float travel=std::sqrt(distance_squared)*PLAYER_RAISE_WAVE_DURATION/PLAYER_RAISE_RADIUS;
      player_raise_queue.push_back({i,clock-DT+travel});
      player_raise_reserved[i]=1;
     }
     std::stable_sort(player_raise_queue.begin(),player_raise_queue.end(),
      [](const PlayerRaiseTarget& a,const PlayerRaiseTarget& b){return a.arrives_at<b.arrives_at;});
     // E owns the queued graves before the next priest planning phase.
     for(int i:teams[0])if(u.role[i]==Cleric&&u.patient[i]>=0&&player_raise_reserved[u.patient[i]])clear_support(i);
     if(player_raise_queue.empty()){
      ++event_counts[RaiseComplete];events.push_back({tick_,RaiseComplete,0,0,0,player_position});
     }
    }
    continue;
   }
   if(c.kind==LightningField&&campaign)continue;
   if(c.kind==PlayerBody){
    player_position=c.origin;player_radius=c.amount;player_projectile_radius=c.width>0.f?c.width:player_radius;
    if(campaign){player_protected=c.direction.x>0;player_dash_time=std::clamp(c.direction.y,0.f,DT);}
    if(player_hp<0.f)player_hp=20.f;
    continue;
   }
   if(c.kind==PlayerSupport&&campaign){
    player_support_shield=c.amount;
    if(player_hp>0.f&&c.speed>0.f)player_hp=std::min(c.life,player_hp+c.speed);
    if(c.width>0.f)player_immune_until=std::max(player_immune_until,clock+c.width);
    continue;
   }
   if(c.kind==PlayerShield&&campaign){shield_radius=c.direction.x;shield_mana=c.amount;auto_shield_enabled=c.direction.y>0.f;continue;}
   if((c.kind==PlayerWeapon||c.kind==ArcaneBeamCast||c.kind==ClearArcaneBeams)&&campaign)continue; // Resolve after the spatial grid is rebuilt.
   if(c.kind==PlayerShot){
    const Vec direction=c.direction.normalized();
    if(direction.length_squared()>0.f)
     bullets.push_back({c.origin,c.origin,direction*710.f,c.amount,1.6f,0,Archer,0});
    continue;
   }
   if(campaign&&c.kind==ExternalHit){
    auto source=u.index.find(c.cast_group);
    if(source==u.index.end()||!alive(source->second)||u.role[source->second]!=Traveler||clock<u.stun[source->second])continue;
    if(c.id==0&&u.team[source->second]==1)hurt_player(c.amount,c.cast_group,c.origin,c.direction,true);
    else{
     auto target=u.index.find(c.id);
     if(target!=u.index.end()&&u.team[target->second]!=u.team[source->second])damage(target->second,c.amount,c.direction,c.cast_group);
    }
    continue;
   }
   auto it=u.index.find(c.id);if(it==u.index.end())continue;int i=it->second;
   if(u.deployment_pending[i]&&c.kind!=TroopSupport)continue;
   // The duel has one projectile/contact owner (the existing boss-aware
   // BulletSimulation). Its resolved results enter the army AI before each
   // native step. This is an explicit bounded specialist boundary.
   if(external_duel&&c.kind==DuelState){
    if(u.role[i]==BossProxy){u.previous[i]=u.position[i];u.position[i]=c.origin;u.hp[i]=std::clamp(c.amount,0.f,u.max_hp[i]);u.active[i]=c.guided&&u.hp[i]>0.f;continue;}
    const float before=u.hp[i];u.hp[i]=std::clamp(c.amount,0.f,u.max_hp[i]);
    if(before<=0&&u.hp[i]>0)damage_visual[i]={};
    record_damage_visual(i,before,u.hp[i],clock-DT);
    if(u.role[i]==Cleric&&c.priest_escape_status.x>0.f){
     auto& a=support_actions[i];
     const float ready=clock-DT+c.priest_escape_status.x;
     if(ready>a.escape_ready+.05f){
      clear_support(i);a.approach_until=0;a.failed=-1;a.failed_until=0;
      orders[i]={};if(!detours.empty())detours[i]={};if(tactical_motion)firing_posts[i]={};
      motion_recovery[i]={};
      a.escape_origin=u.position[i];a.escape_end=c.origin;a.escape_at=ready-PRIEST_ESCAPE_COOLDOWN;
      u.previous[i]=c.origin;
     }
     a.escape_ready=ready;
     a.recover_until=clock-DT+c.priest_escape_status.y;
    }
    u.position[i]=c.origin;u.velocity[i]=c.view_min;u.facing[i]=c.direction;
    if(u.hp[i]<before||(u.hp[i]<=0.f&&c.cast_group>0&&u.hit[i]==-INF))u.hit[i]=clock-DT;
    if(u.hp[i]<=0.f&&before>0.f)reset_actions(i);
    u.active[i]=c.guided&&u.hp[i]>0.f;
    troop_support[i]={c.width,clock-DT+c.view_max.x,clock-DT+c.view_max.y};
    const float stun=c.speed>0.f?clock-DT+c.speed:-INF;
    if(stun>u.stun[i]+.001f&&stun>clock)stun_unit(i,stun-clock);
    else u.stun[i]=stun;
    arcane_slow_until[i]=c.life>0.f?clock-DT+c.life:-INF;
    continue;
   }
   if(external_duel&&c.kind==DuelEscape){if(u.team[i]==0&&alive(i)){duel_escape[i]=c.origin;duel_escaping[i]=1;}continue;}
   if(campaign&&c.kind==ExternalPose){
    if(alive(i)&&u.role[i]==Traveler){
     u.previous[i]=u.position[i];
     if(clock>=u.stun[i]){u.position[i]=c.origin;u.velocity[i]=c.view_min;u.facing[i]=c.direction;}
     else u.velocity[i]={};
    }
    continue;
   }
   if(c.kind==TroopSupport&&campaign){
    troop_support[i]={c.amount,clock-DT+c.speed,clock-DT+c.life};
   }else if(c.kind==UnitStats&&campaign){
    if(c.amount>0&&c.direction.x>0&&c.direction.y>0){
     const float ratio=u.hp[i]/u.max_hp[i];u.max_hp[i]=c.amount;u.hp[i]=c.amount*ratio;
     u.attack_scale[i]=c.direction.x;u.attack_rate[i]=c.direction.y;if(c.speed>=0)u.rank[i]=int(c.speed);
    }
   }else if(c.kind==Hit)damage(i,c.amount,c.direction,0);
   else if(c.kind==Restore)heal(i,c.amount,0);
   else if(c.kind==Raise&&u.hp[i]<=0)restore(i,true);
  }
  // Portal bodies are inserted before the ordinary role planner and damage
  // pass. No second AI, marching target, or formation completion condition.
  bool released_portal=false;
  if(has_portal_releases&&campaign&&!external_duel)for(const auto& c:commands)if(c.kind==PortalRelease){
   const auto found=u.index.find(c.id);
   if(found==u.index.end())break;
   const int i=found->second;
   if(!u.deployment_pending[i]||u.hp[i]<=0)break;
   const Vec p=c.origin;
   const float r=std::max(18.f,u.radius[i]);
   if(!std::isfinite(p.x)||!std::isfinite(p.y)||p.x<low.x+r+3||p.y<low.y+r+3||p.x>=high.x-r-3||p.y>=high.y-r-3)break;
   if(player_hp>0&&(p-player_position).length_squared()<std::pow(r+player_radius,2))break;
   bool blocked=inside_landing_footprint(p);
   for(int j=0;!blocked&&j<int(u.size());++j)
    if(j!=i&&!u.deployment_pending[j]&&u.hp[j]>0&&(p-u.position[j]).length_squared()<std::pow(r+u.radius[j],2))blocked=true;
   if(!blocked)visit_terrain(p,Vec{},r,[&](const TerrainEdge& edge){
    const Vec near=edge.a+edge.axis*std::clamp((p-edge.a).dot(edge.axis),0.f,edge.length);
    blocked=(p-near).length_squared()<r*r;return blocked;
   });
   // Reject the suffix, preserving the GDScript class queue. Retry next tick.
   if(blocked)break;
   u.deployment_pending[i]=0;u.active[i]=1;
   u.position[i]=u.previous[i]=u.home[i]=u.goal[i]=p;
   u.facing[i]=c.direction.normalized();
   u.rise[i]=-INF;
   reset_actions(i);
   if(c.amount!=0){
    const Vec forward=u.facing[i];
    exit_fans[i]={(forward+forward.orthogonal()*(c.amount*.55f)).normalized(),clock+.32f};
   }
   released_portal=true;
  }
  int activated=0;
  for(int i=0;i<int(u.size());++i){
   if(u.deployment_pending[i])continue;
   if(u.hp[i]<=0&&replenish)restore(i,false);
   if(u.role[i]!=BossProxy&&u.hp[i]>0&&!u.active[i]&&clock>=u.rise[i]&&(!campaign||activated<20)){u.active[i]=1;++activated;}
  }
  if(tactical_motion||centralized)rebuild_crowd();
  if(campaign){
   // Resolve E against current terrain and bodies, including rises already
   // accepted this tick. A large cast shares work across simulation ticks.
   if(!player_raise_queue.empty()){
    const auto started=std::chrono::steady_clock::now();
    const size_t first=player_raise_next;
    size_t limit=std::min(player_raise_queue.size(),first+20);
    while(player_raise_next<limit){
     // Same soft time budget as ResurrectionQueue; always process one grave.
     if(player_raise_next>first&&std::chrono::steady_clock::now()-started>=std::chrono::microseconds(1500))break;
     const auto& target=player_raise_queue[player_raise_next];
     if(target.arrives_at>clock+1e-5f)break;
     const int i=target.unit;
     ++player_raise_next;
     player_raise_reserved[i]=0;
     Vec landing;
     if(!grave_valid(i)||!priest_landing(i,landing))continue;
     const Vec grave=u.position[i];
     u.position[i]=u.previous[i]=landing;
     restore(i,true);
     u.player_raised[i]=1;
     events.back().axis=grave;
     events.back().length=1.f; // Revive carries the original grave only for the player's wave.
     ++player_raise_success;
     insert_crowd(i,landing);
    }
    if(player_raise_next==player_raise_queue.size()){
     ++event_counts[RaiseComplete];events.push_back({tick_,RaiseComplete,0,0,float(player_raise_success),player_position});
     player_raise_queue.clear();player_raise_next=0;
    }
   }
   // Same roster slot, native clock and existing landing/rise pipeline.
   // Player E owns its reserved graves first; other priest revivals clear hit.
   // The existing roster pass is bounded; no separate simulation or unit spawn.
   if(player_hp>0.f)for(int i:teams[0]){
    if(u.role[i]!=Cleric||!grave_valid(i)||clock+1e-5f<u.hit[i]+PRIEST_SELF_REVIVE_DELAY)continue;
    Vec landing;
    if(!priest_landing(i,landing))continue;
    u.position[i]=u.previous[i]=landing;
    restore(i,true,u.id[i]);
    insert_crowd(i,landing);
   }
   traces.erase(std::remove_if(traces.begin(),traces.end(),[&](const WeaponTrace&t){return clock>=t.until;}),traces.end());
   for(const auto& c:commands){
    if(c.kind==PlayerWeapon&&c.id!=0&&c.id!=2&&c.id!=4)player_weapon(c);
    if(c.kind==ArcaneBeamCast)start_arcane_ray(c);
    if(c.kind==ClearArcaneBeams){
     arcane_rays.clear();arcane_cast_hits.clear();
     std::fill(arcane_ready.begin(),arcane_ready.end(),-INF);
    }
    if(c.kind==LightningField){
     std::vector<int> contacts;
     nearby(c.origin,c.origin,145.f,[&](int i){
      if(alive(i)&&u.team[i]==1&&(u.position[i]-c.origin).length_squared()<=145.f*145.f)contacts.push_back(i);
     });
     std::sort(contacts.begin(),contacts.end());
     for(size_t n=0;n<contacts.size();++n){
      int i=contacts[n];stun_unit(i,1.f);
      if(n<12){++event_counts[LightningContact];events.push_back({tick_,LightningContact,0,u.id[i],0,u.position[i]});}
     }
    }
   }
  }
  if(campaign){
   player_motion=(player_position-player_previous)/DT;
   lone_player=player_hp>0&&std::none_of(teams[0].begin(),teams[0].end(),[&](int i){return alive(i);});
   // Default campaign disables troop wards and uses independent mobile fire.
   if(dynamic_pursuit&&!external_duel){
    if((tick_-1)%15==0||pressure_review_now||(!pressure_members.empty()&&player_hp<=0)){
     pressure_review_now=false;pressure_last_review=clock;sync_dynamic_pursuit();
    }
   }else if((tick_-1)%6==0)sync_pursuit();
  }
  if(centralized){
   if(released_portal||tick_==1||(tick_-1)%6==0){plan_director();if(campaign){plan_guards();}}
   priest_movement_phase=campaign;
   for(int i=0;i<int(u.size());++i){
    execute_order(i);
    for(int moved:priest_relocations)relocate_priest_crowd(moved);
    priest_relocations.clear();
   }
   priest_movement_phase=false;
  }else for(int i=0;i<int(u.size());++i)step_unit(i);
  if(!released_portal&&!portal_clearance.empty())yield_portal_mouths(portal_clearance);
  if(campaign)rebuild_crowd(false);
  if(!arcane_rays.empty())step_arcane_rays();
  step_bullets();
  if(!relay_requests.empty())resolve_relays();
  if(campaign)for(const auto& c:commands)if(c.kind==PlayerWeapon&&(c.id==0||c.id==2||c.id==4))player_weapon(c);
  resolve_player_damage();
  resolve_unit_damage();
  if(campaign)for(int i:walking_visual_ids)if(alive(i))visual_walk[i]=std::fmod(visual_walk[i]+(u.position[i]-u.previous[i]).length(),80.f);
 }
 void snapshot_into(Snapshot&s)const{
  s.navigation=alive(navigation_unit)?navigation:NavigationInspection{};
  s.recovery_work=recovery_work;
  s.tick=tick_;s.clock=clock;s.bullets=bullets;s.events=events;s.event_counts=event_counts;s.checks=checks;
  s.detour_requests=detour_requests;s.detour_found=detour_found;s.detour_us=detour_us;
  s.terrain_projectile_blocks=terrain_projectile_blocks;s.terrain_melee_blocks=terrain_melee_blocks;
  s.player_hp=player_hp;s.shield_mana=shield_mana;s.auto_shield_active=auto_shield_active;s.raise_player_position=player_position;s.raising=!player_raise_queue.empty();s.traces=traces;s.campaign=campaign;s.projectile_candidates=projectile_candidates;
  s.wards.clear();s.ward_blocks=s.ward_breaks=0;
  s.melee_plans=melee_plans;s.melee_reuses=melee_reuses;s.melee_intercepts=melee_intercepts;s.melee_lunges=melee_lunges;
  s.volley_cycles=volley_cycles;s.volley_shots=volley_shots;s.pursuit_shots=pursuit_shots;s.rear_retreats=rear_retreats;s.pursuing=0;s.pressure_level=0;s.pressure_local=0;
  if(dynamic_pursuit)for(int i:pressure_members)if(alive(i)&&local_player_aggro[i])++s.pressure_local;
  // Compatibility telemetry: 0/1 contact, no three-tier threat policy.
  s.pressure_level=s.pressure_local>0?1:0;
  s.centralized=centralized;s.director_updates=director_updates;s.director_cells=director_cells;s.director_commands=director_commands;s.director_us=director_us;
  s.allies=s.enemies=0;s.units.clear();s.units.reserve(u.size());uint64_t hash=1469598103934665603ull;
  auto mix=[&](uint64_t v){hash^=v;hash*=1099511628211ull;};
  auto mf=[&](float v){uint32_t n;std::memcpy(&n,&v,sizeof(n));mix(n);};
  auto mv=[&](Vec v){mf(v.x);mf(v.y);};
  if(centralized){mix(director_updates);mix(director_cells);mix(director_commands);}
  mix(tick_);mix(replenish);mv(low);mv(high);mix(checks);
  if(player_hp>=0.f){mf(player_hp);mf(player_radius);if(player_projectile_radius!=player_radius)mf(player_projectile_radius);mv(player_position);}
  if(campaign){mv(player_previous);mf(player_dash_time);mf(player_support_shield);mix(player_protected);mf(player_immune_until);mix(player_view_valid);if(player_view_valid){mv(player_view_min);mv(player_view_max);}mf(shield_mana);mf(shield_radius);if(auto_shield_enabled||auto_shield_active){mix(auto_shield_enabled);mix(auto_shield_active);mix(auto_shield_min_until);mix(auto_shield_safe_until);}for(const auto&t:traces){mv(t.start);mv(t.end);mf(t.until);mf(t.width);mix(t.type);}}
  for(int i=0;i<int(u.size());++i){
   if(!detours.empty()){mv(detours[i].point);mf(detours[i].retry_at);mf(detours[i].expires_at);}
   if(tactical_motion){mv(firing_posts[i].point);mf(firing_posts[i].retry_at);mix(firing_posts[i].valid);}
   s.units.push_back({u.id[i],u.team[i],u.role[i],u.squad[i],u.formation[i],bool(u.undead[i]),bool(u.active[i]),u.previous[i],u.position[i],u.velocity[i],u.facing[i],u.aim[i],u.hit_direction[i],u.hp[i],u.max_hp[i],u.swing[i],u.strike[i],u.fire[i],u.ready[i],u.flash[i],u.heal[i],u.ward[i],u.hit[i],bool(u.guarded[i]),u.radius[i]});
   if(campaign){
    s.units.back().deployment_pending=bool(u.deployment_pending[i]);s.units.back().rise_until=u.rise[i];s.units.back().player_raised=bool(u.player_raised[i]);s.units.back().raise_reserved=!player_raise_reserved.empty()&&player_raise_reserved[i];
     if(u.role[i]==Cleric){
      const auto& a=support_actions[i];auto& p=s.units.back();
      p.priest_escape_ready=a.escape_ready;p.priest_escape_at=a.escape_at;p.priest_recover_until=a.recover_until;p.priest_escape_origin=a.escape_origin;p.priest_escape_end=a.escape_end;
     }
     if(u.role[i]==Cleric&&std::isfinite(u.heal[i])&&u.patient[i]>=0&&patient_valid(i,u.patient[i])){
      auto& p=s.units.back();p.visual_patient=u.patient[i];
      p.heal_reconnecting=support_actions[i].reconnect!=-INF;
      p.healing_active=!u.undead[i]&&clock>=u.heal[i]&&!p.heal_reconnecting;
     }
     if(tracks_walk(i))s.units.back().walk_distance=visual_walk[i];
     s.units.back().specialty=u.specialty[i];
     s.units.back().reaction=damage_visual[i].reaction;
     s.units.back().last_loss=damage_visual[i].last_loss;s.units.back().danger_until=damage_visual[i].danger_until;
     s.units.back().support=troop_support[i];s.units.back().stun_until=u.stun[i];s.units.back().slow_until=arcane_slow_until[i];
    if(u.role[i]==Knight){
     const auto& a=knights[i];auto& p=s.units.back();
     p.special_action=a.mode;p.special_axis=a.axis;p.special_origin=a.origin;p.knight_combo_count=a.combo_count;p.knight_combo_ready=a.thrust_ready;p.knight_combo_completed=a.completed;p.knight_combo_reason=a.combo_reason;
      if(alive(a.combo_target)){p.knight_combo_target=u.id[a.combo_target];p.knight_combo_distance=(u.position[a.combo_target]-u.position[i]).length();}
      else if(a.combo_target<0&&u.team[i]==1&&lone_player&&player_hp>0){p.knight_combo_target=0;p.knight_combo_distance=(player_position-u.position[i]).length();}
     if(a.mode==1||a.mode==2){
      p.special_origin=u.position[i];
      const float duration=a.mode==1?.40f:a.combo_count==0?.60f:.45f;
      p.special_progress=std::clamp(1.f-(u.swing[i]-clock)/duration,0.f,1.f);
      p.special_locked=a.mode==2?tick_+KNIGHT_LOCK>=a.combo_until:clock>=u.swing[i]-.10f;
      if(a.mode==2){
       // Authored thrust preview follows the real locked attack direction.
       // Bound by terrain and field; never used to resolve damage.
       float reach=a.combo_route?a.combo_left:360.f;const Vec at=u.position[i],axis=a.axis;
       if(axis.x>1e-5f)reach=std::min(reach,(high.x-24-at.x)/axis.x);
       if(axis.x< -1e-5f)reach=std::min(reach,(low.x+24-at.x)/axis.x);
       if(axis.y>1e-5f)reach=std::min(reach,(high.y-24-at.y)/axis.y);
       if(axis.y< -1e-5f)reach=std::min(reach,(low.y+24-at.y)/axis.y);
       Vec travel=axis*std::max(0.f,reach);
       const float wall=terrain_contact(at,travel,u.radius[i]);
       p.special_end=at+travel*std::max(0.f,std::min(1.f,wall-.005f));
      }
     }else if(a.mode==3||a.mode==4){
      p.special_progress=std::clamp(1.f-(a.until-clock)/(a.mode==3?.28f:.30f),0.f,1.f);
     }else if(a.dash_left>0||u.velocity[i].length_squared()>700.f*700.f){
      p.special_action=5;p.special_axis=u.velocity[i].normalized();p.special_origin=a.dash_origin;
     }

    }
    const auto& status=troop_support[i];
    mf(status.shield);mf(status.shield_until);mf(status.power_until);
   }
   if(campaign){
    auto& pose=s.units.back();
    pose.targeting_player=dynamic_pursuit&&alive(i)&&local_player_aggro[i];
    // Read the existing action/target ownership; never modify AI or aggro.
    if(u.team[i]==1&&alive(i)&&!u.deployment_pending[i]&&player_hp>0&&clock>=u.stun[i]&&!external_duel){
     const int role=u.role[i];
     const bool no_soldier=!alive(orders[i].target);
     if(melee_role(i)){
      const auto& a=melee_actions[i];
      const bool committed=a.charge!=0||std::isfinite(u.swing[i]);
      pose.player_threat=committed?a.target==-2:(dynamic_pursuit&&hunts_player(i))||a.target==-2||(no_soldier&&!alive(a.target));
      pose.player_threat_committed=pose.player_threat&&committed;
     }else if(role==Archer||role==Mage||role==Shield){
      pose.player_threat=hunts_player(i)||no_soldier;
      pose.player_threat_committed=pose.player_threat&&role!=Shield&&std::isfinite(u.fire[i]);
     }else if(role==Knight){
      pose.player_threat=lone_player&&no_soldier;
      pose.player_threat_committed=pose.player_threat&&knights[i].mode!=0&&knights[i].mode!=8&&knights[i].mode!=9;
     }
    }
   }
   if(campaign&&u.role[i]<=Cleric){
    auto& pose=s.units.back();pose.pursuing=ranged_actions[i].pursuit&&alive(i);
    s.pursuing+=pose.pursuing;
    mix(ranged_actions[i].pursuit);
   }
   if(campaign&&(u.role[i]==Archer||u.role[i]==Mage)){
    const auto& a=ranged_actions[i];auto& pose=s.units.back();
    pose.retreating=a.escaping||a.dodge.phase!=0;pose.volley_group=-1;
     if(u.role[i]==Archer){const auto& d=a.dodge;pose.archer_dodge_phase=d.phase;pose.archer_dodge_ready=float(d.ready)*DT;
      if(d.phase||d.ready||!d.armed||d.danger||d.unsafe||d.safe_since){mix(d.phase);mix(d.until);mix(d.ready);mix(d.safe_since);mix(d.travel_end);mix(d.armed);mix(d.danger);mix(d.unsafe);mv(d.hazard);mv(d.axis);mv(d.end);}}
    mf(a.review);mf(a.safe_after);mv(a.retreat);mv(a.hazard);mix(a.escaping);mix(a.imminent);
    if(mage_projectiles&&u.role[i]==Mage){pose.mage_barrage=a.mage_cast&&(u.fire[i]!=-INF||clock<u.flash[i]);pose.mage_locked=a.mage_locked&&pose.mage_barrage;pose.mage_ready=a.mage_ready;pose.mage_cooldown_span=a.mage_cooldown_span;mf(a.mage_ready);mix(a.mage_waves);mix(a.mage_cast);mix(a.mage_locked);if(a.mage_locked){mv(a.mage_axis);mv(a.mage_origin);}}
    // Presentation only; use the current authoritative aim and launch geometry.
    if(u.team[i]==1&&alive(i)&&!u.deployment_pending[i]&&clock>=u.stun[i]&&std::isfinite(u.fire[i])&&u.fire[i]>clock){
     const bool mage=u.role[i]==Mage,barrage=mage&&mage_projectiles&&a.mage_cast;
     const Vec axis=barrage&&a.mage_locked?a.mage_axis:(u.aim[i]-u.position[i]).normalized();
     if(axis.length_squared()>0){
      const float speed=barrage?565.f:ranged_speed(i),life=barrage?1.6f:ranged_life(i);
      pose.aim_origin=barrage&&a.mage_locked?a.mage_origin:ranged_muzzle(u.position[i],u.aim[i],mage);
      pose.aim_arrival=u.fire[i]+(u.aim[i]-pose.aim_origin).length()/speed;
      const bool fan=u.specialty[i]==Specialty::Tracker;
      pose.aim_ray_count=barrage?5:fan?3:1;
      for(int k=0;k<pose.aim_ray_count;++k){
       const Vec travel=barrage?mage_barrage_direction(axis,k)*(speed*life):fan?mage_barrage_direction(axis,k+1)*(u.aim[i]-pose.aim_origin).length():u.aim[i]-pose.aim_origin;
       const float stop=terrain_combat?terrain_contact(pose.aim_origin,travel,ProjectileContact::bullet_radius,nullptr,false):INF;
       pose.aim_ends[k]=pose.aim_origin+travel*std::clamp(stop,0.f,1.f);
      }
     }
    }
   }
   if(campaign&&melee_role(i)){
    const auto& a=melee_actions[i];auto& pose=s.units.back();
    pose.melee_target=a.target==-2?0:a.target>=0?u.id[a.target]:-1;pose.melee_goal=a.goal;
    pose.melee_reserved=a.reserved;pose.melee_lunging=a.lunging;pose.melee_intercept=a.cutoff;
    if(warrior_charge(i)){
     if(a.charge_ready>0.f)pose.sword_charge_ready=a.charge_ready;
     pose.sword_charge_recover=a.charge_recover&&clock<u.strike[i];
     mix(a.charge);mf(a.charge_ready);mf(a.charge_left);mv(a.charge_axis);mv(a.charge_origin);mix(a.charge_player_hit);mix(a.charge_hits.size());for(int k:a.charge_hits)mix(k);
     if(a.charge&&alive(i)){
      const bool preparing=a.charge!=2;
      pose.special_action=preparing?6:7;pose.special_axis=a.charge_axis;pose.special_locked=a.charge!=1;
      pose.special_origin=preparing?u.position[i]:a.charge_origin;
      pose.special_end=u.position[i]+sword_charge_travel(i,a.charge_axis,preparing?SWORD_CHARGE_RANGE:a.charge_left);
      pose.special_progress=preparing?std::clamp(1.f-(u.swing[i]-clock)/SWORD_CHARGE_WINDUP,0.f,1.f):1.f-a.charge_left/SWORD_CHARGE_RANGE;
     }
    }
    mix(a.target);mv(a.goal);mv(a.planned);mf(a.review);mf(a.lease);mix(a.key);mix(a.reserved);mix(a.lunging);mix(a.cutoff);
   }
   if(u.hp[i]>0&&u.role[i]!=BossProxy)(u.team[i]==0?s.allies:s.enemies)++;
   if(u.deployment_pending[i])mix(0x504f5254414cULL);
   mix(u.id[i]);mix(u.team[i]);mix(u.role[i]);mix(u.squad[i]);mix(u.formation[i]);mix(u.undead[i]);mix(u.active[i]);mix(u.guarded[i]);mix(u.target[i]);mix(u.patient[i]);
   mv(u.position[i]);mv(u.previous[i]);mv(u.velocity[i]);mv(u.facing[i]);mv(u.home[i]);mv(u.goal[i]);mv(u.aim[i]);mv(u.hit_direction[i]);
   mf(u.hp[i]);mf(u.max_hp[i]);mf(u.radius[i]);mf(u.swing[i]);mf(u.strike[i]);mf(u.ready[i]);mf(u.plan[i]);mf(u.fire[i]);mf(u.flash[i]);mf(u.heal[i]);mf(u.ward[i]);mf(u.ward_ready[i]);mf(u.rise[i]);if(!u.active[i]&&u.hp[i]>0.f&&u.player_raised[i])mix(1);mf(u.hit[i]);if(campaign){mf(u.stun[i]);mix(u.rank[i]);mf(u.attack_rate[i]);mf(u.attack_scale[i]);}
  }
  if(campaign)for(int i=0;i<int(u.size());++i){
   if(u.role[i]==Knight){const auto& a=knights[i];mix(a.mode);mf(a.thrust_ready);mf(a.until);mf(a.dash_ready);mf(a.dash_left);mv(a.axis);mv(a.origin);mix(a.player_hit);for(int k:a.hits)mix(k);if(a.combo_count||a.combo_until||a.retry_until||a.mode==9||!a.combo_hits.empty()||a.combo_player_hit){mix(a.combo_count);mix(a.combo_until);mix(a.combo_target);mix(a.combo_player_hit);mix(a.combo_route);mv(a.combo_goal);mf(a.combo_left);mix(a.completed);mix(a.combo_reason);mix(a.retry_until);mix(a.repath_at);mf(a.leg_distance);for(int k:a.combo_hits)mix(k);}}
   if(u.role[i]==Cleric){const auto& a=support_actions[i];mf(a.approach_until);mf(a.reconnect);mf(a.failed_until);mix(a.failed);mix(a.treated);mix(a.following);if(std::isfinite(a.escape_ready)){mf(a.escape_ready);mf(a.escape_at);mf(a.recover_until);mv(a.escape_origin);mv(a.escape_end);}}
  }
  if(campaign){for(size_t i=0;i<arcane_ready.size();++i){mf(arcane_ready[i]);mf(arcane_slow_until[i]);}
   for(const auto& ray:arcane_rays){mix(ray.serial);mix(ray.group);mv(ray.origin);mv(ray.axis);mf(ray.range);mf(ray.next);mix(ray.pulse);mix(ray.relay_source);mix(ray.chained);mf(ray.relay_power);}
   mix(relay_random);mix(player_raise_success);mix(player_raise_next);for(const auto& target:player_raise_queue){mix(target.unit);mf(target.arrives_at);mix(player_raise_reserved[target.unit]);}mix(pursuit_enabled);mix(pursuit_last_total);if(mage_projectiles)mix(25);
    if(dynamic_pursuit){mix(1);mix(pressure_review_now);mf(pressure_last_review);
     for(int i:teams[1]){mix(local_player_aggro[i]);mf(player_aggro_until[i]);mf(player_hit_until[i]);}
     for(int i:pressure_members)mix(i);}
    mix(volley_cycles);mix(volley_shots);mix(pursuit_shots);mix(rear_retreats);mix(melee_plans);mix(melee_reuses);mix(melee_intercepts);mix(melee_lunges);}
  for(const auto&b:bullets){mix(b.source);mix(b.team);mix(b.role);mv(b.previous);mv(b.position);mv(b.velocity);mf(b.damage);mf(b.life);if(campaign){mix(b.serial);mix(b.shell_rank);mix(b.target);mix(b.retarget);mix(b.sigil);mf(b.relay_power);mix(b.relay_source);mv(b.relay_origin);mv(b.view_min);mv(b.view_max);if(b.mage_kind){mix(b.mage_kind);mix(b.mage_hits);mix(b.mage_undead);for(int k=0;k<b.mage_hits;++k)mix(b.mage_hit_ids[k]);}}}
  for(const auto& echo:shell_echoes){mv(echo.point);mf(echo.due);mix(echo.direct);}
  for(const auto&e:events){mix(e.tick);mix(e.kind);mix(e.source);mix(e.target);mf(e.value);mv(e.point);if(campaign&&e.kind==Damage)mf(e.length);}
  for(auto n:event_counts)mix(n);s.hash=hash;
 }
 Snapshot snapshot()const{Snapshot s;snapshot_into(s);return s;}
};
inline bool Core::priest_landing(int k,Vec& landing){
 const Vec corpse=u.position[k];const float r=u.radius[k];
 if(corpse.x<low.x||corpse.y<low.y||corpse.x>=high.x||corpse.y>=high.y||high.x-low.x<=2*(r+4)||high.y-low.y<=2*(r+4))return false;
 const Vec origin={std::clamp(corpse.x,low.x+r+4,high.x-r-4),std::clamp(corpse.y,low.y+r+4,high.y-r-4)};
 auto free=[&](Vec p){
  if(p.x<low.x+r+3||p.y<low.y+r+3||p.x>=high.x-r-3||p.y>=high.y-r-3)return false;
  if(player_hp>0&&(p-player_position).length_squared()<std::pow(r+player_radius,2))return false;
  // Dense casts reject occupied positions before static geometry. Same
  // predicates, no expanded resurrection range or weakened clearance.
  if(nearby_any(p,p,r+projectile_margin+4,[&](int j){
   return j!=k&&u.hp[j]>0&&(u.position[j]-p).length_squared()<std::pow(r+u.radius[j],2);
  }))return false;
  if(inside_landing_footprint(p))return false;
  const float clearance=std::max(18.f,r);
  bool blocked=false;
  visit_terrain(p,Vec{},clearance,[&](const TerrainEdge& edge){
   const Vec near=edge.a+edge.axis*std::clamp((p-edge.a).dot(edge.axis),0.f,edge.length);
   blocked=(p-near).length_squared()<clearance*clearance;
   return blocked;
  });
  return !blocked;
 };
 if(free(origin)){landing=origin;return true;}
 for(int ring=1;ring<=4;++ring)for(int n=0;n<16;++n){
  float angle=n*6.2831853f/16.f;Vec p=origin+Vec{std::cos(angle),std::sin(angle)}*(16.f*ring);
  if(free(p)){landing=p;return true;}
 }
 return false;
}
// Deterministic, bounded landing candidates. Only inspect on a real hit;
// use current body positions (the grid may be a pre-movement snapshot).
inline bool Core::try_priest_escape(int i,Vec direction,int64_t source){
 if(external_duel||u.role[i]!=Cleric||(u.team[i]==0&&u.undead[i])||u.deployment_pending[i]||clock<u.stun[i])return false;
 auto& a=support_actions[i];
 if(clock<a.escape_ready)return false;
 const Vec origin=u.position[i];const float r=std::max(18.f,u.radius[i]);
 const int team=u.team[i];Vec threat=origin-direction.normalized()*100.f;
 if(source==0&&team==1&&player_hp>0)threat=player_position;
 else if(source>0){auto it=u.index.find(source);if(it!=u.index.end())threat=u.position[it->second];}
 Vec away=(origin-threat).normalized();if(away.length_squared()==0)away={1,0};
 std::vector<int> allies,local_bodies,local_enemies;
 // All candidates lie within 360 px, so distant bodies cannot block them.
 for(int j:teams[team])if(j!=i&&alive(j)&&!u.deployment_pending[j]&&u.role[j]!=BossProxy){
  if((u.position[j]-origin).length_squared()<=520.f*520.f)allies.push_back(j);
 }
 // No solitary priest escapes. A faraway surviving ally permits the bounded fallback.
 bool has_ally=!allies.empty();
 if(!has_ally)for(int j:teams[team])if(j!=i&&alive(j)&&!u.deployment_pending[j]&&u.role[j]!=BossProxy){has_ally=true;break;}
 if(!has_ally)return false;
 for(int j=0;j<int(u.size());++j)if(j!=i&&u.hp[j]>0&&!u.deployment_pending[j]){
  const float gap=(u.position[j]-origin).length_squared();
  const float reach=PRIEST_ESCAPE_MAX+r+u.radius[j]+4.f;
  if(gap<=reach*reach)local_bodies.push_back(j);
  if(u.team[j]!=team&&alive(j)&&gap<=470.f*470.f)local_enemies.push_back(j);
 }
 auto safe=[&](Vec p){
  const float d=(p-origin).length_squared();
  if(d<PRIEST_ESCAPE_MIN*PRIEST_ESCAPE_MIN||d>PRIEST_ESCAPE_MAX*PRIEST_ESCAPE_MAX)return false;
  if(p.x<low.x+r+4||p.y<low.y+r+4||p.x>=high.x-r-4||p.y>=high.y-r-4)return false;
  if((p-threat).length()+24.f<(origin-threat).length())return false;
  if(player_hp>0&&(p-player_position).length_squared()<std::pow(team==1?PRIEST_ESCAPE_SAFE:r+player_radius+4.f,2))return false;
  for(int j:local_enemies)if((p-u.position[j]).length_squared()<PRIEST_ESCAPE_SAFE*PRIEST_ESCAPE_SAFE)return false;
  for(int j:local_bodies)if((p-u.position[j]).length_squared()<std::pow(r+u.radius[j]+4.f,2))return false;
  if(inside_landing_footprint(p))return false;
  bool blocked=false;
  visit_terrain(p,Vec{},r,[&](const TerrainEdge& edge){
   const Vec near=edge.a+edge.axis*std::clamp((p-edge.a).dot(edge.axis),0.f,edge.length);
   blocked=(p-near).length_squared()<r*r;return blocked;
  });
  return !blocked;
 };
 std::sort(allies.begin(),allies.end(),[&](int x,int y){
  const bool wx=u.hp[x]<u.max_hp[x],wy=u.hp[y]<u.max_hp[y];
  if(wx!=wy)return wx>wy;
  const float dx=std::abs((u.position[x]-origin).length()-270.f),dy=std::abs((u.position[y]-origin).length()-270.f);
  return dx==dy?x<y:dx<dy;
 });
 Vec landing{};bool found=false;
 // Prefer wounded allies, then any living ally's rear, then safe local ground.
 int wounded_checked=0,healthy_checked=0;
 for(size_t j=0;j<allies.size()&&!found;++j){
  const int ally=allies[j];
  int& checked=u.hp[ally]<u.max_hp[ally]?wounded_checked:healthy_checked;
  if(checked>=4)continue;++checked;
  const Vec center=u.position[ally];
  Vec back=(center-threat).normalized();if(back.length_squared()==0)back=away;
  for(float radius:{64.f,104.f,144.f})for(int n=0;n<8&&!found;++n){
   const int turn=(n+1)/2*(n%2?1:-1);
   const float angle=turn*3.14159265f/4.f;
   const Vec p=center+(back*std::cos(angle)+back.orthogonal()*std::sin(angle))*radius;
   if(safe(p)){landing=p;found=true;}
  }
 }
 for(float radius:{300.f,240.f,180.f,360.f})for(int n=0;n<12&&!found;++n){
  const int turn=(n+1)/2*(n%2?1:-1);const float angle=turn*3.14159265f/6.f;
  const Vec p=origin+(away*std::cos(angle)+away.orthogonal()*std::sin(angle))*radius;
  if(safe(p)){landing=p;found=true;}
 }
 if(!found)return false;
 clear_support(i);
 // Leave the resurrection cooldown untouched; reset only current intentions.
 a.approach_until=0;a.failed=-1;a.failed_until=0;
 orders[i]={};if(!detours.empty())detours[i]={};if(tactical_motion)firing_posts[i]={};
 motion_recovery[i]={};
 u.position[i]=u.previous[i]=u.goal[i]=landing;u.velocity[i]={};
 a.escape_origin=origin;a.escape_end=landing;a.escape_at=clock;a.escape_ready=clock+PRIEST_ESCAPE_COOLDOWN;a.recover_until=clock+PRIEST_ESCAPE_RECOVERY;
 if(priest_movement_phase)priest_relocations.push_back(i);
 return true;
}
inline void Core::relocate_priest_crowd(int i){
 const Vec old=crowd_positions[i];
 const int cell=crowd_y(old.y)*crowd_columns+crowd_x(old.x);
 int* link=&crowd_heads[cell];
 while(*link>=0&&*link!=i)link=&crowd_next[*link];
 if(*link==i)*link=crowd_next[i];else return;
 if(crowd_skip_active)crowd_skip_counts[cell]=-1;
 insert_crowd(i,u.position[i]);
}
inline void Core::execute_support(int i){
 auto& a=support_actions[i];const auto& o=orders[i];int k=o.patient,j=o.target;
 // Priests never become attackers. Break contact only for an immediate player threat.
 if(dynamic_pursuit&&u.team[i]==1&&player_hp>0){
  const Vec away=u.position[i]-player_position;
  if(away.length_squared()<112.f*112.f&&!line_blocked(u.position[i],player_position,0)){
   if(u.heal[i]!=-INF)clear_support(i,true);
   Vec axis=away.normalized();if(axis.length_squared()==0)axis=u.facing[i]*(-1.f);
   move(i,u.position[i]+axis*110.f,145.f);return;
  }
 }
 auto travel=[&](Vec goal,float speed){
  if(o.route&&line_blocked(u.position[i],goal,u.radius[i]))goal=o.waypoint;
  move(i,goal,hunts_player(i)?std::max(238.f,speed):speed);
 };
 if(clock<u.ready[i]||!patient_valid(i,k)){
  if(k>=0)clear_support(i);
  int escort=pursuit_escorts[i];
  Vec goal=u.position[i];
  if(alive(escort)&&(hunts_player(i)||alive(j))){
   const Vec threat=hunts_player(i)?player_position:u.position[j];
   Vec post=u.position[escort]+(u.position[escort]-threat).normalized()*135.f;
   if((post-goal).length_squared()>=28.f*28.f)goal=post;
  }
  travel(goal,145.f);
  return;
 }
 const bool raising=u.undead[i];
 Vec d=u.position[k]-u.position[i];float gap=d.length();Vec axis=d.normalized();
 bool linked=!line_blocked(u.position[i],u.position[k],0);
 if(raising){
  if(alive(j)&&(u.position[j]-u.position[i]).length_squared()<150.f*150.f){clear_support(i,true);return;}
  if(gap>405.f||!linked){
   u.heal[i]=-INF;travel(u.position[k]-axis*275.f,175.f);return;
  }
  u.velocity[i]={};u.facing[i]=axis;u.aim[i]=u.position[k];
  if(u.heal[i]==-INF)u.heal[i]=clock+.6f;
  if(clock>=u.heal[i]){
   Vec landing;
   if(priest_landing(k,landing)){
    u.position[k]=u.previous[k]=landing;restore(k,true,u.id[i]);u.ready[i]=clock+PRIEST_RESURRECTION_COOLDOWN;
    // Newly rising body is reserved immediately for the next priest.
    insert_crowd(k,landing);
    clear_support(i);
   }else clear_support(i,true);
  }
  return;
 }
 if(u.heal[i]!=-INF){
  if(!linked){clear_support(i,true);return;}
  if(gap>405.f){
   if(a.reconnect==-INF)a.reconnect=clock+.25f;
   if(clock>=a.reconnect){clear_support(i,true);return;}
  }else if(a.reconnect!=-INF){a.reconnect=-INF;}
  else if(clock>u.heal[i]){
   heal(k,3.6f*DT,u.id[i]);a.treated=true;
   if(u.hp[k]>=u.max_hp[k]){troop_support[k].heal_completed=clock;clear_support(i);return;}
  }
 }else if(gap<=405.f&&linked){u.heal[i]=clock+.6f;}
 if(gap>320.f||!linked)a.following=true;
 if(gap<=275.f&&linked)a.following=false;
 u.facing[i]=axis;u.aim[i]=u.position[k];
 if(a.following)travel(u.position[k]+u.velocity[k]*.25f-axis*275.f,175.f);
 else u.velocity[i]={};
}
inline void Core::plan_melee(int i,int k,float hand,float reach,Vec axis,float flee){
 auto& a=melee_actions[i];Vec point=melee_point(k),origin=u.position[i];
 if(a.reserved&&a.target==k&&flee<55.f&&(a.planned-point).length_squared()<=144.f&&
    (a.goal-point).length_squared()<=reach*reach&&!melee_screened(u.team[i],a.goal,point)){
  a.lease=clock+.55f;a.review=clock+.20f;++melee_reuses;return;
 }
 release_melee_post(i);a.cutoff=false;a.planned=point;a.review=clock+.20f;++melee_plans;
 Vec outward=axis*(-1.f);if(outward.length_squared()==0)outward=u.facing[i]*(-1.f);
 if(outward.length_squared()==0)outward={1,0};
 const bool giant=u.role[i]==Giant;
 float radius=reach-hand*(giant?.45f:.5f);
 Vec direct=point+outward*radius;
 float max_travel=(direct-origin).length()+64.f;
 Vec best=direct;float best_score=INF;bool found=false;
 constexpr float c=.70710678118f;
 constexpr float cs[]={1,c,c,0,0,-c,-c,-1},sn[]={0,c,-c,1,-1,c,-c,0};
 for(int n=0;n<8;++n){
  Vec candidate=point+(outward*cs[n]+outward.orthogonal()*sn[n])*radius;
  float d=(candidate-origin).length_squared();
  if(!melee_inside(candidate)||d>max_travel*max_travel||d>=best_score)continue;
  if(!free_melee_post(i,melee_key(u.team[i],candidate)))continue;
  if(melee_screened(u.team[i],candidate,point))continue;
  if(terrain_contact(candidate,{},u.radius[i],nullptr,false)<=1.f)continue;
  best=candidate;best_score=d;found=true;
 }
 // Nearby cohort members split around a retreating rear unit. The
 // leading pursuer keeps the direct route; a shield/knight screen
 // prevents the cutoff. Search only the existing local crowd cells.
 if(k>=0&&(u.role[k]==Archer||u.role[k]==Mage||u.role[k]==Cleric)&&flee>=55.f){
  Vec v=melee_motion(k),heading=v.normalized();int rank=0;bool screened=false;
  float gap=(point-origin).length_squared();
  nearby(origin,origin,210.f,[&](int ally){
   if(ally==i||!alive(ally)||u.team[ally]!=u.team[i]||u.squad[ally]!=u.squad[i]||!melee_role(ally))return;
   if(melee_actions[ally].target!=k&&orders[ally].target!=k)return;
   Vec offset=point-u.position[ally];float d=offset.length_squared();
   if((u.position[ally]-origin).length_squared()>210.f*210.f||v.dot(offset.normalized())<55.f)return;
   if(d<gap||(d==gap&&u.formation[ally]<u.formation[i]))++rank;
  });
  if(rank>0)nearby(point,point,150.f,[&](int guard){
   if(!alive(guard)||u.team[guard]!=u.team[k]||(u.role[guard]!=Shield&&u.role[guard]!=Knight))return;
   Vec d=u.position[guard]-point;
   if(d.length_squared()<=150.f*150.f&&d.dot(heading)<=0)screened=true;
  });
  if(rank>0&&!screened){
   Vec ahead=point+v*.45f,side=heading.orthogonal();
   float sign=rank%2?1.f:-1.f,limit=(best-origin).length()+85.f;
   for(float direction:{sign,-sign}){
    Vec candidate=ahead+side*(direction*45.f);
    if(!melee_inside(candidate)||(candidate-origin).length_squared()>limit*limit||
       !free_melee_post(i,melee_key(u.team[i],candidate))||
       terrain_contact(origin,candidate-origin,u.radius[i],nullptr,false)<=1.f)continue;
    claim_melee_post(i,candidate);a.cutoff=true;++melee_intercepts;return;
   }
  }
 }
 if(found){claim_melee_post(i,best);return;}
 // Keep pursuing when every post is occupied; this fallback is NOT a
 // reservation and cannot evict another living owner's slot.
 a.goal={std::clamp(direct.x,low.x+24,high.x-24),std::clamp(direct.y,low.y+24,high.y-24)};
}
inline void Core::execute_melee(int i,int j){
 auto& a=melee_actions[i];const bool giant=u.role[i]==Giant,swordsman=u.role[i]==Warrior||(u.role[i]==Skeleton&&!u.undead[i]);
 if(a.reserved&&!melee_valid(i,a.target))release_melee_post(i);
 const float hand=giant?22.f:8.f,speed=giant?132.f:swordsman?180.f:150.f;
 const float windup=giant?.43f:swordsman?.30f:.23f,recovery=giant?.32f:.18f;
 const float interval=giant?1.85f:swordsman?1.f:1.25f,dot=giant?.56f:.72f,lunge=giant?.19f:.16f;
 const float power=giant?attack_power(i,4.f,2.f):swordsman?attack_power(i,3.f,2.f,1):attack_power(i,2.f,1.f);
 if(a.charge){
  auto finish=[&](){a.charge=0;a.charge_recover=true;a.charge_left=0;a.charge_hits.clear();a.charge_player_hit=false;u.swing[i]=-INF;u.strike[i]=clock+.40f;u.ready[i]=std::max(u.ready[i],u.strike[i]);u.velocity[i]={};};
  // 1 = tracking aim, 3 = stationary locked warning, 2 = dash.
  if(a.charge!=2){
   if(!melee_valid(i,a.target)){finish();return;}
   if(a.charge==1){
    const Vec off=melee_point(a.target)-u.position[i];const Vec axis=off.normalized();
    if(axis.length_squared()>0){a.charge_axis=axis;u.facing[i]=axis;}
    if(clock<u.swing[i]-SWORD_CHARGE_LOCK){
     // Advance only during the first 0.30 seconds.
     const float distance=std::min(speed*DT,std::max(0.f,off.length()-u.radius[i]-melee_radius(a.target)));
     const Vec step=sword_charge_travel(i,a.charge_axis,distance);
     u.position[i]=u.position[i]+step;u.velocity[i]=step/DT;return;
    }
    a.charge=3;
   }
   u.velocity[i]={};
   if(clock<u.swing[i])return;
   a.charge=2;a.charge_origin=u.position[i];a.charge_left=SWORD_CHARGE_RANGE;
   u.swing[i]=-INF;u.strike[i]=clock+.28f;
  }
  const Vec start=u.position[i];
  const float requested=std::min(a.charge_left,SWORD_CHARGE_SPEED*DT);
  const Vec step=sword_charge_travel(i,a.charge_axis,requested);
  const float length=step.length();
  if(length<=.001f){finish();return;}
  // Like the knight sweep, track each victim across the whole action.
  // No additional roster scan: the existing crowd grid supplies candidates.
  nearby(start,start+step,SWORD_CHARGE_WIDTH+projectile_margin,[&](int k){
   if(!melee_valid(i,k)||std::find(a.charge_hits.begin(),a.charge_hits.end(),k)!=a.charge_hits.end())return;
   const float t=ProjectileContact::circle(start,step,u.position[k],SWORD_CHARGE_WIDTH+u.radius[k]);
   if(t<=1.f&&!melee_screened(u.team[i],start,u.position[k])){
    a.charge_hits.push_back(k);damage(k,power,a.charge_axis,u.id[i],1);
   }
  });
  if(u.team[i]==1&&!a.charge_player_hit&&player_hp>0){
   const Vec motion=player_position-player_previous;
   const float t=ProjectileContact::circle(start-player_previous,step-motion,{},SWORD_CHARGE_WIDTH+player_radius);
   if(t<=1.f&&!melee_screened(u.team[i],start,player_previous+motion*t)){
    a.charge_player_hit=true;hurt_player(power,u.id[i],player_position,a.charge_axis,true);
   }
  }
  u.position[i]=start+step;u.velocity[i]=step/DT;
  a.charge_left=std::max(0.f,a.charge_left-length);
  if(a.charge_left<=.001f||length<requested-.001f)finish();
  return;
 }
 auto strike=[&](int k){
  if(!melee_valid(i,k))return;
  Vec point=melee_point(k),d=point-u.position[i];float r=u.radius[i]+melee_radius(k)+hand;
  if(d.length_squared()>r*r||u.facing[i].dot(d.normalized())<dot)return;
  if(melee_screened(u.team[i],u.position[i],point)){++terrain_melee_blocks;return;}
  if(k==-2)hurt_player(power,u.id[i],point,d.normalized(),true);else damage(k,power,d.normalized(),u.id[i],1);
 };
 if(u.swing[i]!=-INF){
  int k=a.target;
  if(clock<u.swing[i]){
   if(a.lunging&&melee_valid(i,k)&&u.swing[i]-clock>windup-lunge){
    Vec d=melee_point(k)-u.position[i],axis=d.normalized();
    if(u.facing[i].dot(axis)>=dot&&d.length()>u.radius[i]+melee_radius(k)-5.f&&
       !melee_screened(u.team[i],u.position[i],melee_point(k))){
     move(i,melee_point(k),speed,{},true);return;
    }
   }
   a.lunging=false;u.velocity[i]={};return;
  }
  if(giant){
   nearby(u.position[i],u.position[i],u.radius[i]+hand+projectile_margin,[&](int k){strike(k);});
   if(u.team[i]==1&&player_hp>0)strike(-2);
  }else strike(k);
  u.swing[i]=-INF;u.strike[i]=clock+recovery;a.lunging=false;u.velocity[i]={};return;
 }
 if(clock<u.strike[i]){u.velocity[i]={};return;}
 a.charge_recover=false;
 int k=alive(j)?j:u.team[i]==1&&player_hp>0?-2:-1;
 // Director reviews in batches; a killed target can be replaced immediately
 // by a local reachable enemy instead of waiting for the next director tick.
 if(!melee_valid(i,k)&&k!=-2&&(j>=0||a.target>=0)){
  float best=INF;
  nearby(u.position[i],u.position[i],210.f,[&](int other){
   if(!melee_valid(i,other))return;
   float gap=(u.position[other]-u.position[i]).length_squared();
   if(gap<best){best=gap;k=other;}
  });
 }
 if(!melee_valid(i,k)){release_melee_post(i);const float ready=a.charge_ready;a={};a.charge_ready=ready;u.velocity[i]={};return;}
 if(a.target!=k){release_melee_post(i);const float ready=a.charge_ready;a={};a.charge_ready=ready;a.target=k;
  // First long approach is cheap; expensive slot selection is staggered.
  a.review=clock+float(uint64_t(u.id[i])%8)*DT;
  Vec away=(u.position[i]-melee_point(k)).normalized();a.goal=melee_point(k)+away*(u.radius[i]+melee_radius(k)+hand*.5f);
  a.planned=melee_point(k);
 }
 Vec point=melee_point(k),off=point-u.position[i],axis=off.normalized();
 float distance=off.length(),reach=u.radius[i]+melee_radius(k)+hand;
 float flee=melee_motion(k).dot(axis);
 // An idle warrior spends its special before starting another basic attack.
 // Range is a maximum, not a band: close enemies are valid as well.
 if(warrior_charge(i)&&distance>.001f&&distance<=SWORD_CHARGE_TRIGGER&&clock>=a.charge_ready&&
    !melee_screened(u.team[i],u.position[i],point)&&sword_charge_travel(i,axis,SWORD_CHARGE_RANGE).length()>=std::max(1.f,distance-reach)){
  release_melee_post(i);a.cutoff=a.lunging=false;a.charge=1;a.charge_ready=clock+SWORD_CHARGE_COOLDOWN;a.charge_axis=axis;
  a.charge_origin=u.position[i];a.charge_left=SWORD_CHARGE_RANGE;a.charge_hits.clear();a.charge_player_hit=false;u.facing[i]=axis;
  u.swing[i]=clock+SWORD_CHARGE_WINDUP;u.velocity[i]={};return;
 }
 if(distance<=reach&&!melee_screened(u.team[i],u.position[i],point)){
  if(flee>=55.f){
   float closing=std::clamp(u.velocity[i].dot(axis),0.f,speed);
   if(clock<u.ready[i]||distance+flee*windup-closing*lunge>reach){
    release_melee_post(i);a.cutoff=false;
    move(i,point-axis*(u.radius[i]+melee_radius(k)-6.f),speed,{},true);return;
   }
   a.lunging=true;++melee_lunges;
  }else{a.lunging=false;u.velocity[i]={};}
  a.cutoff=false;
  if(a.reserved&&(a.goal-u.position[i]).length_squared()<=24.f*24.f&&(a.goal-point).length_squared()<=reach*reach)a.lease=clock+.55f;
  else release_melee_post(i);
  if(axis.length_squared()>0)u.facing[i]=axis;
  if(clock>=u.ready[i]){u.swing[i]=clock+windup;u.ready[i]=clock+interval/u.attack_rate[i];}
  return;
 }
 if(clock>=a.review)plan_melee(i,k,hand,reach,axis,flee);
 Vec goal=a.goal;const auto& o=orders[i];
 if(k!=-2&&o.route&&terrain_contact(u.position[i],goal-u.position[i],u.radius[i],nullptr,false)<=1.f)goal=o.waypoint;
 move(i,goal,speed,{},true);if(u.velocity[i].length_squared()>900)u.facing[i]=u.velocity[i].normalized();
}
inline void Core::plan_guards(){
 std::array<int,2> front{};
 for(int i=0;i<int(u.size());++i)if(alive(i)&&u.role[i]==Shield&&!ranged_actions[i].pursuit)++front[u.team[i]];
 for(int i=0;i<int(u.size());++i)if(alive(i)&&u.role[i]==Shield){
  int j=hunts_player(i)?-1:orders[i].target;bool target=alive(j),player=!target&&u.team[i]==1&&player_hp>0;
  Vec origin=u.position[i];shield_goals[i]=origin;
  if(!target&&!player)continue;
  Vec off=(target?u.position[j]:player_position)-origin;float gap=off.length();Vec forward=off.normalized();
  if(forward.length_squared()==0)continue;
  u.facing[i]=forward;
  if(ranged_actions[i].pursuit||(dynamic_pursuit&&local_player_aggro[i])){
   shield_goals[i]=origin+forward*std::clamp(gap-200.f,-100.f,105.f);
   continue;
  }
  int neighbor=-1;float neighbor_gap=135.f*135.f;
  // Same cell rectangle and reverse-insertion tie order as nearby().
  // The filtered grid avoids visiting unrelated archers/mages/infantry.
  const int x0=crowd_x(origin.x-135.f),x1=crowd_x(origin.x+135.f);
  const int y0=crowd_y(origin.y-135.f),y1=crowd_y(origin.y+135.f);
  for(int y=y0;y<=y1;++y)for(int x=x0;x<=x1;++x)
   for(int k=crowd_shield_heads[y*crowd_columns+x];k>=0;k=crowd_shield_next[k]){
    if(k==i||!alive(k)||u.team[k]!=u.team[i])continue;
    float previous_gap=(u.previous[k]-origin).length_squared();
    if(previous_gap<neighbor_gap){neighbor_gap=previous_gap;neighbor=k;}
   }
  float spacing=front[1-u.team[i]]>0?155.f:290.f;
  float advance=std::clamp(gap-spacing,0.f,105.f);
  Vec goal=origin+forward*advance;
  if(neighbor>=0&&std::abs(advance)<70.f){
   Vec side=forward.orthogonal();Vec d=u.previous[neighbor]-origin;
   // Align locally without imposing a fixed group or slot on any guard.
   float lateral=d.dot(side);float sign=lateral>0?-1.f:lateral<0?1.f:(u.id[i]<u.id[neighbor]?-1.f:1.f);
   goal=goal+side*std::clamp((lateral+sign*49.f)*.65f,-28.f,28.f);
  }
  shield_goals[i]=goal;
 }
}
inline void Core::execute_guard(int i){
 const auto& o=orders[i];Vec goal=shield_goals[i];
 const bool pursuing=ranged_actions[i].pursuit;
 int j=hunts_player(i)?-1:o.target;
 if(alive(j))u.facing[i]=(u.position[j]-u.position[i]).normalized();
 else if(u.team[i]==1&&player_hp>0)u.facing[i]=(player_position-u.position[i]).normalized();
 if(!(dynamic_pursuit&&local_player_aggro[i])&&o.route&&(detours.empty()||(recovery_enabled()&&clock<motion_recovery[i].until))&&
    line_blocked(u.position[i],goal,u.radius[i]))goal=o.waypoint;
 move(i,goal,(pursuing||hunts_player(i))&&(!dynamic_pursuit||pursuing||lone_player)?238.f:145.f);
}
inline void Core::clear_dynamic_pursuit(){
 for(int i:pressure_members){local_player_aggro[i]=0;ranged_actions[i].pursuit=false;player_aggro_until[i]=-INF;}
 pressure_members.clear();
}
inline void Core::sync_dynamic_pursuit(){
 using namespace PlayerPressure;
 if(!pursuit_enabled||player_hp<=0||lone_player||external_duel){clear_dynamic_pursuit();return;}
 // Reuse the existing spatial grid on the existing .25-second review.
 // No reserve, population quota, recruitment, or global threat tier.
 std::vector<int> next;next.reserve(pressure_members.size()+8);
 auto clear=[&](int i){local_player_aggro[i]=0;player_aggro_until[i]=-INF;};
 for(int i:pressure_members){
  if(!alive(i)){clear(i);continue;}
  const float gap=(u.position[i]-player_position).length_squared();
  if(gap>Notice*Notice){
   // Finish a committed shot only while its actual attack range still permits it.
   const bool ranged=u.role[i]==Archer||u.role[i]==Mage;
   if(local_player_aggro[i]&&ranged&&u.fire[i]!=-INF&&gap<=ranged_fire_reach(i)*ranged_fire_reach(i))
    next.push_back(i);
   else clear(i);
  }
 }
 nearby(player_position,player_position,Notice,[&](int i){
  if(!alive(i)||u.team[i]!=1||!local_role(u.role[i]))return;
  const Vec origin=u.position[i];const float gap_sq=(origin-player_position).length_squared();
  if(gap_sq>Notice*Notice)return;
  const bool was=local_player_aggro[i]!=0;
  const bool ranged=u.role[i]==Archer||u.role[i]==Mage;
  const float ray=ranged?ProjectileContact::bullet_radius:0.f;
  const bool visible=!line_blocked(origin,player_position,ray);
  const float gap=std::sqrt(gap_sq);
  const bool hit=clock<player_hit_until[i];
  // Close player is weighted as a greater threat, but a closer engaged ally
  // still wins. A recent direct hit can override distance, not a wall.
  const float ally_limit=gap<=Close?gap*.70f:gap+80.f;
  auto closer=[&](int k){
   return alive(k)&&u.team[k]==0&&u.role[k]!=Traveler&&u.role[k]!=BossProxy&&
    (u.position[k]-origin).length_squared()<ally_limit*ally_limit&&
    !line_blocked(origin,u.position[k],ray);
  };
  bool prefer=false;
  if(visible){
   if(hit)prefer=true;
   else if(!closer(orders[i].target))
    prefer=!nearby_any(origin,origin,ally_limit,closer);
  }
  // Do not retarget a committed windup. A briefly lost line of sight or
  // small distance change does not cause target oscillation.
  const bool keep=was&&(pressure_committed(i)||clock<player_aggro_until[i]);
  const bool choose=keep||(prefer&&(was||!pressure_committed(i)||!alive(orders[i].target)));
  if(!choose){clear(i);return;}
  if(!was){
   player_aggro_until[i]=clock+LocalHold;
   if(tactical_motion)firing_posts[i]={};
   if(!detours.empty())detours[i]={};
  }else if(prefer)player_aggro_until[i]=clock+LocalHold;
  local_player_aggro[i]=1;next.push_back(i);
 });
 pressure_members.swap(next);
}
inline void Core::sync_pursuit(){
 if(!pursuit_enabled||player_hp<=0){
  if(pursuit_last_total==0)return;
  pursuit_last_total=0;
  for(int i:teams[1])if(ranged_actions[i].pursuit){ranged_actions[i].pursuit=false;u.fire[i]=-INF;}
  return;
 }
 int total=0;for(int i:teams[1])if(alive(i))++total;
 if(total==pursuit_last_total)return;
 pursuit_last_total=total;
 std::array<std::vector<int>,4> available;
 for(int i:teams[1])if(u.role[i]>=Shield&&u.role[i]<=Cleric){
  if(alive(i))available[u.role[i]].push_back(i);
  else ranged_actions[i].pursuit=false;
 }
 constexpr int pattern[]={0,1,1,2,1,0,1,3,1,0,1,2,1,0,1,1,0,1,0,1,1,0,1,1,0,1,1,0,1,1};
 int wanted[4]={};
 if(pursuit_enabled&&player_hp>0)for(int n=0;n<total/2;++n)++wanted[pattern[n%30]];
 constexpr int reserve[]={10,12,2,2};
 for(int r=Shield;r<=Cleric;++r){
  auto& pool=available[r];int quota=std::min(wanted[r],std::max(0,int(pool.size())-reserve[r]));
  // Keep surviving assigned members, then fill evenly across the remaining roster.
  std::vector<int> candidates;
  auto set=[&](int i,bool on){auto& a=ranged_actions[i];if(a.pursuit!=on){a.pursuit=on;u.fire[i]=-INF;}};
  for(int i:pool)if(ranged_actions[i].pursuit&&quota>0)--quota;else{set(i,false);candidates.push_back(i);}
  for(int n=0;n<quota;++n){int seat=int((n+.5)*candidates.size()/quota);set(candidates[seat],true);}
 }
}
inline bool Core::rear_escape(int i){
 auto& a=ranged_actions[i];Vec origin=u.position[i];
 if(clock>=a.review){
  a.review=float(tick_+6)/60.f;Vec hazard{};float best=INF;
   a.imminent=false;
   auto& dodge=a.dodge;
   const bool archer=u.role[i]==Archer;
   float dodge_best=INF;
   if(archer){dodge.danger=false;dodge.unsafe=false;}
   auto inspect_dodge=[&](Vec p,Vec velocity,float contact){
    if(!archer)return;
    Vec off=origin-p;float distance=off.length();
    if(distance>ARCHER_DODGE_CLEAR||line_blocked(origin,p,0.f))return;
    dodge.unsafe=true;
    // A nearby but retreating enemy does not trigger an emergency jump.
    bool approaching=velocity.dot(off)>1.f;
    if(distance<=ARCHER_DODGE_DANGER&&(approaching||distance<=contact)&&distance<dodge_best){
     dodge_best=distance;dodge.hazard=p;dodge.danger=true;
    }
   };
   // Local projected melee pressure, independent of the director's selected target.
  nearby(origin,origin,230.f,[&](int k){
   if(!alive(k)||u.team[k]==u.team[i]||(!melee_role(k)&&u.role[k]!=Knight)||clock<u.stun[k])return;
    Vec start=u.position[k],step=u.velocity[k]*.30f,d=origin-start;
    if(archer&&(start-origin).length_squared()<=ARCHER_DODGE_CLEAR*ARCHER_DODGE_CLEAR&&!melee_screened(u.team[k],start,origin))
     inspect_dodge(start,u.velocity[k],u.radius[k]+u.radius[i]+(u.role[k]==Knight?45.f:u.role[k]==Giant?22.f:8.f));
   float t=step.length_squared()>0?std::clamp(d.dot(step)/step.length_squared(),0.f,1.f):0.f;
   Vec closest=start+step*t;float gap=(origin-closest).length_squared();
   float reach=u.radius[k]+u.radius[i]+(u.role[k]==Giant?22.f:u.role[k]==Knight?45.f:8.f)+46.f;
   if(gap>reach*reach||melee_screened(u.team[k],closest,origin))return;
   a.imminent=a.imminent||gap<=(reach-46.f)*(reach-46.f);
   if(gap<best){best=gap;hazard=closest;}
  });
   if(archer){
    if(u.team[i]==1&&player_hp>0&&!external_duel)
     inspect_dodge(player_position,player_motion,u.radius[i]+player_radius+12.f);
    if(dodge.unsafe)dodge.safe_since=0;
    else if(!dodge.armed){
     if(!dodge.safe_since)dodge.safe_since=tick_;
     if(tick_-dodge.safe_since>=ARCHER_DODGE_REARM)dodge.armed=true;
    }
   }
   if(std::isfinite(best)){
    bool reuse=a.escaping&&(a.hazard-hazard).length_squared()<=26.f*26.f&&
    (a.retreat-origin).length_squared()>18.f*18.f&&(a.retreat-hazard).length()>(origin-hazard).length()+8.f&&
    terrain_contact(origin,a.retreat-origin,u.radius[i],nullptr,false)>1.f;
   if(!reuse){
    Vec away=(origin-hazard).normalized();if(away.length_squared()==0)away=u.facing[i]*(-1.f);
    if(away.length_squared()==0)away={1,0};
    float start=(origin-hazard).length(),score=-INF;Vec goal=origin,post;bool escort=escort_post(i,post);
    auto edge=[&](Vec p){return std::min({p.x-low.x,high.x-p.x,p.y-low.y,high.y-p.y});};
    float edge_dist=edge(origin);bool near_edge=edge_dist<130.f;
    constexpr float angles[]={0,-.65f,.65f,-1.35f,1.35f,-1.85f,1.85f,-2.35f,2.35f,3.14159265f};
    for(int n=0;n<(near_edge?10:5);++n){
     float angle=angles[n];Vec candidate=origin+(away*std::cos(angle)+away.orthogonal()*std::sin(angle))*110.f;
     candidate={std::clamp(candidate.x,low.x+24,high.x-24),std::clamp(candidate.y,low.y+24,high.y-24)};
     float gain=(candidate-hazard).length()-start;
     if(gain<=1.f||terrain_contact(origin,candidate-origin,u.radius[i],nullptr,false)<=1.f)continue;
     bool unsafe=nearby_any(candidate,candidate,140.f,[&](int k){
      if(!alive(k)||u.team[k]==u.team[i]||(!melee_role(k)&&u.role[k]!=Knight)||clock<u.stun[k])return false;
      Vec off=u.position[k]-origin,travel=candidate-origin;
      float t=travel.length_squared()>0?std::clamp(off.dot(travel)/travel.length_squared(),0.f,1.f):0.f;
      float r=u.radius[k]+u.radius[i]+(u.role[k]==Knight?45.f:u.role[k]==Giant?22.f:8.f);
      return (u.position[k]-(origin+travel*t)).length_squared()<=r*r&&
         (candidate-u.position[k]).length_squared()<=(origin-u.position[k]).length_squared();
     });
     if(unsafe)continue;
     float value=gain+(near_edge?(std::min(130.f,edge(candidate))-edge_dist)*1.2f:0.f);
     if(escort)value-=(candidate-post).length()*.3f;
     if(melee_screened(1-u.team[i],hazard,candidate))value+=15.f;
     if(value>score){score=value;goal=candidate;}
    }
    a.retreat=goal;
   }
   a.hazard=hazard;a.safe_after=clock+.35f;
   if(!a.escaping)++rear_retreats;
   a.escaping=true;
  }else if(clock>=a.safe_after)a.escaping=false;
 }
 if(!a.escaping)return false;
 return true;
}
inline bool Core::dodge_path_safe(int i,Vec start,Vec end,bool landing){
 Vec step=end-start;
 const float radius=u.radius[i],margin=std::max(24.f,radius);
 if(end.x<low.x+margin||end.x>high.x-margin||end.y<low.y+margin||end.y>high.y-margin)return false;
 if(terrain_contact(start,step,radius,nullptr,false)<=1.f)return false;
 auto blocks=[&](Vec p,float r){
  // If already touching, allow an outward segment only.
  if((start-p).length_squared()<=r*r)return (start-p).dot(step)<=0.f;
  return ProjectileContact::circle(start,step,p,r)<=1.f;
 };
 if(u.team[i]==1&&player_hp>0&&!external_duel&&blocks(player_position,radius+player_radius))return false;
 return !nearby_any(start,end,radius+projectile_margin,[&](int k){
  if(k==i||!alive(k))return false;
  const float r=radius+u.radius[k];
  if(u.team[k]==u.team[i])return landing&&(end-u.position[k]).length_squared()<r*r;
  return blocks(u.position[k],r);
 });
}
inline bool Core::begin_archer_dodge(int i){
 auto& d=ranged_actions[i].dodge;
 if(d.phase||!d.armed||tick_<d.ready||!d.danger)return false;
 const Vec start=u.position[i];Vec away=(start-d.hazard).normalized();
 if(away.length_squared()==0)away=u.facing[i]*(-1.f);
 if(away.length_squared()==0)away={1,0};
 constexpr float cosines[]={1.f,.8660254f,.8660254f,.5f,.5f,0.f,0.f};
 constexpr float sines[]={0.f,.5f,-.5f,.8660254f,-.8660254f,1.f,-1.f};
 float best=-INF;Vec goal{};
 for(float distance:{160.f,120.f,80.f}){
  for(int n=0;n<7;++n){
   Vec candidate=start+(away*cosines[n]+away.orthogonal()*sines[n])*distance;
   float gain=(candidate-d.hazard).length()-(start-d.hazard).length();
   if(gain<40.f||!dodge_path_safe(i,start,candidate,true))continue;
   // Prefer rearward clearance; deterministic candidate order breaks ties.
   float score=gain;
   if(score>best){best=score;goal=candidate;}
  }
  if(best>-INF)break;
 }
 if(best==-INF)return false;
 d.phase=1;d.until=tick_+ARCHER_DODGE_PREP;d.ready=tick_+ARCHER_DODGE_COOLDOWN;
 d.armed=false;d.safe_since=0;d.end=goal;d.axis=(goal-start).normalized();
 u.fire[i]=-INF;u.flash[i]=-INF;u.velocity[i]={};u.facing[i]=away*(-1.f);
 return true;
}
inline bool Core::advance_archer_dodge(int i){
 auto& d=ranged_actions[i].dodge;
 if(!d.phase)return false;
 u.fire[i]=-INF;u.velocity[i]={};
 if(d.phase==3){
  if(tick_<d.until)return true;
  d.phase=0;return false;
 }
 if(d.phase==1){
  if(tick_<d.until)return true;
  if(!dodge_path_safe(i,u.position[i],d.end,true)){cancel_archer_dodge(i);return true;}
  d.phase=2;d.travel_end=tick_+12;
 }
 const Vec start=u.position[i],off=d.end-start;
 const float speed=clock<arcane_slow_until[i]?ARCHER_DODGE_SPEED*.85f:ARCHER_DODGE_SPEED;
 const Vec step=off.limit(speed*DT);
 if(step.length_squared()<.0001f||!dodge_path_safe(i,start,start+step,off.length_squared()<=step.length_squared()+.001f)){
  cancel_archer_dodge(i);return true;
 }
 u.position[i]=start+step;u.velocity[i]=step/DT;
 if(off.length()<=speed*DT+.001f||tick_+1>=d.travel_end){
  d.phase=3;d.until=tick_+ARCHER_DODGE_RECOVER+1;
 }
 return true;
}
inline void Core::execute_ranged(int i){
 const bool tracker=u.specialty[i]==Specialty::Tracker,weaver=u.specialty[i]==Specialty::Weaver;
 const auto& o=orders[i];auto& a=ranged_actions[i];
 int j=o.target;
  const bool mage=u.role[i]==Mage;
  if(!mage&&advance_archer_dodge(i))return;
  const bool mage_new=mage&&mage_projectiles;
 if(mage_new&&u.fire[i]==-INF){a.mage_waves=0;a.mage_cast=false;a.mage_locked=false;}
 if(mage_new&&a.mage_cast&&u.fire[i]!=-INF&&(a.mage_locked||clock>=u.fire[i]-.25f)){
  if(!a.mage_locked){
   a.mage_axis=(u.aim[i]-u.position[i]).normalized();
   if(a.mage_axis.length_squared()==0){u.fire[i]=-INF;return;}
   a.mage_origin=ranged_muzzle(u.position[i],u.aim[i],true);
   a.mage_locked=true;
  }
  u.velocity[i]={};u.facing[i]=a.mage_axis;
  if(clock<u.fire[i])return;
  const float power=attack_power(i,1.f,1.f,-1);
  for(int k=0;k<5;++k){
   const Vec direction=mage_barrage_direction(a.mage_axis,k);
   if(external_duel){++event_counts[DuelShot];events.push_back({tick_,DuelShot,u.id[i],u.undead[i]?32:31,power,a.mage_origin,direction*565.f,1.6f});}
   else{Bullet b{a.mage_origin,a.mage_origin,direction*565.f,power,1.6f,u.team[i],u.role[i],u.id[i]};b.mage_kind=2;b.mage_undead=u.undead[i];bullets.push_back(b);}
  }
  if(a.mage_waves==0){a.mage_waves=weaver?2:3;a.mage_cooldown_span=weaver?6.f:10.f;a.mage_ready=clock+a.mage_cooldown_span;}
  --a.mage_waves;u.flash[i]=clock+.12f;u.ready[i]=clock+2.4f/u.attack_rate[i];
  if(a.pursuit||(dynamic_pursuit&&local_player_aggro[i]))++pursuit_shots;
  ++event_counts[Shot];events.push_back({tick_,Shot,u.id[i],0,0,a.mage_origin});
  u.fire[i]=a.mage_waves>0?clock+(weaver?.38f:.20f):-INF;return;
 }
 const bool hunting=hunts_player(i);
 const bool active_hunter=dynamic_pursuit&&local_player_aggro[i]&&hunting;
 const float pursuit_move_speed=dynamic_pursuit&&!a.pursuit&&!lone_player?145.f:238.f;
 if(hunting){j=-1;u.target[i]=-1;}
 const bool target=alive(j),player=!target&&u.team[i]==1&&player_hp>0;
  const bool dodge_review=clock>=a.review;
  const bool escaping=rear_escape(i);
  if(!mage&&dodge_review&&begin_archer_dodge(i))return;
  if(escaping){
  const bool keep_aim=!a.imminent&&(active_hunter||(u.fire[i]!=-INF&&!hunting&&!a.pursuit));
  move(i,a.retreat,(hunting?pursuit_move_speed:145.f)*(keep_aim&&!active_hunter?.70f:1.f));
  if(!keep_aim){u.fire[i]=-INF;return;}
 }
 if(!target&&!player){u.fire[i]=-INF;u.velocity[i]={};return;}
 Vec point=target?u.position[j]:player_position;
 Vec off=point-u.position[i];float gap=off.length();
 const bool barrage=mage_new&&(u.fire[i]==-INF?clock>=a.mage_ready:a.mage_cast);
 const float speed=barrage?565.f:ranged_speed(i),life=barrage?1.6f:ranged_life(i),windup=barrage?.80f:mage?.60f:tracker?.50f:.32f;
 const float reach=ranged_fire_reach(i);
 auto travel=[&](Vec goal){
  // Main-force routes point toward soldiers, not the pursuing unit's player target.
  if(!active_hunter&&o.route&&line_blocked(u.position[i],goal,u.radius[i]))goal=o.waypoint;
  move(i,goal,hunting?pursuit_move_speed:145.f);
 };
 // Current IndividualCombat advances movement before mobile fire.
 // Independent pursuit keeps moving while a shot is prepared.
 if(!escaping&&target&&gap<112.f&&(melee_role(j)||u.role[j]==Knight)){travel(u.position[i]-off.normalized()*180.f);u.fire[i]=-INF;return;}
 if(!escaping){
  if(active_hunter){
   // Keep moving during the normal attack cooldown/windup until close enough.
   // This is a movement goal, not a change to attack range or movement speed.
   constexpr float preferred=420.f;
   if(line_blocked(u.position[i],point,ProjectileContact::bullet_radius))seek_firing_post_at(i,point,off.normalized(),pursuit_move_speed);
   else if(gap>preferred+20.f||gap<270.f)travel(u.position[i]+off.normalized()*std::clamp(gap-preferred,-105.f,105.f));
   else u.velocity[i]={};
  }else if(hunting&&(gap>reach*.90f||gap<270.f))
   travel(u.position[i]+off.normalized()*std::clamp(gap-reach*.66f,-105.f,105.f));
  else if(gap>reach)travel(point-off.normalized()*(reach*.66f));
  else if(line_blocked(u.position[i],point,ProjectileContact::bullet_radius)){
   if(target)seek_firing_post(i,j,off.normalized());else travel(point-off.normalized()*(reach*.66f));
  }else if(tracker&&gap>210.f&&clock<u.ready[i]){
   // Alternate flanks between shots, using the ordinary swept movement path.
   const float side=((u.formation[i]+int(u.ready[i]/2.f))&1)?1.f:-1.f;
   travel(u.position[i]+off.normalized().orthogonal()*(side*82.f));
  }else if(weaver&&gap<310.f&&u.fire[i]==-INF){
   travel(u.position[i]-off.normalized()*90.f);
  }else u.velocity[i]={};
 }
 off=point-u.position[i];gap=off.length();u.facing[i]=off.normalized();
 // A ready barrage does not wait for the ordinary shot cooldown.
 // The existing committed cast, retreat and line-of-fire checks still apply.
 if((clock<u.ready[i]&&!barrage&&!(mage_new&&a.mage_waves>0))||gap>reach||gap<=.001f){u.fire[i]=-INF;return;}
 // SoldierFire.advance_mobile recomputes the ray every tick, including release.
 // Only the player is led; an invalid intercept falls back to current position.
 Vec aim=point,predicted;
 float delay=u.fire[i]==-INF?windup:std::max(0.f,u.fire[i]-clock);
 if(player&&intercept(u.position[i],point,player_motion,speed,delay,life,predicted)&&
    (predicted-u.position[i]).length_squared()<=reach*reach&&
    !line_blocked(u.position[i],predicted,ProjectileContact::bullet_radius))aim=predicted;
 if(line_blocked(u.position[i],aim,ProjectileContact::bullet_radius)){u.fire[i]=-INF;return;}
 Vec axis=(aim-u.position[i]).normalized();if(axis.length_squared()==0){u.fire[i]=-INF;return;}
 u.aim[i]=aim;u.facing[i]=axis;
 if(u.fire[i]==-INF){a.mage_cast=barrage;u.fire[i]=clock+windup;return;}
 if(clock<u.fire[i]||barrage)return;
 Vec origin=ranged_muzzle(u.position[i],aim,mage);
  const float power=mage&&!barrage?attack_power(i,2.f,1.f):attack_power(i,1.f,1.f,-1);
  const float flight_life=mage?life:INF; // arrows end at collision or field exit, never range timeout
  auto emit=[&](Vec direction){
   if(external_duel){
    ++event_counts[DuelShot];events.push_back({tick_,DuelShot,u.id[i],mage_new?(u.undead[i]?32:31):0,power,origin,direction*speed,flight_life});
   }else{
    Bullet b{origin,origin,direction*speed,power,flight_life,u.team[i],u.role[i],u.id[i]};
    b.mage_kind=mage_new?(barrage?2:1):0;b.mage_undead=u.undead[i];
    bullets.push_back(b);
   }
  };
  // Locked barrages return above. Trackers use the middle three preview rays.
  if(tracker){for(int k=1;k<=3;++k)emit(mage_barrage_direction(axis,k));}
  else emit(axis);
 u.flash[i]=clock+.12f;u.ready[i]=clock+(mage?2.4f:tracker?2.f:1.35f)/u.attack_rate[i];
 if(a.pursuit||active_hunter)++pursuit_shots;
 if(target)event(Shot,u.id[i],j,0,origin);
 else{++event_counts[Shot];events.push_back({tick_,Shot,u.id[i],0,0,origin});}
 u.fire[i]=-INF;
}
inline void Core::player_weapon(const Command& c){
 Vec axis=c.direction.normalized();
 if(c.id==5||c.id==6){
  const Vec cursor=c.direction;
  axis=(cursor-c.origin).normalized();
  int target=arcane_cast_target(c);
  if(target>=0)axis=(u.position[target]-c.origin).normalized();
  if(axis.length_squared()==0)axis={1,0};
  const float life=c.life; // Primary guided projectiles retain the current map-sized safety budget.
  Bullet b{c.origin,c.origin,axis*c.speed,c.amount,life,0,Archer,0};
  b.shell_rank=c.id==6?int(c.width):0;
  b.target=target;b.retarget=target>=0;b.view_min=c.view_min;b.view_max=c.view_max;b.sigil=c.sigil;b.relay_power=c.relay_power;
  bullets.push_back(b);return;
 }
 if(axis.length_squared()==0)return;
 if(c.id==1||c.id==3){bullets.push_back({c.origin,c.origin,axis*c.speed,c.amount,c.life,0,c.id==3?8:Archer,0});return;}
 const float reach=c.speed,width=c.width;Vec end=c.origin+axis*reach;
 if(c.id==0||c.id==4){
  std::vector<int> hit;
  const auto beam=[&](Vec origin){
   const Vec travel=axis*reach,tip=origin+travel;
   const float wall=terrain_combat?terrain_contact(origin,travel,width,nullptr,false):INF;
   const float obstacle=wall;
   float stop=std::min(1.f,obstacle);
   struct Contact {float time;int unit;bool shield;};
   std::vector<Contact> contacts;
   nearby(origin,tip,width+projectile_margin,[&](int k){
    if(!alive(k)||u.team[k]!=1)return;
    const float body=ProjectileContact::circle(origin,travel,u.position[k],width+u.radius[k]);
    const float shield=u.role[k]==Shield?ProjectileContact::shield(origin,tip,u.position[k],u.facing[k]):INF;
    const float time=std::min(body,shield);
    if(time<=1.f&&time<obstacle)contacts.push_back({time,k,shield<obstacle});
   });
   std::sort(contacts.begin(),contacts.end(),[](const Contact& a,const Contact& b){
    return a.time==b.time?a.unit<b.unit:a.time<b.time;
   });
   int tier=0;
   for(const auto& contact:contacts){
    if(std::find(hit.begin(),hit.end(),contact.unit)==hit.end()){
     queue_unit_damage(contact.unit,c.amount,axis,0);
     hit.push_back(contact.unit);
     ++tier;
    }
    if(contact.shield||tier>=int(c.life)){stop=contact.time;break;}
   }
   traces.push_back({origin,origin+travel*stop,clock+.13f,width,0});
  };
  if(c.id==4){
   const Vec side=axis.orthogonal()*18.f;
   beam(c.origin-side);beam(c.origin+side);
  }else beam(c.origin);
 }else if(c.id==2){
  nearby(c.origin,c.origin,reach+projectile_margin,[&](int k){
   if(!alive(k)||u.team[k]!=1)return;
   Vec off=u.position[k]-c.origin;float dist=off.length();
   if(dist>reach+u.radius[k])return;
   const Vec side=axis.orthogonal();
   const float angle=std::clamp(std::atan2(off.dot(side),off.dot(axis)),-width,width);
   const Vec direction=axis*std::cos(angle)+side*std::sin(angle),travel=direction*reach;
   const float contact=ProjectileContact::circle(c.origin,travel,u.position[k],u.radius[k]);
   if(contact>1.f||(terrain_combat&&terrain_contact(c.origin,travel,0.f,nullptr,false)<=contact))return;
   queue_unit_damage(k,c.amount,direction,0);
  });
  traces.push_back({c.origin,end,clock+.18f,width,2});
 }
}
inline bool Core::select_knight_followup(int i){
 auto& a=knights[i];const Vec at=u.position[i];const float radius=u.radius[i];
 auto valid=[&](int k){return alive(k)&&u.team[k]!=u.team[i]&&u.role[k]!=Traveler;};
 auto direct=[&](Vec point){
  Vec off=point-at;
  if(off.length_squared()<=.0001f||line_blocked(at,point,0.f))return false;
  const Vec end=at+off.normalized()*20.f;
  return end.x>=low.x+24&&end.x<=high.x-24&&end.y>=low.y+24&&end.y<=high.y-24&&
    terrain_contact(at,end-at,radius)>1.f;
 };
 auto set=[&](int k,Vec point,bool route){
  a.combo_target=k;a.combo_route=route;a.combo_goal=point;
  a.axis=(point-at).normalized();u.facing[i]=a.axis;
  a.combo_left=route?std::min(360.f,(point-at).length()):360.f;
 };
 int next=-1;float best=KNIGHT_FOLLOW_RANGE*KNIGHT_FOLLOW_RANGE;
 nearby(at,at,KNIGHT_FOLLOW_RANGE,[&](int k){
  if(!valid(k))return;
  float d=(u.position[k]-at).length_squared();
  if(d>best||(d==best&&next>=0&&k>next)||!direct(u.position[k]))return;
  best=d;next=k;
 });
 if(next>=0){set(next,u.position[next],false);return true;}
 // The director already computed a map-wide reachable enemy field.
 // Read it at the actual post-charge location, not the old windup order.
 int cell=director_index(at);const auto& field=fields[u.team[i]][Enemy];
 if(recovery_enabled()&&!terrain.empty())cell=attach_director(i);
 int field_target=cell>=0&&size_t(cell)<field.target.size()?field.target[cell]:-1;
 const auto& order=orders[i];
 for(int k:{field_target,order.target,a.combo_target}){
  if(valid(k)&&direct(u.position[k])){set(k,u.position[k],false);return true;}
 }
 if(u.team[i]==1&&lone_player&&player_hp>0&&direct(player_position)){
  set(-1,player_position,false);return true;
 }
 auto route=[&](int k,Vec point){
  if(!valid(k)||(point-at).length_squared()<16.f*16.f)return false;
  Vec step=(point-at).limit(360.f),end=at+step;
  if(end.x<low.x+24||end.x>high.x-24||end.y<low.y+24||end.y>high.y-24||
     !safe_director_link(at,end,radius))return false;
  set(k,end,true);return true;
 };
 if(valid(field_target)&&cell>=0&&size_t(cell)<field.next.size()){
  int hop=field.next[cell];
  if(hop>=0&&hop!=cell&&route(field_target,director_center(hop)))return true;
  if(route(field_target,director_center(cell)))return true;
 }
 if(order.route&&route(order.target,order.waypoint))return true;
 // A field target can be stale, blocked, or absent on the current cell.
 // Rare fallback: scan opposing roster ONCE, independent of distance.
 int remote=-1;float remote_dist=INF;
 for(int k:teams[1-u.team[i]])if(valid(k)){
  float d=(u.position[k]-at).length_squared();
  if(d>.0001f&&(d<remote_dist||(d==remote_dist&&k<remote))){remote=k;remote_dist=d;}
 }
 const bool player=remote<0&&u.team[i]==1&&lone_player&&player_hp>0;
 if(remote<0&&!player)return false;
 const Vec goal=player?player_position:u.position[remote];
 if(direct(goal)){set(remote,goal,false);return true;}
 // A wall beyond this leg does not invalidate the target. Search
 // safe partial progress toward it, including diagonal alternatives.
 const Vec axis=(goal-at).normalized();
 if(axis.length_squared()<.0001f)return false;
 Vec best_end{};float best_gain=0.f;
 constexpr float cs[]={1.f,.8660254f,.8660254f,.5f,.5f};
 constexpr float sn[]={0.f,.5f,-.5f,.8660254f,-.8660254f};
 for(int n=0;n<5;++n){
  Vec dir=axis*cs[n]+axis.orthogonal()*sn[n],step=dir*360.f;
  Vec end=at+step;end={std::clamp(end.x,low.x+24,high.x-24),std::clamp(end.y,low.y+24,high.y-24)};
  step=end-at;
  float wall=terrain_contact(at,step,radius);
  step=step*std::max(0.f,std::min(1.f,wall-.01f));
  end=at+step;
  float gain=(goal-at).length()-(goal-end).length();
  if(step.length_squared()<16.f*16.f||gain<=best_gain||!safe_director_link(at,end,radius))continue;
  best_gain=gain;best_end=end;
 }
 if(best_gain>0){set(remote,best_end,true);return true;}
 return false;
}
inline void Core::execute_knight(int i,int j){
 auto& a=knights[i];
 if(a.mode==8){u.velocity[i]={};if(tick_<a.combo_until)return;a.mode=0;a.combo_count=a.completed=0;a.combo_until=0;u.strike[i]=-INF;}
 if(a.mode==9){
  if(tick_>=a.retry_until){a.combo_reason=8;abort_knight_route(i);return;}
  if(tick_>=a.repath_at){
   a.repath_at=tick_+KNIGHT_REPATH;
   if(!knight_enemy_exists(i)){a.combo_reason=6;abort_knight_route(i);return;}
   if(select_knight_followup(i)){
    a.mode=2;a.combo_until=tick_+KNIGHT_NEXT_PREP;
    u.swing[i]=float(a.combo_until)*DT;u.strike[i]=-INF;u.velocity[i]={};return;
   }
  }
  const auto& o=orders[i];int k=alive(o.target)?o.target:a.combo_target;
  if(alive(k)&&u.team[k]!=u.team[i]){
   Vec goal=o.route?o.waypoint:u.position[k];move(i,goal,220.f);
  }else if(u.team[i]==1&&lone_player&&player_hp>0)move(i,player_position,220.f);
  else u.velocity[i]={};
  return;
 }
 if(a.mode==2&&a.retry_until&&tick_>=a.retry_until){a.combo_reason=8;abort_knight_route(i);return;}
 if(a.mode==2)j=a.combo_target;
 if(a.mode==0&&clock>=u.strike[i]&&clock>=u.ready[i]&&clock>=u.plan[i]){
  u.plan[i]=clock+.10f;
  int best=-1;float nearest=INF;
  nearby(u.position[i],u.position[i],95.f+projectile_margin,[&](int k){
   if(!alive(k)||u.team[k]==u.team[i])return;
   Vec d=u.position[k]-u.position[i];float gap=d.length();
   if(gap>u.radius[i]+u.radius[k]+45.f||line_blocked(u.position[i],u.position[k],0))return;
   if(gap<nearest||(gap==nearest&&k<best)){nearest=gap;best=k;}
  });
  if(best>=0){j=best;orders[i].target=j;u.target[i]=j;}
 }
 // Knights stay with the main force. Only a truly lone player is a fallback target.
 const bool soldier_target=alive(j)&&u.team[j]!=u.team[i];
 const bool player_target=!soldier_target&&u.team[i]==1&&lone_player&&player_hp>0&&(a.mode!=2||a.combo_target<0);
 const bool target=soldier_target||player_target;
 const float target_radius=player_target?player_radius:(soldier_target?u.radius[j]:0.f);
 Vec point=player_target?player_position:(soldier_target?u.position[j]:u.position[i]),off=point-u.position[i];
 float gap=off.length();
 bool shield_stop=false;
 auto hit=[&](Vec start,Vec end,float width,float power){
  Vec step=end-start;std::vector<std::pair<float,int>> contacts;
  nearby(start,end,width+projectile_margin,[&](int k){
   if(!alive(k)||u.team[k]==u.team[i]||std::find(a.hits.begin(),a.hits.end(),k)!=a.hits.end())return;
   float t=ProjectileContact::circle(start,step,u.position[k],width+u.radius[k]);
   if(t<=1&&!line_blocked(start,u.position[k],0))contacts.emplace_back(t,k);
  });
  std::sort(contacts.begin(),contacts.end());
  float stop=1.f;
  for(auto [t,k]:contacts){if(t>stop)break;Vec dir=(u.position[k]-start).normalized();if(dir.length_squared()==0)dir=a.axis;
   a.hits.push_back(k);
    float dealt=power;
    if(a.mode==4){if(std::find(a.combo_hits.begin(),a.combo_hits.end(),k)!=a.combo_hits.end())dealt*=.5f;else a.combo_hits.push_back(k);}
    damage(k,dealt,dir,u.id[i],1);
   if(u.role[k]==Shield&&u.facing[k].dot(dir*(-1))>.58f){stop=t;shield_stop=true;}
  }
  if(!a.player_hit&&u.team[i]==1&&player_hp>0){
   float t=ProjectileContact::circle(start,step,player_position,width+player_radius);
   if(t<=stop&&!line_blocked(start,player_position,0)){a.player_hit=true;float dealt=power;if(a.mode==4){if(a.combo_player_hit)dealt*=.5f;a.combo_player_hit=true;}hurt_player(dealt,u.id[i],player_position,(player_position-start).normalized(),true);}
  }
  return stop;
 };
 if(a.mode==1||a.mode==2){
  u.velocity[i]={};
  if(a.mode==2){
    // The first 9 ticks of follow-up windup are braking. The final 9
    // ticks are locked, matching the existing telegraph.
    const bool track=tick_+KNIGHT_LOCK<a.combo_until&&(a.combo_count==0||tick_+18>=a.combo_until);
if(track){
      if(!target||(a.combo_route&&!safe_director_link(u.position[i],a.combo_goal,u.radius[i]))){
       if(!select_knight_followup(i)){seek_knight_combo(i,5);return;}
      }else if(!a.combo_route&&gap>.01f){
       if(line_blocked(u.position[i],point,0.f)){
        if(!select_knight_followup(i)){seek_knight_combo(i,5);return;}
       }else{a.axis=off.normalized();u.facing[i]=a.axis;}
      }
     }
     if(tick_<a.combo_until)return;
     // A locked direction remains committed even if its target dies.
     if(a.axis.length_squared()<.0001f){seek_knight_combo(i,5);return;}
   }
  if(a.mode==1&&clock<u.swing[i]-.10f&&target&&gap>40.f+target_radius&&gap<=145.f+target_radius){
   Vec axis=off.normalized(),step=axis*std::min(180.f*DT,gap-40.f-target_radius);
   if(terrain_contact(u.position[i],step,u.radius[i])>1.f){
    u.position[i]=u.position[i]+step;u.velocity[i]=step/DT;a.axis=axis;u.facing[i]=axis;
   }
  }
if(a.mode==1&&clock<u.swing[i])return;
  if(a.mode==1){
   bool victim=player_target&&gap<=95.f+player_radius&&!line_blocked(u.position[i],player_position,0);
   nearby(u.position[i],u.position[i],95.f+projectile_margin,[&](int k){
    if(alive(k)&&u.team[k]!=u.team[i]&&(u.position[k]-u.position[i]).length_squared()<=std::pow(95.f+u.radius[k],2)&&!line_blocked(u.position[i],u.position[k],0))victim=true;
   });
   if(!victim){a.mode=0;u.swing[i]=-INF;return;}
  }
  a.origin=u.position[i];a.hits.clear();a.player_hit=false;
  if(a.mode==1){a.mode=3;a.until=clock+.28f;}
  else{a.mode=4;a.combo_count=a.completed+1;a.leg_distance=0;a.combo_until=tick_+KNIGHT_TRAVEL;a.until=float(a.combo_until)*DT;}
  u.swing[i]=-INF;u.strike[i]=a.until;
 }
 if(a.mode==3){
  // Sweep a radial blade over the active window; each victim hit once.
  float phase=std::clamp(1.f-(a.until-clock)/.28f,0.f,1.f);
  float prev=std::max(0.f,phase-DT/.28f);
  for(int n=0;n<=5;++n){float angle=(prev+(phase-prev)*n/5.f)*6.2831853f;
   Vec axis=a.axis*std::cos(angle)+a.axis.orthogonal()*std::sin(angle);
   Vec travel=axis*95.f;float wall=terrain_contact(a.origin,travel,2.f,nullptr,false);
   if(wall>11.f/95.f)hit(a.origin+axis*11.f,a.origin+travel*std::min(1.f,wall),2.f,attack_power(i,7.f,3.f));
  }
  if(clock>=a.until){a.mode=0;u.strike[i]=clock+.20f;u.ready[i]=clock+.20f;}
  return;
 }
 if(a.mode==4){
  Vec start=u.position[i],step=a.axis*std::min(a.combo_left,KNIGHT_COMBO_SPEED*DT);
   const float intended=step.length();
  Vec end=start+step;end={std::clamp(end.x,low.x+24,high.x-24),std::clamp(end.y,low.y+24,high.y-24)};
  step=end-start;float wall=terrain_contact(start,step,u.radius[i]);
  step=step*std::max(0.f,std::min(1.f,wall-.005f));
  if(step.length_squared()<.0001f){end_knight_leg(i,2);return;}
  float stop=hit(start,start+step,35.f,attack_power(i,10.f,5.f));u.position[i]=start+step*stop;u.velocity[i]=(u.position[i]-start)/DT;
   const float traveled=(u.position[i]-start).length();a.leg_distance+=traveled;a.combo_left=std::max(0.f,a.combo_left-traveled);
    const bool boundary=step.length()+.01f<intended&&wall>1.f;
    if(wall<=1.f||shield_stop||stop<1.f||boundary){end_knight_leg(i,shield_stop?3:2);return;}
    if(tick_+1>=a.combo_until||a.combo_left<.01f){end_knight_leg(i,1);return;}
  return;
 }
 if(clock<u.strike[i])return;
 if(!target){a.dash_left=0;u.velocity[i]={};return;}
 Vec axis=off.normalized();u.facing[i]=axis;
 float reach=u.radius[i]+target_radius+45.f;
 if(!line_blocked(u.position[i],point,0)){
  // Thrust takes priority at any valid distance, including melee range.
  // Never interrupt a running attack or its recovery (handled above).
  const bool lancer=u.specialty[i]==Specialty::Lancer;
  if(gap>(lancer?reach:.001f)&&gap<=(lancer?355.f:300.f)&&clock>=a.thrust_ready&&terrain_contact(u.position[i],axis*std::min(20.f,gap),u.radius[i])>1.f){
   if(a.dash_left>0){a.dash_left=0;a.dash_ready=clock+.8f;}
   a.mode=2;a.combo_count=a.completed=0;a.combo_reason=0;a.retry_until=a.repath_at=0;a.leg_distance=0;a.combo_target=player_target?-1:j;a.combo_route=false;a.combo_goal=point;a.combo_left=360.f;
    a.combo_hits.clear();a.combo_player_hit=false;a.combo_until=tick_+KNIGHT_FIRST_PREP;
    a.thrust_ready=float(tick_+(lancer?420:KNIGHT_COOLDOWN))*DT;
    a.axis=axis;u.swing[i]=float(a.combo_until)*DT;u.velocity[i]={};return;
  }
  if(clock>=u.ready[i]&&gap<=reach){if(a.dash_left>0){a.dash_left=0;a.dash_ready=clock+.8f;}a.mode=1;a.axis=axis;u.swing[i]=clock+.40f;u.velocity[i]={};return;}
 }
 Vec goal=player_target?point-axis*(reach-3.f):melee_post(i,j,reach,axis);
 const auto& o=orders[i];
 const bool direct=!line_blocked(u.position[i],goal,u.radius[i]);
 if(!player_target&&o.route&&!direct)goal=o.waypoint;
 float distance=(goal-u.position[i]).length();
 // A dash must end in engagement range, never just shorten a long route.
 if(direct&&distance<=180.f&&distance>.1f&&(goal-point).length()<=reach&&
    (a.dash_left>0||clock>=a.dash_ready)){
  if(a.dash_left<=0){a.dash_left=180.f;a.dash_origin=u.position[i];}
  Vec step=(goal-u.position[i]).limit(std::min(a.dash_left,1000.f*DT));
  bool blocked=false;
  nearby(u.position[i],u.position[i]+step,53.f+projectile_margin,[&](int k){
   if(k!=j&&alive(k)&&u.team[k]!=u.team[i]&&u.role[k]==Shield&&ProjectileContact::circle(u.position[i],step,u.position[k],53.f)<=1)blocked=true;
  });
  if(!blocked&&terrain_contact(u.position[i],step,u.radius[i])>1.f){
   u.position[i]=u.position[i]+step;u.velocity[i]=step/DT;a.dash_left-=step.length();
   if(a.dash_left<=.01f||distance<=step.length()+.01f){a.dash_left=0;a.dash_ready=clock+.8f;}
   return;
  }
 }
 if(a.dash_left>0){a.dash_left=0;a.dash_ready=clock+.8f;}
 move(i,goal,220.f);
}
}
