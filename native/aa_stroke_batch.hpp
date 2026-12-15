#pragma once
// AA polyline tessellation adapted from Godot Engine renderer_canvas_cull.cpp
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

namespace AaStroke {
using namespace godot;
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
  PackedVector2Array core,left,right;PackedColorArray cc,lc,rc;
  core.resize(n*2+(loop?0:4));left.resize(n*2+(loop?0:5));right.resize(left.size());
  cc.resize(core.size());lc.resize(left.size());rc.resize(right.size());
  auto* cp=core.ptrw();auto* lp=left.ptrw();auto* rp=right.ptrw();
  auto* ci=cc.ptrw();auto* li=lc.ptrw();auto* ri=rc.ptrw();
  for(int i=0;i<n;++i){
   Vector2 seg=i==n-1?prev:(path[i+1]-path[i]).normalized();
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
   const Vector2 edge=miter*(w*.5f),border=miter*feather,a=path[i]+edge,b=path[i]-edge;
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
  strip(core,cc);strip(left,lc);strip(right,rc);
 }
 void draw(RenderWork::Server* rs,RID id){
  if(!indices.is_empty())rs->canvas_item_add_triangle_array(id,indices,vertices,colors);
 }
};
}
