from pathlib import Path
from PIL import Image,ImageDraw,ImageFilter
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
# Hand-reviewed interior cloth regions, in 192px cell coordinates.
# Avoid color-only segmentation: skin, wood and cloth have overlapping hues.
def cloth_region(job,column):
 back=3<=column<6 or 9<=column<12
 if job in (0,3):
  # Left side of the cloak; clear of both hands and the staff.
  return [(62,94),(83,91),(86,121),(75,140),(57,136),(54,118)] if back else [(58,97),(72,91),(79,98),(67,111),(61,132),(53,137),(51,123)]
 if job==1:
  if back:
   return [(76,79),(96,80),(104,91),(98,101),(77,100),(70,91)]
  # Lower tunic, away from the forearms in the actual axe frames.
  if column in (7,14):
   return [(62,113),(78,113),(80,123),(71,127),(62,122)]
  return [(73,113),(89,113),(93,123),(81,128),(73,125)]
 # Stablehand: sleeve/shoulder cloth only; no face, hands, bag or tools.
 if back:
  return [(78,85),(99,85),(106,96),(101,105),(83,101),(76,94)]
 if column==14:
  return []  # bent work pose has no reliably isolated patch here
 return [(62,88),(73,84),(81,91),(77,102),(65,105),(61,99)]

def cloth_mask(im,job,column):
 region=cloth_region(job,column)
 mask=Image.new('L',(S,S))
 if region:
  ImageDraw.Draw(mask).polygon(region,fill=255)
 hard=np.asarray(mask,dtype=np.float32)/255
 soft=np.asarray(mask.filter(ImageFilter.GaussianBlur(2)),dtype=np.float32)/255
 rgb=np.asarray(im,dtype=np.float32)[:,:,:3]
 r,g,b=rgb.transpose(2,0,1)
 # Extra conservative gate: leave bright skin, metal and neutral pixels untouched.
 warm=np.clip((r-b-12)/22,0,1)*np.clip((g-b-4)/14,0,1)
 dark=np.clip((150-r)/36,0,1)
 return np.minimum(hard,soft)*warm*dark*(np.asarray(im)[:,:,3]/255)

def variant(im,job,column):
 arr=np.asarray(im,dtype=np.float32).copy()
 rgb=arr[:,:,:3]
 mask=cloth_mask(im,job,column)
 # Mild chromatic shifts, not multiplicative darkening. Preserve luminance.
 delta=np.array([[18,-4,-9],[-4,3,9],[10,5,-8],[-10,6,8]][job],dtype=np.float32)
 weights=np.array([.2126,.7152,.0722],dtype=np.float32)
 delta-=delta@weights
 shift=mask[:,:,None]*delta
 # Prevent gamut clipping from changing luminance.
 scale=np.minimum(1.0,np.min(np.where(shift>0,(255-rgb)/np.maximum(shift,1e-6),np.where(shift<0,rgb/np.maximum(-shift,1e-6),1.0)),axis=2))
 arr[:,:,:3]=np.rint(np.clip(rgb+shift*scale[:,:,None],0,255))
 return Image.fromarray(arr.astype(np.uint8),'RGBA')

# Legacy palette atlas: only gatekeeper and shepherd rows are used at runtime.
# Masons and stablehands use the independent entrance_professions.webp asset.
atlas=Image.new('RGBA',(15*S,4*S))
for job in range(4):
 for back in range(2):
  for phase in range(3):
   if job==1:
    im=get(W,phase,2+back,160)
   else:
    kind=0 if job==2 else 2
    im=get(T,kind*2+back,phase,128)
   atlas.alpha_composite(variant(im,job,back*3+phase),((back*3+phase)*S,job*S))
   attack_row=[5,1,3,5][job]
   im=get(A,back*3+phase,attack_row,192)
   atlas.alpha_composite(variant(im,job,6+back*3+phase),((6+back*3+phase)*S,job*S))
 for phase in range(3):
  im=get(W,phase,1 if job==1 else 4,160) if job in (1,2) else get(T,4,phase,128)
  atlas.alpha_composite(variant(im,job,12+phase),((12+phase)*S,job*S))
work=ROOT/'.godot/entrance_art';work.mkdir(parents=True,exist_ok=True)
atlas.save(work/'civilian_variants.png')
prev=Image.new('RGB',atlas.size,(51,54,56));prev.paste(atlas,(0,0),atlas);prev.thumbnail((1440,720));prev.save(work/'civilian_variants.jpg',quality=92)
print('4 profession variants, 60 cells including work, movement and combat.')
