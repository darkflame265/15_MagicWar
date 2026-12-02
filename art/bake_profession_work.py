from pathlib import Path
from PIL import Image, ImageDraw, ImageChops
import math, random
ROOT=Path(__file__).resolve().parents[1]
src=Image.open(ROOT/'art/environment/village_entrance/entrance_professions.webp').convert('RGBA')
OUT=ROOT/'.godot/profession_work'
OUT.mkdir(parents=True,exist_ok=True)
W,H=256,192
def tile(row,col):
    im=Image.new('RGBA',(W,H))
    im.alpha_composite(src.crop((col*192,row*192,(col+1)*192,(row+1)*192)),(0,0))
    return im
def erase(im,poly):
    mask=Image.new('L',im.size)
    ImageDraw.Draw(mask).polygon(poly,fill=255)
    im.putalpha(ImageChops.multiply(im.getchannel('A'),ImageChops.invert(mask)))
    return im
def shaft(d,a,b,width=5):
    d.line([a,b],fill=(46,32,23,255),width=width+3)
    d.line([a,b],fill=(133,92,52,255),width=width)
    d.line([(a[0],a[1]-1),(b[0],b[1]-1)],fill=(191,143,83,255),width=2)
def hammer(row,phase):
    # Use the original painted hammer for every phase, so its length,
    # material and hand grip cannot pop between frames. The two smiths'
    # individual downstroke contact pixels determine their world positions.
    return tile(row,[12,13,14,0][phase])
def stable_body(row,phase):
    if row==2:
        im=tile(row,[0,13,14,0][phase])
        # Move the original painted forearm from the sleeve pivot; do not
        # deform the hat, face, basket, legs or torso.
        poly=[(88,109),(105,109),(111,126),(106,136),(91,135),(86,126)]
        mask=Image.new('L',im.size);ImageDraw.Draw(mask).polygon(poly,fill=255)
        arm=im.copy();arm.putalpha(ImageChops.multiply(im.getchannel('A'),mask))
        erase(im,poly)
        arm=arm.rotate([48,76,100,52][phase],resample=Image.Resampling.BICUBIC,center=(97,110))
        im.alpha_composite(arm)
        return im
    # B's old broom shares a few pixels with the near boot. Reconstruct the
    # obscured boot from the same character, then remove the wooden shaft.
    im=tile(row,0)
    boot=im.crop((73,126,89,161))
    erase(im,[(112,79),(128,79),(126,112),(116,112),(112,104)])
    erase(im,[(103,120),(117,120),(119,163),(83,163),(84,145),(96,132)])
    im.alpha_composite(boot.transpose(Image.Transpose.FLIP_LEFT_RIGHT),(91,126))
    # A small upper-body lean while the feet stay planted.
    lean=[0,3,7,1][phase]
    if lean:
        torso=im.crop((0,0,W,126))
        im.paste((0,0,0,0),(0,0,W,126))
        im.alpha_composite(torso,(lean,0))
    return im
def straw(d,center,seed,rx,ry):
    r=random.Random(seed)
    x,y=center
    palette=[(145,101,46,255),(183,137,61,255),(216,171,78,255),(237,197,108,255),(112,76,36,255)]
    for k in range(90):
        u=r.uniform(-1,1);v=r.uniform(-1,1)
        if u*u+v*v>1:continue
        a=(x+u*rx,y+v*ry)
        b=(a[0]+r.uniform(6,19),a[1]+r.uniform(-7,4))
        d.line([a,b],fill=r.choice(palette),width=r.choice([1,2,2,3]))
def fork(d,grip,tip):
    gx,gy=grip;tx,ty=tip
    vx,vy=tx-gx,ty-gy
    length=math.hypot(vx,vy);ux,uy=vx/length,vy/length
    nx,ny=-uy,ux
    start=(gx-ux*29,gy-uy*29)
    base=(tx-ux*17,ty-uy*17)
    shaft(d,start,base,5)
    # Three curved steel tines; the ferrule and fork are a tool, not an attack arc.
    d.line([(base[0]-nx*9,base[1]-ny*9),(base[0]+nx*9,base[1]+ny*9)],fill=(48,48,43,255),width=6)
    for n in [-9,0,9]:
        a=(base[0]+nx*n,base[1]+ny*n)
        b=(tx+nx*n,ty+ny*n)
        c=(b[0]+nx*.6,b[1]-3)
        d.line([a,b,c],fill=(44,46,45,255),width=5)
        d.line([(a[0],a[1]-1),(b[0],b[1]-1),c],fill=(158,166,162,255),width=2)
    d.line([base,(base[0]+ux*8,base[1]+uy*8)],fill=(188,187,168,255),width=4)
