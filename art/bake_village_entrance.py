from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter
import numpy as np, random, math
ROOT=Path(__file__).resolve().parents[1]
ART=ROOT/'art/environment'
OUT=ART/'village_entrance'
OUT.mkdir(parents=True,exist_ok=True)
WORK=ROOT/'.godot/entrance_art'
WORK.mkdir(parents=True,exist_ok=True)
rng=np.random.default_rng(13578)
forest=Image.open(ART/'forest_path/forest_ground.webp').convert('RGB')
village=Image.open(ART/'village_a/village_ground_districts.webp').convert('RGB')
W,H=2560,1440
# Hand-painted source terrain crops, tiled by overlapping randomly selected patches
# at native detail; no repeated full map or copied buildings.
def crops(src,boxes):
 return [np.asarray(src.crop(box)).astype(np.float32) for box in boxes]
grass=crops(village,[(10,10,190,110),(410,10,620,115),(910,5,1110,115),(1460,125,1660,260),(430,795,680,935),(920,805,1140,935),(1410,815,1660,935)])
dirt=crops(village,[(680,400,940,550),(620,410,920,545),(1000,405,1230,480)])+crops(forest,[(690,365,1000,480),(720,385,990,505)])
def quilt(patches,side,overlap,seed):
 gen=np.random.default_rng(seed); stride=side-overlap
 patches=[p for p in patches if min(p.shape[:2])>=side]
 canvas=np.zeros((H+side,W+side,3),np.float32);weight=np.zeros((H+side,W+side),np.float32)
 ramp=np.linspace(0,1,overlap,dtype=np.float32);ramp=ramp*ramp*(3-2*ramp)
 for y in range(0,H,stride):
  for x in range(0,W,stride):
   p=patches[gen.integers(len(patches))]
   sy=gen.integers(p.shape[0]-side+1);sx=gen.integers(p.shape[1]-side+1)
   q=p[sy:sy+side,sx:sx+side]
   if gen.random()<.5:q=q[:,::-1]
   win=np.ones((side,side),np.float32)
   if x:win[:,:overlap]*=ramp[None,:]
   if y:win[:overlap,:]*=ramp[:,None]
   if x+side<W:win[:,-overlap:]*=(1-ramp)[None,:]
   if y+side<H:win[-overlap:,:]*=(1-ramp)[:,None]
   canvas[y:y+side,x:x+side]+=q*win[:,:,None];weight[y:y+side,x:x+side]+=win
 return Image.fromarray(np.uint8(np.clip(canvas[:H,:W]/np.maximum(weight[:H,:W,None],1e-6),0,255)))
