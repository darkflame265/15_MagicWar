from pathlib import Path
from PIL import Image
import numpy as np, zipfile, io, hashlib
root=Path.cwd()
inbox=Path.home()/'Downloads'/'MagicWarInbox'
spec=dict(aimed=2914631,convergence=3081517,ring=2506577,beam=2677492,sanctuary=2462841,blades=2963960,cross=2773331,walls=2408665)
archive=root/'.design/ai_art/sources'
archive.mkdir(parents=True,exist_ok=True)
dest=inbox/'MagicWar_Grimoire_Aura_Aligned.zip'
with zipfile.ZipFile(dest,'w',zipfile.ZIP_DEFLATED) as z:
 for name,length in spec.items():
  matches=[p for p in inbox.glob('*.png') if p.stat().st_size==length]
  assert len(matches)==1,(name,matches)
  raw=matches[0].read_bytes()
  original=archive/(hashlib.sha256(raw).hexdigest()+'.png')
  if not original.exists(): original.write_bytes(raw)
  im=Image.open(io.BytesIO(raw)).convert('RGBA')
  assert im.size==(1448,1086)
  out=Image.new('RGBA',(1536,1152))
  for i in range(12):
   x,y=i%4,i//4
   c=im.crop((x*362,y*362,(x+1)*362,(y+1)*362))
   a=np.asarray(c.getchannel('A')).astype(float)
   yy,xx=np.mgrid[:362,:362]
   edge=np.minimum.reduce([xx,yy,361-xx,361-yy])
   # Suppress faint background and fade cut edges without altering book colors.
   floor=35 if name=='cross' else 10
   a=np.clip((a-floor)*255/(253-floor),0,255)*np.clip((edge-2)/16,0,1)
   c.putalpha(Image.fromarray(a.astype('uint8')))
   c=c.resize((360,360),Image.Resampling.LANCZOS)
   out.paste(c,(x*384+12,y*384+12))
  b=io.BytesIO();out.save(b,format='PNG')
  z.writestr('lord_grimoire_aura_'+name+'.png',b.getvalue())
  print(name, '12 frames',flush=True)
print(dest)
