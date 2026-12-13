from pathlib import Path
import math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT=Path(__file__).resolve().parents[1]/"art/environment/shared"
FRAMES=48
COLS=6
PAD=2
TAU=math.tau

def make(name,shop):
    source=Image.open(ROOT/(name+"_energy.png")).convert("RGBA")
    w,h=source.size
    arr=np.asarray(source,dtype=np.float32)/255
    arr[:,:,:3]*=arr[:,:,3:4]
    yy,xx=np.mgrid[:h,:w].astype(np.float32)
    u=xx/(w-1);v=yy/(h-1)
    foot=.75 if shop else .86
    rise=np.clip((foot-v)/foot,0,1)
    edge=np.sin(np.pi*u)
    atlas=Image.new("RGBA",(COLS*(w+2*PAD),(FRAMES//COLS)*(h+2*PAD)))
    for i in range(FRAMES):
        t=i/FRAMES;phase=TAU*t
        # Internal flow only. Fade displacement toward the foot and margins.
        dx=(np.sin(v*12+phase*2)+.42*np.sin(v*24-phase*3+u*4))*rise*edge*(3.1 if shop else 2.4)
        dy=np.sin(u*9+phase+v*8)*rise*edge*1.25
        sx=np.clip(xx+dx,0,w-1);sy=np.clip(yy+dy,0,h-1)
        x0=sx.astype(int);y0=sy.astype(int)
        x1=np.minimum(x0+1,w-1);y1=np.minimum(y0+1,h-1)
        fx=(sx-x0)[...,None];fy=(sy-y0)[...,None]
        sample=(arr[y0,x0]*(1-fx)+arr[y0,x1]*fx)*(1-fy)+(arr[y1,x0]*(1-fx)+arr[y1,x1]*fx)*fy
        alpha=sample[:,:,3:4]
        rgb=np.divide(sample[:,:,:3],alpha,out=np.zeros_like(sample[:,:,:3]),where=alpha>1e-5)
        # Travelling luminous bands in the actual source, not a global flash.
        flow=(.5+.5*np.sin(TAU*(v*2.2+t*3)+u*3))**3
        glint=(.5+.5*np.sin(TAU*(v*4+t*2)-u*7))**5
        mask=np.clip((flow*.20+glint*.08)*rise,0,.3)[...,None]
        tint=np.array([.94,.80,1.] if shop else [1.,.95,.76],dtype=np.float32)
        rgb=rgb*(1-mask)+tint*mask
        frame=Image.fromarray(np.uint8(np.clip(np.concatenate((rgb,alpha),axis=2),0,1)*255+.5),"RGBA")
        # Independent projected rune tracks, ribbons and motes. Supersample
        # the effect layer only, then composite into the single energy frame.
        S=2
        fximg=Image.new("RGBA",(w*S,h*S))
        d=ImageDraw.Draw(fximg)
        cx=w*.5;cy=h*foot
        color=(201,161,255) if shop else (255,219,148)
        def line(points,a,width=1.):
            d.line([(round(x*S),round(y*S)) for x,y in points],fill=(*color,int(max(0,min(255,a)))),width=max(1,round(width*S)),joint="curve")
        def point(x,y,r,a):
            d.ellipse(((x-r)*S,(y-r)*S,(x+r)*S,(y+r)*S),fill=(*color,int(max(0,min(255,a)))))
        rx=w*.40;ry=(w*.40)*(.44 if shop else .48)
        for track in range(2 if shop else 1):
            n=12 if track==0 else 8
            rr=1.0 if track==0 else .76
            direction=1 if track==0 else -1
            for j in range(n):
                a=TAU*(j+direction*t)/n
                # Symmetric runes, loop one glyph interval, no discontinuity.
                x=cx+rx*rr*math.cos(a);y=cy+ry*rr*math.sin(a)
                p=(cx+rx*rr*math.cos(a-.045),cy+ry*rr*math.sin(a-.045))
                q=(cx+rx*rr*math.cos(a+.045),cy+ry*rr*math.sin(a+.045))
                line([p,(x,y-1.8),q],140 if track==0 else 103,1.15)
        # Two phase-offset spiral ribbons, travelling segments with taper.
        for k in range(2):
            for j in range(2):
                life=(t*(1 if shop else 2)+k*.5+j*.5)%1
                pts=[]
                for a in np.linspace(max(0,life-.24),life,15):
                    y=cy-a*h*(.53 if shop else .65)
                    x=cx+math.sin(a*TAU*1.15+k*math.pi+phase)*w*(.23 if shop else .29)*(1-a*.72)
                    pts.append((x,y))
                line(pts,133*math.sin(math.pi*life),1.3)
        # Twelve particles with deterministic phase offsets and rise.
        for j in range(12):
            life=(t+j/12)%1
            angle=TAU*(j*.381966+life*(.82 if shop else .38))
            x=cx+math.cos(angle)*w*(.32 if shop else .29)*(1-.55*life)
            y=cy+math.sin(angle)*ry*.72*(1-life)-life*h*(.48 if shop else .61)
            a=165*math.sin(math.pi*life)**1.5
            point(x,y,1.35 if j%4==0 else .85,a)
        # Once per three-second loop, a faint expanding ground wave.
        wave=(t+.12)%1
        if wave<.32:
            f=wave/.32
            rr=.35+.68*f
            pts=[(cx+rx*rr*math.cos(a),cy+ry*rr*math.sin(a)) for a in np.linspace(0,TAU,65)]
            line(pts,95*math.sin(math.pi*f),1.1)
        fximg=fximg.resize((w,h),Image.Resampling.LANCZOS)
        # Local soft radiance only, alpha-composited; no full-screen glow.
        glow=fximg.filter(ImageFilter.GaussianBlur(2.0))
        glow.putalpha(glow.getchannel("A").point(lambda a:round(a*.48)))
        frame=Image.alpha_composite(Image.alpha_composite(frame,glow),fximg)
        # Fully transparent padding prevents atlas neighbour sampling.
        atlas.alpha_composite(frame,((i%COLS)*(w+2*PAD)+PAD,(i//COLS)*(h+2*PAD)+PAD))
    out=ROOT/(name+"_idle.png")
    atlas.save(out,optimize=True)
    print(out.name,atlas.size,out.stat().st_size)

if __name__=="__main__":
    make("forward_rift",False)
    make("exchange_rift",True)