gr=quilt(grass,96,28,21)
dr=quilt(dirt,100,30,22)
# Draw a gently curving road and two workyards. World coords scaled x2.
road=Image.new('L',(W,H));d=ImageDraw.Draw(road)
def line(pts,width):d.line([(int(x*2),int(y*2)) for x,y in pts],fill=255,width=int(width*2),joint='curve')
line([(-50,425),(100,420),(250,401),(420,381),(540,376),(715,375),(920,365),(1100,352),(1330,350)],112)
line([(725,375),(770,305),(804,250)],70)
line([(880,367),(930,460),(1000,610)],66)
line([(1050,360),(1070,500),(1080,590)],48)
d.ellipse((2*690,2*230,2*925,2*337),fill=255)
d.ellipse((2*870,2*495,2*1180,2*650),fill=255)
road=road.filter(ImageFilter.GaussianBlur(18))
out=Image.composite(dr,gr,road)
# Retain the forest's actual painted trees at the woodland-side edges. Fade
# into the custom village-side terrain before the gate.
f=forest.resize((W,H),Image.Resampling.LANCZOS)
yy,xx=np.mgrid[:H,:W]
mx=np.clip((880-xx)/540,0,1)
my=np.maximum(np.clip((400-yy)/220,0,1),np.clip((yy-1080)/220,0,1))
mask=Image.fromarray(np.uint8(mx*my*255))
out=Image.composite(f,out,mask)
out.save(WORK/'ground.png')
# Original painted timber texture, with hand-shaped pointed posts. Transparent sprite.
# Each short module has a matching collision mask.
S=512
fence=Image.new('RGBA',(S,S))
rr=random.Random(732)
# Foot line y=450 (~.88 of cell), recedes up to y=155; post tops project upward.
# X shifts slightly to convey the top-down oblique view.
for i in range(8):
 x=int(218+i*5);y=int(160+i*41)
 w=68+rr.randrange(-5,6); h=135+rr.randrange(-9,10)
 post=Image.new('RGBA',(S,S));p=ImageDraw.Draw(post)
 poly=[(x-w//2,y),(x-w//2,y-h+22),(x-6,y-h),(x+w//2,y-h+28),(x+w//2,y)]
 p.polygon(poly,fill=(115,82,49,255),outline=(53,39,28,255),width=3)
 p.polygon([(x-w//2+4,y-3),(x-w//2+4,y-h+23),(x-6,y-h+4),(x-6,y-2)],fill=(133,93,55,255))
 p.line([(x+w//2-5,y-h+30),(x+w//2-5,y-3)],fill=(68,48,32,255),width=9)
 for j in range(12):
  gx=x-w//2+8+j*4
  if gx>=x+w//2-5:break
  gy=y-h+32+rr.randint(0,12)
  p.line([(gx,gy),(gx+rr.randrange(-3,4),y-rr.randint(6,22))],fill=rr.choice([(95,65,42,170),(166,118,70,180),(111,75,45,255)]),width=rr.choice([1,2,3]))
 p.line([(x-w//2+8,y-8),(x+w//2-6,y-8)],fill=(58,44,32,230),width=3)
 # Subtle wood texture only within post alpha.
 arr=np.array(post);noise=rng.normal(0,3.0,(S,S,1))
 arr[:,:,:3]=np.uint8(np.clip(arr[:,:,:3].astype(float)+noise,0,255))
 fence.alpha_composite(Image.fromarray(arr))
# Diagonal crossbrace across the receding wall, with iron pin details.
d=ImageDraw.Draw(fence)
d.line([(186,207),(220,421)],fill=(64,44,29,255),width=16)
d.line([(188,205),(222,419)],fill=(124,86,49,255),width=10)
for x,y in [(188,206),(205,312),(222,418)]:
 d.ellipse((x-3,y-3,x+3,y+3),fill=(48,48,45,255))
atlas=Image.new('RGBA',(S*3,S))
atlas.alpha_composite(fence,(0,0))
pillar=Image.new('RGBA',(S,S))
d=ImageDraw.Draw(pillar)
# Gate pier: broad timber with split faces and a stone footing.
d.ellipse((145,391,372,476),fill=(41,38,27,65))
d.polygon([(175,406),(246,380),(334,409),(342,448),(244,463),(170,440)],fill=(95,96,85,255),outline=(50,51,44,255),width=5)
d.polygon([(196,111),(242,53),(289,105),(289,417),(240,438),(196,413)],fill=(113,76,42,255),outline=(54,38,26,255),width=5)
d.polygon([(196,111),(242,53),(240,438),(196,413)],fill=(150,107,60,255))
d.polygon([(242,53),(289,105),(289,417),(240,438)],fill=(86,58,35,255))
for x in range(204,238,7):
 d.line((x,115+rr.randint(0,12),x-rr.randint(0,3),399-rr.randint(0,14)),fill=(107,73,41,255),width=3)
for x in range(249,281,8):
 d.line((x,116,x-3,410),fill=(58,42,29,255),width=3)
for y in [128,350,405]:
 d.polygon([(190,y),(241,y+13),(296,y),(296,y+20),(241,y+31),(190,y+19)],fill=(68,65,58,255),outline=(41,40,34,255),width=3)
 d.line((194,y+4,240,y+17),fill=(129,124,104,255),width=4)
# Cloth flag with restrained red/ochre palette.
d.polygon([(205,172),(268,189),(267,294),(239,281),(209,284)],fill=(117,57,46,255),outline=(73,39,33,255),width=3)
d.line((213,182,215,273),fill=(184,136,77,255),width=4)
d.line((259,195,258,282),fill=(174,116,69,255),width=3)
d.polygon([(232,207),(251,211),(242,231),(243,250),(226,245),(232,228)],fill=(197,151,85,255))
atlas.alpha_composite(pillar,(S,0))
rail=Image.new('RGBA',(S,S))
d=ImageDraw.Draw(rail)
for x in [56,180,304,428]:
 d.polygon([(x-20,410),(x-20,265),(x,244),(x+20,265),(x+20,418)],fill=(115,78,43,255),outline=(53,37,25,255),width=4)
 d.line((x-13,273,x-13,404),fill=(175,124,71,255),width=5)
for y in [290,355]:
 d.polygon([(38,y),(450,y+17),(450,y+37),(38,y+20)],fill=(124,87,47,255),outline=(62,42,26,255),width=4)
 d.line((42,y+4,445,y+20),fill=(177,128,72,255),width=4)
 for x in [56,180,304,428]:
  d.ellipse((x-3,y+10+x//30,x+4,y+17+x//30),fill=(60,54,44,255))
atlas.alpha_composite(rail,(2*S,0))
atlas.save(WORK/'palisade.png')
collision=Image.new('RGBA',(S*3,S));d=ImageDraw.Draw(collision)
d.polygon([(181,150),(253,150),(288,449),(216,449)],fill=(255,255,255,255))
d.polygon([(S+170,404),(S+246,380),(S+334,409),(S+342,448),(S+244,463),(S+170,440)],fill=(255,255,255,255))
d.polygon([(2*S+35,395),(2*S+451,409),(2*S+451,433),(2*S+35,419)],fill=(255,255,255,255))
collision.save(OUT/'palisade_collision.png')
print('Entrance art baked:',out.size,atlas.size)
