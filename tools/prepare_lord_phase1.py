from pathlib import Path
from PIL import Image
import hashlib
from collections import deque
import sys
sys.path.insert(0,str(Path('art').resolve()))
from convert_atlas_to_webp import convert
inbox=Path.home()/'Downloads'/'MagicWarInbox'
src=max(inbox.glob('*.png'),key=lambda p:p.stat().st_mtime)
assert src.stat().st_size==3649664
im=Image.open(src).convert('RGBA')
assert im.size==(1254,1254)
out=Image.new('RGBA',(1536,1536))
for i in range(16):
    x,y=i%4,i//4
    cell=im.crop((x*1254//4,y*1254//4,(x+1)*1254//4,(y+1)*1254//4))
    w,h=cell.size
    alpha=cell.getchannel('A')
    mask=alpha.point(lambda a:255 if a>=185 else 0)
    # Keep the largest opaque connected subject, with adjacent antialiased edge.
    data=bytearray(mask.tobytes()); best=[]
    for k in range(w*h):
        if not data[k]: continue
        data[k]=0; q=[k]
        for j in q:
            xx,yy=j%w,j//w
            for n in (j-1 if xx else -1,j+1 if xx<w-1 else -1,j-w if yy else -1,j+w if yy<h-1 else -1):
                if n>=0 and data[n]: data[n]=0; q.append(n)
        if len(q)>len(best): best=q
    from PIL import ImageFilter, ImageChops
    core=bytearray(w*h)
    for k in best: core[k]=255
    support=Image.frombytes('L',(w,h),bytes(core)).filter(ImageFilter.MaxFilter(3))
    cleaned=alpha.point(lambda a:0 if a<=135 else min(255,round((a-135)*255/115)))
    cleaned=ImageChops.multiply(cleaned,support)
    cell.putalpha(cleaned)
    box=mask.getbbox()
    assert box and len(best)>10000
    # Use one common scale, align the foot baseline to the legacy atlas.
    scale=1.02
    cell=cell.resize((round(w*scale),round(h*scale)),Image.Resampling.LANCZOS)
    dx=round(192-(box[0]+box[2])*0.5*scale)
    dy=round(320-box[3]*scale)
    frame=Image.new('RGBA',(384,384))
    frame.alpha_composite(cell,(dx,dy))
    assert frame.getchannel('A').getbbox()
    out.paste(frame,(x*384,y*384))
    print(i,frame.getchannel('A').getbbox())
dest=Path('art/units/bosses/animation/lord_phase1.webp')
assert not dest.exists() or hashlib.sha256(dest.read_bytes()).hexdigest()=='f7855f78802844ee2d81b6d7203ede04bcdde06ae99295c03c9ab9ac203bc078', 'Existing asset; refusing overwrite'
dest.parent.mkdir(parents=True,exist_ok=True)
archive=Path('.design/ai_art/sources'); archive.mkdir(parents=True,exist_ok=True)
raw=src.read_bytes(); original=archive/(hashlib.sha256(raw).hexdigest()+'.png')
if not original.exists(): original.write_bytes(raw)
aligned=Path('.design/lord_phase1_aligned.png')

out.save(aligned)
convert(aligned,dest)
print('SHA256',hashlib.sha256(dest.read_bytes()).hexdigest())
