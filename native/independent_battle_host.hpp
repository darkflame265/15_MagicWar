#pragma once
#include "independent_battle_runner.hpp"
#include "troop_pose_kernel.hpp"
#include "campaign_unit_fx.hpp"
#include "info_gpu_batch.hpp"
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/classes/rendering_server.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_color_array.hpp>
#include <godot_cpp/variant/aabb.hpp>
#include <godot_cpp/variant/rect2.hpp>
#include <unordered_map>
#include <godot_cpp/variant/utility_functions.hpp>
#if __has_include(".objects/native_build_id.hpp")
#include ".objects/native_build_id.hpp"
#endif
#ifndef MAGICWAR_NATIVE_BUILD_ID
#define MAGICWAR_NATIVE_BUILD_ID "manual-" __DATE__ "-" __TIME__
#endif

class IndependentBattleHost : public godot::RefCounted {
 GDCLASS(IndependentBattleHost,godot::RefCounted)
 using V=godot::Vector2;using RID=godot::RID;
 IndependentBattle::Runner runner;
 std::vector<IndependentBattle::Command> commands;
 std::shared_ptr<const IndependentBattle::Snapshot> displayed;
 struct Sprite{RID rid,texture;godot::Rect2 region,body;godot::Transform2D pose;godot::Color color;bool initialized=false,visible=false;int phase=-1,depth_key=0;godot::Transform2D base_basis;double basis_rotation=0,basis_mirror=0;bool basis_valid=false;};
 std::unordered_map<int64_t,Sprite> sprites;
 bool reuse_sprite_lookup=true, use_sprite_index_cache=true;
 uint64_t sprite_lookup_calls=0,sprite_index_hits=0;
 // Snapshot rows preserve imported roster order. Keep the map as owner
 // (unordered_map element references survive rehash) and validate the
 // ID on every indexed hit; missing or reordered entries use the map.
 struct SpriteRef {int64_t id=0;Sprite* ptr=nullptr;bool known=false;};
 std::vector<SpriteRef> sprite_refs;
 Sprite* find_sprite(int64_t id,size_t index,bool create,bool culling=false){
  SpriteRef* cached=use_sprite_index_cache&&reuse_sprite_lookup&&index<sprite_refs.size()?&sprite_refs[index]:nullptr;
  if(cached&&cached->known&&cached->id==id&&(cached->ptr||!create)){
   if(work_profiling)++sprite_index_hits;
   return cached->ptr;
  }
  if(work_profiling)++sprite_lookup_calls;
  auto found=sprites.find(id);
  Sprite* slot=nullptr;
  if(found!=sprites.end()&&(culling||reuse_sprite_lookup))slot=&found->second;
  else if(create||found!=sprites.end()){if(work_profiling)++sprite_lookup_calls;slot=&sprites[id];}
  if(cached)*cached={id,slot,true};
  return slot;
 }
 static constexpr int CAMPAIGN_ATLASES=12;
 RID textures[CAMPAIGN_ATLASES],projectile_atlas,parent,overlay,unit_underlay,projectile_layer,warning_layer,info_layer;
 // Two retained team-ring batches share the existing approved ring textures.
 RID ring_mesh[2],ring_item[2];
 godot::PackedFloat32Array ring_buffer[2];
 int ring_capacity[2]{},ring_visible[2]{};
 uint64_t ring_uploads=0;
 bool lazy_ring_writes=false;
 uint64_t ring_component_tests=0,ring_write_acquires=0;

 int presented_bodies=0,culled_bodies=0,special_visuals=0;
 bool cull_offscreen_attacks=true;
 int culled_projectile_visuals=0,culled_trace_visuals=0;
 // Presentation-only query, populated during the existing render traversal.
 godot::Rect2 hud_occlusion_rect;
 bool hud_occluded=false;
 // Presentation-only, common across campaign maps. Slots follow the
 // immutable imported roster, so no per-frame hash lookup is required.
 int target_ring_level=2,target_ring_count=0,target_ring_committed=0,target_ring_flashes=0;
 struct TargetRingState {
  bool active=false,flash=false,committed=false;
  float acquired=-IndependentBattle::INF,last_clock=-IndependentBattle::INF,alpha=0;
  int level=0;
 };
 bool cache_target_ring_style=true;
 uint64_t target_ring_style_builds=0,target_ring_style_hits=0;
 std::vector<TargetRingState> target_ring_states;
 CampaignUnitFx::Counts unit_fx{};
 // Exact ordered underlay packets. No per-unit CanvasItem allocation.
 // Only rebuild commands when the actual visual inputs change.
 struct UnderlayPacket {
  int kind=0;V point;float progress=0;
  godot::Transform2D transform;godot::Rect2 body,region;godot::Color ink;
  bool operator==(const UnderlayPacket& o)const{
   return kind==o.kind&&point==o.point&&progress==o.progress&&transform==o.transform&&body==o.body&&region==o.region&&ink==o.ink;
  }
 };
 std::vector<UnderlayPacket> underlay_current,underlay_previous;
 bool retain_unit_underlay=false,underlay_initialized=false;
 bool retain_empty_fx=true,projectile_was_empty=false,underlay_was_empty=false;
 uint64_t empty_fx_skips=0;
 V visual_shield_center;float visual_shield_radius=0;
 bool use_exact_arc_cache=false;
 bool use_fx_geometry=true,trace_fx_geometry=false;
 godot::Array fx_geometry_paths;
 uint64_t fx_basis_vertices=0,fx_computed_vertices=0,fx_stun_builds=0,fx_stun_reuses=0,fx_path_array_reuses=0;
 bool work_profiling=false;
 ThreadWork::Totals present_work;
 bool profile_present_sections=false,use_fast_stroke_storage=true,use_basis_reuse=true,use_flame_multiline=true;
 bool skip_overwritten_pose=true,reuse_info_background=true,profile_unit_sections=false;
 uint64_t overwritten_basis_skips=0,info_background_hits=0;
 AaStroke::Batch fixed_info_background;
 std::array<ThreadWork::Totals,4> unit_sections{};
 std::array<ThreadWork::Totals,5> present_sections{};
 uint64_t basis_hits=0,basis_builds=0,flame_batches=0;
 bool use_attack_runs=true,use_mage_circle_batch=true,use_info_circle_batch=true,use_live_circle_runs=true;
 bool batch_underlay_arcs=true,batch_cast_sigils=true,batch_air_runs=true,batch_air_circle_stroke=true;
 uint64_t underlay_arc_batches=0;
 uint64_t attack_texture_visits=0,attack_mage_visits=0,attack_line_visits=0,attack_trace_visits=0,attack_resets_saved=0,attack_line_batches=0,attack_circle_batches=0;
 ThreadWork::Totals attack_traces_work,attack_bullets_work;


 RenderWork::Counts render_work;
 bool batch_overlay_rects=false;
 bool retain_combat_layers=true;
 std::array<RenderWork::RetainedLayer,3> combat_layers;
 std::vector<RenderWork::Server::Quad> overlay_rects;
 bool use_health_style_cache=false,trace_health_rects=false;
 struct HealthEntry{
  uint64_t tick=std::numeric_limits<uint64_t>::max();
  int64_t id=0;
  CampaignUnitFx::HealthStyle style;
 };
 std::vector<HealthEntry> health_styles;
 // Lazily allocated native CanvasItems only for visible combat information.
 // One slot per roster index, ordered as in the original single info layer.
 struct InfoSlot {
  RID rid;V anchor,ring_offset;CampaignUnitFx::HealthStyle health;
  CampaignUnitFx::CooldownStyle cooldown;
  uint64_t seen=0;bool visible=false,initialized=false,batched_strokes=false,batched_circle=false;
 };
 bool use_local_info=true,local_info_active=false,use_info_stroke_batch=true;
 // 0 reference, 1 explicit diagnostic, 2 common rendered dense policy.
 int gpu_info_policy=0;
 bool gpu_info_active=false;
 InfoGpu::Batch gpu_info;
 std::vector<InfoSlot> info_slots;
 std::vector<size_t> info_active,info_next;
 uint64_t info_rebuilds=0,info_reuses=0,info_moves=0,info_created=0;
 void hide_info_slots(RenderWork::Server* rs){
  for(size_t i:info_active){auto& slot=info_slots[i];rs->canvas_item_set_visible(slot.rid,false);slot.visible=false;}
  info_active.clear();info_next.clear();
 }
 void present_local_info(RenderWork::Server* rs,size_t i,const IndependentBattle::Pose& u,float clock,V point,V hit_point){
  const auto health=CampaignUnitFx::prepare_health(u,clock);
  const auto cooldown=CampaignUnitFx::prepare_cooldown(u,clock);
  if(!health.visible&&cooldown.kind==0)return;
  const V anchor=health.visible?point:hit_point;
  const V offset=cooldown.kind!=0?hit_point-anchor:V();
  if(health.visible){++unit_fx.health_bars;if(health.danger>0)++unit_fx.danger_bars;}
  if(cooldown.kind==1)++unit_fx.cooldowns;
  if(gpu_info_active){gpu_info.add(health,cooldown,offset,anchor,i);return;}
  emit_local_info(rs,i,health,cooldown,anchor,offset);
 }
 void emit_local_info(RenderWork::Server* rs,size_t i,const CampaignUnitFx::HealthStyle& health,const CampaignUnitFx::CooldownStyle& cooldown,V anchor,V offset){
  auto& slot=info_slots[i];
  if(!slot.rid.is_valid()){
   slot.rid=rs->canvas_item_create();
   rs->canvas_item_set_parent(slot.rid,info_layer);
   rs->canvas_item_set_draw_index(slot.rid,int(i));
   ++info_created;
  }
  if(!slot.initialized||slot.anchor!=anchor){
   rs->canvas_item_set_transform(slot.rid,godot::Transform2D(0,anchor));
   slot.anchor=anchor;++info_moves;
  }
  if(!slot.initialized||!CampaignUnitFx::same_health(slot.health,health)||!(slot.cooldown==cooldown)||slot.ring_offset!=offset||slot.batched_strokes!=use_info_stroke_batch||slot.batched_circle!=use_info_circle_batch){
   rs->canvas_item_clear(slot.rid);
   CampaignUnitFx::Counts ignored;
   CampaignUnitFx::draw_prepared_health(rs,slot.rid,health,V(),ignored);
   const bool fixed_bg=reuse_info_background&&cooldown.kind==1&&offset==V()&&use_info_stroke_batch&&use_info_circle_batch;
   if(fixed_bg&&work_profiling)++info_background_hits;
   CampaignUnitFx::draw_prepared_cooldown(rs,slot.rid,cooldown,offset,ignored,use_info_stroke_batch,use_info_circle_batch,fixed_bg?&fixed_info_background:nullptr);
   slot.health=health;slot.cooldown=cooldown;slot.ring_offset=offset;slot.batched_strokes=use_info_stroke_batch;slot.batched_circle=use_info_circle_batch;slot.initialized=true;++info_rebuilds;
  }else ++info_reuses;
  if(!slot.visible){rs->canvas_item_set_visible(slot.rid,true);slot.visible=true;}
  slot.seen=frames;info_next.push_back(i);
  // Diagnostic records the actual local geometry translated into world space.
  if(trace_health_rects&&health.visible){
   RenderWork::Server trace{rs->rs,nullptr};trace.trace_rect_target=slot.rid;trace.trace_rects=&health_trace;trace.trace_only=true;trace.trace_offset=anchor;
   CampaignUnitFx::Counts ignored;CampaignUnitFx::draw_prepared_health(&trace,slot.rid,health,V(),ignored);
  }
 }
 void finish_local_info(RenderWork::Server* rs){
  for(size_t i:info_active){auto& slot=info_slots[i];if(slot.seen!=frames){rs->canvas_item_set_visible(slot.rid,false);slot.visible=false;}}
  info_active.swap(info_next);info_next.clear();
 }

 std::vector<RenderWork::Server::Quad> health_trace;
 uint64_t health_style_evaluations=0,health_style_reuses=0,health_style_requests=0;

