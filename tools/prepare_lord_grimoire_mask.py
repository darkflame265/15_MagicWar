from pathlib import Path
from PIL import Image
root=Path(__file__).resolve().parents[1]
p=root/'art/units/bosses/animation'
im=Image.open(p/'lord_grimoire.webp').convert('RGBA')
assert im.size==(1024,1024)
out=Image.new('RGBA',im.size)
# Soft luminance/chroma mask: bright parchment, not burgundy leather or gold trim.
for i in range(16):
 if i in (0,1,15): continue
 x,y=i%4*256,i//4*256
 c=im.crop((x,y,x+256,y+256))
 data=[]
 for j,(r,g,b,a) in enumerate(c.getdata()):
  xx,yy=j%256,j//256
  # Open pages sit above the lower spine and within the central book silhouette.
  l=min(r,g,b)
  v=max(0,min(1,(l-135)/65))*max(0,min(1,(b/max(r,1)-.55)/.23))
  edge=min(1,max(0,(xx-28)/12),max(0,(228-xx)/12),max(0,(190-yy)/12))
  data.append((255,255,255,round(a*v*edge)))
 mask=Image.new('RGBA',(256,256));mask.putdata(data)
 out.paste(mask,(x,y))
dest=p/'lord_grimoire_page_mask.webp'
assert not dest.exists()
out.save(dest,lossless=True,exact=True,method=6)
assert Image.open(dest).convert('RGBA').tobytes()==out.tobytes()
print(dest, dest.stat().st_size)
