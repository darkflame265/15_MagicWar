#pragma once
// AA filled circle tessellation adapted from Godot Engine renderer_canvas_cull.cpp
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
#include <godot_cpp/classes/rendering_server.hpp>
#include <array>
#include <vector>
#include <cmath>
#include <algorithm>
namespace AaCircle {
using namespace godot;
struct Entry {
 Vector2 point;float radius;Color ink;
 bool operator==(const Entry& o)const{return point==o.point&&radius==o.radius&&ink==o.ink;}
};
inline void append(const std::vector<Entry>& entries,PackedVector2Array& vertices,PackedColorArray& colors,PackedInt32Array& indices){
 if(entries.empty())return;
  constexpr int segments=64,fan=66,feather=130,vertex_count=196,index_count=576;
  static const auto axes=[](){
   std::array<Vector2,65> result{};
   const float step=6.2831853071795864769f/64.f;
   for(int i=0;i<=64;++i){float angle=i*step;result[i]=Vector2(std::cos(angle),std::sin(angle));}
   return result;
  }();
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
}
}
