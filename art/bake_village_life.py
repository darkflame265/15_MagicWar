from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageChops
import math,random
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'.godot/life_art';OUT.mkdir(parents=True,exist_ok=True)
SOURCE=ROOT/'art/environment/village_a/life_portraits.png'
src=Image.open(SOURCE).convert('RGBA')
rears=Image.open(SOURCE.with_name('life_rears.png')).convert('RGBA')
S=192
# Source portraits are separately extracted original character illustrations.
# The animation is a first-pass cutout adaptation with consistent foot anchors.
def erase(a,poly):
 m=Image.new('L',a.size);ImageDraw.Draw(m).polygon(poly,fill=255)
 a.putalpha(ImageChops.multiply(a.getchannel('A'),ImageChops.invert(m)))
def arm(a,poly,pivot,angle):
 m=Image.new('L',a.size);ImageDraw.Draw(m).polygon(poly,fill=255)
 part=a.copy();part.putalpha(ImageChops.multiply(a.getchannel('A'),m))
 erase(a,poly)
 a.alpha_composite(part.rotate(angle,resample=Image.Resampling.BICUBIC,center=pivot))
 return a
def body(row,col):
 if col in (3,4,5):
  a=rears.crop(((col-3)*48,row*52,(col-2)*48,(row+1)*52))
  a=a.crop(a.getbbox())
  a=a.resize((round(a.width*144/a.height),144),Image.Resampling.LANCZOS)
  q=Image.new('RGBA',(S,S));q.alpha_composite(a,((S-a.width)//2,16))
  return q
 a=src.crop((row*S,0,(row+1)*S,S))
 # Basket and bucket are independent render objects. Retain hands, skirt and feet.
 if row in (2,3):
  erase(a,[(54,104),(66,104),(70,113),(84,113),(90,108),(95,117),(94,139),(89,148),(64,149),(54,141)])
  # A short patch of matching skirt covers the old inner basket edge.
  patch=a.crop((97,114,109,139))
  a.alpha_composite(patch,(86,114))
 if col in (1,2):
  q=a.copy()
  for x0,x1,sgn in [(65,95,1),(95,128,-1)]:
   box=(x0,145,x1,160);foot=a.crop(box);q.paste((0,0,0,0),box)
   dy=3*sgn*(1 if col==1 else -1)
   q.alpha_composite(foot,(x0+sgn,145+dy))
  a=q
 if col==6 and row==0:
  q=Image.new('RGBA',(S,S))
  q.alpha_composite(a.crop((0,0,S,113)),(0,16))
  # Bent knees extend forward from the lowered seated torso.
  legs=a.crop((59,108,126,160)).resize((77,37),Image.Resampling.LANCZOS)
  q.alpha_composite(legs,(61,124))
  a=q
 if col in (7,8,9) and row in (2,3):
  # The free forward forearm reaches toward the counter / well.
  a=arm(a,[(120,91),(126,91),(133,102),(133,113),(126,116),(120,105)],(122,91),[18,75,40][col-7])
 return a
atlas=Image.new('RGBA',(10*S,4*S))
for r in range(4):
 for c in range(10):atlas.alpha_composite(body(r,c),(c*S,r*S))
atlas.save(OUT/'residents.png')
# Independently drawn wood objects, sized for the existing world-space sprites.
def wood(im,poly,fill):
 d=ImageDraw.Draw(im);d.polygon(poly,fill=fill,outline=(61,42,28,255),width=3)
def bench():
 im=Image.new('RGBA',(256,128));d=ImageDraw.Draw(im)
 for x in [36,199]:
  wood(im,[(x,72),(x+15,76),(x+15,112),(x,108)],(104,72,41,255))
  wood(im,[(x+3,18),(x+16,18),(x+16,83),(x+3,83)],(110,77,45,255))
 for y in [21,40]:
  wood(im,[(24,y),(211,y),(226,y+12),(39,y+12)],(150,105,61,255))
  d.line((29,y+2,208,y+2),fill=(200,153,93,255),width=3)
 wood(im,[(24,66),(210,66),(235,86),(49,86)],(157,112,66,255))
 wood(im,[(49,86),(235,86),(235,98),(49,98)],(102,70,40,255))
 d.line((50,88,233,88),fill=(182,129,74,255),width=2)
 for i in range(14):
  y=68+i%3*5;x=35+i*12;d.line((x,y,x+25,y+1),fill=(119,83,48,255),width=1)
 return im
def bucket(full):
 im=Image.new('RGBA',(96,96));d=ImageDraw.Draw(im)
 d.ellipse((18,12,78,44),fill=(107,73,42,255),outline=(50,39,28,255),width=3)
 d.polygon([(19,29),(28,77),(47,83),(69,76),(77,29)],fill=(146,98,51,255),outline=(61,43,29,255),width=3)
 for x in range(28,75,9):d.line((x,38,48+(x-48)*.76,76),fill=(91,61,36,255),width=3)
 d.ellipse((19,15,77,44),fill=(53,42,32,255),outline=(163,117,65,255),width=4)
 if full:
  d.ellipse((25,23,71,38),fill=(87,146,151,255));d.line((32,28,59,26),fill=(173,217,208,255),width=2)
 for y in [50,68]:d.arc((23,y-10,73,y+10),0,180,fill=(78,78,70,255),width=5)
 d.arc((20,2,77,52),180,360,fill=(121,125,115,255),width=4)
 return im
def basket():
 im=Image.new('RGBA',(96,96));d=ImageDraw.Draw(im)
 d.ellipse((12,28,84,83),fill=(151,108,57,255),outline=(78,52,29,255),width=3)
 d.ellipse((12,27,84,51),fill=(82,57,34,255),outline=(191,149,78,255),width=4)
 for x in range(18,82,7):d.line((x,48,48+(x-48)*.7,78),fill=(207,157,83,255),width=2)
 for y in range(51,80,7):d.arc((13,y-8,83,y+7),0,180,fill=(87,56,32,255),width=2)
 d.arc((19,5,77,62),180,360,fill=(172,121,58,255),width=7);d.arc((20,5,76,61),180,360,fill=(213,167,95,255),width=2)
 return im
bench().save(OUT/'bench.png');bucket(False).save(OUT/'bucket_empty.png');bucket(True).save(OUT/'bucket_full.png');basket().save(OUT/'basket.png')
print('Resident atlas and props baked:',atlas.size)

# Preserve the merchant's existing painted body; only animate the far forearm.
merchant=Image.open(ROOT/'art/environment/forest_path/travelers.webp').convert('RGBA')
gestures=Image.new('RGBA',(192*3,192*2))
for back in range(2):
 for c,angle in enumerate([0,67,35]):
  a=merchant.crop((128*back,0,128*(back+1),128))
  if angle:
   if back:
    a=arm(a,[(77,72),(84,70),(91,76),(91,87),(85,92),(78,87)],(80,73),angle)
   else:
    a=arm(a,[(81,65),(87,64),(91,70),(91,79),(86,82),(81,77)],(83,66),angle)
  a=a.resize((192,192),Image.Resampling.LANCZOS)
  gestures.alpha_composite(a,(c*192,back*192))
gestures.save(OUT/'merchant_gesture.png')
