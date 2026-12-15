#pragma once
// AA polyline and filled circle tessellation adapted from Godot Engine renderer_canvas_cull.cpp
// (MIT; Copyright (c) 2014-present Godot Engine contributors,
// Copyright (c) 2007-2014 Juan Linietsky, Ariel Manzur).
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.
#include "render_work_meter.hpp"
#include <array>
#include <cmath>
#include <algorithm>
#include <vector>

namespace AaStroke {
using namespace godot;
inline thread_local bool direct_storage=true;
struct Batch {
 PackedVector2Array vertices;
 PackedColorArray colors;
 PackedInt32Array indices;
 void strip(const PackedVector2Array& p,const PackedColorArray& c){
  int base=vertices.size();vertices.append_array(p);colors.append_array(c);
  for(int i=0;i<p.size()-2;++i){
   indices.append(base+i+(i&1));indices.append(base+i+1-(i&1));indices.append(base+i+2);
  }
 }
 void stroke(const PackedVector2Array& path,Color ink,float width){
  const int n=path.size();if(n<2)return;
  const bool loop=path[0].is_equal_approx(path[n-1]);
  Vector2 first,last,prev;
  for(int i=1;i<n;++i){first=(path[i]-path[i-1]).normalized();if(!first.is_zero_approx())break;}
  for(int i=n-1;i>0;--i){last=(path[i]-path[i-1]).normalized();if(!last.is_zero_approx())break;}
  const float w=width<=2.50001f?width*.5f:width<=5.00001f?Math::remap(width,2.5f,5.f,width*.5f,width-.625f):width-.625f;
  const float feather=1.25f*std::min(w,1.f);
  Color clear=ink;clear.a=0;
  const int cn=n*2+(loop?0:4),sn=n*2+(loop?0:5);
  PackedVector2Array core,left,right;PackedColorArray cc,lc,rc;
  const int base=vertices.size();
  Vector2 *cp,*lp,*rp;Color *ci,*li,*ri;
  if(direct_storage){
   vertices.resize(base+cn+sn*2);colors.resize(vertices.size());
   cp=vertices.ptrw()+base;lp=cp+cn;rp=lp+sn;
   ci=colors.ptrw()+base;li=ci+cn;ri=li+sn;
  }else{
   core.resize(cn);left.resize(sn);right.resize(sn);
   cc.resize(cn);lc.resize(sn);rc.resize(sn);
   cp=core.ptrw();lp=left.ptrw();rp=right.ptrw();ci=cc.ptrw();li=lc.ptrw();ri=rc.ptrw();
  }
  const auto* path_data=path.ptr();
  for(int i=0;i<n;++i){
   Vector2 seg=i==n-1?prev:(path_data[i+1]-path_data[i]).normalized();
   if(seg.is_zero_approx())seg=prev;
   if(loop&&i==0)prev=last;else if(loop&&i==n-1)prev=first;
   Vector2 miter=seg.orthogonal();
   if(!loop&&i==0)miter=first.orthogonal();
   else if(!loop&&i==n-1)miter=last.orthogonal();
   else{
    Vector2 bis=(prev*seg.length()-seg*prev.length()).normalized();
    float sine=std::sin(std::atan2(bis.cross(prev),bis.dot(prev)));
    if(!Math::is_zero_approx(sine)&&!seg.is_equal_approx(prev)&&!bis.is_zero_approx())miter=bis*std::clamp(1.f/sine,-3.f,3.f);
   }
   const Vector2 edge=miter*(w*.5f),border=miter*feather,a=path_data[i]+edge,b=path_data[i]-edge;
   const int j=i*2+(loop?0:2);
   cp[j]=lp[j]=a;cp[j+1]=rp[j]=b;lp[j+1]=a+border;rp[j+1]=b-border;
   ci[j]=ci[j+1]=li[j]=ri[j]=ink;li[j+1]=ri[j+1]=clear;
   if(!loop&&i==0){
    const Vector2 cap=-seg*feather;
    cp[0]=lp[0]=a+cap;cp[1]=rp[0]=b+cap;
    lp[1]=a+cap+border;rp[1]=b+cap-border;
    ci[0]=ci[1]=li[0]=li[1]=ri[0]=ri[1]=clear;
   }
   if(!loop&&i==n-1){
    const Vector2 cap=prev*feather;const int k=n*2+2;
    cp[k]=a+cap;cp[k+1]=b+cap;ci[k]=ci[k+1]=clear;
    lp[k]=a;rp[k]=b;lp[k+1]=a+cap+border;rp[k+1]=b+cap-border;lp[k+2]=a+cap;rp[k+2]=b+cap;
    li[k]=ri[k]=ink;li[k+1]=li[k+2]=ri[k+1]=ri[k+2]=clear;
   }
   prev=seg;
  }
  if(direct_storage){
   const int offset=indices.size();indices.resize(offset+3*(cn+2*sn-6));
   auto* out=indices.ptrw()+offset;
   int start=base;
   for(int count:{cn,sn,sn}){
    for(int i=0;i<count-2;++i){*out++=start+i+(i&1);*out++=start+i+1-(i&1);*out++=start+i+2;}
    start+=count;
   }
  }else{strip(core,cc);strip(left,lc);strip(right,rc);}
 }
 void draw(RenderWork::Server* rs,RID id){
  if(!indices.is_empty())rs->canvas_item_add_triangle_array(id,indices,vertices,colors);
 }
};
// Exact 64-segment AA ellipse fan and feather, in original world space.
// Keep fill/feather order per circle; never move across other commands.
// Bounded input storage, one final packed allocation per run.
struct CircleBatch {
 struct Entry {Vector2 point;float radius;Color ink;};
 std::vector<Entry> entries;
 bool empty()const{return entries.empty();}
 void add(Vector2 point,float radius,Color ink){entries.push_back({point,radius,ink});}
 void append_to(Batch& batch){
  if(entries.empty())return;
  constexpr int segments=64,fan=66,feather=130,vertex_count=196,index_count=576;
  static const auto axes=[](){
   std::array<Vector2,65> result{};
   const float step=6.2831853071795864769f/64.f;
   for(int i=0;i<=64;++i){float angle=i*step;result[i]=Vector2(std::cos(angle),std::sin(angle));}
   return result;
  }();
  auto& vertices=batch.vertices;auto& colors=batch.colors;auto& indices=batch.indices;
  int base=vertices.size();const int offset=indices.size();
  vertices.resize(base+entries.size()*vertex_count);colors.resize(vertices.size());indices.resize(offset+entries.size()*index_count);
  auto* v=vertices.ptrw();auto* c=colors.ptrw();auto* ix=indices.ptrw()+offset;
  for(const auto& e:entries){
   const float r=std::max(0.f,e.radius-1.25f*.25f);
   const float size=2.f*r,border=size<1.f?1.25f*size*.5f:1.25f;
   const float outer=r+border;
   Color clear=e.ink;clear.a=0.f;
   for(int i=0;i<=segments;++i){
    const auto a=axes[i];
    const Vector2 inner=Vector2(a.x*r,a.y*r)+e.point;
    v[base+i]=inner;c[base+i]=e.ink;
    v[base+fan+2*i]=inner;c[base+fan+2*i]=e.ink;
    v[base+fan+2*i+1]=Vector2(a.x*outer,a.y*outer)+e.point;c[base+fan+2*i+1]=clear;
   }
   v[base+fan-1]=e.point;c[base+fan-1]=e.ink;
   for(int i=0;i<segments;++i){*ix++=base+fan-1;*ix++=base+i;*ix++=base+i+1;}
   for(int i=0;i<feather-2;++i){*ix++=base+fan+i+(i&1);*ix++=base+fan+i+1-(i&1);*ix++=base+fan+i+2;}
   base+=vertex_count;
  }
  entries.clear();
 }
 void draw(RenderWork::Server* rs,RID id){Batch batch;append_to(batch);batch.draw(rs,id);}
};

}
