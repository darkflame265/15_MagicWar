#pragma once
// Presentation only. Uses authoritative snapshot clocks and the same painted
// atlas transform as the body. No AI calls, target search or simulation state.
#include "independent_battle_core.hpp"
#include "troop_pose_kernel.hpp"
#include "render_work_meter.hpp"
#include "aa_stroke_batch.hpp"
#include <godot_cpp/classes/rendering_server.hpp>
#include <godot_cpp/variant/packed_color_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>

namespace CampaignUnitFx {
using namespace godot;
using V=Vector2;
constexpr float PI=3.14159265358979323846f,TAU=2*PI;
struct Counts {int cooldowns=0,beams=0,priest=0,mage=0,status=0,heal_bursts=0,giant_walk=0,giant_sweep=0,dash_ghosts=0,fall_dust=0,rise_fx=0,health_bars=0,protected_marks=0,danger_bars=0;};
inline Color rgb(int r,int g,int b,float a=1){return Color(r/255.f,g/255.f,b/255.f,a);}
inline Color alpha(Color c,float a){c.a=a;return c;}
inline V v(IndependentBattle::Vec p){return V(p.x,p.y);}
inline float clamp01(float x){return std::clamp(x,0.f,1.f);}
inline V axis(float a){return V(std::cos(a),std::sin(a));}
// Fixed-size exact geometry cache. The key uses the bit patterns of every
// geometric input; no angle/position/time quantization, no gameplay state.
// Each draw still submits identical vertex order, colors and antialiasing.
struct ArcEntry {
 std::array<uint32_t,5> key{};
 std::array<V,64> offsets{};
 bool valid=false;
};
inline thread_local std::array<ArcEntry,128> arc_cache{};
inline thread_local bool fast_arcs=false;
// Fixed angular bases, not the rejected general hashed arc cache.
// Every direction uses exactly the reference angle expression.
inline thread_local bool fast_geometry=false;
inline thread_local uint64_t basis_vertices=0,computed_vertices=0,stun_axis_builds=0,stun_axis_reuses=0,path_array_reuses=0;
inline thread_local bool stun_valid=false;
inline thread_local float stun_turn=0;
inline thread_local std::array<V,2> stun_axes;
inline thread_local godot::Array* geometry_trace=nullptr;
inline thread_local AaStroke::Batch* stroke_collector=nullptr;
inline thread_local bool batch_live_circles=true,batch_cast_sigils=true,batch_air_runs=true,batch_air_circle_stroke=true;
inline thread_local uint64_t air_circle_stroke_batches=0;
inline void emit_circle_run(RenderWork::Server* rs,RID id,std::vector<AaCircle::Entry> entries){
 if(batch_live_circles)rs->canvas_item_add_circle_run(id,std::move(entries));
 else for(const auto& e:entries)rs->canvas_item_add_circle(id,e.point,e.radius,e.ink,true);
}
template<int N> inline std::array<V,N> directions(float start,float end){
 std::array<V,N> out;for(int i=0;i<N;++i)out[i]=axis(start+(end-start)*float(i)/float(N-1));return out;
}
template<int N> inline const V* circle_basis(){
 static const auto data=directions<N>(0,TAU);return data.data();
}
inline const V* fixed_basis(float start,float end,int n){
 if(start==0&&end==TAU){
  switch(n){case 14:return circle_basis<14>();case 18:return circle_basis<18>();case 20:return circle_basis<20>();case 22:return circle_basis<22>();case 24:return circle_basis<24>();case 32:return circle_basis<32>();}
 }else if(n==15){
  if(start==PI*.16f&&end==PI*.84f){static const auto a=directions<15>(PI*.16f,PI*.84f);return a.data();}
  if(start==.15f&&end==PI-.15f){static const auto a=directions<15>(.15f,PI-.15f);return a.data();}
 }
 return nullptr;
}
inline void emit_path(RenderWork::Server* rs,RID id,const PackedVector2Array& points,const PackedColorArray& colors,float width){
 if(geometry_trace){godot::Array row;row.append(id);row.append(points);row.append(colors);row.append(width);geometry_trace->append(row);}
 if(stroke_collector)stroke_collector->stroke(points,colors[0],width);else rs->canvas_item_add_polyline(id,points,colors,width,true);
}
// This only advances an exact retained prefix. It does not skip any
// drawing on a changed layer, or change the order of translucent FX.
inline bool reuse_path(RenderWork::Server* rs,RID id,const V* points,int n,Color color,float width){
 if(geometry_trace||stroke_collector)return false;
 auto* layer=rs->layer(id);
 if(layer&&layer->reuse_path(points,n,color,width,true)){++path_array_reuses;return true;}
 return false;
}

template<int N> inline std::array<V,N> radial_directions(float offset){
 std::array<V,N> out;for(int i=0;i<N;++i)out[i]=axis(i*TAU/N+offset);return out;
}

inline thread_local uint64_t arc_calls=0,arc_hits=0,arc_points=0;
inline uint32_t float_bits(float value){uint32_t bits;std::memcpy(&bits,&value,sizeof(bits));return bits;}
inline void arc(RenderWork::Server* rs,RID id,V center,float radius,float start,float end,int n,Color color,float width,float flatten=1.f){
 if(n<2||radius<=0)return;
 ++arc_calls;arc_points+=n;
 // Reuse exact unchanged arc commands before allocating Godot arrays.
 // The common moving/rebuild path below still writes directly into ptrw().
 if(fast_geometry&&!fast_arcs&&!geometry_trace&&!stroke_collector&&n<=64){
  auto* layer=rs->layer(id);
  if(layer&&layer->can_reuse_path()){
   std::array<V,64> vertices;
   const auto* basis=fixed_basis(start,end,n);
   if(basis)basis_vertices+=n;else computed_vertices+=n;
   for(int i=0;i<n;++i){V p=(basis?basis[i]:axis(start+(end-start)*float(i)/float(n-1)))*radius;p.y*=flatten;vertices[i]=center+p;}
   if(layer->reuse_path(vertices.data(),n,color,width,true)){++path_array_reuses;return;}
   PackedVector2Array points;points.resize(n);std::copy_n(vertices.data(),n,points.ptrw());
   PackedColorArray colors;colors.append(color);emit_path(rs,id,points,colors,width);return;
  }
 }
 PackedVector2Array points;points.resize(n);
 if(fast_arcs&&n<=64){
  const std::array<uint32_t,5> key={float_bits(radius),float_bits(start),float_bits(end),uint32_t(n),float_bits(flatten)};
  uint32_t hash=2166136261u;for(uint32_t word:key){hash=(hash^word)*16777619u;hash^=hash>>13;}
  auto& entry=arc_cache[hash%arc_cache.size()];
  if(entry.valid&&entry.key==key)++arc_hits;
  else{
   entry.valid=true;entry.key=key;
   for(int i=0;i<n;++i){V p=axis(start+(end-start)*float(i)/float(n-1))*radius;p.y*=flatten;entry.offsets[i]=p;}
  }
  auto* out=points.ptrw();
  for(int i=0;i<n;++i)out[i]=center+entry.offsets[i];
 }else if(fast_geometry){
  const V* basis=fixed_basis(start,end,n);
  auto* out=points.ptrw();
  if(basis){
   basis_vertices+=n;
   for(int i=0;i<n;++i){V p=basis[i]*radius;p.y*=flatten;out[i]=center+p;}
  }else{
   computed_vertices+=n;
   for(int i=0;i<n;++i){V p=axis(start+(end-start)*float(i)/float(n-1))*radius;p.y*=flatten;out[i]=center+p;}
  }
 }else{
  computed_vertices+=n;
  for(int i=0;i<n;++i){V p=axis(start+(end-start)*float(i)/float(n-1))*radius;p.y*=flatten;points.set(i,center+p);}
 }
 PackedColorArray colors;colors.append(color);emit_path(rs,id,points,colors,width);
}
inline void same_lines(RenderWork::Server* rs,RID id,const PackedVector2Array& points,Color ink,float width){
 if(batch_air_runs&&points.size()>2){PackedColorArray colors;colors.append(ink);rs->canvas_item_add_multiline(id,points,colors,width,true);}
 else for(int i=0;i+1<points.size();i+=2)rs->canvas_item_add_line(id,points[i],points[i+1],ink,width,true);
}
struct AirStrokeRun {
 RenderWork::Server* rs;RID id;AaStroke::Batch batch;bool enabled;
 AirStrokeRun(RenderWork::Server* r,RID target):rs(r),id(target),enabled(batch_air_runs&&!stroke_collector&&!geometry_trace){if(enabled)stroke_collector=&batch;}
 ~AirStrokeRun(){if(enabled){stroke_collector=nullptr;rs->canvas_item_add_stroke_triangles(id,batch.indices,batch.vertices,batch.colors);}}
};
inline void circle(RenderWork::Server* rs,RID id,V p,float r,Color c,bool aa=true){rs->canvas_item_add_circle(id,p,r,c,aa);}
inline void ring_strokes(RenderWork::Server* rs,RID id,V center,float progress,Color ink){
 arc(rs,id,center,5.7f,0,TAU,14,rgb(112,120,138),2.2f);
 if(progress>0)arc(rs,id,center,5.7f,-PI*.5f,-PI*.5f+TAU*clamp01(progress),14,ink,2.2f);
}
inline void ring(RenderWork::Server* rs,RID id,V center,float progress,Color ink){
 circle(rs,id,center,7,rgb(21,26,39,237/255.f));
 ring_strokes(rs,id,center,progress,ink);
}
inline V socket(const Transform2D& t,V cell){return t.xform(V(-27,-27)+cell*(54.f/128.f));}
inline float smooth(float x){x=clamp01(x);return x*x*(3-2*x);}
inline float ease_out(float x,float curve){return 1-std::pow(1-clamp01(x),1/curve);}
inline void draw_giant_sweep(RenderWork::Server* rs,RID id,const IndependentBattle::Pose& u,V point,float elapsed,Counts& counts){
 const float swing=clamp01(elapsed/.19f),half=std::acos(.56f),facing=v(u.facing).angle();
 const float end=facing+(-.8f*half+1.8f*half*swing);
 const float start=std::max(facing-half,end-half),fade=1-smooth((swing-.38f)/.62f);
 AirStrokeRun run(rs,id);
 arc(rs,id,point,u.radius+22,start,end,16,rgb(184,133,80,.45f*fade),4.5f);
 arc(rs,id,point,u.radius+23,start+.10f,end,14,rgb(255,240,209,.78f*fade),2.2f);
 ++counts.giant_sweep;
}
// Normalized inside the existing grave transition. No simulation state or timers.
struct FallStyle {
 float landing,travel,roll,compress,lift;
 Color tint;
};
inline FallStyle fall_style(const IndependentBattle::Pose& u){
 using namespace IndependentBattle;
 const Color bone=rgb(243,221,184),dust=rgb(227,198,146);
 switch(u.role){
  case Shield:return {.64f,5,.44f,.52f,4,rgb(226,206,168)};
  case Knight:return {.71f,8,.78f,.48f,5,rgb(221,225,230)};
  case Warrior:return {.59f,11,.94f,.49f,7,u.undead?bone:dust};
  case Skeleton:if(u.undead)return {.46f,7,.61f,.68f,12,bone};
                return {.57f,10,.9f,.50f,7,dust};
  case Archer:return {.54f,14,1.04f,.43f,8,u.undead?bone:dust};
  case Mage:return {.58f,5,.36f,.54f,17,rgb(207,161,255)};
  case Cleric:return {.66f,3,.22f,.62f,14,u.undead?rgb(164,228,211):rgb(255,227,157)};
  default:return {0,0,0,0,0,dust};
 }
}
inline float fall_debris_time(float p,const FallStyle& style){
 if(style.landing==0)return p;
 const float start=style.landing-.12f;
 return clamp01((p-start)/(1-start));
}
inline void draw_fall_dust(RenderWork::Server* rs,RID id,const IndependentBattle::Pose& u,float progress,Counts& counts){
 const bool giant=u.role==IndependentBattle::Giant;
 const auto style=fall_style(u);
 progress=fall_debris_time(progress,style);
 if(progress<=0&&style.landing>0)return;
 const float fall=ease_out(progress,giant?.58f:.55f),scale=giant?1.f:41.f/51.f;
 PackedVector2Array lines;
 for(int i=0;i<(giant?7:5);++i){
  static const auto giant_axes=radial_directions<7>(.4f);
  static const auto small_axes=radial_directions<5>(.7f);
  V direction=fast_geometry?(giant?giant_axes[i]:small_axes[i]):axis(i*TAU/(giant?7:5)+(giant?.4f:.7f));
  V p=v(u.position)+(direction*((giant?10:5)+(giant?19:17)*fall)-V(0,std::sin(progress*PI)*(giant?9:style.lift)))*scale;
  lines.append(p);lines.append(p+direction.orthogonal()*((5-2*(giant?fall:progress))*scale));
 }
 same_lines(rs,id,lines,Color(style.tint,1-progress),(giant?1.8f:2.1f)*scale);
 ++counts.fall_dust;
}
inline void draw_rise(RenderWork::Server* rs,RID id,V point,float progress,Counts& counts){
 const float fade=1-progress;const V y=point+V(0,9);
 arc(rs,id,y,13+progress*11,0,TAU,24,rgb(147,245,205,fade*.82f),2.8f,.48f);
 for(int i=0;i<7;++i){
  static const auto rise_axes=radial_directions<7>(.6f);
  V direction=fast_geometry?rise_axes[i]:axis(i*TAU/7+.6f);direction.y*=.5f;
  V dust=y+direction*(7+progress*(15+i%3*4))-V(0,std::sin(progress*PI)*(8+i%4*4));
  if(geometry_trace){godot::Array row;row.append(id);row.append(dust);row.append(2.7f-progress*1.5f);row.append(rgb(183,155,120,fade*.76f));geometry_trace->append(row);}
  circle(rs,id,dust,2.7f-progress*1.5f,rgb(183,155,120,fade*.76f),false);
 }
 for(int i=0;i<3;++i){V p=y+V(-12+i*12,-progress*(22+i*8));rs->canvas_item_add_line(id,p,p+V(1,-6),rgb(147,245,205,fade*.85f),1.75f,true);}
 ++counts.rise_fx;
}
inline void draw_health(RenderWork::Server* rs,RID id,const IndependentBattle::Pose& u,V point,float clock,Counts& counts){
 if(u.hp>=u.max_hp||u.hp<=0||u.max_hp<=0||(u.hp>u.max_hp*.5f&&clock-u.last_loss>=1.5f))return;
 const bool giant=u.role==IndependentBattle::Giant,knight=u.role==IndependentBattle::Knight;
 const float ratio=u.hp/u.max_hp;
 const V size=giant||knight?V(40,4):V(23,3.5);
 const Rect2 bounds(point+V(0,giant?45:knight?38:19)-size*.5f,size);
 Color ink=ratio<=.25f?rgb(255,105,97):ratio<=.5f?rgb(255,180,94):u.team==0?rgb(113,219,168):rgb(255,116,138);
 const float danger=clamp01((u.danger_until-clock)/.65f);
 if(danger>0){
  ink=ink.lerp(rgb(255,105,97),danger);
  const Rect2 edge=bounds.grow(3);
  const Color warning=rgb(255,105,97,danger*.7f);
  // CanvasItem's unfilled 1px rectangle uses four non-overlapping strips.
  const V lo=edge.position,hi=edge.get_end();
  rs->canvas_item_add_rect(id,Rect2(lo-V(.5,.5),V(edge.size.x+1,1)),warning);
  rs->canvas_item_add_rect(id,Rect2(V(lo.x-.5,hi.y-.5),V(edge.size.x+1,1)),warning);
  rs->canvas_item_add_rect(id,Rect2(lo+V(-.5,.5),V(1,edge.size.y-1)),warning);
  rs->canvas_item_add_rect(id,Rect2(V(hi.x-.5,lo.y+.5),V(1,edge.size.y-1)),warning);
  ++counts.danger_bars;
 }
 rs->canvas_item_add_rect(id,bounds.grow(1),rgb(16,23,34));
 rs->canvas_item_add_rect(id,bounds,rgb(52,67,85));
 rs->canvas_item_add_rect(id,Rect2(bounds.position,V(size.x*ratio,size.y)),ink);
 ++counts.health_bars;
}
// Snapshot-only health attributes. Keep all world-coordinate arithmetic
// in the emission path and keep the original command order/rectangle API.
struct HealthStyle {
 bool visible=false;
 V size;
 float offset=0,fill_width=0,danger=0;
 Color ink,warning;
};
inline HealthStyle prepare_health(const IndependentBattle::Pose& u,float clock){
 HealthStyle p;
 if(u.hp>=u.max_hp||u.hp<=0||u.max_hp<=0||(u.hp>u.max_hp*.5f&&clock-u.last_loss>=1.5f))return p;
 p.visible=true;
 const bool giant=u.role==IndependentBattle::Giant,knight=u.role==IndependentBattle::Knight;
 const float ratio=u.hp/u.max_hp;
 p.size=giant||knight?V(40,4):V(23,3.5);
 p.offset=giant?45:knight?38:19;
 p.fill_width=p.size.x*ratio;
 p.ink=ratio<=.25f?rgb(255,105,97):ratio<=.5f?rgb(255,180,94):u.team==0?rgb(113,219,168):rgb(255,116,138);
 p.danger=clamp01((u.danger_until-clock)/.65f);
 if(p.danger>0){p.ink=p.ink.lerp(rgb(255,105,97),p.danger);p.warning=rgb(255,105,97,p.danger*.7f);}
 return p;
}
inline void draw_prepared_health(RenderWork::Server* rs,RID id,const HealthStyle& p,V point,Counts& counts){
 if(!p.visible)return;
 const Rect2 bounds(point+V(0,p.offset)-p.size*.5f,p.size);
 if(p.danger>0){
  const Rect2 edge=bounds.grow(3);
  const V lo=edge.position,hi=edge.get_end();
  rs->canvas_item_add_rect(id,Rect2(lo-V(.5,.5),V(edge.size.x+1,1)),p.warning);
  rs->canvas_item_add_rect(id,Rect2(V(lo.x-.5,hi.y-.5),V(edge.size.x+1,1)),p.warning);
  rs->canvas_item_add_rect(id,Rect2(lo+V(-.5,.5),V(1,edge.size.y-1)),p.warning);
  rs->canvas_item_add_rect(id,Rect2(V(hi.x-.5,lo.y+.5),V(1,edge.size.y-1)),p.warning);
  ++counts.danger_bars;
 }
 rs->canvas_item_add_rect(id,bounds.grow(1),rgb(16,23,34));
 rs->canvas_item_add_rect(id,bounds,rgb(52,67,85));
 rs->canvas_item_add_rect(id,Rect2(bounds.position,V(p.fill_width,p.size.y)),p.ink);
 ++counts.health_bars;
}
inline void cast_sigil(RenderWork::Server* rs,RID id,V point,float progress,Color ink,bool priest){
 const V center=point+V(0,11);const float opacity=.35f+.55f*clamp01(progress);
 AaStroke::Batch batch;
 if(batch_cast_sigils)stroke_collector=&batch;
 arc(rs,id,center,31,0,TAU,32,alpha(ink,opacity),2.3f,.52f);
 arc(rs,id,center,24,0,TAU,24,alpha(ink,opacity*.65f),1.2f,.52f);
 arc(rs,id,center,34,-PI*.5f,-PI*.5f+TAU*std::max(.02f,progress),32,alpha(ink,opacity),2.8f,.52f);
 if(!priest){PackedVector2Array triangle;for(int k=0;k<=3;++k){V a=axis(-PI*.5f+TAU*k/3.f)*23.f;a.y*=.52f;triangle.append(center+a);}
  if(batch_cast_sigils)batch.stroke(triangle,alpha(ink,opacity),1.5f);
  else{PackedColorArray colors;colors.append(alpha(ink,opacity));rs->canvas_item_add_polyline(id,triangle,colors,1.5f,true);}
 }
 if(batch_cast_sigils){stroke_collector=nullptr;rs->canvas_item_add_stroke_triangles(id,batch.indices,batch.vertices,batch.colors);}
 if(priest){rs->canvas_item_add_line(id,center-V(8,0),center+V(8,0),alpha(ink,opacity),2,true);rs->canvas_item_add_line(id,center-V(0,5),center+V(0,5),alpha(ink,opacity),2,true);}
}
inline void draw_cast_warning(RenderWork::Server* rs,RID id,const IndependentBattle::Pose& u,const IndependentBattle::Snapshot& s,V point,float fraction,Rect2 view){
 if(!u.active||u.hp<=0||u.deployment_pending||s.clock<u.stun_until)return;
 if(u.role==IndependentBattle::Mage&&u.mage_barrage&&std::isfinite(u.fire)&&u.fire>s.clock){
  cast_sigil(rs,id,point,clamp01(1-(u.fire-s.clock)/.8f),u.undead?rgb(147,245,205):rgb(190,105,255),false);
 }else if(u.role==IndependentBattle::Cleric&&u.visual_patient>=0&&size_t(u.visual_patient)<s.units.size()&&!u.heal_reconnecting&&std::isfinite(u.heal)&&s.clock<u.heal){
  const float progress=clamp01(1-(u.heal-s.clock)/.6f);const Color ink=u.undead?rgb(147,245,205):rgb(255,211,115);
  cast_sigil(rs,id,point,progress,ink,true);
  const auto& patient=s.units[size_t(u.visual_patient)];const V target=v(patient.previous).lerp(v(patient.position),fraction)+V(0,11);
  if(!view.has_area()||view.grow(20).has_point(target)){
   arc(rs,id,target,16,0,TAU,20,alpha(ink,.65f),1.6f,.55f);
   rs->canvas_item_add_line(id,target-V(6,0),target+V(6,0),ink,1.8f,true);
   rs->canvas_item_add_line(id,target-V(0,6),target+V(0,6),ink,1.8f,true);
  }
 }
}
// Independent of interpolation: preserve the original cooldown ring and
// expiry pulse parameters. Geometry can live in the unit's local canvas.
struct CooldownStyle {
 int kind=0;float value=0;Color ink;
 bool operator==(const CooldownStyle& o)const{return kind==o.kind&&(kind==0||(value==o.value&&ink==o.ink));}
};
inline CooldownStyle prepare_cooldown(const IndependentBattle::Pose& u,float clock){
 const Color gold=rgb(255,223,145),jade=rgb(147,245,205);
 if(u.role==IndependentBattle::Cleric){
  if(clock<u.priest_escape_ready)return {1,clamp01(1-(u.priest_escape_ready-clock)/IndependentBattle::PRIEST_ESCAPE_COOLDOWN),gold};
  if(std::isfinite(u.priest_escape_ready)&&clock-u.priest_escape_ready<.22f&&clock>=u.stun_until)return {2,clock-u.priest_escape_ready,gold};
  if(u.undead&&clock<u.ready)return {1,clamp01(1-(u.ready-clock)/IndependentBattle::PRIEST_RESURRECTION_COOLDOWN),jade};
 }else if(u.role==IndependentBattle::Mage&&std::isfinite(u.mage_ready)&&u.active&&u.hp>0&&!u.deployment_pending){
  const Color ink=u.team==0?jade:rgb(190,143,245);
  if(clock<u.mage_ready)return {1,1-(u.mage_ready-clock)/std::max(.01f,u.mage_cooldown_span),ink};
  if(clock-u.mage_ready<.22f&&clock>=u.stun_until)return {2,clock-u.mage_ready,ink};
 }
 if(u.role==IndependentBattle::Warrior&&u.active&&u.hp>0&&!u.deployment_pending&&std::isfinite(u.sword_charge_ready)){
  const Color ink=u.team==0?jade:rgb(255,185,120);
  if(clock<u.sword_charge_ready)return {1,clamp01(1-(u.sword_charge_ready-clock)/IndependentBattle::SWORD_CHARGE_COOLDOWN),ink};
  if(clock-u.sword_charge_ready<.22f&&clock>=u.stun_until)return {2,clock-u.sword_charge_ready,ink};
 }
 return {};
}
inline void draw_prepared_cooldown(RenderWork::Server* rs,RID id,const CooldownStyle& p,V point,Counts& counts,bool batch_strokes=false,bool batch_circle=false,AaStroke::Batch* fixed_background=nullptr){
 const V center=point+V(0,-32);
 if(!p.kind)return;
 AaStroke::Batch batch;
 if(batch_strokes)stroke_collector=&batch;
 if(p.kind==1){
  if(batch_strokes&&batch_circle){
   if(fixed_background&&center==V(0,-32)){
    if(fixed_background->indices.is_empty()){
     AaStroke::CircleBatch background;background.add(center,7,rgb(21,26,39,237/255.f));background.append_to(*fixed_background);
    }
    batch=*fixed_background;
   }else{
    AaStroke::CircleBatch background;background.add(center,7,rgb(21,26,39,237/255.f));background.append_to(batch);
   }
   ring_strokes(rs,id,center,p.value,p.ink);
  }else ring(rs,id,center,p.value,p.ink);
  ++counts.cooldowns;
 }
 else if(p.kind==2)arc(rs,id,center,5.7f+p.value*22,0,TAU,14,alpha(p.ink,1-p.value/.22f),1.6f);
 if(batch_strokes){stroke_collector=nullptr;batch.draw(rs,id);}
}
inline bool same_health(const HealthStyle& a,const HealthStyle& b){
 return a.visible==b.visible&&(!a.visible||(a.size==b.size&&a.offset==b.offset&&a.fill_width==b.fill_width&&a.danger==b.danger&&a.ink==b.ink&&(a.danger<=0||a.warning==b.warning)));
}
inline void draw_live(RenderWork::Server* rs,RID id,RID info,const IndependentBattle::Pose& u,const IndependentBattle::Snapshot& s,const TroopPoseKernel::Frame<V>& f,const Transform2D& t,V point,float fraction,Rect2 view,Counts& counts,bool draw_info=true){
 const float clock=s.clock;
 const Color gold=rgb(255,223,145),jade=rgb(147,245,205);
 if(u.role==IndependentBattle::Cleric){
  if(draw_info)draw_prepared_cooldown(rs,info,prepare_cooldown(u,clock),point,counts);
  const float escape_age=clock-u.priest_escape_at;
  if(escape_age>=0.f&&escape_age<.35f){
   const float p=escape_age/.35f,fade=1.f-p;const Color ink=u.undead?jade:gold;
   for(V center:{v(u.priest_escape_origin),v(u.priest_escape_end)}){
    circle(rs,id,center,13.f+18.f*p,alpha(ink,.15f*fade));
    arc(rs,id,center,12.f+22.f*p,0,TAU,24,alpha(ink,fade),2.f);
    rs->canvas_item_add_line(id,center-V(0,28.f*fade),center+V(0,12.f),alpha(ink,.8f*fade),2.f,true);
   }
  }
  if(u.visual_patient>=0&&size_t(u.visual_patient)<s.units.size()&&f.row>=3&&f.row<=4){
   const auto& patient=s.units[size_t(u.visual_patient)];
   const V target=v(patient.previous).lerp(v(patient.position),fraction);
   const float progress=clamp01(1-(u.heal-clock)/.6f);
   if(u.undead){
    static const V lantern[2][5]={{V(96,32.4),V(97.5,33),V(101.6,33),V(92.5,28.5),V(36.9,29.3)},{V(95.8,61.5),V(104.9,60),V(106.4,56.3),V(109.2,49.5),V(30.9,48.1)}};
    const V origin=socket(t,lantern[f.row-3][f.column]);
    std::vector<AaCircle::Entry> circles{{origin,3.5f+progress*2,alpha(jade,.18f+progress*.28f)},{origin,1.7f+progress,alpha(jade,.55f+progress*.40f)}};
    if(progress>=.58f){
     const float flight=(progress-.58f)/.42f;
     const V foot=target+V(0,8);
     for(int i=6;i>=0;--i){const float tail=std::max(0.f,flight-i*.053f);circles.push_back({origin.lerp(foot,tail)+V(0,-std::sin(tail*PI)*19),3.f-i*.33f,alpha(jade,.95f-i*.115f)});}
     emit_circle_run(rs,id,std::move(circles));
     const float x=clamp01((flight-.48f)/.52f),fill=x*x*(3-2*x);
     arc(rs,id,foot,14,-PI*.5f,-PI*.5f+TAU*std::max(.02f,fill),20,alpha(jade,fill*.86f),2,.48f);
    }else emit_circle_run(rs,id,std::move(circles));
    ++counts.priest;
   }else{
    static const V staff[2][5]={{V(96.6,53),V(95.9,45.8),V(103.5,41.2),V(90.5,33.1),V(29.8,23.8)},{V(100.7,70.9),V(107.2,57),V(110.7,54.9),V(104.7,33.6),V(46.7,18.4)}};
    const V origin=socket(t,staff[f.row-3][f.column]);
    const float strength=u.heal_reconnecting?.18f:progress;
    emit_circle_run(rs,id,{{origin,2.4f+strength*2.5f,alpha(gold,strength*.40f)},{origin,1.2f+strength*1.5f,rgb(255,247,212,.30f+strength*.66f)}});
    if(u.healing_active&&patient.active&&patient.hp>0){
     const Rect2 bounds=Rect2(origin,V()).expand(target).grow(20);
     if(!view.has_area()||view.intersects(bounds,true)){
      const Color beam=rgb(255,221,142);
      rs->canvas_item_add_line(id,origin,target,alpha(beam,.28f),6,true);
      rs->canvas_item_add_line(id,origin,target,beam,1.6f,true);
      arc(rs,id,target,17,0,TAU,22,beam,2);
      const float flow=(clock-u.heal)*2.2f;
      for(int i=0;i<5;++i){const float x=flow+i*.2f;circle(rs,id,origin.lerp(target,x-std::floor(x))+V(0,-(i%3)*2),2.4f,beam,false);}
      ++counts.beams;
     }
    }
   }
  }
 }
 // Both direct and retained info paths share the sword timer style.
 if(draw_info&&u.role==IndependentBattle::Warrior)
  draw_prepared_cooldown(rs,info,prepare_cooldown(u,clock),point,counts);
 // Match the priest timer: use the actual special-skill cooldown, not normal fire.
 if(draw_info&&u.role==IndependentBattle::Mage&&std::isfinite(u.mage_ready)&&u.active&&u.hp>0&&!u.deployment_pending){
  const V center=point+V(0,-32);
  const Color ink=u.team==0?jade:rgb(190,143,245);
  if(clock<u.mage_ready){
   ring(rs,info,center,1-(u.mage_ready-clock)/std::max(.01f,u.mage_cooldown_span),ink);++counts.cooldowns;
  }else if(clock-u.mage_ready<.22f&&clock>=u.stun_until){
   const float age=clock-u.mage_ready;
   arc(rs,info,center,5.7f+age*22,0,TAU,14,alpha(ink,1-age/.22f),1.6f);
  }
 }
 if(u.role==IndependentBattle::Mage&&u.mage_barrage&&clock>=u.stun_until&&(f.row==3||f.row==4)){
  static const V royal[2][5]={{V(45.3,66.3),V(65.1,72.9),V(91.3,62.7),V(98.6,54.6),V(94.1,49.9)},{V(50.5,91.6),V(80.6,88.9),V(100.9,68.6),V(105,48),V(95,40.6)}};
  static const V undead[2][5]={{V(49.2,52.6),V(65.3,59.8),V(97.1,50),V(98.9,45.8),V(94.4,38.8)},{V(66,84.8),V(105.5,68.4),V(109.9,65.4),V(108.2,57.8),V(104.6,51.4)}};
  const float charge=f.row==4?clamp01((u.flash-clock)/.12f):clamp01(1-(u.fire-clock)/.80f);
  const float scale=1.35f;
  const V origin=socket(t,(u.undead?undead:royal)[f.row-3][f.column]);
  std::vector<AaCircle::Entry> glow{{origin,2.5f+2.4f*charge,Color(.72,.44,1,.18f+charge*.36f)},{origin,1.2f+charge,Color(.95,.8,1,.25f+charge*.66f)}};
  const V center=point+v(u.facing)*29.f;
  const bool combine=batch_air_circle_stroke&&batch_live_circles&&batch_air_runs&&!stroke_collector&&!geometry_trace;
  if(!combine)emit_circle_run(rs,id,std::move(glow));
  {AirStrokeRun run(rs,id);
   if(combine){AaCircle::append(glow,run.batch.vertices,run.batch.colors,run.batch.indices);++air_circle_stroke_batches;}
   arc(rs,id,center,14+4*charge,0,TAU,22,rgb(224,179,255),3);
   arc(rs,id,center,9,clock*5,clock*5+TAU*.72f,14,Color(1,1,1),1.6f);
  }
  circle(rs,id,center,(2+6*charge)*scale,rgb(244,217,255),false);++counts.mage;
 }
 if(clock-u.support.heal_completed>=0&&clock-u.support.heal_completed<.48f){
  const float age=clock-u.support.heal_completed,fade=1-age/.48f;
  const Color ink=rgb(255,234,185,fade);
  arc(rs,id,point,8+age*62,0,TAU,22,ink,2.3f);
  static const auto heal_axes=[](){std::array<V,8> a;for(int i=0;i<8;++i)a[i]=axis(i*TAU/8);return a;}();
  PackedVector2Array lines;
  for(int i=0;i<8;++i){const V direction=fast_geometry?heal_axes[i]:axis(i*TAU/8);const V mote=point+direction*(10+age*(40+i%3*10))+V(0,-age*28);lines.append(mote);lines.append(mote-direction*(5*fade));}
  same_lines(rs,id,lines,ink,2.2f);
  ++counts.heal_bursts;
 }
 if(clock<u.stun_until){
  AirStrokeRun run(rs,id);
  const float turn=std::floor(clock*12)*.37f;
  if(fast_geometry){
   if(!stun_valid||stun_turn!=turn){stun_valid=true;stun_turn=turn;for(int i=0;i<2;++i)stun_axes[i]=axis(turn+i*PI);++stun_axis_builds;}
   else ++stun_axis_reuses;
   const Color colors[2]={rgb(255,245,201,.84f),rgb(255,203,88,.84f)};
   for(int i=0;i<2;++i){const V at=point+stun_axes[i]*18;const V vertices[4]={at-V(4,9),at+V(3,-3),at-V(2,0),at+V(5,7)};
    if(reuse_path(rs,id,vertices,4,colors[i],1.8f))continue;
    PackedVector2Array path;path.resize(4);std::copy_n(vertices,4,path.ptrw());
    PackedColorArray inks;inks.append(colors[i]);emit_path(rs,id,path,inks,1.8f);}
  }else{
   ++stun_axis_builds;
   for(int i=0;i<2;++i){V at=point+axis(turn+i*PI)*18;PackedVector2Array path;path.append(at-V(4,9));path.append(at+V(3,-3));path.append(at-V(2,0));path.append(at+V(5,7));PackedColorArray colors;colors.append(i?rgb(255,203,88,.84f):rgb(255,245,201,.84f));emit_path(rs,id,path,colors,1.8f);}
  }
  ++counts.status;
 }
 if(clock<u.slow_until){arc(rs,id,point,u.radius+4,PI*.16f,PI*.84f,15,rgb(168,220,255,std::min(1.f,(u.slow_until-clock)/.12f)*.9f),2);++counts.status;}
}
}