def stable(row,phase):
    im=stable_body(row,phase)
    # A scoop, a low lift, a forward deposit, and the return stroke.
    grips=[(108,117),(114,112),(114,112),(108,117)] if row==2 else [(107,115),(110,115),(114,115),(108,115)]
    tips=[(187,161),(170,133),(199,144),(190,158)]
    grip=grips[phase];tip=tips[phase]
    layer=Image.new('RGBA',im.size);d=ImageDraw.Draw(layer)
    # Straw moves visibly with the fork during the lift, and is laid down
    # at the right of its starting point. Keep the amount small.
    straw(d,[(180,165),(164,137),(195,150),(200,166)][phase],42+row,19,8)
    fork(d,grip,tip)
    im.alpha_composite(layer)
    # Recover real hand pixels instead of painting a new skin color.
    # The fingers overlap the shaft at the grip.
    hand=tile(row,0).crop((90,111,105,127) if row==2 else (99,108,114,123))
    im.alpha_composite(hand,(int(grip[0]-7),int(grip[1]-7)))
    return im
atlas=Image.new('RGBA',(W*4,H*4))
for r in range(4):
    for c in range(4):
        im=hammer(r,c) if r<2 else stable(r,c)
        atlas.alpha_composite(im,(c*W,r*H))
atlas.save(OUT/'profession_work.png')
preview=Image.new('RGB',atlas.size,(54,58,54));preview.paste(atlas,(0,0),atlas)
preview.save(OUT/'preview.jpg',quality=94)
print('16 dedicated work frames:',atlas.size)

# Loose straw stays on the ground even after the worker is interrupted.
straw_ground=Image.new('RGBA',(192,80))
d=ImageDraw.Draw(straw_ground)
for cx,cy,seed,rx,ry in [(63,42,420,37,14),(114,43,421,30,12)]:
    straw(d,(cx,cy),seed,rx,ry)
straw_ground.save(OUT/'straw_ground.png')

# Stablehand B keeps the same long-handled tool when walking or fleeing.
# Preserve the original walking poses and replace the old broom head only.
travel=Image.new('RGBA',(192*6,192))
head_regions=[
    [(96,126),(107,126),(115,161),(81,161),(84,146)],
    [(99,125),(110,125),(120,161),(89,161),(91,146)],
    [(91,125),(104,125),(109,161),(77,161),(79,146)],
    [(114,125),(125,125),(134,161),(105,161),(107,145)],
    [(111,125),(121,125),(131,161),(102,161),(104,145)],
    [(117,125),(128,125),(137,161),(108,161),(110,145)],
]
for c,poly in enumerate(head_regions):
    im=tile(3,c)
    # Leave the wooden handle and hand; the replacement fits the old tool's footprint.
    x=int((poly[0][0]+poly[1][0])/2)
    erase(im,poly)
    d=ImageDraw.Draw(im)
    bottom=x-7 if c<3 else x+1
    d.line([(x,124),(bottom,140)],fill=(67,60,46,255),width=8)
    d.line([(x-1,125),(bottom-1,139)],fill=(167,171,158,255),width=3)
    d.line([(bottom-10,140),(bottom+10,140)],fill=(51,54,51,255),width=6)
    for dx in [-9,0,9]:
        d.line([(bottom+dx,140),(bottom+dx-2,157),(bottom+dx,159)],fill=(46,48,46,255),width=5)
        d.line([(bottom+dx,141),(bottom+dx-2,156)],fill=(161,172,165,255),width=2)
    travel.alpha_composite(im.crop((0,0,192,192)),(c*192,0))
travel.save(OUT/'stablehand_b_travel.png')
