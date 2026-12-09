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
#include <unordered_map>
#include <cstdint>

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

// Tick-start shared spatial hash. Dense cells use a stable rotating bounded
// sample; exact distance checks still apply, including coincident centers.
inline PackedVector2Array spacing(const PackedVector2Array& pos,int phase){
 PackedVector2Array result;int n=pos.size();result.resize(n);
 const auto*p=pos.ptr();auto*out=result.ptrw();
 auto key=[](int x,int y){return (uint64_t(uint32_t(x))<<32)|uint32_t(y);};
 constexpr float cell=36.f;
 std::unordered_map<uint64_t,std::vector<int>> buckets;buckets.reserve(n);
 for(int i=0;i<n;++i)buckets[key(int(std::floor(p[i].x/cell)),int(std::floor(p[i].y/cell)))].push_back(i);
 for(int i=0;i<n;++i){
  int x=int(std::floor(p[i].x/cell)),y=int(std::floor(p[i].y/cell)),budget=48;
  Vector2 push;
  for(int dy=-1;dy<=1&&budget>0;++dy)for(int dx=-1;dx<=1&&budget>0;++dx){
   auto it=buckets.find(key(x+dx,y+dy));if(it==buckets.end())continue;
   const auto&b=it->second;int count=std::min({int(b.size()),16,budget});
   size_t start=b.size()>16?(size_t(i)*7+size_t(std::max(0,phase))*11)%b.size():0;
   for(int k=0;k<count;++k){
    int j=b[(start+k)%b.size()];--budget;if(i==j)continue;
    Vector2 gap=p[i]-p[j];float d=gap.length_squared();
    if(d<=.01f){push+=Vector2(i<j?-1.f:1.f,0)*14.f;continue;}
    if(d<29.f*29.f){float len=std::sqrt(d);push+=gap/len*(29.f-len);}
   }
  }
  out[i]=push.limit_length(36.f);
 }
 return result;
}
// One call for all ordinary movement orders. Status-modified speed is
// supplied by the campaign. Geometry and live contact stay authoritative.
inline PackedVector4Array integrate(const PackedVector2Array& pos,const PackedVector2Array& vel,const PackedVector4Array& request,const PackedVector2Array& separation,double dt){
 PackedVector4Array result;int n=pos.size();
 if(vel.size()!=n||request.size()!=n||separation.size()!=n||dt<=0||dt>.1)return result;
 result.resize(n);auto*out=result.ptrw();const auto*p=pos.ptr();const auto*v=vel.ptr();const auto*r=request.ptr();const auto*s=separation.ptr();
 for(int i=0;i<n;++i){
  Vector2 offset=Vector2(r[i].x,r[i].y)-p[i];double speed=std::max(0.0,double(r[i].z));
  Vector2 desired=offset.normalized()*speed*std::clamp(double(offset.length())/21.,0.,1.);
  if(r[i].w>0&&s[i].length_squared()>1600.f){double inward=desired.dot(s[i]);if(inward<0)desired-=s[i]*(inward/s[i].length_squared());}
  desired+=s[i];Vector2 next=v[i].move_toward(desired.limit_length(speed+25.),1150.*dt),point=p[i]+next*dt;
  out[i]=Vector4(next.x,next.y,point.x,point.y);
 }
 return result;
}
inline float point_segment_sq(Vector2 p,Vector2 a,Vector2 b){
 Vector2 v=b-a;float len=v.length_squared();
 if(len<=.00001f)return p.distance_squared_to(a);
 return p.distance_squared_to(a+v*std::clamp(float((p-a).dot(v)/len),0.f,1.f));
}
inline bool blocked(Vector2 a,Vector2 b,const PackedVector2Array& edges,float radius){
 const auto*e=edges.ptr();float rr=radius*radius;
 for(int k=0;k+1<edges.size();k+=2){
  Vector2 c=e[k],d=e[k+1];
  if(std::max(a.x,b.x)+radius<std::min(c.x,d.x)||std::min(a.x,b.x)-radius>std::max(c.x,d.x)||
     std::max(a.y,b.y)+radius<std::min(c.y,d.y)||std::min(a.y,b.y)-radius>std::max(c.y,d.y))continue;
  float ab1=(b-a).cross(c-a),ab2=(b-a).cross(d-a),cd1=(d-c).cross(a-c),cd2=(d-c).cross(b-c);
  if(((ab1>0&&ab2<0)||(ab1<0&&ab2>0))&&((cd1>0&&cd2<0)||(cd1<0&&cd2>0)))return true;
  if(std::min({point_segment_sq(a,c,d),point_segment_sq(b,c,d),point_segment_sq(c,a,b),point_segment_sq(d,a,b)})<=rr)return true;
 }
 return false;
}
// Multi-source reverse BFS on terrain cells, shared by destination cell and
// clearance class. Only requested blocked destinations create a field.
// Returned point is a candidate, never permission to cross geometry.
inline PackedVector2Array flow(const PackedVector2Array& origins,const PackedVector2Array& goals,const PackedFloat64Array& clearance,Rect2 bounds,const PackedVector2Array& edges){
 PackedVector2Array result;int n=origins.size();
 if(goals.size()!=n||clearance.size()!=n||!bounds.has_area())return result;
 result.resize(n);auto*out=result.ptrw();const auto*p=origins.ptr(),*g=goals.ptr();const auto*r=clearance.ptr();
 const float inf=std::numeric_limits<float>::infinity();
 int cols=std::clamp(int(std::ceil(bounds.size.x/72.f)),1,96),rows=std::clamp(int(std::ceil(bounds.size.y/72.f)),1,96),cells=cols*rows;
 Vector2 step(bounds.size.x/cols,bounds.size.y/rows);
 auto center=[&](int c){return bounds.position+Vector2((c%cols+.5f)*step.x,(c/cols+.5f)*step.y);};
 auto cell=[&](Vector2 v){return std::clamp(int((v.y-bounds.position.y)/step.y),0,rows-1)*cols+std::clamp(int((v.x-bounds.position.x)/step.x),0,cols-1);};
 struct Grid{std::vector<uint8_t> links;std::unordered_map<int,std::vector<int>> fields;};
 std::unordered_map<int,Grid> grids;
 auto neighbors=[&](int c){int x=c%cols,y=c/cols;return std::array<int,4>{x?c-1:-1,x+1<cols?c+1:-1,y?c-cols:-1,y+1<rows?c+cols:-1};};
 for(int i=0;i<n;++i){
  out[i]=Vector2(inf,inf);if(!p[i].is_finite()||!g[i].is_finite())continue;
  int radius=std::max(8,int(std::ceil(r[i]/8.))*8);int start=cell(p[i]),dest=cell(g[i]);
  if(!blocked(p[i],g[i],edges,float(radius))){out[i]=g[i];continue;}
  auto it=grids.find(radius);
  if(it==grids.end()){
   Grid grid;grid.links.assign(cells,0);
   for(int c=0;c<cells;++c){auto ns=neighbors(c);for(int k:{1,3})if(ns[k]>=0&&!blocked(center(c),center(ns[k]),edges,float(radius))){grid.links[c]|=1<<k;grid.links[ns[k]]|=1<<(k-1);}}
   it=grids.emplace(radius,std::move(grid)).first;
  }
  auto&grid=it->second;auto f=grid.fields.find(dest);
  if(f==grid.fields.end()){
   if(grid.fields.size()>=32)continue;
   std::vector<int> next(cells,-1),q;q.reserve(cells);
   next[dest]=dest;q.push_back(dest);
   for(size_t head=0;head<q.size();++head){int c=q[head];auto ns=neighbors(c);for(int k=0;k<4;++k)if((grid.links[c]&(1<<k))&&next[ns[k]]<0){next[ns[k]]=c;q.push_back(ns[k]);}}
   f=grid.fields.emplace(dest,std::move(next)).first;
  }
  const auto&next=f->second;int c=start;
  // Look one or two cells ahead, but never through an obstruction.
  for(int j=0;j<3;++j){if(next[c]<0||next[c]==c)break;int nc=next[c];Vector2 point=center(nc);if(blocked(p[i],point,edges,float(radius)))break;out[i]=point;c=nc;}
 }
 return result;
}
}
