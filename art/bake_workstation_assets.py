from pathlib import Path
from PIL import Image, ImageDraw
import numpy as np, wave
ROOT=Path(__file__).resolve().parents[1]
out=ROOT/'.godot/workstation_art'
out.mkdir(parents=True,exist_ok=True)
assets=ROOT/'art/environment/village_entrance'
# Reuse the painted hay texture and silhouette as an independent loose pile.
# This is a derived object, not an enlarged replacement for the source painting.
p=Image.open(ROOT/'art/environment/village_a/village_props.webp').convert('RGBA').crop((512,256,768,512))
a=p.getchannel('A')
box=a.point(lambda x:255 if x>45 else 0).getbbox()
p=p.crop(box)
p.resize((192,76),Image.Resampling.LANCZOS).save(out/'hay_work_pile.png')
p.resize((96,54),Image.Resampling.LANCZOS).save(out/'hay_work_bundle.png')
# A small heated iron blank, separate from the anvil and the worker.
im=Image.new('RGBA',(96,48))
d=ImageDraw.Draw(im)
d.polygon([(8,25),(68,10),(89,21),(30,37)],fill=(111,65,39,255))
d.polygon([(8,25),(30,37),(30,43),(8,31)],fill=(73,43,30,255))
d.polygon([(30,37),(89,21),(89,27),(30,43)],fill=(143,70,34,255))
d.polygon([(13,24),(67,13),(82,21),(29,33)],fill=(191,107,47,255))
d.line((17,24,66,14,78,21),fill=(243,161,78,255),width=3)
im.save(out/'iron_blank.png')
# Short original synthesized material contact sounds; no external audio needed.
audio=ROOT/'art/audio/work'
audio.mkdir(parents=True,exist_ok=True)
sr=22050
rng=np.random.default_rng(983)
for name,dur in [('anvil',.24),('hay',.21),('wood',.18)]:
 t=np.arange(int(sr*dur))/sr
 noise=rng.normal(0,1,len(t))
 if name=='anvil':
  y=sum(g*np.sin(2*np.pi*f*t)*np.exp(-t*d) for f,g,d in [(740,.25,24),(1317,.22,18),(2191,.13,26),(3203,.07,38)])+.14*noise*np.exp(-t*100)
 elif name=='wood':
  y=.42*np.sin(2*np.pi*170*t)*np.exp(-t*35)+.20*noise*np.exp(-t*65)
 else:
  y=.30*np.concatenate(([0],np.diff(noise)))*np.exp(-t*20)*(1-np.exp(-t*110))
 y*=np.minimum(1,t/.002)*np.minimum(1,(dur-t)/.025)
 pcm=np.int16(np.clip(y,-1,1)*22000)
 with wave.open(str(audio/(name+'.wav')),'wb') as f:
  f.setnchannels(1);f.setsampwidth(2);f.setframerate(sr);f.writeframes(pcm.tobytes())
print('Independent painted hay pile, bundle, iron blank and material audio prepared.')
