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
#include "aa_circle_geometry.hpp"
#include <array>
#include <cmath>
#include <algorithm>
#include <vector>

namespace AaStroke {
using namespace godot;
inline thread_local bool direct_storage=true;
// Shared exact geometry kernel. Resident paths already own immutable
// index topology and an alpha mask, so they need only the positions.
template<bool WriteColors>
inline void stroke_geometry(const Vector2* path_data,int n,bool loop,float width,
 Vector2* cp,Vector2* lp,Vector2* rp,Color ink=Color(),Color* ci=nullptr,Color* li=nullptr,Color* ri=nullptr){
 Color clear=ink;clear.a=0;
  Vector2 first,last,prev;
  for(int i=1;i<n;++i){first=(path_data[i]-path_data[i-1]).normalized();if(!first.is_zero_approx())break;}
  for(int i=n-1;i>0;--i){last=(path_data[i]-path_data[i-1]).normalized();if(!last.is_zero_approx())break;}
  const float w=width<=2.50001f?width*.5f:width<=5.00001f?Math::remap(width,2.5f,5.f,width*.5f,width-.625f):width-.625f;
  const float feather=1.25f*std::min(w,1.f);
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
   if constexpr(WriteColors){ci[j]=ci[j+1]=li[j]=ri[j]=ink;li[j+1]=ri[j+1]=clear;}
   if(!loop&&i==0){
    const Vector2 cap=-seg*feather;
    cp[0]=lp[0]=a+cap;cp[1]=rp[0]=b+cap;
    lp[1]=a+cap+border;rp[1]=b+cap-border;
    if constexpr(WriteColors){ci[0]=ci[1]=li[0]=li[1]=ri[0]=ri[1]=clear;}
   }
   if(!loop&&i==n-1){
    const Vector2 cap=prev*feather;const int k=n*2+2;
    cp[k]=a+cap;cp[k+1]=b+cap;if constexpr(WriteColors){ci[k]=ci[k+1]=clear;}
    lp[k]=a;rp[k]=b;lp[k+1]=a+cap+border;rp[k+1]=b+cap-border;lp[k+2]=a+cap;rp[k+2]=b+cap;
    if constexpr(WriteColors){li[k]=ri[k]=ink;li[k+1]=li[k+2]=ri[k+1]=ri[k+2]=clear;}
   }
   prev=seg;
  }
}
// The caller supplies a contiguous buffer of the same three strips as Batch.
inline int stroke_positions(const Vector2* path,int n,bool loop,float width,Vector2* out,int capacity){
 if(n<2||!path||!out||path[0].is_equal_approx(path[n-1])!=loop)return 0;
 const int cn=n*2+(loop?0:4),sn=n*2+(loop?0:5),count=cn+2*sn;
 if(count>capacity)return 0;
 stroke_geometry<false>(path,n,loop,width,out,out+cn,out+cn+sn);
 return count;
}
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
  stroke_geometry<true>(path.ptr(),n,loop,width,cp,lp,rp,ink,ci,li,ri);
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
 std::vector<AaCircle::Entry> entries;
 bool empty()const{return entries.empty();}
 void add(Vector2 point,float radius,Color ink){entries.push_back({point,radius,ink});}
 void append_to(Batch& batch){
  if(entries.empty())return;
  AaCircle::append(entries,batch.vertices,batch.colors,batch.indices);
  entries.clear();
 }
 void draw(RenderWork::Server* rs,RID id){Batch batch;append_to(batch);batch.draw(rs,id);}
};

}
