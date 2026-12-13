from pathlib import Path
import numpy as np
from PIL import Image
root=Path(__file__).resolve().parents[1]/"art/environment/shared"
src=Image.open(root/"exchange_door.webp").convert("RGBA")
# Interior only: never deform the gold frame, flags, stone or base.
x0,y0,x1,y1=22,43,74,130
w,h=x1-x0,y1-y0
N=120; COLS=10; PAD=2
atlas=Image.new("RGBA",(COLS*(w+4),(N//COLS)*(h+4)))
a=np.asarray(src,dtype=np.float32)/255
yy,xx=np.mgrid[y0:y1,x0:x1].astype(np.float32)
cx,cy=48.,86.;rx,ry=20.,39.
u=(xx-cx)/rx; v=(yy-cy)/ry
r=np.sqrt(u*u+v*v); theta=np.arctan2(v,u)
mask=np.clip((.94-r)/.22,0,1)
mask=mask*mask*(3-2*mask)
for i in range(N):
 t=2*np.pi*i/N
 # Rotate normalized interior and add radial twist; continuous cyclic motion.
 ang=theta-t+1.7*(1-r)
 sx=np.clip(cx+rx*r*np.cos(ang),0,src.width-1)
 sy=np.clip(cy+ry*r*np.sin(ang),0,src.height-1)
 ix=sx.astype(int);iy=sy.astype(int)
 jx=np.minimum(ix+1,src.width-1);jy=np.minimum(iy+1,src.height-1)
 fx=(sx-ix)[...,None];fy=(sy-iy)[...,None]
 p=(a[iy,ix]*(1-fx)+a[iy,jx]*fx)*(1-fy)+(a[jy,ix]*(1-fx)+a[jy,jx]*fx)*fy
 # Two curved inward traveling bands, subtle and localized to the aperture.
 stream=(.5+.5*np.cos(3*theta+13*r+2*t))**6
 light=stream*(.20+.12*np.sin(np.pi*np.clip(r,0,1)))*mask
 rgb=np.clip(p[:,:,:3]*(1-light[...,None])+np.array([.66,.34,.97])*light[...,None],0,1)
 # Keep center dark: depth, not a solid purple glow.
 rgb*= (.79+.21*np.clip(r,0,1))[...,None]
 rgba=np.concatenate([rgb,(mask*p[:,:,3])[...,None]],axis=2)
 frame=Image.fromarray(np.uint8(np.clip(rgba,0,1)*255+.5),"RGBA")
 atlas.alpha_composite(frame,((i%COLS)*(w+4)+PAD,(i//COLS)*(h+4)+PAD))
out=root/"exchange_door_vortex.png"
atlas.save(out,optimize=True)
print(out.name,atlas.size,out.stat().st_size)
