from pathlib import Path
from PIL import Image,ImageDraw
import numpy as np
ROOT=Path(__file__).resolve().parents[1]
ART=ROOT/'art/environment/forest_path'
W=Image.open(ART/'forest_work.webp').convert('RGBA')
T=Image.open(ART/'travelers.webp').convert('RGBA')
A=Image.open(ART/'civilian_attack.webp').convert('RGBA')
S=192
def get(src,x,y,cell):
 im=src.crop((x*cell,y*cell,(x+1)*cell,(y+1)*cell))
 im=im.resize((S,S),Image.Resampling.LANCZOS)
 if cell==160:
  out=Image.new('RGBA',(S,S));out.alpha_composite(im,(0,-7));return out
 return im
def variant(im,job):
 arr=np.asarray(im,dtype=np.float32).copy()
 rgb=arr[:,:,:3];r,g,b=rgb.transpose(2,0,1)
 yy,xx=np.mgrid[:S,:S]
 # Color the cloth without changing the original shading, face, hands or steel.
 # Guide cloak is olive, mason tunic red, stable hand shirt ochre.
 if job in (0,3):
  mask=np.clip((g-b-5)/17,0,1)*np.clip((g-r+36)/32,0,1)*np.clip((144-xx)/20,0,1)
  factor=np.array([1.30,.68,.65]) if job==0 else np.array([.68,1.16,1.09])
 elif job==1:
  mask=np.clip((r-g-12)/23,0,1)*np.clip((g-b+8)/30,0,1)
  factor=np.array([.78,.99,1.23])
 else:
  mask=np.clip((r-b-19)/25,0,1)*np.clip((g-b-9)/20,0,1)
  factor=np.array([.79,1.02,1.18])
 # Stay on garment body and sleeves; leave head and boots alone.
 mask*=np.clip((yy-49)/20,0,1)*np.clip((166-yy)/19,0,1)
 mask*=np.clip((r+g+b)/140,0,1)
 rgb*=1+mask[:,:,None]*(factor-1)
 arr[:,:,:3]=np.clip(rgb,0,255)
 return Image.fromarray(arr.astype(np.uint8),'RGBA')
atlas=Image.new('RGBA',(15*S,4*S))
for job in range(4):
 for back in range(2):
  for phase in range(3):
   if job==1:
    im=get(W,phase,2+back,160)
   else:
    kind=0 if job==2 else 2
    im=get(T,kind*2+back,phase,128)
   atlas.alpha_composite(variant(im,job),((back*3+phase)*S,job*S))
   attack_row=[5,1,3,5][job]
   im=get(A,back*3+phase,attack_row,192)
   atlas.alpha_composite(variant(im,job),((6+back*3+phase)*S,job*S))
 for phase in range(3):
  im=get(W,phase,1 if job==1 else 4,160) if job in (1,2) else get(T,4,phase,128)
  atlas.alpha_composite(variant(im,job),((12+phase)*S,job*S))
work=ROOT/'.godot/entrance_art';work.mkdir(parents=True,exist_ok=True)
atlas.save(work/'civilian_variants.png')
prev=Image.new('RGB',atlas.size,(51,54,56));prev.paste(atlas,(0,0),atlas);prev.thumbnail((1440,720));prev.save(work/'civilian_variants.jpg',quality=92)
print('4 profession variants, 60 cells including work, movement and combat.')
