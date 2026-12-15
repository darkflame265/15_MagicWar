#pragma once
#include "campaign_body_pose.hpp"
namespace Engine7 {
inline bool has_air_weapon(const IndependentBattle::Pose& u){
 return (u.role==IndependentBattle::Warrior&&u.team==0&&u.undead&&(u.special_action==6||u.special_action==7))||
 u.role==IndependentBattle::Knight||((u.role==IndependentBattle::Skeleton||u.role==IndependentBattle::Warrior)&&!u.undead);
}
// Exact shared original authored sword and attack telegraphs.
template<class Counter> inline void draw_air_weapon(RenderWork::Server* rs,godot::RID overlay,const IndependentBattle::Snapshot& s,const IndependentBattle::Pose& u,godot::Vector2 point,const godot::Transform2D& t,CampaignBodyPose::Extras extras,Counter& special_visuals){
 using namespace godot;using V=Vector2;
 V blade_axis=extras.blade_axis;
 const int knight_row=extras.knight_row,knight_column=extras.knight_column;
   if(u.role==IndependentBattle::Warrior&&u.team==0&&u.undead&&(u.special_action==6||u.special_action==7)){
    ++special_visuals;
    const V axis=CampaignBodyPose::vec(u.special_axis),side=axis.orthogonal();
    const Color jade(.44,.86,.66);
    auto line=[&](V a,V b,Color c,float w){rs->canvas_item_add_line(overlay,a,b,c,w,true);};
    if(u.special_action==6){
     const V origin=CampaignBodyPose::vec(u.special_origin),end=CampaignBodyPose::vec(u.special_end);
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
   if((u.role==IndependentBattle::Knight||((u.role==IndependentBattle::Skeleton||u.role==IndependentBattle::Warrior)&&!u.undead))){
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
     if(swordsman)blade_axis=CampaignBodyPose::vec(u.facing).rotated(u.special_action==6?-.95f:u.special_action==7?(-.9f+1.8f*u.special_progress):u.swing!=-IndependentBattle::INF?-.8f:s.clock<u.strike?.85f:.42f);
     V tip=u.special_action==3?CampaignBodyPose::vec(u.special_origin)+blade_axis*95.f:hand+blade_axis*(swordsman?24.f:u.special_action==2||u.special_action==4?48.f:38.f);
     V direction=hand.direction_to(tip),side=direction.orthogonal();
     line(hand-direction*6,hand+direction*3,Color(.49,.31,.25),4.5f);
     line(hand,tip,Color(.88,.90,.94),4.f);
     line(hand,tip,Color(1,.98,.90),1.5f);
     line(hand-side*5,hand+side*5,Color(1,.78,.42),2.5f);
     if(u.special_action==1||u.special_action==3){
      const V origin=CampaignBodyPose::vec(u.special_origin),axis=CampaignBodyPose::vec(u.special_axis);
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
      V origin=CampaignBodyPose::vec(u.special_origin),end=CampaignBodyPose::vec(u.special_end),side=CampaignBodyPose::vec(u.special_axis).orthogonal()*(u.special_action==6?28.f:35.f);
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
     const V axis=CampaignBodyPose::vec(u.special_axis),side=axis.orthogonal();
     {PackedVector2Array lines;for(int n=-1;n<=1;++n){lines.append(point-axis*8+side*(n*7));lines.append(point-axis*34+side*(n*7));}CampaignUnitFx::same_lines(rs,overlay,lines,Color(1,.85,.62,.58),1.6f);}
     PackedVector2Array slash;for(int n=0;n<=8;++n)slash.append(point+axis.rotated(-.9f+1.8f*float(n)/8.f)*28.f);
     poly(slash,Color(1,.9,.72,.80),3.f);
    }
    if(u.special_action==4||u.special_action==5){
     V axis=CampaignBodyPose::vec(u.special_axis),side=axis.orthogonal();
     {PackedVector2Array lines;for(int n=-1;n<=1;++n){lines.append(point-axis*15+side*(n*11));lines.append(point-axis*45+side*(n*11));}CampaignUnitFx::same_lines(rs,overlay,lines,Color(1,.84,.59,.48),1.5f);}
    }
   }
}
}
