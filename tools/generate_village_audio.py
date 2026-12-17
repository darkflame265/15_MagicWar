"""Generate original mono village ambience and one-shots with a fixed seed."""
from pathlib import Path
import wave

import numpy as np

OUT = Path(__file__).resolve().parents[1] / "art/audio/village_entrance"
OUT.mkdir(exist_ok=True, parents=True)
RATE = 24000
rng = np.random.default_rng(713)


def timeline(seconds):
    return np.arange(round(RATE * seconds)) / RATE


def noise(t, center, width):
    f = np.fft.rfftfreq(t.size, 1 / RATE)
    spectrum = np.fft.rfft(rng.normal(size=t.size))
    spectrum *= np.exp(-0.5 * ((f - center) / width) ** 2) * np.minimum(f / 120, 1)
    x = np.fft.irfft(spectrum, n=t.size)
    return x / x.std()


def tone(freq):
    return np.sin(2 * np.pi * np.cumsum(freq) / RATE)


def save(name, data):
    if name != "breeze":
        data[:48] *= np.linspace(0, 1, 48)
        data[-180:] *= np.linspace(1, 0, 180)
    with wave.open(str(OUT / (name + ".wav")), "wb") as file:
        file.setparams((1, 2, RATE, 0, "NONE", ""))
        file.writeframes((data * (22500 / abs(data).max())).astype("<i2").tobytes())


t = timeline(12)
phase = t * np.pi / 6
save("breeze", noise(t, 320, 165) * (0.7 + 0.21 * np.sin(phase * 2))
     + noise(t, 2200, 960) * (0.26 + 0.1 * np.sin(phase * 3 + 0.7)))
t = timeline(0.8)
save("linen", (noise(t, 230, 120) + 0.34 * noise(t, 1500, 780)) *
     sum(np.exp(-((t - i) / s) ** 2) for i, s in [(0.09, .04), (.25, .065), (.54, .1)]))
save("straw", noise(t, 4300, 1600) * np.exp(-6*t) * np.abs(noise(t, 46, 31)))
save("wood", (tone(175 + 62*np.exp(-38*t)) + 0.46*tone(421+14*t)
              + noise(t, 1560, 960)*np.exp(-49*t)) * np.exp(-22*t))
save("stone", noise(t, 2900, 1760)*np.exp(-68*t) + 0.28*noise(t, 620, 220)*np.exp(-21*t)
     + 0.17*tone(1850-49*t)*np.exp(-20*t))
save("creak", (tone(280+45*np.sin(t*6)+6*np.sin(146*t))+0.42*noise(t, 710, 90))
     * np.sin(t*np.pi/.8)**3 * (0.6+0.4*np.sin(133*t)))
for name, notes in [("peeps", [(0.03,.12,3200),(.26,.10,3500),(.51,.15,3000)]),
                    ("cluck", [(.04,.16,515),(.33,.12,490)])]:
    data = t*0
    for start, length, base in notes:
        u = np.clip((t-start)/length, 0, 1)
        f = base*(1+0.15*np.sin(4*u)-0.23*u)
        note = tone(f) + 0.14*tone(2*f)
        if name == "cluck":
            note += 0.45*noise(t, 1070, 260) + 0.45*tone(f*3)
        data += note*np.sin(np.pi*u)**2
    save(name, data)

OUT = OUT.parent / "village_a"
OUT.mkdir(exist_ok=True, parents=True)
t = timeline(1.05)
water = noise(t, 2400, 1800)*np.exp(-6*t)*0.2
for at in (0.05, 0.14, 0.32, 0.52, 0.65):
    u = np.maximum(t-at, 0)
    water += np.sin(2*np.pi*rng.uniform(480, 990)*u*(1+2.3*u))*np.exp(-36*u)
save("water", water)
t = timeline(3.2)
flame = noise(t, 260, 150)*0.16
for at in rng.uniform(0, 3, 32):
    u = t-at
    flame += noise(t, 1750, 1300)*np.exp(-170*np.abs(u))*rng.uniform(.1, 1)
save("embers", flame*np.sin(np.pi*t/3.2))
t = timeline(5)
# Quiet overlapping formants, no intelligible speech.
crowd = np.zeros_like(t)
for i in range(32):
    base = rng.uniform(105, 225)
    u = (t-rng.uniform(.2,4.7))/rng.uniform(.09,.34)
    f = base*(1+.052*np.sin(12*t+i)+.044*np.sin(23*t+i))
    voice = sum(tone(f*k)*np.exp(-((k*base-530)/390)**2) for k in range(1,10))
    crowd += (voice+noise(t, 1230, 580)*.38)*np.exp(-u*u)
save("market", crowd*np.sin(np.pi*t/5))
