#pragma once
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_vector4_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/rect2.hpp>
#include <algorithm>
#include <array>
#include <cmath>
#include <vector>
#include <limits>

namespace CampaignDirector {
using namespace godot;
// Role indices are BattalionBattle.Role. Flags: targetable=1, actor=2,
// wounded/unreserved=4, grave/unreserved=8, undead=16, existing support=32.
inline PackedInt32Array plan(const PackedVector2Array& positions,const PackedVector4Array& meta,Rect2 bounds){
 const int n=positions.size();
 PackedInt32Array result;
 if(meta.size()!=n||n>20000||!bounds.has_area())return result;
 result.resize(n*4);auto*out=result.ptrw();std::fill(out,out+n*4,-1);
 if(n==0)return result;
 const int cols=std::clamp(int(std::ceil(bounds.size.x/96.0)),1,128),rows=std::clamp(int(std::ceil(bounds.size.y/96.0)),1,128),cells=cols*rows;
 const auto*p=positions.ptr();const auto*m=meta.ptr();
 auto cell=[&](Vector2 v){return std::clamp(int((v.y-bounds.position.y)/bounds.size.y*rows),0,rows-1)*cols+std::clamp(int((v.x-bounds.position.x)/bounds.size.x*cols),0,cols-1);};
 struct Bucket{std::array<int,12> ids{};int count=0;void add(int i){if(count<12)ids[count++]=i;}};
 struct Field{std::vector<Bucket> buckets;std::vector<int> nearest;};
 std::array<std::array<Field,4>,2> f;
 for(auto&t:f)for(auto&v:t){v.buckets.resize(cells);v.nearest.assign(cells,-1);}
 for(int i=0;i<n;++i){
  int team=int(m[i].x),role=int(m[i].y),flag=int(m[i].z);
  if(team<0||team>1||!p[i].is_finite())continue;
  int c=cell(p[i]);
  if(flag&1){f[team][0].buckets[c].add(i);if(role==1||role==2||role==3)f[team][1].buckets[c].add(i);}
  if(flag&4)f[team][2].buckets[c].add(i);
  if(flag&8)f[team][3].buckets[c].add(i);
 }
 std::vector<int> queue;queue.reserve(cells);
 for(auto&t:f)for(auto&v:t){
  queue.clear();
  for(int c=0;c<cells;++c)if(v.buckets[c].count){v.nearest[c]=c;queue.push_back(c);}
  for(size_t k=0;k<queue.size();++k){
   int c=queue[k],x=c%cols,y=c/cols;
   int ns[]={x?c-1:-1,x+1<cols?c+1:-1,y?c-cols:-1,y+1<rows?c+cols:-1};
   for(int j:ns)if(j>=0&&v.nearest[j]<0){v.nearest[j]=v.nearest[c];queue.push_back(j);}
  }
 }
 std::vector<int> load(n,0),escort_load(n,0),claimed(n,0);
 auto choose=[&](int i,Field&v,int kind){
  int c=cell(p[i]),source=v.nearest[c],best=-1;float score=std::numeric_limits<float>::infinity();
  if(source<0)return best;
  // At most 18 cells x 12 entries, independent of total army size.
  auto visit=[&](int center){
   int x=center%cols,y=center/cols;
   for(int dy=-1;dy<=1;++dy)for(int dx=-1;dx<=1;++dx){
    int xx=x+dx,yy=y+dy;if(xx<0||yy<0||xx>=cols||yy>=rows)continue;
    const auto&b=v.buckets[yy*cols+xx];
    for(int k=0;k<b.count;++k){
     int j=b.ids[k];if((kind!=2&&j==i)||(kind>=2&&claimed[j]))continue;
     float cost=p[i].distance_to(p[j]);
     if(kind==0){int cap=(int(m[i].y)==6||int(m[i].y)==7)?3:5;cost+=std::max(0,load[j]-cap+1)*95.f; if(int(m[j].y)==-1)cost+=float(load[j])*36.f;cost-=m[j].w;}
     if(kind==1)cost+=escort_load[j]*80.f;
     if(cost<score){score=cost;best=j;}
    }
   }
  };
  visit(source);if(c!=source)visit(c);return best;
 };
 for(int i=0;i<n;++i){
  int team=int(m[i].x),role=int(m[i].y),flag=int(m[i].z);
  if(!(flag&2)||team<0||team>1)continue;
  int target=choose(i,f[1-team][0],0);
  out[i*4]=target;
  if(target>=0)out[i*4+3]=load[target]++;
  if(role==0){int escort=choose(i,f[team][1],1);out[i*4+1]=escort;if(escort>=0)++escort_load[escort];}
  if(role==3&&!(flag&32)){
   int support=choose(i,f[team][(flag&16)?3:2],(flag&16)?3:2);
   out[i*4+2]=support;if(support>=0)claimed[support]=1;
  }
 }
 return result;
}
}
