#pragma once
// Experimental ordered information instancing. Reuse the authoritative CPU
// tessellation exactly; GPU fetches style vertices and colors, then applies
// the instance anchor. No approximation, timer quantization or reordering.
#include "campaign_unit_fx.hpp"
#include <godot_cpp/classes/image.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <unordered_map>
#include <cstring>

namespace InfoGpu {
using namespace godot;
using V=Vector2;
using H=CampaignUnitFx::HealthStyle;
using C=CampaignUnitFx::CooldownStyle;
struct Style {
 H health; C cooldown; V offset;
 bool operator==(const Style& b)const{
  return CampaignUnitFx::same_health(health,b.health)&&cooldown==b.cooldown&&offset==b.offset;
 }
};
struct Hash {
 size_t operator()(const Style& s)const{
  size_t h=0;auto add=[&](float f){h^=std::hash<float>{}(f)+size_t(0x9e3779b9)+(h<<6)+(h>>2);};
  auto color=[&](Color c){add(c.r);add(c.g);add(c.b);add(c.a);};
  add(s.health.visible);if(s.health.visible){
   add(s.health.size.x);add(s.health.size.y);add(s.health.offset);add(s.health.fill_width);add(s.health.danger);color(s.health.ink);if(s.health.danger>0)color(s.health.warning);
  }
  add(s.cooldown.kind);if(s.cooldown.kind){add(s.cooldown.value);color(s.cooldown.ink);}
  add(s.offset.x);add(s.offset.y);return h;
 }
};
struct Entry {V anchor;int style;size_t roster_index;};
struct Batch {
 // 7 ordered HP rectangles; exact circle and two AA strokes. Open/closed
 // topology occupies separate ranges; inactive ranges degenerate to zero.
 static constexpr int HP=28,CIRCLE=196,CLOSED=84,OPEN=98;
 static constexpr int BG=HP,GRAY=BG+CIRCLE,PROGRESS=GRAY+CLOSED,LOOP=PROGRESS+OPEN,VERTS=LOOP+CLOSED;
 // Compact dynamic rows: 2 metadata texels, 7 rectangle pairs,
 // at most 98 exact arc vertices. Fixed circles/grey strokes have
 // independent rows keyed ONLY by exact hit offset.
 static constexpr int ARC_START=16,WIDTH=ARC_START+OPEN,BG_WIDTH=(CIRCLE+CLOSED)*2,MAX_STYLES=2048;
 RID item,mesh,instances,material,shader,texture,background_texture;
 int capacity=0,style_capacity=0,background_capacity=0,visible=0;
 bool ready=false,failed=false,resident_shader=false;
 AABB last_bounds;bool bounds_valid=false;
 std::vector<Style> styles,previous;
 std::unordered_map<Style,int,Hash> lookup;
 std::vector<Entry> entries;
 PackedFloat32Array transforms;
 PackedByteArray data,background_data;
 struct OffsetHash {size_t operator()(V p)const{return std::hash<float>{}(p.x)^(std::hash<float>{}(p.y)<<1);}};
 std::vector<V> offsets,previous_offsets;
 std::unordered_map<V,int,OffsetHash> offset_lookup;
 uint64_t background_uploads=0,background_bytes=0;
 uint64_t uploads=0,style_builds=0,style_hits=0,texture_bytes=0,frames=0,instance_uploads=0,instance_bytes=0;
 int unique_styles=0;
 void release(RenderingServer* rs){
  if(rs){
   if(item.is_valid()){rs->canvas_item_set_visible(item,false);rs->canvas_item_clear(item);rs->free_rid(item);}
   for(RID rid:{instances,mesh,material,shader,texture,background_texture})if(rid.is_valid())rs->free_rid(rid);
  }
  *this=Batch{};
 }
 void hide(RenderingServer* rs){if(item.is_valid()&&visible){rs->multimesh_set_visible_instances(instances,0);visible=0;}}
 void begin(){styles.clear();lookup.clear();entries.clear();}
 void add(const H& h,const C& c,V offset,V anchor,size_t roster_index){
  Style s{h,c,offset};auto found=lookup.find(s);int index;
  if(found==lookup.end()){index=int(styles.size());styles.push_back(s);lookup.emplace(s,index);}
  else index=found->second;
  entries.push_back({anchor,index,roster_index});
 }
 static void strip(PackedInt32Array& ix,int start,int n){
  for(int i=0;i<n-2;++i){ix.append(start+i+(i&1));ix.append(start+i+1-(i&1));ix.append(start+i+2);}
 }
 static void stroke_indices(PackedInt32Array& ix,int base,bool loop){
  const int cn=28+(loop?0:4),sn=28+(loop?0:5);
  strip(ix,base,cn);strip(ix,base+cn,sn);strip(ix,base+cn+sn,sn);
 }
 bool initialize(RenderingServer* rs,RID parent){
  if(ready)return true;if(failed)return false;
  PackedVector2Array vertices,uv;vertices.resize(VERTS);uv.resize(VERTS);
  auto* vv=vertices.ptrw();auto* uu=uv.ptrw();
  for(int i=0;i<VERTS;++i){vv[i]=V(i&1?64:-64,i&2?64:-64);uu[i]=V(float(i),0);}
  PackedInt32Array ix;
  for(int i=0;i<7;++i){int k=i*4;for(int x:{k,k+1,k+2,k,k+2,k+3})ix.append(x);}
  AaStroke::Batch circle;AaStroke::CircleBatch circles;circles.add(V(),7,Color(1,1,1));circles.append_to(circle);
  for(int i=0;i<circle.indices.size();++i)ix.append(BG+circle.indices[i]);
  stroke_indices(ix,GRAY,true);stroke_indices(ix,PROGRESS,false);stroke_indices(ix,LOOP,true);
  Array arrays;arrays.resize(RenderingServer::ARRAY_MAX);
  arrays[RenderingServer::ARRAY_VERTEX]=vertices;arrays[RenderingServer::ARRAY_TEX_UV]=uv;arrays[RenderingServer::ARRAY_INDEX]=ix;
  mesh=rs->mesh_create();rs->mesh_add_surface_from_arrays(mesh,RenderingServer::PRIMITIVE_TRIANGLES,arrays);
  shader=rs->shader_create();
  String code=R"SHADER(shader_type canvas_item;
render_mode unshaded;
uniform sampler2D geometry_rows : filter_nearest, repeat_disable;
uniform sampler2D background_rows : filter_nearest, repeat_disable;
void vertex() {
 int v = int(UV.x + 0.5);
 int row = int(INSTANCE_CUSTOM.x + 0.5);
 vec4 meta = texelFetch(geometry_rows, ivec2(0, row), 0);
 vec2 pos = vec2(0.0);
 vec4 ink = vec4(0.0);
 if (v < 28) {
  int rect_index = v / 4;
  int corner = v % 4;
  if (rect_index < int(meta.z + 0.5)) {
   int k = 2 + rect_index * 2;
   vec4 box = texelFetch(geometry_rows, ivec2(k, row), 0);
   pos = vec2(corner == 1 || corner == 2 ? box.z : box.x,
              corner == 2 || corner == 3 ? box.w : box.y);
   ink = texelFetch(geometry_rows, ivec2(k + 1, row), 0);
  }
 } else if (v < 308) {
  if (meta.x >= 0.0) {
   int k = (v - 28) * 2;
   int bg_row = int(meta.x + 0.5);
   pos = texelFetch(background_rows, ivec2(k, bg_row), 0).xy;
   ink = texelFetch(background_rows, ivec2(k + 1, bg_row), 0);
  }
 } else {
  int n = int(meta.y + 0.5);
  if ((v < 406 && n == 98) || (v >= 406 && n == 84)) {
   int k = 16 + (v < 406 ? v - 308 : v - 406);
   vec4 a = texelFetch(geometry_rows, ivec2(k, row), 0);
   pos = a.xy;
   ink = texelFetch(geometry_rows, ivec2(1, row), 0);
   ink.a = a.z;
  }
 }
 VERTEX = pos;
 COLOR *= ink;
}
void fragment() { COLOR = COLOR; }
)SHADER";
  if(resident_shader){
   code=code.replace("render_mode unshaded;","render_mode unshaded, skip_vertex_transform;");
   code=code.replace("void vertex() {",R"SHADER(// Opt-in Engine 7 resident anchors. The Engine 6 route retains its
// original instance transforms and never uses these uniforms.
uniform bool resident_mode = false;
uniform sampler2D motion_rows : filter_nearest, repeat_disable;
uniform float fraction = 0.0;
// Runtime integer mask prevents the GPU from contracting the rounded
// multiplication into the addition (native Vector2::lerp float32 steps).
uniform uint rounding_mask = 4294967295u;
uniform bool cull_view = false;
uniform vec4 body_bounds;
uniform vec4 effect_bounds;
void vertex() {)SHADER");
   code=code.replace(" int row = int(INSTANCE_CUSTOM.x + 0.5);"," int row = resident_mode ? int(texelFetch(motion_rows, ivec2(1, INSTANCE_ID), 0).w + 0.5) : int(INSTANCE_CUSTOM.x + 0.5);");
   code=code.replace(" VERTEX = pos;",R"SHADER( if (resident_mode) {
  vec4 motion = texelFetch(motion_rows, ivec2(0, INSTANCE_ID), 0);
  vec4 state = texelFetch(motion_rows, ivec2(1, INSTANCE_ID), 0);
  vec2 delta = uintBitsToFloat(floatBitsToUint((motion.zw - motion.xy) * fraction) & uvec2(rounding_mask));
  vec2 point = motion.xy + delta;
  vec4 bounds = state.z > 0.5 ? effect_bounds : body_bounds;
  bool culled = cull_view && (any(lessThan(point, bounds.xy)) || any(greaterThanEqual(point, bounds.zw)));
  vec2 anchor = point + state.xy;
  // Original local info canvas composes the parent transform and
  // anchor before transforming each local geometry vertex.
  vec2 world_anchor=(MODEL_MATRIX*vec4(anchor,0.0,1.0)).xy;
  pos=culled?vec2(0.0):MODEL_MATRIX[0].xy*pos.x+MODEL_MATRIX[1].xy*pos.y+world_anchor;
  if (culled) ink = vec4(0.0);
 }else pos=(MODEL_MATRIX*vec4(pos,0.0,1.0)).xy;
 VERTEX = pos;)SHADER");
  }
  rs->shader_set_code(shader,code);
  material=rs->material_create();rs->material_set_shader(material,shader);
  instances=rs->multimesh_create();item=rs->canvas_item_create();
  rs->canvas_item_set_parent(item,parent);rs->canvas_item_set_material(item,material);
  rs->canvas_item_set_visible(item,false);
  ready=true;return true;
 }
 static void vertex(float* row,int idx,V p,Color c){
  float* v=row+idx*8;v[0]=p.x;v[1]=p.y;v[4]=c.r;v[5]=c.g;v[6]=c.b;v[7]=c.a;
 }
 static void copy(float* row,int dst,const AaStroke::Batch& a,int start,int n){
  const V* v=a.vertices.ptr();const Color* c=a.colors.ptr();
  for(int i=0;i<n;++i)vertex(row,dst+i,v[start+i],c[start+i]);
 }
 bool update_background(RenderingServer* rs){
  // Reserve zero-offset row even if no unit currently has a cooldown.
  offsets.clear();offset_lookup.clear();
  offsets.push_back(V());offset_lookup.emplace(V(),0);
  for(const auto& s:styles)if(s.cooldown.kind==1&&!offset_lookup.count(s.offset)){
   const int id=int(offsets.size());offsets.push_back(s.offset);offset_lookup.emplace(s.offset,id);
  }
  if(offsets==previous_offsets&&background_texture.is_valid())return true;
  const int old=background_capacity;
  if(background_capacity<int(offsets.size())){background_capacity=1;while(background_capacity<int(offsets.size()))background_capacity*=2;}
  background_data.resize(int64_t(BG_WIDTH)*background_capacity*16);
  auto* bytes=background_data.ptrw();std::memset(bytes,0,background_data.size());
  RenderWork::Server server{rs,nullptr};
  for(int i=0;i<int(offsets.size());++i){
   const V center=offsets[i]+V(0,-32);
   AaStroke::Batch packet;AaStroke::CircleBatch bg;bg.add(center,7,CampaignUnitFx::rgb(21,26,39,237/255.f));bg.append_to(packet);
   auto* previous_collector=CampaignUnitFx::stroke_collector;CampaignUnitFx::stroke_collector=&packet;
   CampaignUnitFx::arc(&server,RID(),center,5.7f,0,CampaignUnitFx::TAU,14,CampaignUnitFx::rgb(112,120,138),2.2f);
   CampaignUnitFx::stroke_collector=previous_collector;
   if(packet.vertices.size()!=CIRCLE+CLOSED)return false;
   copy(reinterpret_cast<float*>(bytes+int64_t(i)*BG_WIDTH*16),0,packet,0,CIRCLE+CLOSED);
  }
  Ref<Image> img=Image::create_from_data(BG_WIDTH,background_capacity,false,Image::FORMAT_RGBAF,background_data);
  if(img.is_null()||img->is_empty())return false;
  if(!background_texture.is_valid()||old!=background_capacity){
   RID next=rs->texture_2d_create(img);if(!next.is_valid())return false;rs->material_set_param(material,StringName("background_rows"),next);
   if(background_texture.is_valid())rs->free_rid(background_texture);
   background_texture=next;
  }else rs->texture_2d_update(background_texture,img,0);
  previous_offsets=offsets;++background_uploads;background_bytes+=background_data.size();return true;
 }
 bool fill_row(RenderingServer* raw,float* row,const Style& s){
  using namespace CampaignUnitFx;
  Counts ignored;RenderWork::Server server{raw,nullptr};
  std::vector<RenderWork::Server::Quad> quads;server.trace_only=true;server.trace_rects=&quads;
  draw_prepared_health(&server,RID(),s.health,V(),ignored);
  if(quads.size()>7)return false;
  row[0]=-1.f;row[2]=float(quads.size());
  for(int i=0;i<int(quads.size());++i){
   const auto& q=quads[i];const V lo=q.rect.position,hi=q.rect.get_end();float* v=row+(2+i*2)*4;
   v[0]=lo.x;v[1]=lo.y;v[2]=hi.x;v[3]=hi.y;v[4]=q.color.r;v[5]=q.color.g;v[6]=q.color.b;v[7]=q.color.a;
  }
  if(!s.cooldown.kind)return true;
  row[4]=s.cooldown.ink.r;row[5]=s.cooldown.ink.g;row[6]=s.cooldown.ink.b;row[7]=s.cooldown.ink.a;
  AaStroke::Batch packet;auto* old=stroke_collector;stroke_collector=&packet;
  const V center=s.offset+V(0,-32);
  if(s.cooldown.kind==1){
   row[0]=float(offset_lookup.at(s.offset));
   if(s.cooldown.value>0)arc(&server,RID(),center,5.7f,-PI*.5f,-PI*.5f+TAU*clamp01(s.cooldown.value),14,s.cooldown.ink,2.2f);
  }else if(s.cooldown.kind==2)arc(&server,RID(),center,5.7f+s.cooldown.value*22,0,TAU,14,alpha(s.cooldown.ink,1-s.cooldown.value/.22f),1.6f);
  stroke_collector=old;
  const int n=packet.vertices.size();if(n!=0&&n!=OPEN&&n!=CLOSED)return false;
  row[1]=float(n);
  const auto* points=packet.vertices.ptr();const auto* colors=packet.colors.ptr();
  for(int i=0;i<n;++i){float* v=row+(ARC_START+i)*4;v[0]=points[i].x;v[1]=points[i].y;v[2]=colors[i].a;}
  return true;
 }
 bool submit(RenderWork::Server* server,RID parent){
  auto* rs=server->rs;
  if(entries.empty()){hide(rs);unique_styles=0;return true;}
  if(styles.size()>MAX_STYLES||!initialize(rs,parent))return false;
  const int count=int(entries.size());unique_styles=int(styles.size());
  if(styles!=previous){
   const auto old_background_bytes=background_bytes;
   const auto old_background_uploads=background_uploads;
   if(!update_background(rs)){failed=true;return false;}
   if(server->c){server->c->uploads+=background_uploads-old_background_uploads;server->c->upload_bytes+=background_bytes-old_background_bytes;}
   const int old_cap=style_capacity;
   if(style_capacity<unique_styles){style_capacity=32;while(style_capacity<unique_styles)style_capacity*=2;}
   data.resize(int64_t(WIDTH)*style_capacity*16);
   auto* bytes=data.ptrw();std::memset(bytes,0,data.size());
   for(int i=0;i<unique_styles;++i){
    auto* row=reinterpret_cast<float*>(bytes+int64_t(i)*WIDTH*16);
    if(!fill_row(rs,row,styles[i])){failed=true;return false;}
   }
   Ref<Image> img=Image::create_from_data(WIDTH,style_capacity,false,Image::FORMAT_RGBAF,data);
   if(img.is_null()||img->is_empty()){failed=true;return false;}
   if(!texture.is_valid()||old_cap!=style_capacity){
    RID next=rs->texture_2d_create(img);if(!next.is_valid())return false;
    rs->material_set_param(material,StringName("geometry_rows"),next);
    if(texture.is_valid())rs->free_rid(texture);
    texture=next;
   }else rs->texture_2d_update(texture,img,0);
   previous=styles;style_builds+=styles.size();++uploads;texture_bytes+=data.size();
   if(server->c){++server->c->uploads;server->c->upload_bytes+=data.size();}
  }else style_hits+=styles.size();
  const bool grow=capacity<count;
  if(grow){
   capacity=32;while(capacity<count)capacity*=2;
   rs->multimesh_allocate_data(instances,capacity,RenderingServer::MULTIMESH_TRANSFORM_2D,false,true);
   rs->multimesh_set_mesh(instances,mesh);
   transforms.resize(capacity*12);transforms.fill(0);bounds_valid=false;
   server->canvas_item_clear(item);rs->canvas_item_add_multimesh(item,instances,RID());if(server->c)++server->c->draw_commands;
   rs->canvas_item_set_visible(item,true);
   visible=0;
  }
  V lo=entries[0].anchor,hi=lo;
  if(resident_shader){
   if(grow){auto* out=transforms.ptrw();for(int i=0;i<capacity;++i)out[i*12]=out[i*12+5]=1;}
  }else{
  auto* out=transforms.ptrw();
  for(int i=0;i<count;++i){
   const auto& e=entries[i];float* f=out+i*12;f[0]=1;f[3]=e.anchor.x;f[5]=1;f[7]=e.anchor.y;f[8]=float(e.style);
   lo=lo.min(e.anchor);hi=hi.max(e.anchor);
  }
  }
  // Bound expanded geometry conservatively. Culling is already authoritative.
  const AABB bounds(Vector3(lo.x-100,lo.y-100,-1),Vector3(hi.x-lo.x+200,hi.y-lo.y+200,2));
  if(!bounds_valid||last_bounds!=bounds){rs->multimesh_set_custom_aabb(instances,bounds);last_bounds=bounds;bounds_valid=true;if(server->c)++server->c->property_sets;}
  if(!resident_shader||grow){server->multimesh_set_buffer(instances,transforms);++instance_uploads;instance_bytes+=uint64_t(transforms.size())*4;}
  if(visible!=count){rs->multimesh_set_visible_instances(instances,count);visible=count;}
  ++frames;return true;
 }
};
}
