#pragma once
// Isolated tick-resident projectile path. One state texture, one shared
// material, ordered contiguous mesh runs. AA lines and static traces use
// the same nine-quad topology as Godot canvas lines. Bounded admission.
#include "engine7_state_stream.hpp"
#include "aa_circle_geometry.hpp"
#include <godot_cpp/classes/image.hpp>
#include <unordered_map>
#include <cstring>
namespace Engine7 {
using namespace godot;
struct ProjectileStyle {
 Rect2 body,region;
 static bool textured(const IndependentBattle::Bullet& b,ProjectileStyle& out,bool campaign=true){
  if(campaign&&b.source!=0&&b.role==IndependentBattle::Archer){
   const Vector2 size(34.f,10.f);
   out={Rect2(Vector2(-size.x*.94f,-size.y*.5f),size),Rect2(Vector2(1.f+64.f*float(b.team==0?8:9),1),Vector2(62,62))};return true;
  }
  if(b.shell_rank>0){
   const float rank=float(b.shell_rank-1);
   const Vector2 size=Vector2(3.f+.44f*rank,1.72f+.39f*rank)*10.5f;
   out={Rect2(-size*.5f,size),Rect2(Vector2(1.f+64.f*float(b.shell_rank+1),1),Vector2(62,62))};return true;
  }
  return false;
 }
};
// Exact bit-keyed path pool. The index is presentation data, not a
// gameplay ID. Never quantize offsets or change the order of effect rows.
struct PathPool {
 using Path=std::array<Vector2,32>;
 struct Hash {size_t operator()(const Path& p)const{
  uint64_t h=14695981039346656037ull;
  for(const auto& v:p)for(float f:{v.x,v.y}){
   uint32_t bits;std::memcpy(&bits,&f,4);h^=bits;h*=1099511628211ull;
  }
  return size_t(h);
 }};
 struct Equal {bool operator()(const Path& a,const Path& b)const{
  for(size_t i=0;i<a.size();++i)
   if(std::memcmp(&a[i].x,&b[i].x,4)||std::memcmp(&a[i].y,&b[i].y,4))return false;
  return true;
 }};
 std::vector<Path> values;
 std::unordered_map<Path,int,Hash,Equal> lookup;
 int references=0;
 int add(const Path& p){
  ++references;
  auto it=lookup.find(p);if(it!=lookup.end())return it->second;
  if(values.size()>=20000)return -1;
  const int i=int(values.size());values.push_back(p);lookup.emplace(p,i);return i;
 }
 bool same(const std::vector<Path>& old)const{
  return old.size()==values.size()&&std::equal(values.begin(),values.end(),old.begin(),Equal{});
 }
};
struct ProjectileResident {
 using V=Vector2;
 static constexpr int WIDTH=5,MAX_RUNS=512,MAX_ROWS=65536;
 static constexpr int PAGE_ROWS=256,FIXED_SHORT_CLOSED=24,FIXED_RING_OPEN=25,SOURCE_MESHES=26,PACKED_KIND=26,QUAD_PAGE_KIND=27,TRI_PAGE_KIND=28,TRI_PAGE_SIZE=8192,TRI_WIDTH=2048,PACK_MIN_SPANS=32,LONG_SPAN=64,VERTEX_STRIDE=512;
 static constexpr size_t MAX_PACKED_VERTICES=4000000,MAX_PACKED_INDICES=12000000;
 struct Run {
  RID item,mm,packed_mesh;
  int capacity=0,kind=-1,uploaded_begin=-1,uploaded_count=0;
  std::vector<uint8_t> layout;
  bool visible=true,bounds_valid=false,order_valid=false,z_relative=false;
  int visible_count=-1,z_index=0,draw_index=0;
  AABB bounds;
  void set_visible(RenderingServer* rs,bool value){if(visible!=value){rs->canvas_item_set_visible(item,value);visible=value;}}
  void set_order(RenderingServer* rs,bool relative,int z,int order){
   if(!order_valid||z_relative!=relative){rs->canvas_item_set_z_as_relative_to_parent(item,relative);z_relative=relative;}
   if(!order_valid||z_index!=z){rs->canvas_item_set_z_index(item,z);z_index=z;}
   if(!order_valid||draw_index!=order){rs->canvas_item_set_draw_index(item,order);draw_index=order;}
   order_valid=true;
  }
  void set_geometry(RenderingServer* rs,int count,const AABB& next){
   if(visible_count!=count){rs->multimesh_set_visible_instances(mm,count);visible_count=count;}
   if(!bounds_valid||bounds!=next){rs->multimesh_set_custom_aabb(mm,next);bounds=next;bounds_valid=true;}
  }
 };
 struct Topology {int vertices=0;PackedInt32Array indices;};
 struct Span {int begin,count,kind;};
 using Row=std::array<float,20>;
 static float width_aa(float w){
  return w<=2.50001f?w*.5f:w<=5.00001f?Math::remap(w,2.5f,5.f,w*.5f,w-.625f):w-.625f;
 }
 static Row static_line(V a,V b,Color ink,float width,Rect2 bounds){
  const V end=bounds.get_end();
  return {a.x,a.y,b.x,b.y,ink.r,ink.g,ink.b,ink.a,bounds.position.x,bounds.position.y,end.x,end.y,width_aa(width),0,0,0,4,1,0,0};
 }
 RID material,shader,state,atlas,parent,arc_offsets,topology_texture,quad_page_mesh,triangle_page_mesh,triangle_schedule,triangle_indices,triangle_kinds;
 std::array<RID,SOURCE_MESHES> meshes;
 std::array<Topology,SOURCE_MESHES> topologies;
 bool force_packed=false,triangle_pages_enabled=false;
 int triangle_pages=0,triangle_height=0,triangle_kind_height=0;
 uint64_t triangle_uploads=0,triangle_bytes=0,triangle_builds=0;
 int source_runs=0,packed_pages=0,quad_pages=0;
 uint64_t page_builds=0,page_reuses=0,page_bytes=0,quad_page_builds=0,quad_page_reuses=0;
 std::vector<Run> runs;
 int height=0,state_columns=0,active_runs=0,rows=0;
 std::vector<Row> sparse_previous;
 uint64_t state_reuses=0;
 int64_t tick=-1,epoch=-1,rejected_tick=-1,rejected_epoch=-1;
 RID rejected_parent,rejected_atlas;
 V rejected_size,source_size;
 String rejected_error;
 bool hidden=true;
 bool frame_view_valid=false,frame_fraction_valid=false;
 Rect2 frame_view;double frame_fraction=0;
 float clock=0;
 uint64_t builds=0,uploads=0,bytes=0,fractions=0,rejections=0,instance_uploads=0,instance_bytes=0,instance_reuses=0;
 String error;
 void hide(RenderingServer* rs){
  if(!rs||hidden)return;
  for(int i=0;i<active_runs;++i)if(runs[i].item.is_valid())runs[i].set_visible(rs,false);
  hidden=true;
 }
 bool reject(RenderingServer* rs,const char* reason){hide(rs);error=reason;++rejections;return false;}
 void release(RenderingServer* rs){
  if(rs){
   for(auto& r:runs){if(r.item.is_valid()){rs->canvas_item_clear(r.item);rs->free_rid(r.item);}if(r.mm.is_valid())rs->free_rid(r.mm);if(r.packed_mesh.is_valid())rs->free_rid(r.packed_mesh);}
   for(auto m:meshes)if(m.is_valid())rs->free_rid(m);
   for(RID r:{material,shader,state,arc_offsets,topology_texture,quad_page_mesh,triangle_page_mesh,triangle_schedule,triangle_indices,triangle_kinds})if(r.is_valid())rs->free_rid(r);
  }
  *this=ProjectileResident{};
 }
 bool initialize(RenderingServer* rs,RID root,RID source){
  if(material.is_valid())return true;
  PackedByteArray topology_data;
  if(topology_data.resize(int64_t(VERTEX_STRIDE)*SOURCE_MESHES*2*16)!=OK)return false;
  topology_data.fill(0);auto* topology_out=reinterpret_cast<float*>(topology_data.ptrw());
  for(int kind=0;kind<SOURCE_MESHES;++kind){
   PackedVector2Array v,uv;PackedInt32Array ix;PackedColorArray colors;
   if(kind==0){
    for(V p:{V(-1,-1),V(1,-1),V(1,1),V(-1,1)})v.append(p);
    for(V p:{V(0,0),V(1,0),V(1,1),V(0,1)})uv.append(p);
    for(int i:{0,1,2,0,2,3})ix.append(i);
   }else if(kind==3){
    // Nine ordered quads: core, two sides, two caps, four corners.
    for(int i=0;i<36;++i){v.append(V(i&1?1:-1,i&2?1:-1));uv.append(V(i,0));}
    for(int q=0;q<9;++q)for(int j:{0,1,2,0,2,3})ix.append(q*4+j);
   }else if(kind==4){
    // One exact 64-segment AA circle topology, variable radius in shader.
    constexpr int fan=66;
    v.resize(196);uv.resize(196);colors.resize(196);
    auto* points=v.ptrw();auto* tex=uv.ptrw();auto* ink=colors.ptrw();
    for(int i=0;i<=64;++i){
     const float angle=i*(6.2831853071795864769f/64.f);
     const V axis(std::cos(angle),std::sin(angle));
     points[i]=points[fan+2*i]=points[fan+2*i+1]=axis;
     tex[i]=tex[fan+2*i]=V();tex[fan+2*i+1]=V(1,0);
     ink[i]=ink[fan+2*i]=Color(1,1,1,1);ink[fan+2*i+1]=Color(1,1,1,0);
    }
    points[65]=V();tex[65]=V();ink[65]=Color(1,1,1,1);
    for(int i=0;i<64;++i){ix.append(65);ix.append(i);ix.append(i+1);}
    for(int i=0;i<128;++i){ix.append(fan+i+(i&1));ix.append(fan+i+1-(i&1));ix.append(fan+i+2);}
   }else if(kind==8){
    // Filled circle without AA, matching the reference fan.
    for(int i=0;i<=64;++i){
     const float angle=i*(6.2831853071795864769f/64.f);
     v.append(V(std::cos(angle),std::sin(angle)));uv.append(V());
    }
    v.append(V());uv.append(V());
    for(int i=0;i<64;++i){ix.append(65);ix.append(i);ix.append(i+1);}
   }else if(kind==23){
    for(int i=0;i<4;++i){v.append(V(i&1?1:-1,i&2?1:-1));uv.append(V(i,0));}
    for(int i:{3,0,1,1,2,3})ix.append(i);
   }else if(kind>=5){
    // Exact AaStroke strip topology. The shader reconstructs each
    // world-space path point and miter (not a translated local stroke).
    const bool loop=kind!=6&&kind!=10&&kind!=14&&kind!=16&&kind!=17&&kind!=18&&kind!=20&&kind!=22&&kind!=FIXED_RING_OPEN;
    const int n=kind==19||kind==FIXED_RING_OPEN?25:kind==20||kind==FIXED_SHORT_CLOSED?11:kind==21?5:kind==22?9:kind==18?20:kind==14?4:kind==15?22:kind==16?16:kind==17?14:kind==7?24:kind==9||kind==10?32:kind==11?24:kind==12?4:kind==13?20:loop?18:15;
    const int cn=n*2+(loop?0:4),sn=n*2+(loop?0:5);
    for(int i=0;i<cn+2*sn;++i){v.append(V(i&1?1:-1,i&2?1:-1));uv.append(V(i,0));}
    int start=0;
    for(int count:{cn,sn,sn}){
     for(int i=0;i<count-2;++i){ix.append(start+i+(i&1));ix.append(start+i+1-(i&1));ix.append(start+i+2);}
     start+=count;
    }
   }else{
    const float radius=kind==1?6.f:5.25f;
    AaCircle::append({{V(),radius,Color(1,1,1)},{V(),radius*.46f,Color(1,1,1)}},v,colors,ix);
    uv.resize(v.size());auto* data=uv.ptrw();
    for(int i=0;i<v.size();++i)data[i]=V(i>=196?1:0,0);
   }
   if(v.size()>VERTEX_STRIDE)return false;
   topologies[kind].vertices=v.size();topologies[kind].indices=ix;
   for(int i=0;i<v.size();++i){
    const V pos=v[i],tex=uv[i];
    const int base=(kind*2*VERTEX_STRIDE+i)*4;
    topology_out[base]=pos.x;topology_out[base+1]=pos.y;topology_out[base+2]=tex.x;topology_out[base+3]=tex.y;
    topology_out[base+VERTEX_STRIDE*4]=colors.size()==v.size()?colors[i].a:1.f;
   }
   Array a;a.resize(RenderingServer::ARRAY_MAX);a[RenderingServer::ARRAY_VERTEX]=v;a[RenderingServer::ARRAY_TEX_UV]=uv;a[RenderingServer::ARRAY_INDEX]=ix;
   if(kind==1||kind==2||kind==4)a[RenderingServer::ARRAY_COLOR]=colors;
   meshes[kind]=rs->mesh_create();if(!meshes[kind].is_valid())return false;
   rs->mesh_add_surface_from_arrays(meshes[kind],RenderingServer::PRIMITIVE_TRIANGLES,a);
  }
  Ref<Image> topology_image=Image::create_from_data(VERTEX_STRIDE,SOURCE_MESHES*2,false,Image::FORMAT_RGBAF,topology_data);
  if(topology_image.is_null()||topology_image->is_empty())return false;
  topology_texture=rs->texture_2d_create(topology_image);if(!topology_texture.is_valid())return false;
  PackedByteArray offsets; if(offsets.resize(24*3*16)!=OK)return false;offsets.fill(0);
  auto* out=reinterpret_cast<float*>(offsets.ptrw());
  constexpr float pi=3.14159265358979323846f;
  for(int kind=0;kind<3;++kind){
   const int n=kind==2?24:kind==0?18:15;
   const float start=kind!=1?0.f:.15f,end=kind!=1?2*pi:pi-.15f,radius=kind==2?1.f:kind==0?18.f:23.f;
   for(int i=0;i<n;++i){
    const float angle=start+(end-start)*float(i)/float(n-1);
    const V p=V(std::cos(angle),std::sin(angle))*radius;
    const int base=(kind*24+i)*4;out[base]=p.x;out[base+1]=p.y;
   }
  }
  Ref<Image> offset_image=Image::create_from_data(24,3,false,Image::FORMAT_RGBAF,offsets);
  arc_offsets=rs->texture_2d_create(offset_image);if(!arc_offsets.is_valid())return false;
  shader=rs->shader_create();rs->shader_set_code(shader,R"SHADER(shader_type canvas_item;
render_mode unshaded, skip_vertex_transform;
uniform sampler2D state_rows : filter_nearest, repeat_disable;
uniform int state_column_shift=0;
uniform sampler2D topology_rows : filter_nearest, repeat_disable;
uniform sampler2D triangle_schedule : filter_nearest, repeat_disable;
uniform sampler2D triangle_indices : filter_nearest, repeat_disable;
uniform sampler2D triangle_kinds : filter_nearest, repeat_disable;
uniform sampler2D projectile_atlas : filter_linear, repeat_disable;
uniform sampler2D ghost_atlas : filter_linear, repeat_disable;
uniform sampler2D arc_offsets : filter_nearest, repeat_disable;
uniform sampler2D custom_paths : filter_nearest, repeat_disable;
uniform sampler2D fixed_strokes : filter_nearest, repeat_disable;
uniform sampler2D protected_arcs : filter_nearest, repeat_disable;
uniform vec4 patient_bounds;
uniform vec4 air_view_bounds;
uniform vec2 shield_center;
uniform float shield_radius_squared=0.0;
uniform uint rounding_mask = 4294967295u;
uniform float fraction=0.0;
uniform bool cull_view=false;
uniform int diagnostic_kind=-1;
uniform vec4 view_bounds;
uniform vec4 threat_body_bounds;
uniform vec4 threat_effect_bounds;
varying flat int kind;
varying flat vec4 uv_region;
// AA topology adapted from Godot renderer_canvas_cull.cpp (MIT):
// Copyright (c) 2014-present Godot Engine contributors,
// Copyright (c) 2007-2014 Juan Linietsky, Ariel Manzur.
// License notice retained in aa_circle_geometry.hpp.
vec2 rounded(vec2 v){return uintBitsToFloat(floatBitsToUint(v)&uvec2(rounding_mask));}
vec2 unit(vec2 d){
 float len=sqrt(dot(d,d));
 return len>0.0?d/len:vec2(0.0);
}
vec2 path_value(int path,int i){
 return texelFetch(custom_paths,ivec2((path%128)*32+i,path/128),0).xy;
}
vec2 arc_point(vec2 point,int i,int style,float radius,int path){
 vec2 p=style==3?texelFetch(custom_paths,ivec2((path%128)*32+i,path/128),0).xy:texelFetch(arc_offsets,ivec2(i,style),0).xy;
 if(style==2){p=rounded(p*radius);p.y*=0.48;}
 return point+p;
}
vec2 ortho(vec2 p){return vec2(p.y,-p.x);}
float cross2(vec2 a,vec2 b){return a.x*b.y-a.y*b.x;}
void arc_vertex(vec2 point,int style,int id,vec4 ink,float w,float radius,int path,int n,bool loop,out vec2 vertex,out vec4 color){
 int cn=n*2+(loop?0:4),sn=n*2+(loop?0:5);
 int strip=id<cn?0:id<cn+sn?1:2;
 int j=strip==0?id:strip==1?id-cn:id-cn-sn;
 int i=loop?j/2:clamp((j-2)/2,0,n-1);
 vec2 p=arc_point(point,i,style,radius,path);
 vec2 first=unit(arc_point(point,1,style,radius,path)-arc_point(point,0,style,radius,path));
 vec2 last=unit(arc_point(point,n-1,style,radius,path)-arc_point(point,n-2,style,radius,path));
 vec2 prev=i==0?(loop?last:vec2(0.0)):unit(p-arc_point(point,i-1,style,radius,path));
 vec2 seg=i==n-1?prev:unit(arc_point(point,i+1,style,radius,path)-p);
 if(loop&&i==n-1)prev=first;
 vec2 miter=ortho(seg);
 if(!loop&&i==0)miter=ortho(first);
 else if(!loop&&i==n-1)miter=ortho(last);
 else{
  vec2 bis=unit(rounded(prev*length(seg))-rounded(seg*length(prev)));
  float sine=sin(atan(cross2(bis,prev),dot(bis,prev)));
  bool same=all(lessThanEqual(abs(seg-prev),max(abs(seg)*0.00001,vec2(0.00001))));
  if(abs(sine)>=0.00001&&!same&&any(greaterThan(abs(bis),vec2(0.00001))))miter=bis*clamp(1.0/sine,-3.0,3.0);
 }
 float feather=1.25*min(w,1.0);
 vec2 edge=rounded(miter*(w*0.5));
 vec2 border=rounded(miter*feather);
 vec2 a=p+edge,b=p-edge;
 float alpha=1.0;
 if(strip==0)vertex=j%2==0?a:b;
 else if(strip==1){vertex=j%2==0?a:a+border;alpha=j%2==0?1.0:0.0;}
 else{vertex=j%2==0?b:b-border;alpha=j%2==0?1.0:0.0;}
 if(!loop&&j<2){
  vec2 cap=rounded(-first*feather);
  if(strip==0)vertex=(j==0?a:b)+cap;
  else if(strip==1)vertex=j==0?a+cap:rounded(a+cap)+border;
  else vertex=j==0?b+cap:rounded(b+cap)-border;
  alpha=0.0;
 }else if(!loop&&j>=n*2+2){
  vec2 cap=rounded(last*feather);
  int k=j-(n*2+2);
  if(strip==0){vertex=(k==0?a:b)+cap;alpha=0.0;}
  else if(strip==1){vertex=k==0?a:k==1?rounded(a+cap)+border:a+cap;alpha=k==0?1.0:0.0;}
  else{vertex=k==0?b:k==1?rounded(b+cap)-border:b+cap;alpha=k==0?1.0:0.0;}
 }
 color=vec4(ink.rgb,ink.a*alpha);
}
void line_vertex(vec2 a,vec2 b,float width,vec4 ink,int id,out vec2 vertex,out vec4 color){
 int quad=id/4;
 int corner=id%4;
 vec2 diff=a-b;
 vec2 normal=unit(vec2(diff.y,-diff.x));
 vec2 t=rounded(normal*width)*0.5;
 float feather=1.25*min(width,1.0);
 vec2 side=normal*feather;
 vec2 cap=unit(diff)*feather;
 vec2 al=a+t,ar=a-t,bl=b+t,br=b-t;
 vec2 p=vec2(0.0);
 float alpha=1.0;
 if(quad==0){
  p=corner==0?al:corner==1?ar:corner==2?br:bl;
 }else if(quad<5){
  vec2 start=quad==1||quad==3?al:quad==2?ar:bl;
  vec2 end=quad==1?bl:quad==2?br:quad==3?ar:br;
  vec2 shift=quad==1?side:quad==2?-side:quad==3?cap:-cap;
  p=corner==0?start:corner==1?start+shift:corner==2?end+shift:end;
  alpha=corner==0||corner==3?1.0:0.0;
 }else{
  vec2 base=quad==5?al:quad==6?ar:quad==7?bl:br;
  vec2 x=quad<=6?cap:-cap;
  vec2 y=quad==5||quad==7?side:-side;
  p=corner==0?base:corner==1?base+x:corner==2?rounded(base+y)+x:base+y;
  alpha=corner==0?1.0:0.0;
 }
 vertex=p;
 // Canvas primitive colors are truncated to binary16 in GL Compatibility.
 vec4 packed_ink=uintBitsToFloat(floatBitsToUint(ink)&uvec4(0xffffe000u));
 color=vec4(packed_ink.rgb,packed_ink.a*alpha);
}
)SHADER" R"SHADER(
void vertex(){
 int row=int(INSTANCE_CUSTOM.x+0.5)+256*int(INSTANCE_CUSTOM.y+0.5);
 bool triangle_page=INSTANCE_CUSTOM.z>2.5;
 bool quad_page=INSTANCE_CUSTOM.z>1.5&&!triangle_page;
 bool empty_triangle=false;
 int slot=0,quad_vertex=0;
 if(triangle_page){
  int key=int(UV.y+0.5);
  int tri=int(INSTANCE_CUSTOM.x+0.5)+2048*int(INSTANCE_CUSTOM.y+0.5)+int(UV.x+0.5)+1024*(key/3);
  int group_id=tri/4,sub=tri%4;
  uvec4 packed=uvec4(texelFetch(triangle_schedule,ivec2(group_id%2048,group_id/2048),0)*255.0+0.5);
  uint code=packed.x|(packed.y<<8u)|(packed.z<<16u)|(packed.w<<24u);
  empty_triangle=sub>=int((code>>28u)&7u);
  row=int(code&65535u);
  int local_tri=int((code>>16u)&511u)+sub;
  // Boundary bits encode each transition to the next contiguous row.
  // Each group preserves all four original triangle identities.
  for(int j=1;j<=3;++j){
   if(j<=sub&&((code>>uint(24+j))&1u)!=0u){row++;local_tri=sub-j;}
  }
  if(empty_triangle){row=0;local_tri=0;}
  int mesh_kind=int(texelFetch(triangle_kinds,ivec2(row%256,row/256),0).r*255.0+0.5);
  mesh_kind=empty_triangle?0:mesh_kind;
  vec3 indices=texelFetch(triangle_indices,ivec2(local_tri,mesh_kind),0).xyz;
  int vertex_id=int(indices[key%3]+0.5);
  vec4 source=texelFetch(topology_rows,ivec2(vertex_id,mesh_kind*2),0);
  VERTEX=source.xy;UV=source.zw;
  COLOR.a*=texelFetch(topology_rows,ivec2(vertex_id,mesh_kind*2+1),0).x;
 }else if(quad_page){
  slot=int(UV.x+0.5);quad_vertex=int(UV.y+0.5);
  row+=min(slot,int(INSTANCE_CUSTOM.w+0.5)-1);
 }else if(INSTANCE_CUSTOM.z>0.5){
  row+=int(UV.x+0.5);
  int key=int(UV.y+0.5);
  int mesh_kind=key/512,vertex_id=key%512;
  vec4 source=texelFetch(topology_rows,ivec2(vertex_id,mesh_kind*2),0);
  VERTEX=source.xy;UV=source.zw;
  COLOR.a*=texelFetch(topology_rows,ivec2(vertex_id,mesh_kind*2+1),0).x;
 }
 // Flatten rows to keep texture height bounded even at 20k projectiles.
 int columns=1<<state_column_shift;
 int x=(row&(columns-1))*5;
 int y=row>>state_column_shift;
 vec4 motion=texelFetch(state_rows,ivec2(x,y),0);
 vec4 basis=texelFetch(state_rows,ivec2(x+1,y),0);
 vec4 region=texelFetch(state_rows,ivec2(x+2,y),0);
 vec4 shape=texelFetch(state_rows,ivec2(x+3,y),0);
 vec4 meta=texelFetch(state_rows,ivec2(x+4,y),0);
 vec2 delta=uintBitsToFloat(floatBitsToUint((motion.zw-motion.xy)*fraction)&uvec2(rounding_mask));
 vec2 point=motion.xy+delta;
 kind=int(meta.x);
 bool empty_quad=false;
 if(quad_page){
  int mesh_kind=(kind==0||kind==8)?0:kind==33?23:3;
  empty_quad=slot>=int(INSTANCE_CUSTOM.w+0.5)||(mesh_kind!=3&&quad_vertex>=4);
  int vertex_id=mesh_kind==3?quad_vertex:quad_vertex%4;
  vec4 source=texelFetch(topology_rows,ivec2(vertex_id,mesh_kind*2),0);
  VERTEX=source.xy;UV=source.zw;
 }
 uv_region=region;
 bool culled=cull_view && meta.y>0.5 && (any(lessThan(point,view_bounds.xy))||any(greaterThanEqual(point,view_bounds.zw)));
 if(kind==0){
  vec2 local=vec2(UV.x<0.5?shape.x:shape.z,UV.y<0.5?shape.y:shape.w);
  // Textured canvas commands compose their local rotation/translation
  // with the canvas matrix before the quad's local coordinates.
  vec2 bx=(MODEL_MATRIX*vec4(basis.xy,0.0,0.0)).xy;
  vec2 by=(MODEL_MATRIX*vec4(basis.zw,0.0,0.0)).xy;
  vec2 anchor=(MODEL_MATRIX*vec4(point,0.0,1.0)).xy;
  VERTEX=bx*local.x+by*local.y+anchor;
  UV=vec2(UV.x<0.5?region.x:region.z,UV.y<0.5?region.y:region.w);
 }else if(kind>=29&&kind<=33){
  vec4 bounds=meta.z>0.5?threat_effect_bounds:threat_body_bounds;
  culled=cull_view&&(any(lessThan(point,bounds.xy))||any(greaterThanEqual(point,bounds.zw)));
  if(kind==29){
   vec2 hand=(point+region.xy)+region.zw;
   vec2 tip=meta.w>0.5?shape.yz:hand+shape.yz;
   vec2 direction=unit(tip-hand),side=ortho(direction);
   int part=int(shape.w);
   vec2 a=part==0?hand-rounded(direction*6.0):part==3?hand-rounded(side*5.0):hand;
   vec2 b=part==0?hand+rounded(direction*3.0):part==3?hand+rounded(side*5.0):tip;
   line_vertex(a,b,shape.x,basis,int(UV.x+0.5),VERTEX,COLOR);
  }else if(kind==30){
   vec2 a=(point-region.xy)+shape.yz,b=(point-region.zw)+shape.yz;
   line_vertex(a,b,shape.x,basis,int(UV.x+0.5),VERTEX,COLOR);
  }else if(kind==33){
   VERTEX=path_value(int(shape.y),int(UV.x+0.5));COLOR=basis;
  }else if(kind==31){
   int id=int(UV.x+0.5),n=int(shape.z);bool loop=shape.w>0.5;
   int cn=n*2+(loop?0:4),sn=n*2+(loop?0:5);
   int strip=id<cn?0:id<cn+sn?1:2;
   int j=strip==0?id:strip==1?id-cn:id-cn-sn;
   bool opaque=loop?(strip==0||j%2==0):(strip==0?(j>=2&&j<n*2+2):(j>=2&&j<=n*2+2&&j%2==0));
   int at=int(shape.y)+id;
   VERTEX=region.xy+texelFetch(fixed_strokes,ivec2(at%2048,at/2048),0).xy;
   COLOR=vec4(basis.rgb,opaque?basis.a:0.0);
  }else{
   arc_vertex(point,3,int(UV.x+0.5),basis,shape.x,1.0,int(shape.y),int(shape.z),shape.w>0.5,VERTEX,COLOR);
  }
 }else if(kind>=23&&kind<=28){
  vec4 bounds=meta.z>0.5?threat_effect_bounds:threat_body_bounds;
  culled=cull_view&&(any(lessThan(point,bounds.xy))||any(greaterThanEqual(point,bounds.zw)));
  int support=int(region.x);
  vec2 origin=((point+path_value(support,0))-path_value(support,1))+path_value(support,2);
  vec2 previous=path_value(support,3),current=path_value(support,4);
  vec2 target=previous+rounded((current-previous)*fraction);
  if(kind==24||kind==25||kind==26){
   vec2 lo=min(origin,target)-vec2(20.0);
   vec2 hi=lo+(max(origin,target)-min(origin,target)+vec2(40.0));
   culled=culled||(cull_view&&(any(lessThan(hi,air_view_bounds.xy))||any(greaterThan(lo,air_view_bounds.zw))));
  }
  if(kind==24){
   line_vertex(origin,target,shape.x,basis,int(UV.x+0.5),VERTEX,COLOR);
  }else if(kind==25||kind==28){
   vec2 center=kind==28?target+vec2(0.0,8.0):target;
   arc_vertex(center,3,int(UV.x+0.5),basis,shape.x,1.0,int(shape.y),int(shape.z),shape.w>0.5,VERTEX,COLOR);
  }else{
   vec2 center=origin;
   if(kind==26)center=(origin+rounded((target-origin)*shape.z))+vec2(0.0,shape.w);
   if(kind==27){
    vec2 foot=target+vec2(0.0,8.0);
    center=(origin+rounded((foot-origin)*shape.z))+vec2(0.0,shape.w);
   }
   float radius=UV.x<0.5?shape.x:shape.y;
   VERTEX=rounded(VERTEX*radius)+center;
   COLOR=vec4(basis.rgb,basis.a*COLOR.a);
  }
 }else if(kind>=19&&kind<=22){
  vec4 bounds=meta.z>0.5?threat_effect_bounds:threat_body_bounds;
  culled=cull_view&&(any(lessThan(point,bounds.xy))||any(greaterThanEqual(point,bounds.zw)));
  if(kind==22){
   arc_vertex(region.xy,3,int(UV.x+0.5),basis,shape.x,1.0,int(shape.y),int(shape.z),shape.w>0.5,VERTEX,COLOR);
  }else{
   vec2 center=kind==19?((point+region.xy)-region.zw)+shape.zw:kind==20?(point+region.xy)+region.zw:region.xy;
   float radius=kind==20?shape.x:UV.x<0.5?shape.x:shape.y;
   VERTEX=rounded(VERTEX*radius)+center;
   COLOR=vec4(basis.rgb,basis.a*COLOR.a);
  }
 }else if(kind>=16&&kind<=18){
  vec4 bounds=meta.z>0.5?threat_effect_bounds:threat_body_bounds;
  culled=cull_view&&meta.w<0.5&&(any(lessThan(point,bounds.xy))||any(greaterThanEqual(point,bounds.zw)));
  if(kind==16){
   vec2 center=(point+region.xy)+region.zw;
   arc_vertex(center,3,int(UV.x+0.5),basis,shape.x,1.0,int(shape.y),int(shape.z),shape.w>0.5,VERTEX,COLOR);
  }else if(kind==17){
   vec2 a=((point+shape.yz)+region.xy)+vec2(0.0,shape.w);
   line_vertex(a,a+region.zw,shape.x,basis,int(UV.x+0.5),VERTEX,COLOR);
  }else{
   line_vertex(region.xy,region.zw,shape.x,basis,int(UV.x+0.5),VERTEX,COLOR);
  }
 }else if(kind>=12&&kind<=15){
  bool patient=kind>=14;
  vec2 center=point+vec2(0.0,11.0);
  vec2 caster=patient?region.xy+rounded((region.zw-region.xy)*fraction):point;
  vec4 bounds=meta.z>0.5?threat_effect_bounds:threat_body_bounds;
  culled=cull_view&&(any(lessThan(caster,bounds.xy))||any(greaterThanEqual(caster,bounds.zw)));
  if(patient&&cull_view)culled=culled||any(lessThan(center,patient_bounds.xy))||any(greaterThanEqual(center,patient_bounds.zw));
  if(kind==12||kind==14){
   arc_vertex(center,3,int(UV.x+0.5),basis,shape.x,1.0,int(shape.y),int(shape.z),shape.w>0.5,VERTEX,COLOR);
  }else{
   line_vertex(center-shape.yz,center+shape.yz,shape.x,basis,int(UV.x+0.5),VERTEX,COLOR);
  }
 }else if(kind==8){
  vec4 bounds=meta.z>0.5?threat_effect_bounds:threat_body_bounds;
  culled=cull_view&&(any(lessThan(point,bounds.xy))||any(greaterThanEqual(point,bounds.zw)));
  vec2 at=point+shape.xy;
  vec2 travel=at-shape.zw;
  vec2 sq=rounded(travel*travel);
  float distance=min(sqrt(sq.x+sq.y),18.0*meta.y);
  culled=culled||distance<3.0;
  vec2 anchor=at-rounded(region.zw*distance);
  vec2 local=vec2(UV.x<0.5?-34.0:34.0,UV.y<0.5?-51.0:17.0);
  VERTEX=rounded(rounded(basis.xy*local.x)+rounded(basis.zw*local.y))+anchor;
  vec2 pixel=vec2(1.0)/vec2(textureSize(ghost_atlas,0));
  vec2 lo=rounded(region.xy*pixel);
  vec2 hi=lo+rounded(vec2(192.0)*pixel);
  uv_region=vec4(lo,hi);
  UV=vec2(UV.x<0.5?lo.x:hi.x,UV.y<0.5?lo.y:hi.y);
  COLOR=vec4(meta.w<0.5?vec3(211.0,228.0,249.0)/255.0:vec3(255.0,228.0,190.0)/255.0,0.35/meta.y);
 }else if(kind==9||kind==10||kind==11){
  culled=cull_view&&(any(lessThan(point,threat_body_bounds.xy))||any(greaterThanEqual(point,threat_body_bounds.zw)));
  vec2 y=point+vec2(0.0,9.0);
  if(kind==9){
   arc_vertex(y,2,int(UV.x+0.5),basis,shape.x,shape.y,0,24,true,VERTEX,COLOR);
  }else if(kind==10){
   vec2 center=(y+shape.yz)-vec2(0.0,shape.w);
   VERTEX=rounded(VERTEX*shape.x)+center;
   COLOR=basis;
  }else{
   vec2 a=y+region.xy;
   line_vertex(a,a+region.zw,shape.x,basis,int(UV.x+0.5),VERTEX,COLOR);
  }
 }else if(kind==5){
  vec4 bounds=meta.z>0.5?threat_effect_bounds:threat_body_bounds;
  culled=cull_view&&(any(lessThan(point,bounds.xy))||any(greaterThanEqual(point,bounds.zw)));
  vec2 anchor=point+vec2(0.0,shape.z);
  vec2 local=rounded(VERTEX*(UV.x<0.5?shape.x:shape.y));
  // Godot's circle primitive uses the composed canvas transform.
  vec2 bx=MODEL_MATRIX[0].xy;
  vec2 by=rounded(MODEL_MATRIX[1].xy*0.49);
  vec2 world_anchor=(MODEL_MATRIX*vec4(anchor,0.0,1.0)).xy;
  VERTEX=bx*local.x+by*local.y+world_anchor;
  COLOR=vec4(basis.rgb,basis.a*COLOR.a);
 }else if(kind==6||kind==7){
  vec4 bounds=meta.z>0.5?threat_effect_bounds:threat_body_bounds;
  culled=cull_view&&(any(lessThan(point,bounds.xy))||any(greaterThanEqual(point,bounds.zw)));
  if(kind==7){
   vec2 d=point-shield_center;
   vec2 sq=rounded(d*d);
   culled=culled||sq.x+sq.y>shield_radius_squared;
  }
  if(kind==7&&shape.y>0.5){
   int id=int(UV.x+0.5);
   int parity=int(floatBitsToUint(point.x)&1u)+2*int(floatBitsToUint(point.y)&1u);
   VERTEX=point+texelFetch(protected_arcs,ivec2(parity*104+id,int(shape.y)-1),0).xy;
   int strip=id<34?0:id<69?1:2,j=strip==0?id:strip==1?id-34:id-69;
   bool opaque=strip==0?(j>=2&&j<32):(j>=2&&j<=32&&j%2==0);
   COLOR=vec4(basis.rgb,opaque?basis.a:0.0);
  }else arc_vertex(point,kind-6,int(UV.x+0.5),basis,shape.x,1.0,0,kind==6?18:15,kind==6,VERTEX,COLOR);
 }else if(kind>=3){
  vec2 a=kind==3?point-shape.yz:motion.xy;
  vec2 b=kind==3?point:motion.zw;
  if(kind==4){
   culled=cull_view && (any(lessThan(region.zw,view_bounds.xy))||any(greaterThan(region.xy,view_bounds.zw)));
  }
  line_vertex(a,b,shape.x,basis,int(UV.x+0.5),VERTEX,COLOR);
 }else{
  VERTEX+=point;
  vec4 ink=UV.x<0.5?basis:region;
  COLOR=vec4(ink.rgb,ink.a*COLOR.a);
 }
 if(kind!=5&&kind!=0)VERTEX=(MODEL_MATRIX*vec4(VERTEX,0.0,1.0)).xy;
 if(culled||empty_quad||empty_triangle||(diagnostic_kind>=0&&kind!=diagnostic_kind)){VERTEX=vec2(0.0);COLOR=vec4(0.0);}
}
void fragment(){
 if(kind==0){
  vec2 half_texel=0.5/vec2(textureSize(projectile_atlas,0));
  COLOR=texture(projectile_atlas,clamp(UV,uv_region.xy+half_texel,uv_region.zw-half_texel))*COLOR;
 }
 else if(kind==8){
  vec2 half_texel=0.5/vec2(textureSize(ghost_atlas,0));
  COLOR=texture(ghost_atlas,clamp(UV,uv_region.xy+half_texel,uv_region.zw-half_texel))*COLOR;
 }
 else COLOR=COLOR;
}
)SHADER");
  material=rs->material_create();rs->material_set_shader(material,shader);
  rs->material_set_param(material,StringName("projectile_atlas"),source);
  rs->material_set_param(material,StringName("arc_offsets"),arc_offsets);
  rs->material_set_param(material,StringName("topology_rows"),topology_texture);return true;
 }
 bool publish_impl(RenderingServer* rs,const IndependentBattle::Snapshot& s,int64_t stage,RID root,RID source,V atlas_size){
  if(!s.campaign||stage<=0||s.bullets.size()>StateStream::MAX_BULLETS||!root.is_valid()||!source.is_valid()||!atlas_size.is_finite()||atlas_size.x<=0||atlas_size.y<=0)return reject(rs,"input");
  if(parent.is_valid()&&(parent!=root||atlas!=source||epoch!=stage||source_size!=atlas_size))return reject(rs,"owner");
  if(tick==int64_t(s.tick)&&epoch==stage&&clock==s.clock)return true;
  if(tick>int64_t(s.tick))return reject(rs,"stale_tick");
  if(s.traces.size()>StateStream::MAX_TRACES)return reject(rs,"trace_budget");
  std::vector<Span> spans;
  std::vector<std::array<float,20>> data;data.reserve(s.bullets.size()+s.traces.size());
  V lo,hi;bool first=true;
  auto expand=[&](V a,V b){
   if(first){lo=a.min(b);hi=a.max(b);first=false;}
   else{lo=lo.min(a).min(b);hi=hi.max(a).max(b);}
  };
  auto append=[&](const std::array<float,20>& r,int kind){
   if(data.size()>=MAX_ROWS)return false;
   if(spans.empty()||spans.back().kind!=kind){if(spans.size()>=MAX_ROWS)return false;spans.push_back({int(data.size()),0,kind});}
   ++spans.back().count;data.push_back(r);return true;
  };
  // Trace segments precede all bullets exactly as the reference canvas.
  auto trace_line=[&](V a,V b,Color ink,float width,Rect2 bounds){
   if(!a.is_finite()||!b.is_finite()||!bounds.is_finite()||!std::isfinite(width)||width<0)return false;
   expand(bounds.position,bounds.get_end());return append(static_line(a,b,ink,width,bounds),3);
  };
  for(const auto& t:s.traces){
   const V a(t.start.x,t.start.y),b(t.end.x,t.end.y),axis=b-a;
   if(t.type==0){
    const Rect2 bounds=Rect2(a,V()).expand(b).grow(std::max(3.f,std::abs(t.width)));
    if(!trace_line(a,b,Color(.35,.85,1,.45),t.width*2,bounds)||!trace_line(a,b,Color(.85,1,1,.95),3,bounds))return reject(rs,"trace_geometry");
   }else{
    const float reach=axis.length()+5.f;const Rect2 bounds(a-V(reach,reach),V(reach*2,reach*2));
    for(int k=-4;k<=4;++k)if(!trace_line(a,a+axis.rotated(k*t.width/4.f),Color(1,.48,.12,.28),5,bounds))return reject(rs,"trace_geometry");
   }
  }
  for(const auto& b:s.bullets){
   const V p(b.previous.x,b.previous.y),q(b.position.x,b.position.y),axis=V(b.velocity.x,b.velocity.y).normalized();
   if(!p.is_finite()||!q.is_finite()||!axis.is_finite())return reject(rs,"motion");
   std::array<float,20> r{};r[0]=p.x;r[1]=p.y;r[2]=q.x;r[3]=q.y;
   ProjectileStyle tex;int kind;
   if(ProjectileStyle::textured(b,tex)){
    kind=0;
    if(tex.region.get_end().x>atlas_size.x||tex.region.get_end().y>atlas_size.y)return reject(rs,"atlas_region");
    const V pixel=V(1,1)/atlas_size,uv0=tex.region.position*pixel,uv1=uv0+tex.region.size*pixel;
    const Transform2D t(axis.angle(),V());
    const V x=t.columns[0],y=t.columns[1],end=tex.body.get_end();
    r[4]=x.x;r[5]=x.y;r[6]=y.x;r[7]=y.y;
    r[8]=uv0.x;r[9]=uv0.y;r[10]=uv1.x;r[11]=uv1.y;
    r[12]=tex.body.position.x;r[13]=tex.body.position.y;r[14]=end.x;r[15]=end.y;
   }else if(b.mage_kind){
    kind=b.mage_kind==1?1:2;
    const Color ink=b.mage_undead?Color(.25,.82,.65):Color(.72,.48,.96),core=ink.lerp(Color(1,1,1),.72f);
    r[4]=ink.r;r[5]=ink.g;r[6]=ink.b;r[7]=ink.a;r[8]=core.r;r[9]=core.g;r[10]=core.b;r[11]=core.a;
   }else{
    kind=3;
    const Color ink=b.role==8?Color(.8,.95,1):b.source==0&&b.team==0?Color(.4,.9,1):b.role==2?Color(.8,.5,1):Color(1,.8,.4);
    const float width=b.role==8?5:b.source==0&&b.team==0?3:b.role==2?4:2;
    const V travel=axis*12;
    r[4]=ink.r;r[5]=ink.g;r[6]=ink.b;r[7]=ink.a;r[12]=width_aa(width);r[13]=travel.x;r[14]=travel.y;
   }
   r[16]=float(kind);r[17]=b.shell_rank<=4?1.f:0.f;
   if(!append(r,kind))return reject(rs,"run_budget");
   expand(p,q);
  }
  return submit_rows(rs,stage,int64_t(s.tick),s.clock,root,source,atlas_size,data,spans,lo,hi,30);
 }
 // Keep one ordered index stream per small page of mixed geometry.
 // Each vertex addresses a row and an immutable source-topology vertex.
 // No per-frame geometry or triangle duplication; a stable layout
 // retains its mesh even when all motion/style rows change.
 bool make_page(RenderingServer* rs,Run& run,const std::vector<uint8_t>& kinds,int begin,int count){
  if(run.packed_mesh.is_valid()&&run.layout.size()==size_t(count)&&std::equal(run.layout.begin(),run.layout.end(),kinds.begin()+begin)){
   ++page_reuses;return true;
  }
  size_t nv=0,ni=0;
  for(int j=0;j<count;++j){const auto& t=topologies[kinds[begin+j]];nv+=t.vertices;ni+=t.indices.size();}
  PackedVector2Array positions,uv;PackedInt32Array indices;
  if(positions.resize(nv)!=OK||uv.resize(nv)!=OK||indices.resize(ni)!=OK)return false;
  auto* p=positions.ptrw();auto* u=uv.ptrw();auto* ix=indices.ptrw();
  int vertex_base=0;
  for(int j=0;j<count;++j){
   const int mesh_kind=kinds[begin+j];const auto& t=topologies[mesh_kind];
   for(int v=0;v<t.vertices;++v){*p++=V(v&1?1:-1,v&2?1:-1);*u++=V(j,mesh_kind*VERTEX_STRIDE+v);}
   const auto* src=t.indices.ptr();for(int i=0;i<t.indices.size();++i)*ix++=vertex_base+src[i];
   vertex_base+=t.vertices;
  }
  Array a;a.resize(RenderingServer::ARRAY_MAX);a[RenderingServer::ARRAY_VERTEX]=positions;a[RenderingServer::ARRAY_TEX_UV]=uv;a[RenderingServer::ARRAY_INDEX]=indices;
  RID next=rs->mesh_create();if(!next.is_valid())return false;
  rs->mesh_add_surface_from_arrays(next,RenderingServer::PRIMITIVE_TRIANGLES,a);
  rs->multimesh_set_mesh(run.mm,next);
  if(run.packed_mesh.is_valid())rs->free_rid(run.packed_mesh);
  run.packed_mesh=next;run.layout.assign(kinds.begin()+begin,kinds.begin()+begin+count);
  ++page_builds;page_bytes+=nv*16+ni*4;
  return true;
 }
 bool ensure_quad_page(RenderingServer* rs){
  if(quad_page_mesh.is_valid()){++quad_page_reuses;return true;}
  constexpr int nv=PAGE_ROWS*36,ni=PAGE_ROWS*54;
  PackedVector2Array positions,uv;PackedInt32Array indices;
  if(positions.resize(nv)!=OK||uv.resize(nv)!=OK||indices.resize(ni)!=OK)return false;
  auto* p=positions.ptrw();auto* t=uv.ptrw();auto* ix=indices.ptrw();
  for(int j=0;j<PAGE_ROWS;++j){
   for(int v=0;v<36;++v){*p++=V(v&1?1:-1,v&2?1:-1);*t++=V(j,v);}
   for(int q=0;q<9;++q)for(int k:{0,1,2,0,2,3})*ix++=j*36+q*4+k;
  }
  Array a;a.resize(RenderingServer::ARRAY_MAX);a[RenderingServer::ARRAY_VERTEX]=positions;a[RenderingServer::ARRAY_TEX_UV]=uv;a[RenderingServer::ARRAY_INDEX]=indices;
  quad_page_mesh=rs->mesh_create();if(!quad_page_mesh.is_valid())return false;
  rs->mesh_add_surface_from_arrays(quad_page_mesh,RenderingServer::PRIMITIVE_TRIANGLES,a);
  ++quad_page_builds;++page_builds;page_bytes+=nv*16+ni*4;return true;
 }
 // Immutable triangle stream: preserve original index order exactly.
 // One compact 32-bit schedule entry per four triangles instead of a new mesh
 // per changed page. This deliberately trades vertex reuse for less
 // CPU/transfer work; opt-in per layer, measured before wider adoption.
 bool ensure_triangle_page(RenderingServer* rs){
  if(triangle_page_mesh.is_valid())return true;
  constexpr int nv=TRI_PAGE_SIZE*3;
  PackedVector2Array pos,uv;
  if(pos.resize(nv)!=OK||uv.resize(nv)!=OK)return false;
  auto* v=pos.ptrw();auto* t=uv.ptrw();
  for(int j=0;j<TRI_PAGE_SIZE;++j)for(int k=0;k<3;++k){
   *v++=V(k==1?1:-1,k==2?1:-1);*t++=V(j%1024,(j/1024)*3+k);
  }
  Array a;a.resize(RenderingServer::ARRAY_MAX);a[RenderingServer::ARRAY_VERTEX]=pos;a[RenderingServer::ARRAY_TEX_UV]=uv;
  triangle_page_mesh=rs->mesh_create();if(!triangle_page_mesh.is_valid())return false;
  rs->mesh_add_surface_from_arrays(triangle_page_mesh,RenderingServer::PRIMITIVE_TRIANGLES,a);
  PackedByteArray data;if(data.resize(512*SOURCE_MESHES*16)!=OK)return false;
  data.fill(0);auto* out=reinterpret_cast<float*>(data.ptrw());
  for(int kind=0;kind<SOURCE_MESHES;++kind){
   const auto& ix=topologies[kind].indices;
   if(ix.size()%3||ix.size()/3>512)return false;
   for(int i=0;i<ix.size()/3;++i)for(int k=0;k<3;++k)out[(kind*512+i)*4+k]=float(ix[i*3+k]);
  }
  Ref<Image> img=Image::create_from_data(512,SOURCE_MESHES,false,Image::FORMAT_RGBAF,data);
  if(img.is_null()||img->is_empty())return false;
  triangle_indices=rs->texture_2d_create(img);if(!triangle_indices.is_valid())return false;
  rs->material_set_param(material,StringName("triangle_indices"),triangle_indices);
  ++triangle_builds;++page_builds;page_bytes+=nv*16+data.size();
  return true;
 }
 bool upload_triangle_schedule(RenderingServer* rs,const std::vector<uint32_t>& schedule,const std::vector<uint8_t>& kinds){
  if(schedule.empty())return true;
  if(!ensure_triangle_page(rs))return false;
  const int needed=(int(schedule.size())+TRI_WIDTH-1)/TRI_WIDTH,old=triangle_height;
  if(triangle_height<needed){triangle_height=1;while(triangle_height<needed)triangle_height*=2;}
  PackedByteArray data;if(data.resize(int64_t(TRI_WIDTH)*triangle_height*4)!=OK)return false;
  data.fill(0);auto* out=data.ptrw();
  // Explicit byte order for normalized RGBA8 lookup, no float bit-cast.
  for(uint32_t code:schedule){*out++=uint8_t(code);*out++=uint8_t(code>>8);*out++=uint8_t(code>>16);*out++=uint8_t(code>>24);}
  Ref<Image> img=Image::create_from_data(TRI_WIDTH,triangle_height,false,Image::FORMAT_RGBA8,data);
  if(img.is_null()||img->is_empty())return false;
  if(!triangle_schedule.is_valid()||old!=triangle_height){
   RID next=rs->texture_2d_create(img);if(!next.is_valid())return false;
   rs->material_set_param(material,StringName("triangle_schedule"),next);
   if(triangle_schedule.is_valid())rs->free_rid(triangle_schedule);triangle_schedule=next;
  }else rs->texture_2d_update(triangle_schedule,img,0);
  const int kind_need=(int(kinds.size())+255)/256,kind_old=triangle_kind_height;
  if(triangle_kind_height<kind_need){triangle_kind_height=1;while(triangle_kind_height<kind_need)triangle_kind_height*=2;}
  PackedByteArray kind_data;if(kind_data.resize(int64_t(256)*triangle_kind_height)!=OK)return false;
  kind_data.fill(0);std::memcpy(kind_data.ptrw(),kinds.data(),kinds.size());
  Ref<Image> kind_img=Image::create_from_data(256,triangle_kind_height,false,Image::FORMAT_R8,kind_data);
  if(kind_img.is_null()||kind_img->is_empty())return false;
  if(!triangle_kinds.is_valid()||kind_old!=triangle_kind_height){
   RID next=rs->texture_2d_create(kind_img);if(!next.is_valid())return false;
   rs->material_set_param(material,StringName("triangle_kinds"),next);
   if(triangle_kinds.is_valid())rs->free_rid(triangle_kinds);triangle_kinds=next;
  }else rs->texture_2d_update(triangle_kinds,kind_img,0);
  ++triangle_uploads;triangle_bytes+=data.size()+kind_data.size();return true;
 }
 bool plan_runs(const std::vector<Span>& spans,int count,bool allow_packed,std::vector<Span>& plan,std::vector<uint8_t>& kinds,std::vector<uint32_t>& schedule,bool allow_triangles){
  source_runs=int(spans.size());packed_pages=quad_pages=triangle_pages=0;
  if(!allow_packed||(!force_packed&&spans.size()<=PACK_MIN_SPANS)){plan=spans;return plan.size()<=MAX_RUNS;}
  kinds.resize(count);
  int end=0;
  for(const auto& span:spans){
   if(span.begin!=end||span.count<=0||span.kind<0||span.kind>=SOURCE_MESHES||span.count>count-end)return false;
   std::fill_n(kinds.begin()+span.begin,span.count,uint8_t(span.kind));end+=span.count;
  }
  if(end!=count)return false;
  size_t nv=0,ni=0;
  for(size_t i=0;i<spans.size();){
   const auto& span=spans[i];
   if(!force_packed&&span.count>=LONG_SPAN){plan.push_back(span);++i;continue;}
   int begin=span.begin,stop=begin+span.count;++i;
   while(i<spans.size()&&(force_packed||spans[i].count<LONG_SPAN)){stop=spans[i].begin+spans[i].count;++i;}
   // Keep homogeneous/quad routes. For genuinely mixed short spans
   // emit a contiguous triangle schedule, with bounded tail padding.
   const bool triangle=allow_triangles&&(force_packed||stop-begin>=PAGE_ROWS)&&
    !std::all_of(kinds.begin()+begin,kinds.begin()+stop,[](uint8_t k){return k==0||k==3;});
   if(triangle){
    const size_t base=schedule.size()*4;
    size_t actual=0;
    uint32_t group=0;int used=0;
    auto finish_group=[&](){schedule.push_back(group|(uint32_t(used)<<28));group=0;used=0;};
    for(int row=begin;row<stop;++row){
     const int kind=kinds[row],triangles=topologies[kind].indices.size()/3;
     if(triangles<=0||triangles>512||base+actual+triangles>MAX_PACKED_INDICES/3)return false;
     int t=0;
     while(t<triangles){
      if(!used)group=uint32_t(row)|(uint32_t(t)<<16);
      else if(t==0)group|=1u<<(24+used);
      const int n=std::min(4-used,triangles-t);
      used+=n;t+=n;actual+=n;
      if(used==4)finish_group();
     }
    }
    if(used)finish_group();
    const size_t padded=((actual+TRI_PAGE_SIZE-1)/TRI_PAGE_SIZE)*TRI_PAGE_SIZE;
    if(base+padded>MAX_PACKED_INDICES/3)return false;
    schedule.resize((base+padded)/4,0u);
    for(size_t j=base;j<base+padded;j+=TRI_PAGE_SIZE){
     plan.push_back({int(j),1,TRI_PAGE_KIND});++packed_pages;++triangle_pages;
    }
    nv+=padded*3;ni+=padded*3;
    if(nv>MAX_PACKED_VERTICES||ni>MAX_PACKED_INDICES)return false;
    continue;
   }
   for(int j=begin;j<stop;){
    const int n=std::min(PAGE_ROWS,stop-j);
    const bool quad=std::all_of(kinds.begin()+j,kinds.begin()+j+n,[](uint8_t k){return k==0||k==3;});
    if(quad){nv+=PAGE_ROWS*36;ni+=PAGE_ROWS*54;++quad_pages;}
    else for(int k=j;k<j+n;++k){const auto& t=topologies[kinds[k]];nv+=t.vertices;ni+=t.indices.size();}
    if(nv>MAX_PACKED_VERTICES||ni>MAX_PACKED_INDICES)return false;
    plan.push_back({j,n,quad?QUAD_PAGE_KIND:PACKED_KIND});++packed_pages;j+=n;
   }
  }
  return plan.size()<=MAX_RUNS;
 }
 // Reused by independent semantic layers. The caller owns the cache key
 // and exact order; no work here is performed in an unchanged frame.
 bool submit_rows(RenderingServer* rs,int64_t stage,int64_t next_tick,float next_clock,RID root,RID source,V atlas_size,
                  const std::vector<Row>& data,const std::vector<Span>& source_spans,V lo,V hi,int z,bool allow_packed=true,bool relative=false,int order_base=0,const std::vector<int>* explicit_orders=nullptr){
  const int count=int(data.size());
  if(!count){hide(rs);active_runs=rows=source_runs=packed_pages=quad_pages=triangle_pages=0;parent=root;atlas=source;source_size=atlas_size;epoch=stage;tick=int64_t(next_tick);clock=next_clock;++builds;error="";return true;}
  if(!initialize(rs,root,source))return reject(rs,"initialize");
  std::vector<Span> spans;std::vector<uint8_t> kinds;std::vector<uint32_t> schedule;
  if(!plan_runs(source_spans,count,allow_packed,spans,kinds,schedule,triangle_pages_enabled)){
   // The expanded triangle stream has a different vertex cost. Preserve
   // the previous exact indexed route when that budget would be exceeded.
   spans.clear();kinds.clear();schedule.clear();
   if(!triangle_pages_enabled||!plan_runs(source_spans,count,allow_packed,spans,kinds,schedule,false))return reject(rs,"topology_budget");
  }
  if(!upload_triangle_schedule(rs,schedule,kinds))return reject(rs,"triangle_schedule");
  const int old_columns=state_columns,old_height=height;
  if(state_columns<count&&state_columns<256){state_columns=1;while(state_columns<count&&state_columns<256)state_columns*=2;}
  const int needed=(count+state_columns-1)/state_columns;
  if(height<needed){height=1;while(height<needed)height*=2;}
  // Sparse rows use a small power-of-two width; dense rows retain the
  // original 256-row packing. Compare complete bits only for bounded
  // sparse payloads, leaving large streaming work free of a second copy.
  const bool same_state=state.is_valid()&&old_columns==state_columns&&old_height==height&&
   count<=256&&sparse_previous.size()==data.size()&&std::memcmp(sparse_previous.data(),data.data(),data.size()*sizeof(Row))==0;
  uint64_t state_bytes=0;
  if(!same_state){
   PackedByteArray packed;if(packed.resize(int64_t(state_columns)*WIDTH*height*16)!=OK)return reject(rs,"allocation");
   auto* dst=packed.ptrw();std::memset(dst,0,packed.size());
   std::memcpy(dst,data.data(),data.size()*sizeof(data[0]));
   Ref<Image> img=Image::create_from_data(state_columns*WIDTH,height,false,Image::FORMAT_RGBAF,packed);
   if(img.is_null()||img->is_empty())return reject(rs,"image");
   if(!state.is_valid()||old_height!=height||old_columns!=state_columns){
    RID next=rs->texture_2d_create(img);if(!next.is_valid())return reject(rs,"texture");
    rs->material_set_param(material,StringName("state_rows"),next);if(state.is_valid())rs->free_rid(state);state=next;
   int shift=0;for(int width=state_columns;width>1;width>>=1)++shift;
   rs->material_set_param(material,StringName("state_column_shift"),shift);
   }else rs->texture_2d_update(state,img,0);
   if(count<=256)sparse_previous=data;else sparse_previous.clear();
   state_bytes=packed.size();++uploads;bytes+=state_bytes;
  }else ++state_reuses;
  const AABB bounds(Vector3(lo.x-100,lo.y-100,-1),Vector3(hi.x-lo.x+200,hi.y-lo.y+200,2));
  while(runs.size()<spans.size()){
   Run r;r.item=rs->canvas_item_create();r.mm=rs->multimesh_create();
   rs->canvas_item_set_parent(r.item,root);rs->canvas_item_set_material(r.item,material);
   rs->canvas_item_set_interpolated(r.item,false);
   runs.push_back(r);
  }
  if(explicit_orders&&explicit_orders->size()!=spans.size())return reject(rs,"draw_order");
  active_runs=int(runs.size());hidden=false;
  for(size_t i=0;i<spans.size();++i){
   const auto& span=spans[i];auto& run=runs[i];
   const bool triangle_run=span.kind==TRI_PAGE_KIND,quad_run=span.kind==QUAD_PAGE_KIND;
   const bool packed_run=span.kind==PACKED_KIND||quad_run||triangle_run;
   const int instance_count=packed_run?1:span.count;
   if(run.capacity<instance_count||(packed_run!=(run.kind==PACKED_KIND||run.kind==QUAD_PAGE_KIND||run.kind==TRI_PAGE_KIND))){
    run.capacity=1;while(run.capacity<instance_count)run.capacity*=2;
    rs->multimesh_allocate_data(run.mm,run.capacity,RenderingServer::MULTIMESH_TRANSFORM_2D,false,true);
    run.kind=-1;run.uploaded_begin=-1;run.uploaded_count=0;run.visible_count=-1;run.bounds_valid=false;
   }
   if(triangle_run){
    if(run.kind!=TRI_PAGE_KIND)rs->multimesh_set_mesh(run.mm,triangle_page_mesh);
    if(run.packed_mesh.is_valid()){rs->free_rid(run.packed_mesh);run.packed_mesh=RID();run.layout.clear();}
    ++page_reuses;
   }else if(quad_run){
    const bool was_valid=quad_page_mesh.is_valid();
    if(!ensure_quad_page(rs))return reject(rs,"quad_page_mesh");
    if(was_valid)++page_reuses;
    if(run.kind!=QUAD_PAGE_KIND)rs->multimesh_set_mesh(run.mm,quad_page_mesh);
    if(run.packed_mesh.is_valid()){rs->free_rid(run.packed_mesh);run.packed_mesh=RID();run.layout.clear();}
   }else if(packed_run){
    if(!make_page(rs,run,kinds,span.begin,span.count))return reject(rs,"page_mesh");
   }else{
    if(run.packed_mesh.is_valid()){
     rs->multimesh_set_mesh(run.mm,meshes[span.kind]);rs->free_rid(run.packed_mesh);run.packed_mesh=RID();run.layout.clear();
    }
    if(run.kind!=span.kind)rs->multimesh_set_mesh(run.mm,meshes[span.kind]);
   }
   if(run.kind!=span.kind){
    run.uploaded_begin=-1;run.uploaded_count=0;
    rs->canvas_item_clear(run.item);rs->canvas_item_add_multimesh(run.item,run.mm,RID());run.kind=span.kind;
   }
   if(run.uploaded_begin!=span.begin||(quad_run?run.uploaded_count!=span.count:run.uploaded_count<instance_count)){
    PackedFloat32Array transforms;if(transforms.resize(run.capacity*12)!=OK)return reject(rs,"instance_allocation");
    transforms.fill(0);auto* out=transforms.ptrw();
    for(int j=0;j<run.capacity;++j){
     out[j*12]=out[j*12+5]=1;const int stride=triangle_run?TRI_WIDTH:256;out[j*12+8]=float((span.begin+j)%stride);out[j*12+9]=float((span.begin+j)/stride);out[j*12+10]=triangle_run?3.f:quad_run?2.f:packed_run?1.f:0.f;out[j*12+11]=quad_run?float(span.count):0.f;
    }
    rs->multimesh_set_buffer(run.mm,transforms);
    run.uploaded_begin=span.begin;run.uploaded_count=quad_run?span.count:run.capacity;
    ++instance_uploads;instance_bytes+=uint64_t(transforms.size())*sizeof(float);
   }else ++instance_reuses;
   run.set_order(rs,relative,z,explicit_orders?(*explicit_orders)[i]:order_base+int(i));
   run.set_geometry(rs,instance_count,bounds);
   run.set_visible(rs,true);
  }
  for(size_t i=spans.size();i<runs.size();++i){
   auto& run=runs[i];run.set_visible(rs,false);
   if(run.packed_mesh.is_valid()){
    rs->multimesh_set_mesh(run.mm,RID());rs->free_rid(run.packed_mesh);run.packed_mesh=RID();run.layout.clear();run.kind=-1;
   }
  }
  active_runs=int(spans.size());rows=count;parent=root;atlas=source;source_size=atlas_size;epoch=stage;hidden=false;tick=int64_t(next_tick);clock=next_clock;++builds;error="";return true;
 }
 bool publish(RenderingServer* rs,const IndependentBattle::Snapshot& s,int64_t stage,RID root,RID source,V size){
  if(rejected_epoch==stage&&rejected_tick==int64_t(s.tick)&&rejected_parent==root&&rejected_atlas==source&&rejected_size==size){
   error=rejected_error;hide(rs);return false;
  }
  if(publish_impl(rs,s,stage,root,source,size)){rejected_tick=-1;rejected_error="";return true;}
  rejected_epoch=stage;rejected_tick=int64_t(s.tick);rejected_parent=root;rejected_atlas=source;rejected_size=size;rejected_error=error;return false;
 }
 bool present(RenderingServer* rs,const IndependentBattle::Snapshot& s,int64_t stage,RID root,RID source,V atlas_size,double f,Rect2 view){
  if(!std::isfinite(f)||!view.is_finite())return reject(rs,"frame");
  if(!publish(rs,s,stage,root,source,atlas_size))return false;
  return update_frame(rs,f,view);
 }
 bool update_frame(RenderingServer* rs,double f,Rect2 view){
  if(rows){
   if(hidden){for(int i=0;i<active_runs;++i)runs[i].set_visible(rs,true);hidden=false;}
   static const StringName fraction_key("fraction"),cull_key("cull_view"),view_key("view_bounds"),body_key("threat_body_bounds"),effect_key("threat_effect_bounds"),patient_key("patient_bounds"),air_key("air_view_bounds");
   const double fraction=std::clamp(f,0.0,1.0);
   if(!frame_fraction_valid||frame_fraction!=fraction){
    rs->material_set_param(material,fraction_key,fraction);frame_fraction=fraction;frame_fraction_valid=true;
   }
   if(!frame_view_valid||frame_view!=view){
    auto pack=[](Rect2 r){const auto e=r.get_end();return Vector4(r.position.x,r.position.y,e.x,e.y);};
    rs->material_set_param(material,cull_key,view.has_area());
    rs->material_set_param(material,view_key,pack(view.grow(64.f)));
    rs->material_set_param(material,body_key,pack(view.grow(160.f)));
    rs->material_set_param(material,effect_key,pack(view.grow(460.f)));
    rs->material_set_param(material,patient_key,pack(view.grow(20.f)));
    rs->material_set_param(material,air_key,pack(view));
    frame_view=view;frame_view_valid=true;
   }
  }
  ++fractions;error="";return true;
 }
 Dictionary statistics()const{
  Dictionary d;d["tick"]=tick;d["epoch"]=epoch;d["builds"]=int64_t(builds);d["uploads"]=int64_t(uploads);d["bytes"]=int64_t(bytes);
  d["instance_uploads"]=int64_t(instance_uploads);d["instance_bytes"]=int64_t(instance_bytes);d["instance_reuses"]=int64_t(instance_reuses);
  d["triangle_pages"]=triangle_pages;d["triangle_uploads"]=int64_t(triangle_uploads);d["triangle_bytes"]=int64_t(triangle_bytes);d["triangle_builds"]=int64_t(triangle_builds);d["source_runs"]=source_runs;d["packed_pages"]=packed_pages;d["quad_pages"]=quad_pages;d["quad_page_builds"]=int64_t(quad_page_builds);d["quad_page_reuses"]=int64_t(quad_page_reuses);d["page_builds"]=int64_t(page_builds);d["page_reuses"]=int64_t(page_reuses);d["page_bytes"]=int64_t(page_bytes);
  d["state_reuses"]=int64_t(state_reuses);d["state_columns"]=state_columns;d["fractions"]=int64_t(fractions);d["runs"]=active_runs;d["rows"]=rows;d["rejections"]=int64_t(rejections);d["error"]=error;return d;
 }
};
}
