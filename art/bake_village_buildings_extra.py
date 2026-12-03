"""Build distinct architectural silhouettes using painted source material.
The source buildings are unchanged; only material patches are reused."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageEnhance, ImageFilter
import numpy as np, math, random
ROOT=Path(__file__).resolve().parents[1]
ART=ROOT/'art/environment/village_a'
OUT=ROOT/'.godot/village_density'; OUT.mkdir(parents=True,exist_ok=True)
S=640
source=Image.open(ART/'village_buildings.webp').convert('RGBA')
a,b,c=[source.crop((i*S,0,(i+1)*S,S)) for i in range(3)]
# Carefully chosen interior material samples, not whole resized buildings.
def material(im,box,brightness=1):
    p=im.crop(box).convert('RGB')
    return ImageEnhance.Brightness(p).enhance(brightness)
def flatten(im,points,w,h):
    return im.convert('RGB').transform((w,h),Image.Transform.QUAD,
        tuple(v for point in [points[0],points[3],points[2],points[1]] for v in point),Image.Resampling.BICUBIC)
# Rectify painted sloping roof planes before projecting onto the new geometry.
slate=flatten(c,[(260,247),(433,188),(486,266),(306,328)],420,224)
thatch=flatten(b,[(244,303),(359,270),(392,403),(283,438)],420,224)
tile=flatten(a,[(401,158),(474,132),(543,251),(477,273)],420,224)
stone=material(c,(185,251,215,336))
plaster=material(a,(350,355,370,379))
pa=np.asarray(plaster,dtype=float); lum=pa.mean(axis=2); lum=(lum-lum.mean())*.32; plaster=Image.fromarray(np.uint8(np.clip(np.array([164,146,112])+lum[:,:,None],0,255)))
wood=material(b,(191,434,221,482))
# Texture patches tiled with alternating flips, preserving painted detail.
def tex(p,w=512,h=256):
    o=Image.new('RGB',(w,h))
    for y in range(0,h,p.height):
        for x in range(0,w,p.width):
            q=p
            if (x//p.width+y//p.height)%2:q=q.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
            o.paste(q,(x,y))
    return o
def plane(im,quad,p,shade=1,edge=None):
    p=ImageEnhance.Brightness(p).enhance(shade).convert('RGBA')
    sw,sh=p.size
    pts=[(0,0),(sw-1,0),(sw-1,sh-1),(0,sh-1)]
    mat=[];vals=[]
    for (x,y),(u,v) in zip(quad,pts):
        mat.extend([[x,y,1,0,0,0,-u*x,-u*y],[0,0,0,x,y,1,-v*x,-v*y]])
        vals.extend([u,v])
    coeff=np.linalg.solve(mat,vals)
    layer=p.transform(im.size,Image.Transform.PERSPECTIVE,coeff,Image.Resampling.BICUBIC)
    mask=Image.new('L',im.size);ImageDraw.Draw(mask).polygon(quad,fill=255)
    layer.putalpha(mask)
    im.alpha_composite(layer)
    if edge:ImageDraw.Draw(im).line(quad+[quad[0]],fill=edge,width=3,joint='curve')
def mix(a,b,t):return tuple(a[i]*(1-t)+b[i]*t for i in (0,1))
def qpoint(q,u,v):return mix(mix(q[0],q[1],u),mix(q[3],q[2],u),v)
def subq(q,u0,v0,u1,v1):return [qpoint(q,u0,v0),qpoint(q,u1,v0),qpoint(q,u1,v1),qpoint(q,u0,v1)]
def beam(im,a,b,w=10):
    d=ImageDraw.Draw(im)
    d.line([a,b],fill=(51,38,27,255),width=w+4)
    d.line([a,b],fill=(111,78,45,255),width=w)
    d.line([(a[0]-1,a[1]-2),(b[0]-1,b[1]-2)],fill=(162,119,70,255),width=max(2,w//3))
def door(im,q,u,v,w,h,double=False):
    face=subq(q,u,v,u+w,v+h)
    plane(im,face,tex(wood,96,128),.85,(55,42,30,255))
    for n in [0,.5,1] if double else [0,1]:
        beam(im,mix(face[0],face[1],n),mix(face[3],face[2],n),7)
    for n in [0,.22,.76,1]:
        beam(im,mix(face[0],face[3],n),mix(face[1],face[2],n),5)
    d=ImageDraw.Draw(im)
    for n in ([.43,.57] if double else [.78]):
        x,y=qpoint(face,n,.55)
        d.ellipse((x-3,y-3,x+3,y+3),fill=(180,167,125,255),outline=(55,46,33,255),width=2)
def window(im,q,u,v,w,h):
    face=subq(q,u,v,u+w,v+h)
    d=ImageDraw.Draw(im);d.polygon(face,fill=(47,38,28,255))
    inset=subq(face,.12,.1,.88,.9);d.polygon(inset,fill=(172,130,62,255))
    beam(im,mix(face[0],face[1],.5),mix(face[3],face[2],.5),4)
    beam(im,mix(face[0],face[3],.48),mix(face[1],face[2],.48),4)
    d.line(face+[face[0]],fill=(87,60,38,255),width=6)
    beam(im,face[3],face[2],7)
props=Image.open(ART/'village_props.webp').convert('RGBA')
def object_crop(i):
    p=props.crop((i%4*256,i//4*256,(i%4+1)*256,(i//4+1)*256))
    return p.crop(p.getchannel('A').point(lambda v:255 if v>40 else 0).getbbox())
def decor(im,i,center,width,height):
    p=object_crop(i).resize((width,height),Image.Resampling.LANCZOS)
    im.alpha_composite(p,(round(center[0]-width/2),round(center[1]-height)))
def roof_material(p):
    # Keep shingle/straw size comparable with the original rather than
    # stretching a small sample across the entire roof.
    q=Image.new('RGB',(p.width*2,p.height))
    q.paste(p,(0,0));q.paste(p,(p.width,0))
    return q
def build(kind):
    im=Image.new('RGBA',(S,S));d=ImageDraw.Draw(im)
    # Different proportions and roof forms: stone store, wide farmhouse, open shed.
    if kind==0:
        A=(103,463);B=(426,550);C=(559,423);D=(236,336);height=176;rise=126;roof=slate
    elif kind==1:
        A=(64,433);B=(454,554);C=(573,429);D=(183,308);height=158;rise=139;roof=thatch
    else:
        A=(81,459);B=(443,553);C=(565,421);D=(203,327);height=140;rise=44;roof=tile
    up=lambda p,h:(p[0],p[1]-h)
    a,b,c,d=[up(p,height) for p in (A,B,C,D)]
    front=[a,b,B,A];side=[b,c,C,B]
    # Slight irregular ground-contact shadow matching the painted atlas.
    shadow=Image.new('RGBA',im.size);ImageDraw.Draw(shadow).polygon([A,B,C,D],fill=(30,28,23,120))
    shadow=shadow.filter(ImageFilter.GaussianBlur(12));im.alpha_composite(shadow)
    if kind==0:
        plane(im,front,tex(stone),1.04,(59,51,40,255))
        plane(im,side,tex(stone),.79,(51,45,37,255))
        door(im,front,.30,.28,.38,.72,True)
        window(im,front,.07,.18,.12,.23)
        window(im,side,.22,.25,.36,.27)
        # Stone lintel and corner edging.
        beam(im,qpoint(front,.27,.26),qpoint(front,.71,.26),9)
    elif kind==1:
        plane(im,front,tex(plaster),1.02,(64,46,32,255))
        plane(im,side,tex(wood),.87,(61,44,32,255))
        plane(im,subq(front,0,.78,1,1),tex(stone),.95)
        for u in [0,.24,.49,.75,1]:beam(im,qpoint(front,u,0),qpoint(front,u,.78),10)
        beam(im,qpoint(front,0,.47),qpoint(front,1,.47),8)
        door(im,front,.40,.31,.18,.69)
        window(im,front,.07,.18,.16,.30);window(im,front,.79,.18,.14,.30)
        window(im,side,.25,.22,.42,.32)
        beam(im,qpoint(side,0,.0),qpoint(side,1,.0),9)
        beam(im,qpoint(side,.55,0),qpoint(side,.55,1),9)
    else:
        # Open-sided shed: dark interior, plank back and straw-filled bays.
        plane(im,side,tex(wood),.75,(48,36,26,255))
        plane(im,front,tex(wood),.55,(48,36,26,255))
        opening=subq(front,.13,.10,.88,.97)
        ImageDraw.Draw(im).polygon(opening,fill=(43,36,26,255))
        decor(im,6,qpoint(front,.30,.94),108,77)
        decor(im,5,qpoint(front,.72,.96),100,83)
        for u in [0,.5,1]:
            beam(im,qpoint(front,u,0),qpoint(front,u,1),16)
        beam(im,qpoint(front,0,.05),qpoint(front,1,.05),14)
        beam(im,qpoint(front,0,.10),qpoint(front,.18,.32),10)
        beam(im,qpoint(front,1,.10),qpoint(front,.82,.32),10)
        beam(im,qpoint(side,0,0),qpoint(side,1,0),13)
        beam(im,qpoint(side,1,0),qpoint(side,1,1),13)
    # Gable ridge along the length of the front. Overhangs cast shade.
    r1=up(mix(a,d,.5),rise);r2=up(mix(b,c,.5),rise)
    # Right gable is visible; painted triangular face and timbers.
    gable=[b,c,r2]
    ImageDraw.Draw(im).polygon(gable,fill=(115,94,64,255) if kind!=0 else (127,123,106,255))
    beam(im,b,r2,9);beam(im,c,r2,9);beam(im,b,c,10)
    beam(im,r2,mix(b,c,.5),8)
    # Overhanging roof planes. Main slope uses the original painted material.
    e1=(a[0]-22,a[1]+9);e2=(b[0]+9,b[1]+14)
    f1=(d[0]-12,d[1]-7);f2=(c[0]+22,c[1]-3)
    rr1=(r1[0]-18,r1[1]-5);rr2=(r2[0]+19,r2[1]+5)
    plane(im,[rr1,rr2,f2,f1],roof_material(roof),.78,(50,42,32,255))
    plane(im,[rr1,rr2,e2,e1],roof_material(roof),1.03,(60,45,31,255))
    beam(im,rr1,rr2,9 if kind!=1 else 13)
    beam(im,e1,e2,8 if kind!=1 else 12)
    beam(im,rr2,e2,7)
    # Add shadow just below the eave and braces on the visible side.
    if kind==2:
        beam(im,qpoint(side,0,.16),qpoint(side,.24,.44),8)
    # Exact ground footprint is a separate editable mask.
    mask=Image.new('RGBA',(S,S));ImageDraw.Draw(mask).polygon([A,B,C,D],fill=(255,255,255,255))
    return im,mask
atlas=Image.new('RGBA',(S*3,S));masks=Image.new('RGBA',atlas.size)
for i in range(3):
    im,m=build(i);atlas.alpha_composite(im,(i*S,0));masks.alpha_composite(m,(i*S,0))
atlas.save(OUT/'buildings_extra.png');masks.save(ART/'village_buildings_extra_collision.png')
preview=Image.new('RGB',atlas.size,(53,61,49));preview.paste(atlas,(0,0),atlas);preview.thumbnail((1200,400));preview.save(OUT/'preview.jpg',quality=94)
print('Three distinct building silhouettes and matching footprint masks.')
