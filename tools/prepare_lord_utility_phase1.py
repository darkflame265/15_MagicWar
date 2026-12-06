from pathlib import Path
from zipfile import ZipFile
from PIL import Image, ImageFilter, ImageChops
import io, hashlib, sys
sys.path.insert(0,str(Path('art').resolve()))
from convert_atlas_to_webp import convert
source=Path.home()/'Downloads'/'MagicWarInbox'/'MagicWar_BossAnimation_Partial.zip'
with ZipFile(source) as z:
    raw=z.read('lord_utility_phase1_candidate.png')
im=Image.open(io.BytesIO(raw)).convert('RGBA')
assert im.size==(1402,1122)
w,h=im.size
# Last three source recovery poses plus neutral; skip duplicate final idle.
order=list(range(13))+[14,15,16,17]
out=Image.new('RGBA',(1920,1536))
for i,k in enumerate(order):
    x,y=k%5,k//5
    cell=im.crop((x*w//5,y*h//4,(x+1)*w//5,(y+1)*h//4))
    a=cell.getchannel('A')
    core=a.point(lambda v:255 if v>=218 else 0)
    box=core.getbbox()
    assert box and core.histogram()[255]>1000
    support=core.filter(ImageFilter.MaxFilter(3))
    cleaned=ImageChops.multiply(a.point(lambda v:0 if v<=205 else min(255,round((v-205)*255/44))),support)
    cell.putalpha(cleaned)
    scale=306/(h/4)
    cell=cell.resize((round(cell.width*scale),round(cell.height*scale)),Image.Resampling.LANCZOS)
    frame=Image.new('RGBA',(384,384))
    frame.alpha_composite(cell,(round(192-(box[0]+box[2])*scale/2),round(320-box[3]*scale)))
    bounds=frame.getchannel('A').getbbox()
    assert bounds and bounds[0]>0 and bounds[1]>0 and bounds[2]<384 and bounds[3]<384
    out.paste(frame,(i%5*384,i//5*384))
    print(i,k,bounds)
archive=Path('.design/ai_art/sources');archive.mkdir(parents=True,exist_ok=True)
original=archive/(hashlib.sha256(raw).hexdigest()+'.png')
if not original.exists(): original.write_bytes(raw)
aligned=Path('.design/lord_utility_phase1_aligned.png')
dest=Path('art/units/bosses/animation/lord_utility_phase1.webp')
assert not dest.exists()
out.save(aligned)
convert(aligned,dest)
print('SHA256',hashlib.sha256(dest.read_bytes()).hexdigest())