 struct PreparedPose{
  uint64_t tick=std::numeric_limits<uint64_t>::max();
  TroopPoseKernel::Input<V> input;
  TroopPoseKernel::Frame<V> frame;
  TroopPoseKernel::PositionTerms<V> terms;
 };
 std::vector<PreparedPose> prepared_poses;
 int prepared_pose_policy=0;
 int ranged_warning_limit=4;
 // The selected ray telegraphs depend on the immutable snapshot and
 // actual view, not the display interpolation fraction.
 bool reuse_ranged_warning_packet=true,warning_packet_valid=false;
 std::weak_ptr<const IndependentBattle::Snapshot> warning_packet_owner;
 uint64_t warning_packet_tick=0,warning_packet_builds=0,warning_packet_hits=0,warning_packet_vertices=0;
 godot::Rect2 warning_packet_view;
 int warning_packet_limit=0;
 godot::PackedVector2Array warning_packet_segments,warning_packet_locked;
 uint64_t pose_builds=0,pose_reuses=0;
 uint64_t arc_calls_total=0,arc_hits_total=0,arc_points_total=0;
 uint64_t underlay_rebuilds=0,underlay_reuses=0;
 void emit_unit_underlay(){
  if(!unit_underlay.is_valid())return;
  if(retain_empty_fx&&underlay_initialized&&underlay_was_empty&&underlay_current.empty()){++underlay_reuses;++empty_fx_skips;return;}
  if(retain_unit_underlay&&underlay_initialized&&underlay_current==underlay_previous){++underlay_reuses;return;}
  RenderWork::Server server{godot::RenderingServer::get_singleton(),work_profiling?&render_work:nullptr};auto*rs=&server;
  rs->canvas_item_clear(unit_underlay);
  AaStroke::Batch arcs;int arc_count=0;
  auto flush_arcs=[&](){
   CampaignUnitFx::stroke_collector=nullptr;
   if(arc_count){arcs.draw(rs,unit_underlay);arcs=AaStroke::Batch{};arc_count=0;if(work_profiling)++underlay_arc_batches;}
  };
  for(const auto& p:underlay_current){
   if(batch_underlay_arcs&&(p.kind==3||p.kind==0)){
    CampaignUnitFx::stroke_collector=&arcs;
    if(p.kind==3)CampaignUnitFx::arc(rs,unit_underlay,p.point,23,.15f,CampaignUnitFx::PI-.15f,15,CampaignUnitFx::rgb(131,255,242,.75f),2.f);
    else CampaignUnitFx::arc(rs,unit_underlay,p.point,18,0,CampaignUnitFx::TAU,18,CampaignUnitFx::rgb(217,169,255,128/255.f),1.6f);
    if(++arc_count==32)flush_arcs();
    continue;
   }
   flush_arcs();
   if(p.kind==3)CampaignUnitFx::arc(rs,unit_underlay,p.point,23,.15f,CampaignUnitFx::PI-.15f,15,CampaignUnitFx::rgb(131,255,242,.75f),2.f);
   else if(p.kind==0)CampaignUnitFx::arc(rs,unit_underlay,p.point,18,0,CampaignUnitFx::TAU,18,CampaignUnitFx::rgb(217,169,255,128/255.f),1.6f);
   else if(p.kind==1){CampaignUnitFx::Counts ignored;CampaignUnitFx::draw_rise(rs,unit_underlay,p.point,p.progress,ignored);}
   else if(p.kind==4){
    rs->canvas_item_add_set_transform(unit_underlay,godot::Transform2D(0,V(1,.49f),0,p.point));
    rs->canvas_item_add_circle(unit_underlay,V(),p.progress,p.ink,true);
    rs->canvas_item_add_set_transform(unit_underlay,godot::Transform2D());
   }
   else{
    rs->canvas_item_add_set_transform(unit_underlay,p.transform);
    rs->canvas_item_add_texture_rect_region(unit_underlay,p.body,textures[10],p.region,p.ink,false,true);
    rs->canvas_item_add_set_transform(unit_underlay,godot::Transform2D());
   }
  }
  flush_arcs();
  // Only the diagnostic full retention policy consumes a copy of the
  // moving packets. The default needs only the previous empty state.
  if(retain_unit_underlay||!retain_empty_fx)underlay_previous=underlay_current;
  underlay_was_empty=underlay_current.empty();underlay_initialized=true;++underlay_rebuilds;
 }
 struct BodyQuad {int atlas;godot::Rect2 body,region;godot::Transform2D transform;godot::Color color;};
 std::vector<BodyQuad> live_quads,grave_quads;
 // Immutable attributes are retained by contiguous atlas run. Compare
 // exact regions/colors; positions/rotation still update every frame.
 struct BatchAttributes {
  int atlas=-1;
  std::vector<godot::Rect2> regions;
  std::vector<godot::Color> tints;
  godot::PackedInt32Array indices;
  godot::PackedVector2Array uv;
  godot::PackedColorArray colors;
 };
 std::vector<BatchAttributes> live_attributes,grave_attributes;
 bool reuse_body_attributes=true;
 RID body_batch_item,grave_batch_item;
 V texture_sizes[CAMPAIGN_ATLASES];
 bool batch_configured=false,batch_visible=false;
 int body_batches=0,batch_sprites=0;
 void emit_body_batches(RID item,const std::vector<BodyQuad>& quads,std::vector<BatchAttributes>& cache){
  using namespace godot;
  RenderWork::Server server{RenderingServer::get_singleton(),work_profiling?&render_work:nullptr};auto*rs=&server;
  rs->canvas_item_clear(item);
  size_t run=0;
  const bool retain=reuse_body_attributes&&quads.size()<=10000;
  if(!retain)cache.clear();
  for(size_t first=0;first<quads.size();){
   const int atlas=quads[first].atlas;size_t end=first+1;
   while(end<quads.size()&&quads[end].atlas==atlas)++end;
   const int count=int(end-first);
   const V size=texture_sizes[atlas];
   BatchAttributes scratch;
   BatchAttributes* attrs=&scratch;
   if(retain&&run<1024){
    if(run>=cache.size())cache.resize(run+1);
    attrs=&cache[run];
   }
   bool same=attrs->atlas==atlas&&attrs->regions.size()==size_t(count);
   if(same)for(int i=0;i<count;++i){
    const auto&q=quads[first+i];
    if(attrs->regions[i]!=q.region||attrs->tints[i]!=q.color){same=false;break;}
   }
   if(!same){
    attrs->atlas=atlas;
    attrs->regions.resize(count);attrs->tints.resize(count);
    attrs->indices.resize(count*6);attrs->uv.resize(count*4);attrs->colors.resize(count*4);
    auto*ix=attrs->indices.ptrw();auto*u=attrs->uv.ptrw();auto*c=attrs->colors.ptrw();
    for(int i=0;i<count;++i){
     const auto&q=quads[first+i];const auto&r=q.region;
     attrs->regions[i]=r;attrs->tints[i]=q.color;
     const int k=i*4,j=i*6;
     const V lo=(r.position+V(.5,.5))/size,hi=(r.get_end()-V(.5,.5))/size;
     u[k]=lo;u[k+1]=V(hi.x,lo.y);u[k+2]=hi;u[k+3]=V(lo.x,hi.y);
     for(int n=0;n<4;++n)c[k+n]=q.color;
     ix[j]=k;ix[j+1]=k+1;ix[j+2]=k+2;ix[j+3]=k;ix[j+4]=k+2;ix[j+5]=k+3;
    }
   }
   PackedVector2Array vertices;vertices.resize(count*4);auto*v=vertices.ptrw();
   for(int i=0;i<count;++i){
    const auto&q=quads[first+i];const auto&b=q.body;const auto&t=q.transform;const int k=i*4;
    v[k]=t.xform(b.position);v[k+1]=t.xform(V(b.get_end().x,b.position.y));v[k+2]=t.xform(b.get_end());v[k+3]=t.xform(V(b.position.x,b.get_end().y));
   }
   rs->canvas_item_add_triangle_array(item,attrs->indices,vertices,attrs->colors,attrs->uv,PackedInt32Array(),PackedFloat32Array(),textures[atlas]);
   ++body_batches;batch_sprites+=count;first=end;++run;
  }
  if(cache.size()>run)cache.resize(run);
 }
 bool campaign=false;
 uint64_t frames=0,draw_updates=0,transform_updates=0,events_drained=0;
 bool configured=false;
 // Presentation only: 0 hidden, 1 live, 2 falling, 3 grave, 4 rising.
 static int visual_phase(const IndependentBattle::Pose& u,float clock,bool campaign){
  if(u.deployment_pending)return 0;
  if(u.hp>0&&u.active)return 1;
  if(!campaign)return 0;
  if(u.hp>0&&u.undead&&std::isfinite(u.rise_until))return 4;
  if(u.hp<=0&&std::isfinite(u.hit)){
   if(clock<u.hit+.44f)return 2;
   // A reserved grave is still visible until a successful landing changes its state.
   if(u.team==0&&u.undead)return 3;
  }
  return 0;
 }
 static V vec(IndependentBattle::Vec p){return V(p.x,p.y);}
 static IndependentBattle::Vec pure(V p){return {float(p.x),float(p.y)};}
 void free_render(){
  auto*rs=godot::RenderingServer::get_singleton();gpu_info.release(rs);gpu_info_active=false;if(rs){for(auto& slot:info_slots)if(slot.rid.is_valid())rs->free_rid(slot.rid);for(auto&it:sprites)if(it.second.rid.is_valid())rs->free_rid(it.second.rid);if(overlay.is_valid())rs->free_rid(overlay);if(unit_underlay.is_valid())rs->free_rid(unit_underlay);if(projectile_layer.is_valid())rs->free_rid(projectile_layer);if(warning_layer.is_valid())rs->free_rid(warning_layer);if(info_layer.is_valid())rs->free_rid(info_layer);}
  if(rs){
   // Remove retained references before releasing meshes. GL compatibility
   // can still have a queued canvas draw command on a same-frame map switch.
   for(int team=0;team<2;++team)if(ring_item[team].is_valid()){
    rs->canvas_item_set_visible(ring_item[team],false);rs->canvas_item_clear(ring_item[team]);
   }
   if(body_batch_item.is_valid()){rs->canvas_item_clear(body_batch_item);rs->free_rid(body_batch_item);}
   if(grave_batch_item.is_valid()){rs->canvas_item_clear(grave_batch_item);rs->free_rid(grave_batch_item);}
  }
  for(int team=0;team<2;++team){
   if(rs){if(ring_item[team].is_valid())rs->free_rid(ring_item[team]);if(ring_mesh[team].is_valid())rs->free_rid(ring_mesh[team]);}
   ring_item[team]=ring_mesh[team]=RID();ring_buffer[team].clear();ring_capacity[team]=ring_visible[team]=0;
  }
  body_batch_item=grave_batch_item=RID();live_quads.clear();grave_quads.clear();live_attributes.clear();grave_attributes.clear();batch_configured=batch_visible=false;
  work_profiling=false;present_work={};render_work={};present_sections={};unit_sections={};basis_hits=basis_builds=flame_batches=overwritten_basis_skips=info_background_hits=0;
  fixed_info_background.vertices.clear();fixed_info_background.colors.clear();fixed_info_background.indices.clear();
  combat_layers={};
  attack_texture_visits=attack_mage_visits=attack_line_visits=attack_trace_visits=attack_resets_saved=attack_line_batches=attack_circle_batches=0;attack_traces_work={};attack_bullets_work={};
  warning_packet_valid=false;warning_packet_owner.reset();warning_packet_segments.clear();warning_packet_locked.clear();
  warning_packet_builds=warning_packet_hits=warning_packet_vertices=0;
  info_slots.clear();info_active.clear();info_next.clear();local_info_active=false;info_rebuilds=info_reuses=info_moves=info_created=0;
  health_styles.clear();health_trace.clear();health_style_requests=health_style_evaluations=health_style_reuses=0;sprite_lookup_calls=sprite_index_hits=0;sprite_refs.clear();target_ring_style_builds=target_ring_style_hits=0;
  sprites.clear();overlay=unit_underlay=projectile_layer=warning_layer=info_layer=RID();parent=RID();configured=false;underlay_current.clear();underlay_previous.clear();target_ring_states.clear();target_ring_count=target_ring_committed=target_ring_flashes=0;prepared_poses.clear();pose_builds=pose_reuses=0;underlay_initialized=false;underlay_was_empty=projectile_was_empty=false;empty_fx_skips=0;underlay_rebuilds=underlay_reuses=0;visual_shield_radius=0;
 }
protected:
 static void _bind_methods(){
  using namespace godot;
  ClassDB::bind_method(D_METHOD("setup","ids","positions","facings","meta","field","refill","threaded","director","campaign"),&IndependentBattleHost::setup,DEFVAL(false),DEFVAL(false));
  ClassDB::bind_method(D_METHOD("campaign_sync"),&IndependentBattleHost::campaign_sync);
  ClassDB::bind_method(D_METHOD("native_build_id"),&IndependentBattleHost::native_build_id);
  ClassDB::bind_method(D_METHOD("campaign_portal_pending","id"),&IndependentBattleHost::campaign_portal_pending);
  ClassDB::bind_method(D_METHOD("campaign_portal_release","id","point","facing","spread"),&IndependentBattleHost::campaign_portal_release,DEFVAL(0.0));
  ClassDB::bind_method(D_METHOD("campaign_portal_clearance","id","points","facing"),&IndependentBattleHost::campaign_portal_clearance);
  ClassDB::bind_method(D_METHOD("set_body_attribute_reuse","enabled"),&IndependentBattleHost::set_body_attribute_reuse);
  ClassDB::bind_method(D_METHOD("campaign_events"),&IndependentBattleHost::campaign_events);
  ClassDB::bind_method(D_METHOD("campaign_ranged_state","id"),&IndependentBattleHost::campaign_ranged_state);
  ClassDB::bind_method(D_METHOD("campaign_inspect_at","cursor","fraction"),&IndependentBattleHost::campaign_inspect_at);
  ClassDB::bind_method(D_METHOD("set_hud_occlusion_rect","world_rect"),&IndependentBattleHost::set_hud_occlusion_rect);
  ClassDB::bind_method(D_METHOD("is_hud_occluded"),&IndependentBattleHost::is_hud_occluded);
  ClassDB::bind_method(D_METHOD("set_target_ring_level","level"),&IndependentBattleHost::set_target_ring_level);
  ClassDB::bind_method(D_METHOD("campaign_navigation_select","id"),&IndependentBattleHost::campaign_navigation_select);
  ClassDB::bind_method(D_METHOD("campaign_navigation_debug","id"),&IndependentBattleHost::campaign_navigation_debug);
  ClassDB::bind_method(D_METHOD("campaign_visual_state","id"),&IndependentBattleHost::campaign_visual_state);
  ClassDB::bind_method(D_METHOD("campaign_set_mage_projectiles","enabled"),&IndependentBattleHost::campaign_set_mage_projectiles);
  ClassDB::bind_method(D_METHOD("campaign_set_pursuit","enabled"),&IndependentBattleHost::campaign_set_pursuit);
  ClassDB::bind_method(D_METHOD("campaign_set_dynamic_pursuit","enabled"),&IndependentBattleHost::campaign_set_dynamic_pursuit);
  ClassDB::bind_method(D_METHOD("campaign_melee_state","id"),&IndependentBattleHost::campaign_melee_state);
  ClassDB::bind_method(D_METHOD("campaign_wards"),&IndependentBattleHost::campaign_wards);
  ClassDB::bind_method(D_METHOD("campaign_roster"),&IndependentBattleHost::campaign_roster);
  ClassDB::bind_method(D_METHOD("campaign_roster_packet"),&IndependentBattleHost::campaign_roster_packet);
  ClassDB::bind_method(D_METHOD("campaign_unit","id"),&IndependentBattleHost::campaign_unit);
  ClassDB::bind_method(D_METHOD("campaign_external_pose","id","point","velocity","facing"),&IndependentBattleHost::campaign_external_pose);
  ClassDB::bind_method(D_METHOD("campaign_external_hit","source","target","damage","point","direction"),&IndependentBattleHost::campaign_external_hit);
  ClassDB::bind_method(D_METHOD("campaign_duel_state","id","point","velocity","facing","hp","active","status","support","reserved"),&IndependentBattleHost::campaign_duel_state);
  ClassDB::bind_method(D_METHOD("campaign_duel_escape","id","goal"),&IndependentBattleHost::campaign_duel_escape);
  ClassDB::bind_method(D_METHOD("campaign_duel_batch","rows"),&IndependentBattleHost::campaign_duel_batch);
  ClassDB::bind_method(D_METHOD("campaign_unit_stats","id","max_hp","power","attack_rate","rank"),&IndependentBattleHost::campaign_unit_stats,DEFVAL(-1));
  ClassDB::bind_method(D_METHOD("campaign_player_init","point","hp","radius","projectile_radius"),&IndependentBattleHost::campaign_player_init,DEFVAL(-1.0));
  ClassDB::bind_method(D_METHOD("campaign_unit_support","id","shield","shield_remaining","power_remaining"),&IndependentBattleHost::campaign_unit_support);
  ClassDB::bind_method(D_METHOD("campaign_player_support","shield","heal","maximum","immunity_remaining"),&IndependentBattleHost::campaign_player_support,DEFVAL(0.0));
  ClassDB::bind_method(D_METHOD("campaign_player_body","point","radius","protected","dash_time","projectile_radius"),&IndependentBattleHost::campaign_player_body,DEFVAL(0.0),DEFVAL(-1.0));
  ClassDB::bind_method(D_METHOD("campaign_set_view","view"),&IndependentBattleHost::campaign_set_view);
  ClassDB::bind_method(D_METHOD("campaign_arcane_lock","cursor","caster","view"),&IndependentBattleHost::campaign_arcane_lock);
  ClassDB::bind_method(D_METHOD("campaign_player_shot","point","direction","damage"),&IndependentBattleHost::campaign_player_shot);
  ClassDB::bind_method(D_METHOD("campaign_player_weapon","type","point","direction","damage","speed_or_reach","life_or_count","width"),&IndependentBattleHost::campaign_player_weapon);
  ClassDB::bind_method(D_METHOD("campaign_arcane_projectile","rank","origin","cursor","damage","speed","life","guided","view","sigil","relay_power","lock_id"),&IndependentBattleHost::campaign_arcane_projectile,DEFVAL(false),DEFVAL(0.0),DEFVAL(-1));
  ClassDB::bind_method(D_METHOD("campaign_arcane_beam","rank","portals","cursor","damage","reach","guided","view","sigil","relay_power","lock_id"),&IndependentBattleHost::campaign_arcane_beam,DEFVAL(0.0),DEFVAL(-1));
  ClassDB::bind_method(D_METHOD("campaign_clear_arcane_beams"),&IndependentBattleHost::campaign_clear_arcane_beams);
  ClassDB::bind_method(D_METHOD("campaign_player_shield","radius","mana"),&IndependentBattleHost::campaign_player_shield);
  ClassDB::bind_method(D_METHOD("campaign_blink","point"),&IndependentBattleHost::campaign_blink);
  ClassDB::bind_method(D_METHOD("campaign_occupants"),&IndependentBattleHost::campaign_occupants);
  ClassDB::bind_method(D_METHOD("campaign_raise","origin"),&IndependentBattleHost::campaign_raise,DEFVAL(V(INFINITY,INFINITY)));
  ClassDB::bind_method(D_METHOD("campaign_landing_footprints","polygons"),&IndependentBattleHost::campaign_landing_footprints);
  ClassDB::bind_method(D_METHOD("campaign_lightning_field","point"),&IndependentBattleHost::campaign_lightning_field);
  ClassDB::bind_method(D_METHOD("configure_render","parent","textures"),&IndependentBattleHost::configure_render);
  ClassDB::bind_method(D_METHOD("configure_team_rings","assets","allies","enemies","field"),&IndependentBattleHost::configure_team_rings);
  ClassDB::bind_method(D_METHOD("configure_director_recovery","enabled"),&IndependentBattleHost::configure_director_recovery);
  ClassDB::bind_method(D_METHOD("configure_terrain","edges","detours","block_attacks","tactical_motion"),&IndependentBattleHost::configure_terrain,DEFVAL(false),DEFVAL(false),DEFVAL(false));
  ClassDB::bind_method(D_METHOD("request_tick"),&IndependentBattleHost::request_tick);
  ClassDB::bind_method(D_METHOD("queue_command","kind","id","amount","direction"),&IndependentBattleHost::queue_command);
  ClassDB::bind_method(D_METHOD("queue_player_shot","origin","direction"),&IndependentBattleHost::queue_player_shot);
  ClassDB::bind_method(D_METHOD("queue_player_body","position","radius"),&IndependentBattleHost::queue_player_body);
  ClassDB::bind_method(D_METHOD("present","fraction","draw_troops","view","batch"),&IndependentBattleHost::present,DEFVAL(godot::Rect2()),DEFVAL(false));
  ClassDB::bind_method(D_METHOD("configure_body_batch","sizes"),&IndependentBattleHost::configure_body_batch);
  ClassDB::bind_method(D_METHOD("campaign_special_visual","id"),&IndependentBattleHost::campaign_special_visual);
  ClassDB::bind_method(D_METHOD("campaign_support_visual","id"),&IndependentBattleHost::campaign_support_visual);
  ClassDB::bind_method(D_METHOD("campaign_presentation_revision"),&IndependentBattleHost::campaign_presentation_revision);
  ClassDB::bind_method(D_METHOD("set_ranged_warning_limit","limit"),&IndependentBattleHost::set_ranged_warning_limit);
  ClassDB::bind_method(D_METHOD("set_ranged_warning_packet_reuse","enabled"),&IndependentBattleHost::set_ranged_warning_packet_reuse);
  ClassDB::bind_method(D_METHOD("set_campaign_shield_visual","center","radius"),&IndependentBattleHost::set_campaign_shield_visual);
  ClassDB::bind_method(D_METHOD("set_exact_arc_cache","enabled"),&IndependentBattleHost::set_exact_arc_cache);
  ClassDB::bind_method(D_METHOD("set_fx_geometry","enabled"),&IndependentBattleHost::set_fx_geometry);
  ClassDB::bind_method(D_METHOD("fx_geometry_enabled"),&IndependentBattleHost::fx_geometry_enabled);
  ClassDB::bind_method(D_METHOD("set_fx_geometry_trace","enabled"),&IndependentBattleHost::set_fx_geometry_trace);
  ClassDB::bind_method(D_METHOD("fx_geometry_trace"),&IndependentBattleHost::fx_geometry_trace);
  ClassDB::bind_method(D_METHOD("fx_geometry_statistics"),&IndependentBattleHost::fx_geometry_statistics);
  ClassDB::bind_method(D_METHOD("set_prepared_poses","enabled"),&IndependentBattleHost::set_prepared_poses);
  ClassDB::bind_method(D_METHOD("set_prepared_pose_policy","policy"),&IndependentBattleHost::set_prepared_pose_policy);
  ClassDB::bind_method(D_METHOD("set_work_profiling","enabled"),&IndependentBattleHost::set_work_profiling);
  ClassDB::bind_method(D_METHOD("set_overlay_rect_batch","enabled"),&IndependentBattleHost::set_overlay_rect_batch);
  ClassDB::bind_method(D_METHOD("set_combat_layer_retention","enabled"),&IndependentBattleHost::set_combat_layer_retention);
  ClassDB::bind_method(D_METHOD("set_local_info_retention","enabled"),&IndependentBattleHost::set_local_info_retention);
  ClassDB::bind_method(D_METHOD("set_gpu_info","enabled"),&IndependentBattleHost::set_gpu_info);
  ClassDB::bind_method(D_METHOD("set_gpu_info_policy","policy"),&IndependentBattleHost::set_gpu_info_policy);
  ClassDB::bind_method(D_METHOD("set_info_stroke_batch","enabled"),&IndependentBattleHost::set_info_stroke_batch);
  ClassDB::bind_method(D_METHOD("set_lazy_ring_writes","enabled"),&IndependentBattleHost::set_lazy_ring_writes);
  ClassDB::bind_method(D_METHOD("set_health_style_cache","enabled"),&IndependentBattleHost::set_health_style_cache);
  ClassDB::bind_method(D_METHOD("set_sprite_lookup_reuse","enabled"),&IndependentBattleHost::set_sprite_lookup_reuse);
  ClassDB::bind_method(D_METHOD("set_snapshot_render_cache","enabled"),&IndependentBattleHost::set_snapshot_render_cache);
  ClassDB::bind_method(D_METHOD("set_attack_visual_culling","enabled"),&IndependentBattleHost::set_attack_visual_culling);
  ClassDB::bind_method(D_METHOD("sprite_lookup_count"),&IndependentBattleHost::sprite_lookup_count);
  ClassDB::bind_method(D_METHOD("set_health_rect_trace","enabled"),&IndependentBattleHost::set_health_rect_trace);
  ClassDB::bind_method(D_METHOD("health_rect_trace"),&IndependentBattleHost::health_rect_trace);
  ClassDB::bind_method(D_METHOD("health_style_statistics"),&IndependentBattleHost::health_style_statistics);
  ClassDB::bind_method(D_METHOD("work_thread_stamp"),&IndependentBattleHost::work_thread_stamp);
  ClassDB::bind_method(D_METHOD("work_statistics"),&IndependentBattleHost::work_statistics);
  ClassDB::bind_method(D_METHOD("set_present_sections","enabled"),&IndependentBattleHost::set_present_sections);
  ClassDB::bind_method(D_METHOD("set_unit_sections","enabled"),&IndependentBattleHost::set_unit_sections);
  ClassDB::bind_method(D_METHOD("set_overwritten_pose_skip","enabled"),&IndependentBattleHost::set_overwritten_pose_skip);
  ClassDB::bind_method(D_METHOD("set_info_background_reuse","enabled"),&IndependentBattleHost::set_info_background_reuse);
  ClassDB::bind_method(D_METHOD("set_present_storage_optimizations","enabled"),&IndependentBattleHost::set_present_storage_optimizations);
  ClassDB::bind_method(D_METHOD("set_flame_multiline","enabled"),&IndependentBattleHost::set_flame_multiline);
  ClassDB::bind_method(D_METHOD("set_attack_runs","enabled"),&IndependentBattleHost::set_attack_runs);
  ClassDB::bind_method(D_METHOD("set_mage_circle_batch","enabled"),&IndependentBattleHost::set_mage_circle_batch);
  ClassDB::bind_method(D_METHOD("set_info_circle_batch","enabled"),&IndependentBattleHost::set_info_circle_batch);
  ClassDB::bind_method(D_METHOD("set_live_circle_runs","enabled"),&IndependentBattleHost::set_live_circle_runs);
  ClassDB::bind_method(D_METHOD("set_underlay_arc_batch","enabled"),&IndependentBattleHost::set_underlay_arc_batch);
  ClassDB::bind_method(D_METHOD("set_cast_sigil_batch","enabled"),&IndependentBattleHost::set_cast_sigil_batch);
  ClassDB::bind_method(D_METHOD("set_air_runs","enabled"),&IndependentBattleHost::set_air_runs);
  ClassDB::bind_method(D_METHOD("diagnostic_move_render_root","root"),&IndependentBattleHost::diagnostic_move_render_root);
  ClassDB::bind_method(D_METHOD("set_air_circle_stroke_batch","enabled"),&IndependentBattleHost::set_air_circle_stroke_batch);
  ClassDB::bind_method(D_METHOD("diagnostic_visible_canvas_items"),&IndependentBattleHost::diagnostic_visible_canvas_items);
  ClassDB::bind_method(D_METHOD("set_unit_underlay_retention","enabled"),&IndependentBattleHost::set_unit_underlay_retention);
  ClassDB::bind_method(D_METHOD("set_empty_fx_retention","enabled"),&IndependentBattleHost::set_empty_fx_retention);
  ClassDB::bind_method(D_METHOD("frame_info"),&IndependentBattleHost::frame_info);
  ClassDB::bind_method(D_METHOD("statistics"),&IndependentBattleHost::statistics);
  ClassDB::bind_method(D_METHOD("shutdown"),&IndependentBattleHost::shutdown);
 }
public:
 godot::String native_build_id() const {return godot::String(MAGICWAR_NATIVE_BUILD_ID);}
 ~IndependentBattleHost(){shutdown();}
 bool setup(const godot::PackedInt64Array&ids,const godot::PackedVector2Array&positions,const godot::PackedVector2Array&facings,
  const godot::PackedFloat64Array&meta,godot::Rect2 field,bool refill,bool threaded,bool director,bool campaign_mode){
  campaign=campaign_mode;const int stride=campaign?(meta.size()==ids.size()*18?18:meta.size()==ids.size()*17?17:meta.size()==ids.size()*15?15:meta.size()==ids.size()*13?13:10):7;
  const int n=ids.size();if(positions.size()!=n||facings.size()!=n||meta.size()!=n*stride)return false;
  std::vector<IndependentBattle::UnitInit> units;units.reserve(n);
  for(int i=0;i<n;++i){
   const double*a=meta.ptr()+i*stride;
   units.push_back({ids[i],int(a[0]),int(a[1]),int(a[2]),int(a[3]),a[4]!=0,pure(positions[i]),pure(facings[i]),float(a[5]),float(a[6]),campaign?float(a[7]):-1.f,campaign?a[8]!=0:true,campaign?float(a[9]):1.f,stride>=13?int(a[10]):-1,stride>=13?IndependentBattle::Vec{float(a[11]),float(a[12])}:IndependentBattle::Vec{},stride>=15?int(a[13]):0,stride>=15?float(a[14]):1.f,stride>=17?int(a[15]):-1,stride>=17?float(a[16]):100.f,stride==18&&a[17]!=0});
  }
  commands.clear();displayed.reset();frames=draw_updates=transform_updates=events_drained=0;
  return runner.setup(units,pure(field.position),pure(field.get_end()),refill,threaded,director,campaign);
 }
 bool configure_render(RID root,const godot::Array&atlases){
  free_render();auto*rs=godot::RenderingServer::get_singleton();const int troop_count=campaign?CAMPAIGN_ATLASES:9;
  if(!rs||!root.is_valid()||(atlases.size()!=troop_count&&(!campaign||atlases.size()!=troop_count+1)))return false;
  projectile_atlas=atlases.size()>troop_count?RID(atlases[troop_count]):RID();
  for(int i=0;i<troop_count;++i){RID r=atlases[i];if(!r.is_valid())return false;textures[i]=r;}
  parent=root;overlay=rs->canvas_item_create();rs->canvas_item_set_parent(overlay,parent);rs->canvas_item_set_draw_index(overlay,100000);
  if(campaign){
   // Absolute world Z, shared with ui/combat/world_layers.gd. Parent Z must not lift graves over the player.
   auto layer=[&](int z){RID item=rs->canvas_item_create();rs->canvas_item_set_parent(item,parent);rs->canvas_item_set_z_as_relative_to_parent(item,false);rs->canvas_item_set_z_index(item,z);return item;};
   rs->canvas_item_set_z_as_relative_to_parent(overlay,false);rs->canvas_item_set_z_index(overlay,20);
   unit_underlay=layer(-30);rs->canvas_item_set_draw_index(unit_underlay,-3);
   warning_layer=layer(-10);projectile_layer=layer(30);info_layer=layer(50);
  }
  configured=true;return true;
 }
 bool configure_body_batch(const godot::PackedVector2Array&sizes){
  using namespace godot;
  auto*rs=RenderingServer::get_singleton();
  if(!campaign||!configured||!rs||sizes.size()!=CAMPAIGN_ATLASES||batch_configured)return false;
  for(int i=0;i<CAMPAIGN_ATLASES;++i){if(!sizes[i].is_finite()||sizes[i].x<=0||sizes[i].y<=0)return false;texture_sizes[i]=sizes[i];}
  body_batch_item=rs->canvas_item_create();rs->canvas_item_set_parent(body_batch_item,parent);rs->canvas_item_set_draw_index(body_batch_item,0);rs->canvas_item_set_z_as_relative_to_parent(body_batch_item,false);rs->canvas_item_set_z_index(body_batch_item,1);
  grave_batch_item=rs->canvas_item_create();rs->canvas_item_set_parent(grave_batch_item,parent);rs->canvas_item_set_draw_index(grave_batch_item,-100001);rs->canvas_item_set_z_as_relative_to_parent(grave_batch_item,false);rs->canvas_item_set_z_index(grave_batch_item,-40);
  rs->canvas_item_set_visible(body_batch_item,false);rs->canvas_item_set_visible(grave_batch_item,false);
  batch_configured=true;return true;
 }
 bool configure_team_rings(const godot::Array&assets,int allies,int enemies,godot::Rect2 field){
  using namespace godot;
  auto*rs=RenderingServer::get_singleton();
  if(!campaign||!configured||!rs||assets.size()!=3||allies<0||enemies<0||ring_item[0].is_valid()||ring_item[1].is_valid())return false;
  RID quad=assets[0];RID tex[2]={RID(assets[1]),RID(assets[2])};
  if(!quad.is_valid()||!tex[0].is_valid()||!tex[1].is_valid())return false;
  ring_uploads=ring_component_tests=ring_write_acquires=0;
  int counts[2]={allies,enemies};
  for(int team=0;team<2;++team){
   if(counts[team]==0)continue;
   ring_capacity[team]=counts[team];ring_buffer[team].resize(counts[team]*8);ring_buffer[team].fill(0);
   ring_mesh[team]=rs->multimesh_create();
   rs->multimesh_allocate_data(ring_mesh[team],counts[team],RenderingServer::MULTIMESH_TRANSFORM_2D);
   rs->multimesh_set_mesh(ring_mesh[team],quad);
   rs->multimesh_set_custom_aabb(ring_mesh[team],AABB(Vector3(field.position.x-64,field.position.y-64,-1),Vector3(field.size.x+128,field.size.y+128,2)));
   rs->multimesh_set_visible_instances(ring_mesh[team],0);
   ring_item[team]=rs->canvas_item_create();rs->canvas_item_set_parent(ring_item[team],parent);
   rs->canvas_item_set_draw_index(ring_item[team],-2+team);rs->canvas_item_set_z_as_relative_to_parent(ring_item[team],false);rs->canvas_item_set_z_index(ring_item[team],-30);
   rs->canvas_item_add_multimesh(ring_item[team],ring_mesh[team],tex[team]);
  }
  return true;
 }
 bool configure_director_recovery(bool enabled){return runner.configure_director_recovery(enabled);}
 bool configure_terrain(const godot::PackedVector2Array& edges,bool enable_detours,bool block_attacks,bool improve_motion){
  if(edges.size()%2!=0)return false;
  std::vector<IndependentBattle::Vec> points;points.reserve(edges.size());
  for(int i=0;i<edges.size();++i){
   if(!edges[i].is_finite())return false;
   points.push_back(pure(edges[i]));
  }
  return runner.configure_terrain(points,enable_detours,block_attacks,improve_motion);
 }
 bool queue_command(int kind,int64_t id,double amount,V direction){
  if(kind<1||kind>3||id<=0||!std::isfinite(amount)||amount<0||!direction.is_finite()||commands.size()>=4096)return false;
  commands.push_back({IndependentBattle::CommandKind(kind),id,float(amount),pure(direction)});return true;
 }
 bool request_tick(){if(!runner.submit(commands))return false;commands.clear();return true;}
 bool queue_player_shot(V origin,V direction){
  if(!origin.is_finite()||!direction.is_finite()||direction==V()||commands.size()>=4096)return false;
  commands.push_back({IndependentBattle::PlayerShot,0,3.f,pure(direction.normalized()),pure(origin)});
  return true;
 }
 bool queue_player_body(V position,double radius){
  if(!position.is_finite()||!std::isfinite(radius)||radius<=0||radius>256||commands.size()>=4096)return false;
  commands.push_back({IndependentBattle::PlayerBody,0,float(radius),{},pure(position)});
  return true;
 }
  int campaign_visual_state(int64_t id)const{
   if(!displayed)return 0;
   for(const auto& u:displayed->units)if(u.id==id)return visual_phase(u,displayed->clock,campaign);
   return 0;
  }
  int campaign_presentation_revision()const{return 4;}
  void set_exact_arc_cache(bool enabled){use_exact_arc_cache=enabled;}
  void set_fx_geometry(bool enabled){use_fx_geometry=enabled;}
  bool fx_geometry_enabled()const{return use_fx_geometry;}
  void set_fx_geometry_trace(bool enabled){trace_fx_geometry=enabled;fx_geometry_paths.clear();}
  godot::Dictionary fx_geometry_statistics()const{
   godot::Dictionary d;d["basis_vertices"]=int64_t(fx_basis_vertices);d["computed_vertices"]=int64_t(fx_computed_vertices);
   d["stun_builds"]=int64_t(fx_stun_builds);d["stun_reuses"]=int64_t(fx_stun_reuses);d["path_array_reuses"]=int64_t(fx_path_array_reuses);return d;
  }
  godot::Array fx_geometry_trace()const{
   // Ordered world-space overlay/warning commands, plus actual arc and
   // stun path inputs (including underlay and cooldown geometry).
   godot::Array out;out.append(fx_geometry_paths.duplicate());
   for(size_t i=0;i<2;++i){
    const auto& layer=combat_layers[i];godot::Array rows;rows.append(layer.valid&&!layer.bypass);
    for(const auto& c:layer.commands){
     godot::Array row;row.append(int(c.kind));row.append(c.rect);row.append(c.a);row.append(c.b);row.append(c.color);row.append(c.width);row.append(c.aa);
     if(c.geometry){row.append(c.geometry->points);row.append(c.geometry->colors);}rows.append(row);
    }
    out.append(rows);
   }
   return out;
  }
  void set_prepared_poses(bool enabled){prepared_pose_policy=enabled?1:0;}
  void set_prepared_pose_policy(int policy){prepared_pose_policy=std::clamp(policy,0,2);}
  void set_overlay_rect_batch(bool enabled){batch_overlay_rects=enabled;}
  void set_combat_layer_retention(bool enabled){retain_combat_layers=enabled;}
  void set_local_info_retention(bool enabled){use_local_info=enabled;}
  void set_gpu_info(bool enabled){gpu_info_policy=enabled?1:0;}
  void set_gpu_info_policy(int policy){gpu_info_policy=std::clamp(policy,0,2);}
  void set_info_stroke_batch(bool enabled){use_info_stroke_batch=enabled;}
  void set_lazy_ring_writes(bool enabled){lazy_ring_writes=enabled;}
  void set_sprite_lookup_reuse(bool enabled){if(enabled!=reuse_sprite_lookup)sprite_refs.clear();reuse_sprite_lookup=enabled;}
  void set_attack_visual_culling(bool enabled){cull_offscreen_attacks=enabled;}
  void set_snapshot_render_cache(bool enabled){
   if(enabled!=use_sprite_index_cache)sprite_refs.clear();
   use_sprite_index_cache=cache_target_ring_style=enabled;
  }
  int64_t sprite_lookup_count()const{return int64_t(sprite_lookup_calls);}
  void set_health_style_cache(bool enabled){use_health_style_cache=enabled;if(!enabled)health_styles.clear();}
  void set_health_rect_trace(bool enabled){trace_health_rects=enabled;health_trace.clear();}
  godot::Array health_rect_trace()const{
   godot::Array out;
   for(const auto& p:health_trace){godot::Array row;row.append(p.rect);row.append(p.color);out.append(row);}
   return out;
  }
  godot::Dictionary health_style_statistics()const{
   godot::Dictionary d;d["requests"]=int64_t(health_style_requests);
   d["evaluations"]=int64_t(health_style_evaluations);d["reuses"]=int64_t(health_style_reuses);
   return d;
  }
  void set_work_profiling(bool enabled){runner.set_work_profiling(enabled);work_profiling=enabled;}
  godot::PackedInt64Array work_thread_stamp()const{
   auto s=ThreadWork::now();godot::PackedInt64Array result;
   result.append(s.valid);result.append(int64_t(s.cpu_ns));result.append(int64_t(s.cycles));return result;
  }
  // Read-only diagnostic: callers may temporarily hide these items in a
  // frozen render fixture. Never changes the simulation or production path.
  godot::Dictionary diagnostic_visible_canvas_items()const{
   godot::Dictionary out;
   godot::Array bodies,graves,rings,air,underlay,warnings,projectiles,info;
   for(const auto& e:sprites)if(e.second.visible){
    if(e.second.phase==3)graves.append(e.second.rid);else bodies.append(e.second.rid);
   }
   if(batch_visible){if(body_batch_item.is_valid())bodies.append(body_batch_item);if(grave_batch_item.is_valid())graves.append(grave_batch_item);}
   for(int i=0;i<2;++i)if(ring_item[i].is_valid())rings.append(ring_item[i]);
   if(overlay.is_valid())air.append(overlay);
   if(unit_underlay.is_valid())underlay.append(unit_underlay);
   if(warning_layer.is_valid())warnings.append(warning_layer);
   if(projectile_layer.is_valid())projectiles.append(projectile_layer);
   if(info_layer.is_valid())info.append(info_layer);
   out["bodies"]=bodies;out["graves"]=graves;out["rings"]=rings;out["air"]=air;
   out["underlay"]=underlay;out["warnings"]=warnings;out["projectiles"]=projectiles;out["info"]=info;
   return out;
  }
  void set_present_sections(bool enabled){profile_present_sections=enabled;}
  void set_unit_sections(bool enabled){profile_unit_sections=enabled;}
  void set_overwritten_pose_skip(bool enabled){skip_overwritten_pose=enabled;}
  void set_info_background_reuse(bool enabled){reuse_info_background=enabled;}
  void set_present_storage_optimizations(bool enabled){use_fast_stroke_storage=enabled;use_basis_reuse=enabled;}
  void set_flame_multiline(bool enabled){use_flame_multiline=enabled;}
  void set_attack_runs(bool enabled){use_attack_runs=enabled;}
  void set_mage_circle_batch(bool enabled){use_mage_circle_batch=enabled;}
  void set_info_circle_batch(bool enabled){use_info_circle_batch=enabled;}
  void set_live_circle_runs(bool enabled){use_live_circle_runs=enabled;}
  void set_underlay_arc_batch(bool enabled){if(batch_underlay_arcs!=enabled){underlay_initialized=false;batch_underlay_arcs=enabled;}}
  void set_cast_sigil_batch(bool enabled){batch_cast_sigils=enabled;}
  void set_air_runs(bool enabled){batch_air_runs=enabled;}
  // Isolated diagnostic viewport only. Move top-level items, preserve
  // relative child hierarchy and Z/draw index. Future slots use same root.
  RID diagnostic_move_render_root(RID root){
   if(!configured||!root.is_valid())return RID();
   auto* rs=godot::RenderingServer::get_singleton();RID previous=parent;
   for(auto& e:sprites)if(e.second.rid.is_valid())rs->canvas_item_set_parent(e.second.rid,root);
   for(RID item:{overlay,unit_underlay,warning_layer,projectile_layer,info_layer,body_batch_item,grave_batch_item,ring_item[0],ring_item[1]})
    if(item.is_valid())rs->canvas_item_set_parent(item,root);
   parent=root;return previous;
  }
  void set_air_circle_stroke_batch(bool enabled){batch_air_circle_stroke=enabled;}
  godot::Dictionary work_statistics(){
   auto stats=runner.stats();godot::Dictionary out;
   const auto put=[&](const char* prefix,const ThreadWork::Totals& t){
    godot::String p(prefix);out[p+"_samples"]=int64_t(t.samples);out[p+"_cpu_samples"]=int64_t(t.cpu_samples);
    out[p+"_cycle_samples"]=int64_t(t.cycle_samples);out[p+"_cpu_ns"]=int64_t(t.cpu_ns);out[p+"_cycles"]=int64_t(t.cycles);
   };
   put("compute",stats.compute_work);put("publish",stats.publish_work);put("present",present_work);
   const char* names[]={"present_setup","present_units","present_underlay_rings_warnings","present_attacks","present_finish"};
   for(int i=0;i<5;++i)put(names[i],present_sections[i]);
   const char* unit_names[]={"unit_pose","unit_body","unit_info","unit_live_fx"};
   for(int i=0;i<4;++i)put(unit_names[i],unit_sections[i]);
   out["overwritten_basis_skips"]=int64_t(overwritten_basis_skips);out["info_background_hits"]=int64_t(info_background_hits);
   out["underlay_arc_batches"]=int64_t(underlay_arc_batches);
   out["gpu_info_frames"]=int64_t(gpu_info.frames);out["gpu_info_styles"]=gpu_info.unique_styles;
   out["gpu_info_style_builds"]=int64_t(gpu_info.style_builds);out["gpu_info_style_hits"]=int64_t(gpu_info.style_hits);
   out["gpu_info_texture_uploads"]=int64_t(gpu_info.uploads);out["gpu_info_texture_bytes"]=int64_t(gpu_info.texture_bytes+gpu_info.background_bytes);out["gpu_info_background_uploads"]=int64_t(gpu_info.background_uploads);out["gpu_info_background_bytes"]=int64_t(gpu_info.background_bytes);
   out["basis_hits"]=int64_t(basis_hits);out["basis_builds"]=int64_t(basis_builds);out["flame_batches"]=int64_t(flame_batches);
   put("attack_traces",attack_traces_work);put("attack_bullets",attack_bullets_work);
   out["attack_texture_visits"]=int64_t(attack_texture_visits);out["attack_mage_visits"]=int64_t(attack_mage_visits);out["attack_line_visits"]=int64_t(attack_line_visits);out["attack_trace_visits"]=int64_t(attack_trace_visits);
   out["attack_resets_saved"]=int64_t(attack_resets_saved);out["attack_line_batches"]=int64_t(attack_line_batches);out["attack_circle_batches"]=int64_t(attack_circle_batches);
#define MW_COUNT(name) out["render_" #name]=int64_t(render_work.name)
   MW_COUNT(frames);MW_COUNT(clears);MW_COUNT(creates);MW_COUNT(property_sets);MW_COUNT(transforms);
   MW_COUNT(draw_commands);MW_COUNT(lines);MW_COUNT(polylines);MW_COUNT(polyline_points);MW_COUNT(circles);MW_COUNT(rects);
   MW_COUNT(texture_rects);MW_COUNT(polygons);MW_COUNT(polygon_points);MW_COUNT(triangle_arrays);MW_COUNT(triangle_vertices);MW_COUNT(triangle_indices);MW_COUNT(uploads);MW_COUNT(upload_bytes);
#undef MW_COUNT
   // V1 render_lines counts submitted commands, not constituent segments.
   out["air_circle_stroke_batches"]=int64_t(CampaignUnitFx::air_circle_stroke_batches);
   out["line_segments_submitted"]=int64_t(render_work.line_segments);out["multiline_commands_submitted"]=int64_t(render_work.multiline_commands);
   return out;
  }
  void set_campaign_shield_visual(V center,double radius){visual_shield_center=center;visual_shield_radius=center.is_finite()&&std::isfinite(radius)&&radius>0?float(radius):0.f;}
  void set_unit_underlay_retention(bool enabled){if(retain_unit_underlay!=enabled){retain_unit_underlay=enabled;if(enabled&&underlay_initialized)underlay_previous=underlay_current;else underlay_previous.clear();}}
  void set_empty_fx_retention(bool enabled){retain_empty_fx=enabled;}
  godot::Array campaign_support_visual(int64_t id)const{
   if(campaign&&displayed)for(const auto& u:displayed->units)if(u.id==id&&u.role==IndependentBattle::Cleric){
    godot::Array out;out.append(u.ready);out.append(u.heal);out.append(u.healing_active);out.append(u.heal_reconnecting);
    out.append(u.visual_patient>=0?displayed->units[size_t(u.visual_patient)].id:int64_t(-1));out.append(displayed->clock);out.append(u.priest_escape_ready);out.append(u.priest_escape_at);out.append(vec(u.priest_escape_origin));out.append(u.priest_recover_until);return out;
   }return {};
  }
  godot::Array campaign_special_visual(int64_t id)const{
   godot::Array row;
   if(!displayed)return row;
   for(const auto& u:displayed->units)if(u.id==id){
    row.append(u.special_action);row.append(vec(u.special_origin));row.append(vec(u.special_axis));row.append(vec(u.special_end));
    row.append(u.special_progress);row.append(u.special_locked);return row;
   }
   return row;
  }
  void set_ranged_warning_limit(int limit){ranged_warning_limit=std::clamp(limit,0,4);}
  void set_ranged_warning_packet_reuse(bool enabled){
   if(reuse_ranged_warning_packet!=enabled){warning_packet_valid=false;warning_packet_owner.reset();}
   reuse_ranged_warning_packet=enabled;
  }
  void set_body_attribute_reuse(bool enabled){reuse_body_attributes=enabled;if(!enabled){live_attributes.clear();grave_attributes.clear();}}
  void present(double fraction,bool draw_troops,godot::Rect2 view=godot::Rect2(),bool batch=false){
  using namespace godot;
  hud_occluded=false;
  auto next=runner.read();if(!next)return;
  displayed=std::move(next);if(!campaign)events_drained+=runner.take_events().size();++frames;
  if(!configured||!draw_troops)return;
  auto*raw=RenderingServer::get_singleton();if(!raw)return;
  ThreadWork::Scope scope(work_profiling?&present_work:nullptr);
  const bool sections=work_profiling&&profile_present_sections;
  auto section_start=sections?ThreadWork::now():ThreadWork::Stamp{};
  auto section=[&](int i){if(sections){const auto now=ThreadWork::now();present_sections[i].add(section_start,now);section_start=now;}};
  AaStroke::direct_storage=use_fast_stroke_storage;
  CampaignUnitFx::batch_cast_sigils=batch_cast_sigils;CampaignUnitFx::batch_air_runs=batch_air_runs;CampaignUnitFx::batch_air_circle_stroke=batch_air_circle_stroke;
  if(work_profiling)++render_work.frames;
  RenderWork::Server server{raw,work_profiling?&render_work:nullptr};auto*rs=&server;
  if(batch_overlay_rects&&campaign){server.rect_target=info_layer;server.pending=&overlay_rects;overlay_rects.clear();}
  const auto&s=*displayed;fraction=std::clamp(fraction,0.0,1.0);
  if(trace_health_rects){health_trace.clear();server.trace_rect_target=campaign?info_layer:overlay;server.trace_rects=&health_trace;}
  const bool health_cache=campaign&&use_health_style_cache&&s.units.size()<=10000;
  if(health_cache&&health_styles.size()!=s.units.size())health_styles.resize(s.units.size());
  // Policy 2 chooses the optimization by visible load, not the room name.
  // Last frame's count avoids another roster scan. First visible frame builds
  // normally; crossing the threshold changes only cost, never pixels.
  const bool prepare=campaign&&(prepared_pose_policy==1||(prepared_pose_policy==2&&presented_bodies>=64))&&s.units.size()<=10000;
  if(prepare&&prepared_poses.size()!=s.units.size())prepared_poses.resize(s.units.size());
  CampaignUnitFx::fast_arcs=use_exact_arc_cache;CampaignUnitFx::arc_calls=CampaignUnitFx::arc_hits=CampaignUnitFx::arc_points=0;
  CampaignUnitFx::fast_geometry=use_fx_geometry;CampaignUnitFx::batch_live_circles=use_live_circle_runs;
  CampaignUnitFx::basis_vertices=CampaignUnitFx::computed_vertices=CampaignUnitFx::stun_axis_builds=CampaignUnitFx::stun_axis_reuses=CampaignUnitFx::path_array_reuses=0;
  CampaignUnitFx::geometry_trace=trace_fx_geometry?&fx_geometry_paths:nullptr;
  if(trace_fx_geometry)fx_geometry_paths.clear();
  const bool local_info=campaign&&use_local_info&&!batch_overlay_rects&&!use_health_style_cache&&s.units.size()<=10000;
  if(local_info!=local_info_active){
   if(local_info){rs->canvas_item_clear(info_layer);combat_layers[2].invalidate();}
   else hide_info_slots(rs);
   local_info_active=local_info;
  }
  if(local_info&&info_slots.size()<s.units.size())info_slots.resize(s.units.size());
  // Select by measured visible body workload, not authored map. A small
  // hysteresis avoids toggling near the validated dense entry threshold.
  const bool gpu_requested=gpu_info_policy==1||(gpu_info_policy==2&&presented_bodies>=(gpu_info_active?800:1000));
  gpu_info_active=gpu_requested&&local_info&&use_info_stroke_batch&&use_info_circle_batch&&!trace_health_rects&&!trace_fx_geometry&&!gpu_info.failed;
  if(gpu_info_active)gpu_info.begin();else gpu_info.hide(raw);
  // The diagnostic triangle batch remains independent of exact retention.
  if(campaign&&retain_combat_layers&&!batch_overlay_rects){
   combat_layers[0].begin(raw,server.c,overlay);
   combat_layers[1].begin(raw,server.c,warning_layer);
   if(!local_info)combat_layers[2].begin(raw,server.c,info_layer);
   server.retained=combat_layers.data();server.retained_count=local_info?2:combat_layers.size();
  }else{
   for(auto& layer:combat_layers)layer.invalidate();
   rs->canvas_item_clear(overlay);
   if(campaign){rs->canvas_item_clear(warning_layer);if(!local_info)rs->canvas_item_clear(info_layer);}
  }
  if(campaign){
   const bool empty=s.bullets.empty()&&s.traces.empty();
   if(retain_empty_fx&&empty&&projectile_was_empty)++empty_fx_skips;
   else rs->canvas_item_clear(projectile_layer);
   projectile_was_empty=empty;
  }
  const RID attack_canvas=campaign?projectile_layer:overlay;
  underlay_current.clear();
  target_ring_count=target_ring_committed=target_ring_flashes=0;
  if(campaign&&target_ring_level>0&&target_ring_states.size()<s.units.size())target_ring_states.resize(s.units.size());
  if(use_sprite_index_cache&&reuse_sprite_lookup&&sprite_refs.size()<s.units.size())sprite_refs.resize(s.units.size());
  int index=0,ring_count[2]{};
  presented_bodies=culled_bodies=special_visuals=body_batches=batch_sprites=0;unit_fx={};
  batch=batch&&batch_configured;
  if(batch!=batch_visible){
   rs->canvas_item_set_visible(body_batch_item,batch);rs->canvas_item_set_visible(grave_batch_item,batch);
   if(batch)for(auto& entry:sprites){auto&slot=entry.second;if(slot.visible){rs->canvas_item_set_visible(slot.rid,false);slot.visible=false;}}
   batch_visible=batch;
  }
  if(batch){live_quads.clear();grave_quads.clear();live_quads.reserve(s.units.size());}
  // Conservative sprite/effect bounds, evaluated against the actual render
  // camera, not a physics-tick or stage-name visibility approximation.
  const bool use_view=campaign&&view.has_area();
  const Rect2 body_view=view.grow(160.f),effect_view=view.grow(460.f);
  // Presentation only. The ordinary projectile art fits inside 64 world
  // units of its interpolated tip, including AA and camera-edge margin.
  // Wide traces are bounded independently; warnings are never affected.
  const bool cull_attacks=use_view&&cull_offscreen_attacks&&view.position.is_finite()&&view.get_end().is_finite();
  const Rect2 attack_view=view.grow(64.f);
  culled_projectile_visuals=culled_trace_visuals=0;
  bool ring_changed[2]{};
  const float* ring_read[2]={ring_capacity[0]>0?ring_buffer[0].ptr():nullptr,ring_capacity[1]>0?ring_buffer[1].ptr():nullptr};
  float* ring_data[2]={};
  if(!lazy_ring_writes)for(int team=0;team<2;++team)if(ring_capacity[team]>0){
   ring_data[team]=ring_buffer[team].ptrw();ring_read[team]=ring_data[team];
   if(work_profiling)++ring_write_acquires;
  }
  std::array<const IndependentBattle::Pose*,4> warnings{};int warning_count=0;
  const bool cache_warnings=campaign&&reuse_ranged_warning_packet;
  const bool reuse_warnings=cache_warnings&&warning_packet_valid&&warning_packet_tick==s.tick&&warning_packet_view==view&&warning_packet_limit==ranged_warning_limit&&!warning_packet_owner.owner_before(displayed)&&!displayed.owner_before(warning_packet_owner);
  const bool check_hud=campaign&&hud_occlusion_rect.has_area();
  section(0);
  for(const auto&u:s.units){
   if(campaign&&u.role==IndependentBattle::Traveler){
    // Civilians are drawn by the authored encounter adapter. Same
    // interpolation and conservative CivilianPose.WORK_BODY footprint.
    if(check_hud&&!hud_occluded&&u.hp>0.f&&u.active&&!u.deployment_pending){
     const V p=vec(u.previous).lerp(vec(u.position),fraction);
     hud_occluded=hud_occlusion_rect.intersects(Rect2(p+V(-24,-30),V(64,48)));
    }
    continue;
   }
   if(campaign&&u.role==IndependentBattle::BossProxy)continue;
   // Select at most four attacks, not four rays. Even offscreen shooters may threaten the view.
   if(campaign&&!reuse_warnings&&u.aim_ray_count&&ranged_warning_limit>0){
    const V start=vec(u.aim_origin);bool visible_ray=!use_view;
    for(int k=0;k<u.aim_ray_count&&!visible_ray;++k)visible_ray=view.intersects(Rect2(start,V()).expand(vec(u.aim_ends[k])).grow(2.f),true);
    if(visible_ray){
     int pos=0;while(pos<warning_count&&(warnings[pos]->aim_arrival<u.aim_arrival||(warnings[pos]->aim_arrival==u.aim_arrival&&warnings[pos]->id<u.id)))++pos;
     if(pos<ranged_warning_limit){
      warning_count=std::min(warning_count+1,ranged_warning_limit);
      for(int k=warning_count-1;k>pos;--k)warnings[k]=warnings[k-1];
      warnings[pos]=&u;
     }
    }
   }
   ++index;
   const int phase=visual_phase(u,s.clock,campaign);
   const V render_point=vec(u.previous).lerp(vec(u.position),fraction);
   float threat_alpha=0.f;bool threat_flash=false;
   if(campaign&&target_ring_level>0){
    auto& state=target_ring_states[size_t(&u-s.units.data())];
    const bool active=phase==1&&u.player_threat;
    if(active&&!state.active){state.acquired=s.clock;state.last_clock=-IndependentBattle::INF;}
    state.active=active;
    if(active){
     // The pulse uses simulation time, not the render interpolation.
     // Keep the exact same math and invalidate on every changing input.
     if(cache_target_ring_style&&state.last_clock==s.clock&&state.level==target_ring_level&&state.committed==u.player_threat_committed){
      threat_alpha=state.alpha;threat_flash=state.flash;
      if(work_profiling)++target_ring_style_hits;
     }else{
      const float age=std::max(0.f,s.clock-state.acquired);
      const float pulse=std::round((.5f+.5f*std::cos(age*CampaignUnitFx::TAU/.8f))*7.f)/7.f;
      const float base=u.player_threat_committed?.40f:.28f;
      threat_flash=age<.16f;
      threat_alpha=base+.06f*pulse+(threat_flash?.10f*(1.f-age/.16f):0.f);
      const float gain=target_ring_level==1?.65f:target_ring_level==3?1.30f:1.f;
      threat_alpha=std::min(.60f,threat_alpha*gain);
      state.last_clock=s.clock;state.level=target_ring_level;state.committed=u.player_threat_committed;state.alpha=threat_alpha;state.flash=threat_flash;
      if(work_profiling)++target_ring_style_builds;
     }
    }
   }
   const bool long_effect=phase==1&&(u.visual_patient>=0||u.healing_active||u.special_action!=0||s.clock-u.priest_escape_at<.35f);
   if(use_view&&phase!=0&&!(long_effect?effect_view:body_view).has_point(render_point)){
    auto* found=find_sprite(u.id,size_t(&u-s.units.data()),false,true);
    if(found&&found->visible){rs->canvas_item_set_visible(found->rid,false);found->visible=false;}
    ++culled_bodies;continue;
   }
   Sprite* slot=nullptr;
   if(!batch){
    slot=find_sprite(u.id,size_t(&u-s.units.data()),phase!=0);
    if(!slot)continue;
    if(!slot->rid.is_valid()){
     slot->rid=rs->canvas_item_create();rs->canvas_item_set_parent(slot->rid,parent);rs->canvas_item_set_draw_index(slot->rid,index-1);
     if(campaign)rs->canvas_item_set_z_as_relative_to_parent(slot->rid,false);
     // Native present() already interpolates snapshot positions. Do not let Godot interpolate the same transform a second time.
     rs->canvas_item_set_interpolated(slot->rid,false);
     rs->canvas_item_set_visible(slot->rid,false);
    }
   }
   if(threat_alpha>0.f){
    UnderlayPacket packet;packet.kind=4;
    packet.point=render_point+V(0,u.role==IndependentBattle::Giant?33:u.role==IndependentBattle::Skeleton?10:12);
    packet.progress=std::max(1.f,u.radius+.2f);
    packet.ink=Color(.93f,.24f,.29f,threat_alpha);
    underlay_current.push_back(packet);++target_ring_count;
    if(u.player_threat_committed)++target_ring_committed;
    if(threat_flash)++target_ring_flashes;
   }
   if(phase==1&&ring_read[u.team]&&ring_count[u.team]<ring_capacity[u.team]){
    const int team=u.team,offset=ring_count[team]++*8;
    const V foot=render_point+V(0,u.role==IndependentBattle::Giant?33:u.role==IndependentBattle::Skeleton?10:12);
    const float scale=(u.radius+1.5f)/18.f;
    const float values[8]={scale,0,0,float(foot.x),0,scale*.49f,0,float(foot.y)};
    if(lazy_ring_writes){
     // The four other components are zero on initialization and on every
     // reference write. No transform or instance order change.
     const float* before=ring_read[team]+offset;
     if(work_profiling)ring_component_tests+=4;
     if((before[0]!=values[0])|(before[3]!=values[3])|(before[5]!=values[5])|(before[7]!=values[7])){
      if(!ring_data[team]){
       ring_data[team]=ring_buffer[team].ptrw();ring_read[team]=ring_data[team];
       if(work_profiling)++ring_write_acquires;
      }
      std::copy_n(values,8,ring_data[team]+offset);ring_changed[team]=true;
     }
    }else{
     float* out=ring_data[team]+offset;
     if(work_profiling)ring_component_tests+=8;
     for(int k=0;k<8;++k)if(out[k]!=values[k]){out[k]=values[k];ring_changed[team]=true;}
    }
   }
    const bool visible=phase!=0;
   if(slot){
    if(slot->visible!=visible){rs->canvas_item_set_visible(slot->rid,visible);slot->visible=visible;}
    if(slot->phase!=phase){
     if(campaign)rs->canvas_item_set_z_index(slot->rid,phase==3?-40:1);
     else rs->canvas_item_set_draw_index(slot->rid,phase==3?index-100001:index-1);
     slot->phase=phase;slot->depth_key=std::numeric_limits<int>::min();
    }
    // Stable foot-depth ordering for existing individual sprite RIDs, no roster sort.
    if(campaign&&visible){const int y=int(std::clamp(render_point.y+(u.role==IndependentBattle::Giant?33.f:u.role==IndependentBattle::Skeleton?10.f:12.f),-30000.f,30000.f));
     const int key=y*32768+std::min(index,32767);if(slot->depth_key!=key){rs->canvas_item_set_draw_index(slot->rid,key);slot->depth_key=key;}}
   }
   if(!visible)continue;
   ++presented_bodies;
   const bool unit_profile=work_profiling&&profile_unit_sections;
   auto unit_stamp=unit_profile?ThreadWork::now():ThreadWork::Stamp{};
   auto unit_section=[&](int i){if(unit_profile){auto now=ThreadWork::now();unit_sections[i].add(unit_stamp,now);unit_stamp=now;}};
   TroopPoseKernel::Input<V> d;
   TroopPoseKernel::Frame<V> f;
   PreparedPose* cached=prepare?&prepared_poses[&u-s.units.data()]:nullptr;
   if(cached&&cached->tick==s.tick&&!(cached->input.flags&TroopPoseKernel::WARD)){
    d=cached->input;f=cached->frame;f.point=TroopPoseKernel::place(d,cached->terms,fraction);++pose_reuses;
   }else{
   d.previous=vec(u.previous);d.current=vec(u.position);d.velocity=vec(u.velocity);d.front=vec(u.facing);d.locked=d.front;
   d.target=vec(u.aim);d.hit_direction=vec(u.hit_direction);d.role=u.role==IndependentBattle::Warrior?IndependentBattle::Skeleton:u.role;d.team=u.team;d.formation=u.formation;d.squad=u.squad;
   d.flags=(u.undead?1:0)|(u.guarded?2:0);
   if(s.clock<u.stun_until)d.flags|=TroopPoseKernel::STUNNED;
    if(u.fire!=-IndependentBattle::INF)d.flags|=TroopPoseKernel::AIMING;
   if(s.clock<u.ward){d.flags|=TroopPoseKernel::WARD;d.target=d.current+d.front*85;}
   if(u.role==3&&u.heal!=-IndependentBattle::INF&&(!campaign||u.visual_patient>=0)){
    d.flags|=u.undead?TroopPoseKernel::CASTING:TroopPoseKernel::TREATING;
    if(s.clock>=u.heal-(u.undead&&campaign?.6f*(1.f-.58f):0.f))d.flags|=TroopPoseKernel::HEAL;
    d.target=d.front;
    if(campaign&&u.visual_patient>=0){const auto& patient=s.units[size_t(u.visual_patient)];d.target=vec(patient.position-u.position).normalized();}
   }
   d.hit_at=u.hit;d.swing=u.swing;d.strike=u.strike;d.pull=std::clamp(1.0-(u.fire-s.clock)/(u.role==IndependentBattle::Mage?.60:.32),0.0,1.0);d.recoil=std::clamp(double(u.flash-s.clock)/.12,0.0,1.0);
    if(phase!=1){d.velocity=V();d.swing=d.strike=-IndependentBattle::INF;d.hit_at=-IndependentBattle::INF;d.flags&=TroopPoseKernel::UNDEAD;d.recoil=0;}
    f=TroopPoseKernel::evaluate(d,s.clock,s.clock,fraction,cached?&cached->terms:nullptr,u.role==IndependentBattle::Warrior&&u.undead,phase==1?u.walk_distance:-1.0,skip_overwritten_pose);
    ++pose_builds;
    if(cached){cached->tick=s.tick;cached->input=d;cached->frame=f;}
   }
   Rect2 body=f.atlas==0?Rect2(-20.5,-25,41,41):Rect2(-27,-27,54,54);
   Rect2 region(f.column*128,f.row*128,128,128);
   if(f.atlas==11){
    body=Rect2(-30,-39,60,60);
    // The existing five directional sword cells already include a
    // committed forward cut. Hold it through the entire charge, with
    // the original anchor/scale; no new art or extra sword overlay.
    int row=f.row;
    if(campaign&&phase==1){
     if(u.special_action==6)row=3;
     else if(u.special_action==7)row=4;
     else if(u.sword_charge_recover)row=5;
     if(u.special_action==7||u.sword_charge_recover){f.point=render_point;f.rotation=0;}
    }
    region=Rect2(f.column*192,row*192,192,192);
   }
   const bool authored_pose=campaign&&(u.role==4||u.role==7||((u.role==IndependentBattle::Skeleton||u.role==IndependentBattle::Warrior)&&!u.undead));
   Transform2D t;
   if(skip_overwritten_pose&&(authored_pose||phase==2||phase==3)){
    if(work_profiling)++overwritten_basis_skips;
   }else if(use_basis_reuse&&slot&&slot->basis_valid&&slot->basis_rotation==f.rotation&&slot->basis_mirror==f.mirror){
    t=slot->base_basis;t.set_origin(f.point);if(work_profiling)++basis_hits;
   }else{
    t=Transform2D(f.rotation,V(f.mirror,1),0,f.point);
    if(use_basis_reuse&&slot){slot->base_basis=t;slot->basis_rotation=f.rotation;slot->basis_mirror=f.mirror;slot->basis_valid=true;}
    if(work_profiling)++basis_builds;
   }
   Color color(f.brightness,f.brightness,f.brightness);
   V blade_axis;
   int knight_row=-1,knight_column=0;
   if(authored_pose){
    constexpr double pi=3.14159265358979323846;
    int sector=0;double flip=1.;
    if(!skip_overwritten_pose||u.role==7){sector=(int(std::round(d.front.angle()*4/pi))%8+8)%8;flip=sector>=3&&sector<=5?-1.:1.;}
    if(u.role==7){
     constexpr int columns[]={1,3,0,3,1,2,2,2};
     int row=0;
     const V at=render_point+d.hit_direction*(phase==1?std::clamp(1.f-(s.clock-u.hit)/.12f,0.f,1.f)*5.f:0.f);
     V feet=at+V(0,33);float rotation=0,scale=1;
     if(phase==1&&std::isfinite(u.swing)){
      const float load=CampaignUnitFx::clamp01(1-(u.swing-s.clock)/.43f);
      feet-=d.front*(4*load);rotation=-d.front.x*load*.13f;scale-=.045f*load;
     }else if(phase==1&&s.clock<u.strike){
      const float elapsed=std::max(0.f,.32f-(u.strike-s.clock));
      if(elapsed<.19f){row=1;CampaignUnitFx::draw_giant_sweep(rs,overlay,u,at,elapsed,unit_fx);}
      const float follow=1-CampaignUnitFx::clamp01(elapsed/.32f);
      feet+=d.front*(5.5f*follow);rotation=d.front.x*.13f*follow;
     }else if(phase==1&&d.previous.distance_to(d.current)>.05f){
      row=2+std::min(3,int(u.walk_distance/20.f));++unit_fx.giant_walk;
     }
     f.atlas=9;body=Rect2(-70,-119.22,140,140);region=Rect2(columns[sector]*640,row*640,640,640);
     const float slant=sector==5?-.16f:sector==7?.16f:0.f;
     t=Transform2D(rotation+slant,V(flip,scale),0,feet);
     color=Color(1+(f.brightness-1)*(.5/.55),1+(f.brightness-1)*(.5/.55),1+(f.brightness-1)*(.5/.55));
    }else{
     constexpr int columns[]={2,1,0,1,2,3,3,3};
     int row=phase==1&&(u.swing!=-IndependentBattle::INF||s.clock<u.strike)?2:d.velocity.length_squared()>25?int(s.clock*5)%2:0;
     V front=d.front;
     blade_axis=front.rotated(.42);
     if(phase==1&&u.special_action!=0){
      V axis=vec(u.special_axis);
      if(axis.length_squared()<.001)axis=front;
      if(u.special_action==1){
       blade_axis=axis.rotated(.42*(1-u.special_progress));row=2;
      }else if(u.special_action==3){
       blade_axis=axis.rotated(u.special_progress*2*pi);front=blade_axis;row=2;
      }else if(u.special_action==2||u.special_action==4||u.special_action==5||u.special_action==6||u.special_action==7){
       blade_axis=axis;front=axis;row=(u.special_action==2||u.special_action==6)?2:3;
      }
     }
     sector=(int(std::round(front.angle()*4/pi))%8+8)%8;flip=sector>=3&&sector<=5?-1.:1.;
     f.mirror=flip;
     knight_row=row;knight_column=columns[sector];
     f.atlas=10;body=Rect2(-34,-51,68,68);region=Rect2(knight_column*192,(row+(u.team==0?4:0))*192,192,192);
     const V at=render_point+d.hit_direction*(phase==1?std::clamp(1.f-(s.clock-u.hit)/.12f,0.f,1.f)*5.f:0.f);
     const float lean=sector==5?-.14f:sector==7?.14f:0.f;
     const float rotation=(phase==1&&(u.special_action==4||u.special_action==5))?front.x*.15f:0.f;
     t=Transform2D(rotation+lean,V(flip,1)*(u.role==IndependentBattle::Knight?1.f:.73f),0,at);
     if(phase==1&&(u.special_action==4||u.special_action==5)){
      const V axis=vec(u.special_axis);
      const float travelled=at.distance_to(vec(u.special_origin));
      const Color ink=u.team==0?CampaignUnitFx::rgb(211,228,249):CampaignUnitFx::rgb(255,228,190);
      for(int i=3;i>=1;--i){
       const float distance=std::min(travelled,18.f*i);if(distance<3)continue;
       const Transform2D ghost(rotation+lean,V(flip,1),0,at-axis*distance);
       UnderlayPacket packet;packet.kind=2;packet.transform=ghost;packet.body=body;packet.region=region;packet.ink=CampaignUnitFx::alpha(ink,.35f/i);
       underlay_current.push_back(packet);++unit_fx.dash_ghosts;
      }
     }
    }
   }
    // Existing approved skeleton grave and rise cells. Other undead use
    // the existing directional idle art revealed from the ground up.
    if(phase==3){
     f.atlas=0;body=Rect2(-25.5,-36,51,51);region=Rect2(0,1152,128,128);
     color=Color(1,1,1);t=Transform2D(0,vec(u.position));
    }else if(phase==2){
     const float p=std::clamp((s.clock-u.hit)/.44f,0.f,1.f);
     const bool giant=u.role==IndependentBattle::Giant;
     const float fall=CampaignUnitFx::ease_out(p,giant?.58f:.55f);
     const float scale=giant?1.f:41.f/51.f;
     const V point=vec(u.position)+(-vec(u.facing)*fall*(giant?10.f:13.f)+V(0,giant?33.f:fall*7))*scale;
     const int sector=(int(std::round(d.front.angle()*4/CampaignUnitFx::PI))%8+8)%8;
     const float slant=giant?(sector==5?-.16f:sector==7?.16f:0.f):float(f.rotation);
     t=Transform2D(slant-(d.front.x>0?1.f:d.front.x<0?-1.f:0.f)*fall*(giant?.65f:1.f),V(f.mirror,1.f-fall*(giant?.76f:.72f)),0,point);
     color=giant?CampaignUnitFx::rgb(226,209,188,1-p*p):Color(.84,.78,.69,1-p*p);
     if(campaign)CampaignUnitFx::draw_fall_dust(rs,overlay,u,p,unit_fx);
    }else if(phase==4){
     const float p=std::clamp(1.f-(u.rise_until-s.clock)/.4f,0.f,1.f);
     const float rise=std::max(.01f,p*p*(3.f-2.f*p));
     if(!u.player_raised){UnderlayPacket packet;packet.kind=1;packet.point=render_point;packet.progress=p;underlay_current.push_back(packet);++unit_fx.rise_fx;}
     if(f.atlas==11){
      region.position.y=(p<.38f?6:p<.75f?7:0)*192;
      color.a=std::min(1.f,p/.24f);
     }else if(u.role==IndependentBattle::Skeleton){
      region.position.y=(6+std::min(2,int(p*3)))*128;
     }else if(u.role==IndependentBattle::Giant){
      const float expansion=CampaignUnitFx::ease_out(p,.48f);
      const int sector=(int(std::round(d.front.angle()*4/CampaignUnitFx::PI))%8+8)%8;
      t=Transform2D(sector==5?-.16f:sector==7?.16f:0.f,V(f.mirror,.3f+.7f*expansion),0,render_point+V(0,33));
      color=Color(1,1,1,expansion);
     }else{
      const float base=body.get_end().y;
      body.size.y*=rise;body.position.y=9+(base-9)*rise*rise-body.size.y;
      region.size.y*=rise;color=Color(1,1,1,std::min(1.f,p/.55f));
     }
     if(u.player_raised){
      const float reveal=std::clamp((p-.24f)/.30f,0.f,1.f);
      color.a*=reveal*reveal*(3.f-2.f*reveal);
     }
    }
   unit_section(0);
   // Use the actual drawn body rectangle and pose transform, not the
   // much smaller collision circle. No extra roster scan or bridge rows.
   if(check_hud&&!hud_occluded&&(phase==1||phase==4)&&color.a>.05f)
    hud_occluded=hud_occlusion_rect.intersects(t.xform(body));
   if(batch){
    // Graves retain their underlay order. Live/transition bodies preserve
    // the exact roster order; only contiguous equal-atlas runs are combined.
    (phase==3?grave_quads:live_quads).push_back({f.atlas,body,region,t,color});
   }else{
    RID texture=textures[f.atlas];
    if(!slot->initialized||slot->texture!=texture||slot->body!=body||slot->region!=region||slot->color!=color){
     rs->canvas_item_clear(slot->rid);rs->canvas_item_add_texture_rect_region(slot->rid,body,texture,region,color,false,true);
     slot->texture=texture;slot->body=body;slot->region=region;slot->color=color;++draw_updates;
    }
    if(!slot->initialized||slot->pose!=t){rs->canvas_item_set_transform(slot->rid,t);slot->pose=t;++transform_updates;}slot->initialized=true;
   }
   unit_section(1);
   V point=render_point;
   if(campaign&&phase==1&&u.role==IndependentBattle::Warrior&&u.team==0&&u.undead&&(u.special_action==6||u.special_action==7)){
    ++special_visuals;
    const V axis=vec(u.special_axis),side=axis.orthogonal();
    const Color jade(.44,.86,.66);
    auto line=[&](V a,V b,Color c,float w){rs->canvas_item_add_line(overlay,a,b,c,w,true);};
    if(u.special_action==6){
     const V origin=vec(u.special_origin),end=vec(u.special_end);
     // Ally cue is intentionally quieter than the hostile filled warning.
     if(origin.distance_squared_to(end)>.01f){
      line(origin,end,Color(jade.r,jade.g,jade.b,.22f+.15f*u.special_progress),1.4f);
      line(end,end-axis*12+side*7,Color(jade.r,jade.g,jade.b,.4f),1.4f);
      line(end,end-axis*12-side*7,Color(jade.r,jade.g,jade.b,.4f),1.4f);
     }
    }else{
     {PackedVector2Array lines;for(int n=-1;n<=1;++n){lines.append(point-axis*8+side*(n*7));lines.append(point-axis*34+side*(n*7));}CampaignUnitFx::same_lines(rs,overlay,lines,Color(jade.r,jade.g,jade.b,.40f),1.5f);}
     PackedVector2Array slash;for(int n=0;n<=8;++n)slash.append(point+axis.rotated(-.9f+1.8f*float(n)/8.f)*28.f);
     PackedColorArray colors;colors.append(Color(jade.r,jade.g,jade.b,.65f));
     rs->canvas_item_add_polyline(overlay,slash,colors,2.4f,true);
    }
   }
   if(campaign&&phase==1&&(u.role==IndependentBattle::Knight||((u.role==IndependentBattle::Skeleton||u.role==IndependentBattle::Warrior)&&!u.undead))){
    // Draw the existing knight sword from the painted glove socket. Telegraphs
    // use the actual native action phase, not a second attack simulation.
    const Color team_color=u.team==0?Color(.44,.86,.66):Color(1,.45,.48);
    const Color warning=u.special_locked?Color(1,.61,.52):team_color;
    auto line=[&](V a,V b,Color c,float w){rs->canvas_item_add_line(overlay,a,b,c,w,true);};
    auto poly=[&](const PackedVector2Array& points,Color c,float w){PackedColorArray colors;colors.append(c);rs->canvas_item_add_polyline(overlay,points,colors,w,true);};
    if(u.special_action!=0)++special_visuals;
    if(knight_row>=0){
     static const V grip[4][4]={{V(1.1,-10.4),V(9.6,-12.4),V(14.9,-13.1),V(5.6,-12)},
      {V(1.6,-15.6),V(11.4,-15.6),V(15.6,-14.7),V(6,-16.2)},
      {V(-12.3,-30),V(-8.9,-29),V(-3.3,-27),V(12.5,-30)},
      {V(-8.9,-10.2),V(-2.5,-12.2),V(15.4,-14.9),V(12.3,-16.2)}};
     V hand=t.xform(grip[knight_row][knight_column]);
     const bool swordsman=u.role!=IndependentBattle::Knight;
     if(swordsman)blade_axis=vec(u.facing).rotated(u.special_action==6?-.95f:u.special_action==7?(-.9f+1.8f*u.special_progress):u.swing!=-IndependentBattle::INF?-.8f:s.clock<u.strike?.85f:.42f);
     V tip=u.special_action==3?vec(u.special_origin)+blade_axis*95.f:hand+blade_axis*(swordsman?24.f:u.special_action==2||u.special_action==4?48.f:38.f);
     V direction=hand.direction_to(tip),side=direction.orthogonal();
     line(hand-direction*6,hand+direction*3,Color(.49,.31,.25),4.5f);
     line(hand,tip,Color(.88,.90,.94),4.f);
     line(hand,tip,Color(1,.98,.90),1.5f);
     line(hand-side*5,hand+side*5,Color(1,.78,.42),2.5f);
     if(u.special_action==1||u.special_action==3){
      const V origin=vec(u.special_origin),axis=vec(u.special_axis);
      const int steps=u.special_action==1?24:10;
      PackedVector2Array points;
      for(int n=0;n<=steps;++n){
       const float p=float(n)/steps;
       const float progress=u.special_action==1?p:std::max(0.f,u.special_progress-.30f)+p*std::min(.30f,u.special_progress);
       points.append(origin+axis.rotated(progress*6.2831853f)*95.f);
      }
      // Contrast under-stroke keeps the authored boundary legible on
      // both pale stone and dark ground. Same radius and action clock.
      if(u.special_action==1){
       poly(points,Color(.07,.05,.08,.68),4.f);
       poly(points,Color(team_color.r,team_color.g,team_color.b,.42f+.26f*u.special_progress),2.f);
      }else poly(points,Color(1,.85,.65,.65),4.5f);
     }
     if(u.special_action==2||u.special_action==6){
      V origin=vec(u.special_origin),end=vec(u.special_end),side=vec(u.special_axis).orthogonal()*(u.special_action==6?28.f:35.f);
      if(origin.distance_squared_to(end)>.01f){
       PackedVector2Array outline;outline.append(origin+side);outline.append(end+side);outline.append(end-side);outline.append(origin-side);
       PackedColorArray colors;colors.append(Color(warning.r,warning.g,warning.b,.10f+.12f*u.special_progress));
       rs->canvas_item_add_polygon(overlay,outline,colors);
       outline.append(origin+side);
       poly(outline,Color(.07,.05,.08,.68),4.f);
       poly(outline,Color(warning.r,warning.g,warning.b,.56f+.30f*u.special_progress),2.f);
       line(origin,end,Color(.07,.05,.08,.55),3.5f);
       line(origin,end,Color(warning.r,warning.g,warning.b,.75f),1.8f);
      }
     }
    }
    if(u.special_action==7){
     const V axis=vec(u.special_axis),side=axis.orthogonal();
     {PackedVector2Array lines;for(int n=-1;n<=1;++n){lines.append(point-axis*8+side*(n*7));lines.append(point-axis*34+side*(n*7));}CampaignUnitFx::same_lines(rs,overlay,lines,Color(1,.85,.62,.58),1.6f);}
     PackedVector2Array slash;for(int n=0;n<=8;++n)slash.append(point+axis.rotated(-.9f+1.8f*float(n)/8.f)*28.f);
     poly(slash,Color(1,.9,.72,.80),3.f);
    }
    if(u.special_action==4||u.special_action==5){
     V axis=vec(u.special_axis),side=axis.orthogonal();
     {PackedVector2Array lines;for(int n=-1;n<=1;++n){lines.append(point-axis*15+side*(n*11));lines.append(point-axis*45+side*(n*11));}CampaignUnitFx::same_lines(rs,overlay,lines,Color(1,.84,.59,.48),1.5f);}
    }
   }
    if(campaign&&phase==1){
     if(!local_info){
      if(work_profiling)++health_style_requests;
      if(health_cache){
       auto& entry=health_styles[size_t(&u-s.units.data())];
       if(entry.tick!=s.tick||entry.id!=u.id){
        entry.tick=s.tick;entry.id=u.id;entry.style=CampaignUnitFx::prepare_health(u,s.clock);
        if(work_profiling)++health_style_evaluations;
       }else if(work_profiling)++health_style_reuses;
       CampaignUnitFx::draw_prepared_health(rs,info_layer,entry.style,point,unit_fx);
      }else{
       if(work_profiling)++health_style_evaluations;
       CampaignUnitFx::draw_health(rs,info_layer,u,point,s.clock,unit_fx);
      }
     }
     if(u.team==0&&visual_shield_radius>0&&point.distance_squared_to(visual_shield_center)<=visual_shield_radius*visual_shield_radius){
      UnderlayPacket packet;packet.kind=3;packet.point=point;underlay_current.push_back(packet);++unit_fx.protected_marks;
     }
    }
    if(!campaign&&phase==1&&u.hp<u.max_hp){
    const V health_origin=point+V(-11.5,-27.f);
    rs->canvas_item_add_rect(overlay,Rect2(health_origin,V(23,3.5)),Color(.08,.08,.08,.8));
    rs->canvas_item_add_rect(overlay,Rect2(health_origin,V(23*u.hp/u.max_hp,3.5)),u.team==0?Color(.3,.9,.6):Color(.95,.3,.25));
   }
    if(campaign&&phase==1){
     if(u.role==IndependentBattle::Mage&&!u.undead){UnderlayPacket packet;packet.point=point;underlay_current.push_back(packet);}
     const V hit_point=point+d.hit_direction*float(std::clamp(1.0-(s.clock-d.hit_at)/.12,0.0,1.0)*(u.guarded?2.0:5.0));
     CampaignUnitFx::draw_cast_warning(rs,warning_layer,u,s,point,fraction,view);
     unit_stamp=unit_profile?ThreadWork::now():ThreadWork::Stamp{};
     if(local_info)present_local_info(rs,size_t(&u-s.units.data()),u,s.clock,point,hit_point);
     unit_section(2);
     CampaignUnitFx::draw_live(rs,overlay,info_layer,u,s,f,t,hit_point,fraction,view,unit_fx,!local_info);
     unit_section(3);
    }
    if(!campaign&&s.clock<u.ward)rs->canvas_item_add_line(overlay,point+d.front*26+d.front.orthogonal()*35,point+d.front*26-d.front.orthogonal()*35,Color(.3,.7,1,.8),3,true);
  }
  section(1);
  rs->flush();
  if(campaign)emit_unit_underlay();
  if(batch){emit_body_batches(grave_batch_item,grave_quads,grave_attributes);emit_body_batches(body_batch_item,live_quads,live_attributes);}
  for(int team=0;team<2;++team)if(ring_mesh[team].is_valid()){
   if(ring_changed[team]){rs->multimesh_set_buffer(ring_mesh[team],ring_buffer[team]);++ring_uploads;}
   if(ring_visible[team]!=ring_count[team]){ring_visible[team]=ring_count[team];rs->multimesh_set_visible_instances(ring_mesh[team],ring_visible[team]);}
  }
  if(reuse_warnings){
   ++warning_packet_hits;
  }else{
   PackedVector2Array segments,locked_segments;
   for(int n=0;n<warning_count;++n){
    const auto& u=*warnings[n];const V start=vec(u.aim_origin);
    for(int k=0;k<u.aim_ray_count;++k){
     const V end=vec(u.aim_ends[k]),delta=end-start;const float length=delta.length();
     if(length<=.01f)continue;const V axis=delta/length;
     auto& lines=u.mage_locked?locked_segments:segments;
     for(float d=0;d<length;d+=24.f){lines.append(start+axis*d);lines.append(start+axis*std::min(d+12.f,length));}
    }
   }
   if(cache_warnings){
    warning_packet_owner=displayed;warning_packet_tick=s.tick;warning_packet_view=view;warning_packet_limit=ranged_warning_limit;warning_packet_valid=true;
    warning_packet_segments=segments;warning_packet_locked=locked_segments;
   }
   ++warning_packet_builds;warning_packet_vertices+=segments.size()+locked_segments.size();
   if(!cache_warnings){
    if(!segments.is_empty()){PackedColorArray colors;colors.append(Color(1.f,208.f/255.f,151.f/255.f,200.f/255.f));rs->canvas_item_add_multiline(warning_layer,segments,colors,2.f,true);}
    if(!locked_segments.is_empty()){PackedColorArray colors;colors.append(Color(1.f,.84f,.95f,1.f));rs->canvas_item_add_multiline(warning_layer,locked_segments,colors,2.8f,true);}
   }
  }
  if(cache_warnings){
   if(!warning_packet_segments.is_empty()){PackedColorArray colors;colors.append(Color(1.f,208.f/255.f,151.f/255.f,200.f/255.f));rs->canvas_item_add_multiline(warning_layer,warning_packet_segments,colors,2.f,true);}
   if(!warning_packet_locked.is_empty()){PackedColorArray colors;colors.append(Color(1.f,.84f,.95f,1.f));rs->canvas_item_add_multiline(warning_layer,warning_packet_locked,colors,2.8f,true);}
  }
  section(2);
  const auto attack_start=sections?ThreadWork::now():ThreadWork::Stamp{};
  for(const auto&t:s.traces){
   V start=vec(t.start),end=vec(t.end);
   if(cull_attacks&&start.is_finite()&&end.is_finite()&&std::isfinite(t.width)){
    Rect2 bounds;
    if(t.type==0)bounds=Rect2(start,V()).expand(end).grow(std::max(3.f,std::abs(t.width)));
    else{const float reach=(end-start).length()+5.f;bounds=Rect2(start-V(reach,reach),V(reach*2,reach*2));}
    if(!attack_view.intersects(bounds,true)){++culled_trace_visuals;continue;}
   }
   if(work_profiling)++attack_trace_visits;
   if(t.type==0){rs->canvas_item_add_line(attack_canvas,start,end,Color(.35,.85,1,.45),t.width*2,true);rs->canvas_item_add_line(attack_canvas,start,end,Color(.85,1,1,.95),3,true);}
   else{V axis=end-start;
    if(use_flame_multiline){
     PackedVector2Array lines;lines.resize(18);auto* points=lines.ptrw();
     for(int k=-4;k<=4;++k){*points++=start;*points++=start+axis.rotated(k*t.width/4.f);}
     PackedColorArray colors;colors.append(Color(1,.48,.12,.28));
     rs->canvas_item_add_multiline(attack_canvas,lines,colors,5,true);if(work_profiling)++flame_batches;
    }else for(int k=-4;k<=4;++k)rs->canvas_item_add_line(attack_canvas,start,start+axis.rotated(k*t.width/4.f),Color(1,.48,.12,.28),5,true);
   }
  }
  if(campaign)for(const auto&w:s.wards){
   Color color=w.team==0?Color(.3,.85,1,.8):Color(.76,.52,1,.8);
   if(w.pending)color.a=.28;
   else color.a=.35f+.5f*w.hp/19.2f;
   for(int n=1;n<9;++n)rs->canvas_item_add_line(overlay,vec(w.points[n-1]),vec(w.points[n]),color,w.pending?2:5,true);
  }
  const auto bullet_start=sections?ThreadWork::now():ThreadWork::Stamp{};
  if(sections)attack_traces_work.add(attack_start,bullet_start);
  // Preserve the original canvas and command order. A texture command
  // overwrites the previous command transform; reset only before the
  // next world-space primitive (or at the end). Adjacent equal-color
  // straight lines may share one ordered multiline, never across textures.
  const bool runs=campaign&&use_attack_runs;
  bool texture_transform=false;
  AaStroke::CircleBatch circles;
  auto flush_circles=[&](){if(!circles.empty()){circles.draw(rs,attack_canvas);if(work_profiling)++attack_circle_batches;}};
  PackedVector2Array line_points;
  Color line_ink;float line_width=0;
  auto flush_lines=[&](){
   if(line_points.is_empty())return;
   if(line_points.size()==2)rs->canvas_item_add_line(attack_canvas,line_points[0],line_points[1],line_ink,line_width,true);
   else{PackedColorArray colors;colors.append(line_ink);rs->canvas_item_add_multiline(attack_canvas,line_points,colors,line_width,true);if(work_profiling)++attack_line_batches;}
   line_points.clear();
  };
  auto reset_transform=[&](){if(texture_transform){rs->canvas_item_add_set_transform(attack_canvas,godot::Transform2D());texture_transform=false;}};
  auto begin_texture=[&](const godot::Transform2D& t){
   flush_circles();
   if(runs){flush_lines();if(texture_transform&&work_profiling)++attack_resets_saved;texture_transform=true;}
   rs->canvas_item_add_set_transform(attack_canvas,t);
  };
  auto end_texture=[&](){if(!runs)rs->canvas_item_add_set_transform(attack_canvas,godot::Transform2D());};
  for(const auto& b:s.bullets){
   const V point=vec(b.previous).lerp(vec(b.position),fraction);
   // Do not cull unfamiliar oversized shell ranks. Full-field/debug
   // presentation, gameplay snapshots and projectile lifetimes are unchanged.
   if(cull_attacks&&b.shell_rank<=4&&point.is_finite()&&!attack_view.has_point(point)){++culled_projectile_visuals;continue;}
   const V axis=vec(b.velocity).normalized();
   if(campaign&&b.source!=0&&b.role==IndependentBattle::Archer&&projectile_atlas.is_valid()){
    // Arrow tip is the simulated contact point. The shared atlas includes
    // the short non-emissive wake, shaft, feathers and steel head.
    const V size(34.f,10.f);
    const godot::Rect2 region(V(1.f+64.f*float(b.team==0?8:9),1),V(62,62));
    if(work_profiling)++attack_texture_visits;
    begin_texture(godot::Transform2D(axis.angle(),point));
    rs->canvas_item_add_texture_rect_region(attack_canvas,godot::Rect2(V(-size.x*.94f,-size.y*.5f),size),projectile_atlas,region);
    end_texture();
    continue;
   }
   if(b.shell_rank>0&&projectile_atlas.is_valid()){
    const float rank=float(b.shell_rank-1);
    const V size=V(3.f+.44f*rank,1.72f+.39f*rank)*10.5f;
    const godot::Rect2 region(V(1.f+64.f*float(b.shell_rank+1),1),V(62,62));
    if(work_profiling)++attack_texture_visits;
    begin_texture(godot::Transform2D(axis.angle(),point));
    rs->canvas_item_add_texture_rect_region(attack_canvas,godot::Rect2(-size*.5f,size),projectile_atlas,region);
    end_texture();
    continue;
   }
   reset_transform();
   if(b.mage_kind){
    flush_lines();
    if(work_profiling)++attack_mage_visits;
    const Color ink=b.mage_undead?Color(.25,.82,.65):Color(.72,.48,.96);
    const float radius=b.mage_kind==1?6.f:5.25f;
    if(campaign&&use_mage_circle_batch){
     circles.add(point,radius,ink);circles.add(point,radius*.46f,ink.lerp(Color(1,1,1),.72f));
     if(circles.entries.size()>=64)flush_circles();
    }else{
     rs->canvas_item_add_circle(attack_canvas,point,radius,ink,true);
     rs->canvas_item_add_circle(attack_canvas,point,radius*.46f,ink.lerp(Color(1,1,1),.72f),true);
    }
    continue;
   }
   flush_circles();
   if(work_profiling)++attack_line_visits;
   const Color ink=campaign&&b.role==8?Color(.8,.95,1):campaign&&b.source==0&&b.team==0?Color(.4,.9,1):b.role==2?Color(.8,.5,1):Color(1,.8,.4);
   const float width=campaign&&b.role==8?5:campaign&&b.source==0&&b.team==0?3:b.role==2?4:2;
   if(runs){
    if(!line_points.is_empty()&&(line_ink!=ink||line_width!=width))flush_lines();
    line_ink=ink;line_width=width;line_points.append(point-axis*12);line_points.append(point);
   }else rs->canvas_item_add_line(attack_canvas,point-axis*12,point,ink,width,true);
  }
  reset_transform();flush_lines();flush_circles();
  if(sections)attack_bullets_work.add(bullet_start,ThreadWork::now());
  section(3);
  rs->flush();
  if(gpu_info_active&&!gpu_info.submit(rs,info_layer)){
   // Fail closed to the original exact path in this very frame, not the
   // next frame. All authoritative styles and roster order remain available.
   gpu_info.failed=true;gpu_info.hide(raw);gpu_info_active=false;
   for(const auto& e:gpu_info.entries){
    const auto& style=gpu_info.styles[e.style];
    emit_local_info(rs,e.roster_index,style.health,style.cooldown,e.anchor,style.offset);
   }
   godot::UtilityFunctions::push_warning("GPU info batching unavailable; retained local information restored");
  }
  if(local_info)finish_local_info(rs);
  rs->finish_layers();
  arc_calls_total+=CampaignUnitFx::arc_calls;arc_hits_total+=CampaignUnitFx::arc_hits;arc_points_total+=CampaignUnitFx::arc_points;
  fx_basis_vertices+=CampaignUnitFx::basis_vertices;fx_computed_vertices+=CampaignUnitFx::computed_vertices;
  fx_stun_builds+=CampaignUnitFx::stun_axis_builds;fx_stun_reuses+=CampaignUnitFx::stun_axis_reuses;fx_path_array_reuses+=CampaignUnitFx::path_array_reuses;
  CampaignUnitFx::geometry_trace=nullptr;section(4);
 }
 void campaign_sync(){if(campaign)displayed=runner.read();}
 godot::Array campaign_events(){
  using namespace godot;Array out;if(!campaign)return out;
  auto events=runner.take_events();events_drained+=events.size();
  for(auto&e:events){Array row;row.append(int(e.kind));row.append(e.source);row.append(e.target);row.append(e.value);row.append(vec(e.point));if(e.kind==IndependentBattle::BeamSample){row.append(vec(e.axis));row.append(e.length);row.append(e.hidden);}else if(e.kind==IndependentBattle::DuelShot){row.append(vec(e.axis));row.append(e.length);}else if(e.kind==IndependentBattle::RelayLaunch){row.append(vec(e.axis));row.append(vec(e.outgoing));}else if(e.kind==IndependentBattle::LightningImpact||e.kind==IndependentBattle::ArrowTerrainImpact||e.kind==IndependentBattle::ShieldContact||e.kind==IndependentBattle::RelayTrail||e.kind==IndependentBattle::PlayerSupportContact||(e.kind==IndependentBattle::Damage&&e.target==0)){row.append(vec(e.axis));}else if(e.kind==IndependentBattle::Revive&&e.length>0.f){row.append(vec(e.axis));}else if(e.kind==IndependentBattle::Damage&&e.target>0){row.append(e.length);row.append(vec(e.axis));row.append(e.hidden);if(e.impact_style)row.append(int(e.impact_style));}out.append(row);}
  return out;
 }
 godot::Array unit_row(const IndependentBattle::Pose&u)const{
  godot::Array row;row.append(u.id);row.append(vec(u.position));row.append(vec(u.velocity));row.append(vec(u.facing));row.append(u.hp);row.append(u.active);
  row.append(u.support.shield);row.append(u.support.shield_until);row.append(u.support.power_until);row.append(u.stun_until);row.append(u.slow_until);row.append(vec(u.previous));return row;
 }
 // Read-only pick from the same published snapshot as the rendered bodies.
 void set_hud_occlusion_rect(godot::Rect2 rect){hud_occlusion_rect=rect;hud_occluded=false;}
 bool is_hud_occluded()const{return hud_occluded;}
 void set_target_ring_level(int level){const int next=std::clamp(level,0,3);if(next==0&&target_ring_level!=0)target_ring_states.clear();target_ring_level=next;}
 godot::Array campaign_inspect_at(V cursor,double fraction)const{
  if(!campaign||!displayed||!cursor.is_finite())return {};
  const IndependentBattle::Pose* best=nullptr;V center;
  float best_sq=std::numeric_limits<float>::infinity();const float f=std::clamp(float(fraction),0.f,1.f);
  for(const auto& u:displayed->units){
   if(!u.active||u.hp<=0.f||u.deployment_pending||u.role==IndependentBattle::BossProxy)continue;
   const V p=vec(u.previous).lerp(vec(u.position),f);
   const float d=cursor.distance_squared_to(p),r=u.radius+3.f;
   if(d<=r*r&&d<best_sq){best=&u;center=p;best_sq=d;}
  }
  if(!best)return {};
  godot::Array row;row.append(best->id);row.append(center);row.append(best->hp);row.append(best->max_hp);row.append(vec(best->facing));row.append(displayed->clock<best->support.power_until?2.f:0.f);return row;
 }
 bool campaign_navigation_select(int64_t id){
  if(!campaign||id<0||commands.size()>=20000)return false;
  commands.push_back({IndependentBattle::InspectNavigation,id,0,{}});return true;
 }
 godot::Array campaign_navigation_debug(int64_t id)const{
  if(!campaign||!displayed||id<=0||displayed->navigation.id!=id)return {};
  const auto& n=displayed->navigation;godot::Array row;
  row.append(displayed->clock-n.moved_at<=2.1f*IndependentBattle::DT);row.append(vec(n.goal));row.append(vec(n.next));
  row.append(displayed->clock-n.contact_at<.65f);row.append(vec(n.contact));return row;
 }
 godot::Array campaign_ranged_state(int64_t id)const{
  if(campaign&&displayed)for(const auto& u:displayed->units)if(u.id==id){
   godot::Array row;row.append(u.pursuing);row.append(u.retreating);row.append(u.volley_group);row.append(u.fire);row.append(vec(u.aim));row.append(u.ready);row.append(u.targeting_player);row.append(u.player_threat);row.append(u.player_threat_committed);return row;
  }return {};
 }
 bool campaign_set_mage_projectiles(bool enabled){
  if(!campaign)return false;
  commands.push_back({IndependentBattle::MageProjectilesEnabled,0,enabled?1.f:0.f,{}});return true;
 }
 bool campaign_set_dynamic_pursuit(bool enabled){
  if(!campaign)return false;
  commands.push_back({IndependentBattle::PursuitEnabled,0,enabled?2.f:0.f,{}});return true;
 }
 bool campaign_set_pursuit(bool enabled){
  if(!campaign)return false;
  commands.push_back({IndependentBattle::PursuitEnabled,0,enabled?1.f:0.f,{}});return true;
 }
 godot::Array campaign_melee_state(int64_t id)const{
  if(campaign&&displayed)for(const auto& u:displayed->units)if(u.id==id){
   godot::Array row;row.append(u.melee_target);row.append(vec(u.melee_goal));row.append(u.melee_reserved);
   row.append(u.melee_lunging);row.append(u.melee_intercept);row.append(u.swing);row.append(u.strike);row.append(u.ready);return row;
  }return {};
 }
 godot::Array campaign_wards()const{
  godot::Array out;if(campaign&&displayed)for(const auto& w:displayed->wards){
   godot::Array row;godot::PackedVector2Array points;for(auto p:w.points)points.append(vec(p));
   row.append(w.target);row.append(w.team);row.append(w.hp);row.append(w.pending);row.append(w.expires);row.append(points);out.append(row);
  }return out;
 }
 godot::Array campaign_roster()const{
  godot::Array out;if(campaign&&displayed)for(auto&u:displayed->units)out.append(unit_row(u));return out;
 }
 godot::Array campaign_roster_packet()const{
  using namespace godot;Array out;PackedInt64Array ids;PackedFloat64Array values;
  if(campaign&&displayed){
   const auto n=displayed->units.size();ids.resize(n);values.resize(n*16);
   auto* ip=ids.ptrw();auto* v=values.ptrw();
   for(const auto&u:displayed->units){
    *ip++=u.id;
    for(double x:{double(u.position.x),double(u.position.y),double(u.velocity.x),double(u.velocity.y),double(u.facing.x),double(u.facing.y),double(u.hp),double(u.active),double(u.support.shield),double(u.support.shield_until),double(u.support.power_until),double(u.stun_until),double(u.slow_until),double(u.previous.x),double(u.previous.y),0.0})*v++=x;
   }
  }
  out.append(ids);out.append(values);return out;
 }
 godot::Array campaign_unit(int64_t id)const{
  if(campaign&&displayed){
   // Actual campaign import assigns consecutive stable IDs.
   if(id>0&&uint64_t(id)<=displayed->units.size()&&displayed->units[size_t(id-1)].id==id)return unit_row(displayed->units[size_t(id-1)]);
   for(auto&u:displayed->units)if(u.id==id)return unit_row(u);
  }
  return {};
 }
 godot::Array campaign_arcane_lock(V cursor,V caster,godot::Rect2 view)const{
  if(!campaign||!displayed||!cursor.is_finite()||!caster.is_finite()||!view.is_finite())return {};
  const IndependentBattle::Pose* best=nullptr;
  float best_edge=std::numeric_limits<float>::infinity(),best_center=best_edge;
  for(const auto& u:displayed->units){
   if(u.team!=1||!u.active||u.hp<=0)continue;
   const V point=vec(u.position);
   if(!view.has_point(point)||caster.distance_squared_to(point)>1000.f*1000.f)continue;
   const float center=cursor.distance_squared_to(point),edge=std::max(0.f,std::sqrt(center)-u.radius);
   const bool tie=std::abs(edge-best_edge)<=.00001f*std::max(1.f,edge);
   if(!best||(tie?center<best_center:edge<best_edge)){best=&u;best_edge=edge;best_center=center;}
  }
  if(!best)return {};
  godot::Array result;result.append(best->id);result.append(vec(best->position));result.append(best->radius);return result;
 }
 bool campaign_set_view(godot::Rect2 view){
  if(!campaign||!view.is_finite()||view.size.x<0||view.size.y<0||commands.size()>=20000)return false;
  IndependentBattle::Command command{IndependentBattle::PlayerView,0,0,{}};
  command.view_min=pure(view.position);command.view_max=pure(view.get_end());commands.push_back(command);return true;
 }
 bool campaign_portal_pending(int64_t id)const{
  return campaign&&displayed&&id>0&&size_t(id)<=displayed->units.size()&&displayed->units[size_t(id-1)].id==id&&displayed->units[size_t(id-1)].deployment_pending;
 }
 bool campaign_portal_release(int64_t id,V point,V facing,double spread=0){
  if(!std::isfinite(spread)||std::abs(spread)>1)return false;
  if(!campaign_portal_pending(id)||!point.is_finite()||!facing.is_finite()||facing.length_squared()<=0.f||commands.size()>=20000)return false;
  for(const auto& c:commands)if(c.kind==IndependentBattle::PortalRelease&&c.id==id)return false;
  commands.push_back({IndependentBattle::PortalRelease,id,float(spread),pure(facing.normalized()),pure(point)});return true;
 }
 bool campaign_portal_clearance(int64_t id,const godot::PackedVector2Array& points,V facing){
  if(!campaign_portal_pending(id)||points.is_empty()||points.size()>32||!facing.is_finite()||facing.length_squared()<=0.f||commands.size()+size_t(points.size())>20000)return false;
  for(int i=0;i<points.size();++i)if(!points[i].is_finite())return false;
  for(int i=0;i<points.size();++i)commands.push_back({IndependentBattle::PortalClearance,id,0,pure(facing.normalized()),pure(points[i])});
  return true;
 }
 bool campaign_external_pose(int64_t id,V point,V velocity,V facing){
  if(!campaign||id<=0||!point.is_finite()||!velocity.is_finite()||!facing.is_finite()||commands.size()>=20000)return false;
  IndependentBattle::Command c{IndependentBattle::ExternalPose,id,0,pure(facing.normalized()),pure(point)};c.view_min=pure(velocity);commands.push_back(c);return true;
 }
 bool campaign_external_hit(int64_t source,int64_t target,double amount,V point,V direction){
  if(!campaign||source<=0||target<0||!std::isfinite(amount)||amount<=0||!point.is_finite()||!direction.is_finite()||commands.size()>=20000)return false;
  IndependentBattle::Command c{IndependentBattle::ExternalHit,target,float(amount),pure(direction.normalized()),pure(point)};c.cast_group=source;commands.push_back(c);return true;
 }
 bool campaign_duel_state(int64_t id,V point,V velocity,V facing,double hp,bool active,godot::Vector3 status,godot::Vector3 support,godot::Vector2 reserved){
  if(!campaign||id<=0||!point.is_finite()||!velocity.is_finite()||!facing.is_finite()||!std::isfinite(hp)||hp<0||!status.is_finite()||!support.is_finite()||!reserved.is_finite()||reserved.x<0||reserved.x>IndependentBattle::PRIEST_ESCAPE_COOLDOWN+.01f||reserved.y<0||reserved.y>IndependentBattle::PRIEST_ESCAPE_RECOVERY+.01f||reserved.y>reserved.x||commands.size()>=20000)return false;
  IndependentBattle::Command c{IndependentBattle::DuelState,id,float(hp),pure(facing.normalized()),pure(point),float(status.x),float(status.y),float(support.x)};
  c.guided=active;c.cast_group=status.z>0?1:0;c.view_min=pure(velocity);c.view_max={float(support.y),float(support.z)};c.priest_escape_status=pure(reserved);
  commands.push_back(c);return true;
 }
 bool campaign_duel_escape(int64_t id,V goal){
  if(!campaign||id<=0||!goal.is_finite()||commands.size()>=20000)return false;
  commands.push_back({IndependentBattle::DuelEscape,id,0,{},pure(goal)});return true;
 }
 // Preserve state/escape interleaving and roll back on a rejected row.
 bool campaign_duel_batch(const godot::Array &rows){
  if(!campaign||rows.size()>20000)return false;
  const auto original=commands.size();
  for(int64_t i=0;i<rows.size();++i){
   const godot::Array row=rows[i];
   if(row.size()!=9&&row.size()!=10){commands.resize(original);return false;}
   const int64_t id=row[0];
   if(!campaign_duel_state(id,row[1],row[2],row[3],row[4],row[5],row[6],row[7],row[8])||
      (row.size()==10&&!campaign_duel_escape(id,row[9]))){commands.resize(original);return false;}
  }
  return true;
 }
 bool campaign_unit_stats(int64_t id,double max_hp,double power,double rate,int rank){
  if(!campaign||id<=0||!std::isfinite(max_hp)||!std::isfinite(power)||!std::isfinite(rate)||max_hp<=0||power<=0||rate<=0||commands.size()>=20000)return false;
  commands.push_back({IndependentBattle::UnitStats,id,float(max_hp),{float(power),float(rate)},{},float(rank)});return true;
 }
 bool campaign_player_init(V p,double hp,double radius,double projectile_radius=-1.0){
  if(!campaign||!p.is_finite()||!std::isfinite(hp)||hp<=0||!std::isfinite(radius)||radius<=0)return false;
  if(!std::isfinite(projectile_radius)||(projectile_radius!=-1.0&&(projectile_radius<=0||projectile_radius>256)))return false;
  commands.push_back({IndependentBattle::PlayerInit,0,float(hp),{float(radius),0},pure(p),0,0,float(projectile_radius)});return true;
 }
 bool campaign_unit_support(int64_t id,double shield,double shield_remaining,double power_remaining){
  if(!campaign||id<=0||!std::isfinite(shield)||shield<0||!std::isfinite(shield_remaining)||shield_remaining<0||!std::isfinite(power_remaining)||power_remaining<0)return false;
  IndependentBattle::Command c{IndependentBattle::TroopSupport,id,float(shield),{}, {},float(shield_remaining),float(power_remaining)};
  commands.push_back(c);return true;
 }
 bool campaign_player_support(double shield,double heal,double maximum,double immunity_remaining=0.0){
  if(!campaign||!std::isfinite(shield)||shield<0||!std::isfinite(heal)||heal<0||!std::isfinite(maximum)||maximum<=0||!std::isfinite(immunity_remaining)||immunity_remaining<0)return false;
  commands.push_back({IndependentBattle::PlayerSupport,0,float(shield),{}, {},float(heal),float(maximum),float(immunity_remaining)});return true;
 }
 bool campaign_player_body(V p,double radius,bool protect,double dash_time=0.0,double projectile_radius=-1.0){
  if(!campaign||!p.is_finite()||!std::isfinite(radius)||radius<=0||radius>256||!std::isfinite(dash_time)||dash_time<0)return false;
  if(!std::isfinite(projectile_radius)||(projectile_radius!=-1.0&&(projectile_radius<=0||projectile_radius>256)))return false;
  commands.push_back({IndependentBattle::PlayerBody,0,float(radius),{protect?1.f:0.f,float(dash_time)},pure(p),0,0,float(projectile_radius)});return true;
 }
 bool campaign_player_shot(V p,V direction,double damage){
  if(!campaign||!p.is_finite()||!direction.is_finite()||direction==V()||!std::isfinite(damage)||damage<=0)return false;
  commands.push_back({IndependentBattle::PlayerShot,0,float(damage),pure(direction.normalized()),pure(p)});return true;
 }
 bool campaign_player_weapon(int type,V p,V direction,double damage,double speed,double life,double width){
  if(!campaign||type<0||type>4||!p.is_finite()||!direction.is_finite()||direction==V()||!std::isfinite(damage)||damage<=0||!std::isfinite(speed)||speed<=0||speed>3000||!std::isfinite(life)||life<=0||life>30||!std::isfinite(width)||width<0||width>100||commands.size()>=20000)return false;
  commands.push_back({IndependentBattle::PlayerWeapon,type,float(damage),pure(direction.normalized()),pure(p),float(speed),float(life),float(width)});return true;
 }
 bool campaign_arcane_projectile(int rank,V origin,V cursor,double damage,double speed,double life,bool guided,godot::Rect2 view,bool sigil,double relay_power,int64_t lock_id=-1){
  if(!campaign||rank<0||rank>4||!origin.is_finite()||!cursor.is_finite()||!view.is_finite()||
     !std::isfinite(damage)||damage<=0||!std::isfinite(relay_power)||relay_power<0||!std::isfinite(speed)||speed<=0||speed>3000||
     !std::isfinite(life)||life<=0||life>30||commands.size()>=20000)return false;
  IndependentBattle::Command command{IndependentBattle::PlayerWeapon,rank==0?5:6,float(damage),pure(cursor),pure(origin),float(speed),float(life),float(rank)};
  command.guided=guided;command.view_min=pure(view.position);command.view_max=pure(view.get_end());command.sigil=sigil;command.relay_power=float(relay_power);command.lock_id=lock_id;
  commands.push_back(command);return true;
 }
 int64_t beam_cast_serial=0;
 bool campaign_arcane_beam(int rank,const godot::PackedVector2Array& portals,V cursor,double damage,double reach,bool guided,godot::Rect2 view,bool sigil,double relay_power,int64_t lock_id=-1){
  if(!campaign||rank<1||rank>4||portals.is_empty()||portals.size()>16||!cursor.is_finite()||!view.is_finite()||
     !std::isfinite(damage)||damage<=0||!std::isfinite(relay_power)||relay_power<0||!std::isfinite(reach)||reach<=0||reach>16000||commands.size()+portals.size()>20000)return false;
  for(int i=0;i<portals.size();++i)if(!portals[i].is_finite())return false;
  const int64_t group=++beam_cast_serial;
  for(int i=0;i<portals.size();++i){
   IndependentBattle::Command command{IndependentBattle::ArcaneBeamCast,rank,float(damage),pure(cursor),pure(portals[i]),float(reach)};
   command.guided=guided;command.view_min=pure(view.position);command.view_max=pure(view.get_end());command.cast_group=group;command.sigil=sigil;command.relay_power=float(relay_power);command.lock_id=lock_id;
   commands.push_back(command);
  }
  return true;
 }
 bool campaign_clear_arcane_beams(){
  if(!campaign||commands.size()>=20000)return false;
  commands.push_back({IndependentBattle::ClearArcaneBeams,0,0,{}});
  return true;
 }
 bool campaign_player_shield(double radius,double mana){
  if(!campaign||!std::isfinite(radius)||radius<0||radius>256||!std::isfinite(mana)||mana<0||commands.size()>=20000)return false;
  commands.push_back({IndependentBattle::PlayerShield,0,float(mana),{float(radius),0}});return true;
 }
 bool campaign_blink(V p){
  if(!campaign||!p.is_finite())return false;
  commands.push_back({IndependentBattle::PlayerBlink,0,0,{},pure(p)});return true;
 }
 godot::PackedVector3Array campaign_occupants()const{
  godot::PackedVector3Array out;
  if(campaign&&displayed)for(const auto& u:displayed->units)if(u.hp>0&&!u.deployment_pending)out.append(godot::Vector3(u.position.x,u.position.y,u.radius));
  return out;
 }
 bool campaign_landing_footprints(const godot::Array& polygons){
  if(!campaign)return false;
  std::vector<std::vector<IndependentBattle::Vec>> data;
  for(int i=0;i<polygons.size();++i){
   if(polygons[i].get_type()!=godot::Variant::PACKED_VECTOR2_ARRAY)return false;
   godot::PackedVector2Array polygon=polygons[i];
   if(polygon.size()<3)return false;
   std::vector<IndependentBattle::Vec> vertices;
   for(int j=0;j<polygon.size();++j){if(!polygon[j].is_finite())return false;vertices.push_back(pure(polygon[j]));}
   data.push_back(std::move(vertices));
  }
  return runner.configure_landing_footprints(data);
 }
 bool campaign_raise(V origin=V(INFINITY,INFINITY)){
  if(!campaign||!displayed||displayed->raising||std::any_of(commands.begin(),commands.end(),[](const IndependentBattle::Command& c){return c.kind==IndependentBattle::PlayerRaise;}))return false;
  if(!origin.is_finite()){
   origin=vec(displayed->raise_player_position);
   for(const auto& c:commands)if(c.kind==IndependentBattle::PlayerBody||c.kind==IndependentBattle::PlayerInit||c.kind==IndependentBattle::PlayerBlink)origin=vec(c.origin);
  }
  if(!origin.is_finite())return false;
  bool eligible=false;
  for(const auto& u:displayed->units)if(u.team==0&&u.undead&&!u.deployment_pending&&!u.raise_reserved&&u.hp<=0&&std::isfinite(u.hit)&&displayed->clock>=u.hit+.44f&&vec(u.position).distance_squared_to(origin)<=IndependentBattle::PLAYER_RAISE_RADIUS*IndependentBattle::PLAYER_RAISE_RADIUS){eligible=true;break;}
  if(!eligible)return false;
  commands.push_back({IndependentBattle::PlayerRaise,0,displayed->clock,{},pure(origin)});return true;
 }
 bool campaign_lightning_field(V p){
  if(!campaign||!p.is_finite())return false;
  commands.push_back({IndependentBattle::LightningField,0,0,{},pure(p)});return true;
 }
 godot::Dictionary frame_info()const{
  godot::Dictionary d;if(!displayed)return d;
  d["clock"]=double(displayed->clock);d["allies"]=displayed->allies;d["enemies"]=displayed->enemies;d["bullets"]=int64_t(displayed->bullets.size());
  d["tick"]=int64_t(displayed->tick);d["player_hp"]=displayed->player_hp;d["raising"]=displayed->raising;d["shield_mana"]=displayed->shield_mana;d["wards"]=int64_t(displayed->wards.size());d["ward_blocks"]=int64_t(displayed->ward_blocks);d["ward_breaks"]=int64_t(displayed->ward_breaks);d["melee_plans"]=int64_t(displayed->melee_plans);d["melee_reuses"]=int64_t(displayed->melee_reuses);d["melee_intercepts"]=int64_t(displayed->melee_intercepts);d["melee_lunges"]=int64_t(displayed->melee_lunges);d["volley_cycles"]=int64_t(displayed->volley_cycles);d["volley_shots"]=int64_t(displayed->volley_shots);d["pursuit_shots"]=int64_t(displayed->pursuit_shots);d["pursuing"]=displayed->pursuing;d["pressure_level"]=displayed->pressure_level;d["pressure_local"]=displayed->pressure_local;d["rear_retreats"]=int64_t(displayed->rear_retreats);return d;
 }
 godot::Dictionary statistics(){
  auto x=runner.stats();auto s=runner.read();godot::Dictionary d;
  d["accepted"]=int64_t(x.accepted);d["completed"]=int64_t(x.completed);d["backpressure"]=int64_t(x.rejected);d["max_backlog"]=int64_t(x.max_backlog);
  d["compute_us"]=int64_t(x.compute_us);d["compute_max_us"]=int64_t(x.compute_max_us);d["publish_us"]=int64_t(x.publish_us);d["buffer_reallocations"]=int64_t(x.buffer_reallocations);
  uint64_t layer_rebuilds=0,layer_reuses=0,layer_commands_reused=0;
  for(const auto& layer:combat_layers){layer_rebuilds+=layer.rebuilds;layer_reuses+=layer.reuses;layer_commands_reused+=layer.commands_reused;}
  d["culled_projectile_visuals"]=culled_projectile_visuals;d["culled_trace_visuals"]=culled_trace_visuals;d["sprite_index_hits"]=int64_t(sprite_index_hits);d["target_ring_style_builds"]=int64_t(target_ring_style_builds);d["target_ring_style_hits"]=int64_t(target_ring_style_hits);
  d["fx_info_rebuilds"]=int64_t(info_rebuilds);d["fx_info_reuses"]=int64_t(info_reuses);d["fx_info_moves"]=int64_t(info_moves);d["fx_info_created"]=int64_t(info_created);d["fx_info_visible"]=int64_t(gpu_info_active?gpu_info.entries.size():info_active.size());d["fx_gpu_info_frames"]=int64_t(gpu_info.frames);d["fx_gpu_info_failed"]=gpu_info.failed;
  d["fx_warning_packet_builds"]=int64_t(warning_packet_builds);d["fx_warning_packet_hits"]=int64_t(warning_packet_hits);d["fx_warning_packet_vertices"]=int64_t(warning_packet_vertices);
  d["fx_empty_layer_skips"]=int64_t(empty_fx_skips);d["fx_layer_rebuilds"]=int64_t(layer_rebuilds);d["fx_layer_reuses"]=int64_t(layer_reuses);d["fx_layer_commands_reused"]=int64_t(layer_commands_reused);
  d["fx_cooldown_rings"]=unit_fx.cooldowns;d["fx_heal_beams"]=unit_fx.beams;d["fx_priest_casts"]=unit_fx.priest;d["fx_mage_charges"]=unit_fx.mage;d["fx_status_marks"]=unit_fx.status;d["fx_heal_bursts"]=unit_fx.heal_bursts;d["fx_giant_walk"]=unit_fx.giant_walk;d["fx_giant_sweep"]=unit_fx.giant_sweep;d["fx_dash_ghosts"]=unit_fx.dash_ghosts;d["fx_fall_dust"]=unit_fx.fall_dust;d["fx_rise"]=unit_fx.rise_fx;d["fx_health_bars"]=unit_fx.health_bars;d["fx_protected_marks"]=unit_fx.protected_marks;d["fx_danger_bars"]=unit_fx.danger_bars;d["fx_arc_calls"]=int64_t(arc_calls_total);d["fx_arc_hits"]=int64_t(arc_hits_total);d["fx_arc_points"]=int64_t(arc_points_total);d["fx_pose_builds"]=int64_t(pose_builds);d["fx_pose_reuses"]=int64_t(pose_reuses);d["fx_underlay_rebuilds"]=int64_t(underlay_rebuilds);d["fx_underlay_reuses"]=int64_t(underlay_reuses);d["fx_underlay_packets"]=int64_t(underlay_current.size());
  d["render_frames"]=int64_t(frames);d["command_updates"]=int64_t(draw_updates);d["transforms"]=int64_t(transform_updates);d["events_drained"]=int64_t(events_drained);d["ring_uploads"]=int64_t(ring_uploads);d["ring_component_tests"]=int64_t(ring_component_tests);d["ring_write_acquires"]=int64_t(ring_write_acquires);d["ring_instances"]=ring_visible[0]+ring_visible[1];d["target_ring_count"]=target_ring_count;d["target_ring_committed"]=target_ring_committed;d["target_ring_flashes"]=target_ring_flashes;d["presented_bodies"]=presented_bodies;d["culled_bodies"]=culled_bodies;d["special_visuals"]=special_visuals;d["body_batches"]=body_batches;d["batch_sprites"]=batch_sprites;
  if(s){d["snapshot_tick"]=int64_t(s->tick);d["checksum"]=godot::String::num_uint64(s->hash);d["candidate_checks"]=int64_t(s->checks);
   d["campaign"]=s->campaign;d["projectile_candidates"]=int64_t(s->projectile_candidates);d["centralized"]=s->centralized;d["director_updates"]=int64_t(s->director_updates);d["director_cells"]=int64_t(s->director_cells);d["director_commands"]=int64_t(s->director_commands);d["director_us"]=int64_t(s->director_us);
   d["detour_requests"]=int64_t(s->detour_requests);d["detour_found"]=int64_t(s->detour_found);d["detour_us"]=int64_t(s->detour_us);
   const char* names[]={"recovery_anchors","recovery_attachments","recovery_projection_rays","recovery_queries","recovery_candidates","recovery_targets","recovery_threats","recovery_replans","recovery_los_checks","recovery_geometry_checks","recovery_cells","recovery_pruned_cells"};
   for(size_t n=0;n<s->recovery_work.size();++n)d[names[n]]=int64_t(s->recovery_work[n]);
   d["terrain_projectile_blocks"]=int64_t(s->terrain_projectile_blocks);d["terrain_melee_blocks"]=int64_t(s->terrain_melee_blocks);
   godot::PackedInt64Array counts;for(auto n:s->event_counts)counts.append(int64_t(n));d["event_counts"]=counts;}
  return d;
 }
 void shutdown(){runner.shutdown();displayed.reset();commands.clear();free_render();}
};
