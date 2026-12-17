"""Original synthesized Reaper Realm ambience and cues; no external samples.
Run once to create missing PCM WAV files. Do not overwrite existing art.
"""
from pathlib import Path
import wave
import numpy as np

RATE=22050
ROOT=Path(__file__).resolve().parents[1]/"art/audio/reaper_corridor"

def time(seconds):return np.arange(round(RATE*seconds),dtype=np.float64)/RATE

def env(t,attack,release):return np.clip(t/attack,0,1)**1.5*np.clip((len(t)/RATE-t)/release,0,1)**2

def noise(t,seed,lo,hi):
    r=np.random.default_rng(seed).normal(size=len(t));f=np.fft.rfftfreq(len(t),1/RATE)
    band=(1-np.exp(-(f/max(lo,1))**4))*np.exp(-(f/hi)**4)
    x=np.fft.irfft(np.fft.rfft(r)*band,n=len(t));return x/max(np.std(x),1e-9)

def sweep(t,a,b):return np.sin(2*np.pi*(a*t+(b-a)*t*t/(2*len(t)/RATE)))

def bell(t,f,decay):return sum(g*np.sin(2*np.pi*f*m*t)*np.exp(-t/(decay/d)) for m,g,d in [(1,.7,1),(2.01,.2,1.6),(3.93,.08,2.9)])*np.minimum(1,t/.012)

def save(name,x,peak):
    path=ROOT/(name+".wav");x=x/max(np.max(np.abs(x)),1e-9)*peak
    with path.open("xb") as raw:
        with wave.open(raw,"wb") as out:
            out.setnchannels(1);out.setsampwidth(2);out.setframerate(RATE);out.writeframes(np.rint(x*32767).astype("<i2").tobytes())
    print(name,len(x)/RATE,round(float(np.sqrt(np.mean(x*x))),4))

def threshold_cues():
    # Resolve two ascending seal notes into the existing C5 break, then echo
    # the G of the approval bell when the traveller emerges on the other side.
    t=time(.42)
    x=.56*bell(t,392,.16)+.17*bell(t,784,.08)+.20*noise(t,83,740,4600)*np.exp(-t*46)
    save("seal_note",x*env(t,.004,.14),.72)
    t=time(1.48)
    air=.14*noise(t,96,190,1700)*env(t,.23,.75)
    u=np.maximum(0,t-.38)
    x=air+.25*sweep(t,110,293)*env(t,.09,.98)+.32*bell(u,392,.4)+.12*bell(u,587.33,.37)
    save("passage",x*env(t,.016,.35),.65)

def main():
    ROOT.mkdir(parents=True,exist_ok=True)
    threshold_cues()
    t=time(8);mod=.72+.28*np.cos(2*np.pi*t/8)
    # Integer cycles in the loop, circular band-limited noise, no hard seam.
    x=mod*(.32*np.sin(2*np.pi*55*t)+.13*np.sin(2*np.pi*82.5*t)+.07*np.sin(2*np.pi*110.125*t))+.12*noise(t,17,90,660)
    save("ambience",x,.43)
    t=time(3.65);x=(.27*sweep(t,155,410)+.13*sweep(t,311,690)+.07*noise(t,23,350,2300))*env(t,.95,.65);save("wish_gather",x,.52)
    t=time(1.65);x=.63*bell(t,392,.57)+.27*bell(t,587.33,.7)+.13*bell(t,784,.8)+.19*sweep(t,115,60)*np.exp(-t*12)*np.minimum(1,t/.009);save("approval",x*env(t,.009,.32),.72)
    t=time(3.1);x=(.34*sweep(t,79,55)+.18*np.sin(2*np.pi*110*t)+.1*np.sin(2*np.pi*164.81*t)+.10*noise(t,31,130,1300))*env(t,.3,1.25);save("divine",x,.65)
    t=time(.24);x=(.55*sweep(t,980,280)+.22*noise(t,47,500,4000))*env(t,.009,.15);save("seal_hit",x,.62)
    t=time(1.05);x=.38*noise(t,53,800,5000)*np.exp(-t*10)+.25*sweep(t,135,64)*np.exp(-t*5)+.21*bell(t,523,.31)+.12*sweep(t,210,520)*env(t,.15,.55);save("seal_break",x*env(t,.008,.28),.75)
    t=time(1.2);x=(.27*sweep(t,160,380)+.17*sweep(t,350,175)+.15*noise(t,67,180,2400))*env(t,.12,.55)+.14*bell(t,659,.35)*env(t,.02,.4);save("crossing",x,.62)

if __name__=="__main__":main()
