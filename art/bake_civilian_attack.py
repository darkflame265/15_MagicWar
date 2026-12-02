"""Bake civilian attack frames from the shipped traveler and work atlases.

Run from the project root: python art/bake_civilian_attack.py
Then convert the generated PNG with art/convert_atlas_to_webp.py.
Front working poses are preserved; other views use original painted limb cutouts.
The 192px cells are packing space, not newly painted high-resolution source art.
"""
from pathlib import Path
from PIL import Image, ImageDraw
PROJECT=Path(__file__).resolve().parents[1]
ROOT=PROJECT/'art/environment/forest_path'
A=Image.open(ROOT/'travelers.webp').convert('RGBA')
W=Image.open(ROOT/'forest_work.webp').convert('RGBA')
SIZE=192
def cell(atlas,x,y,n):
    return atlas.crop((x*n,y*n,(x+1)*n,(y+1)*n))
def normalize(im,n):
    result=Image.new('RGBA',(SIZE,SIZE))
    im=im.resize((SIZE,SIZE),Image.Resampling.LANCZOS)
    # The work frames' feet are lower than travelers; align both to y=165.
    result.alpha_composite(im,(0,-7 if n==160 else 0))
    return result
def articulated(im, polygon, pivot, angle):
    # Rotate the original painted arm/tool separately from the unchanged body.
    # The cut starts at the sleeve so head, legs and torso do not stretch.
    mask=Image.new('L',(SIZE,SIZE))
    ImageDraw.Draw(mask).polygon([(round(x*.75),round(y*.75)) for x,y in polygon],fill=255)
    from PIL import ImageChops
    arm=im.copy()
    arm.putalpha(ImageChops.multiply(im.getchannel('A'),mask))
    base=im.copy()
    base.putalpha(ImageChops.multiply(im.getchannel('A'),ImageChops.invert(mask)))
    layer=arm.rotate(angle,resample=Image.Resampling.BICUBIC,center=tuple(v*.75 for v in pivot))
    base.alpha_composite(layer)
    return base
def art(style,back,phase):
    if style in (0,1,2,4) and not back:
        row=1 if style in (1,2) else 0
        return normalize(cell(W,phase+1,row,160),160)
    if style in (1,2):
        base=normalize(cell(W,0,3,160),160)
        return articulated(base,[(134,131),(161,129),(193,148),(192,215),(153,215),(143,166)],
            (144,143),[-20,77,24][phase])
    col={0:2,3:0,4:2,5:4}[style]+int(back)
    base=normalize(cell(A,col,0,128),128)
    if style==3:
        if back:
            return articulated(base,[(145,137),(166,135),(191,156),(190,193),(157,193),(147,164)],
                (153,150),[-22,105,32][phase])
        return articulated(base,[(162,124),(179,119),(190,135),(188,169),(162,168),(159,143)],
            (167,135),[-30,80,23][phase])
    if style==5:
        return articulated(base,[(163,93),(176,76),(199,75),(202,226),(157,226),(162,151)],
            (169,132),[22,-57,-15][phase])
    # Back shovel: keep the shoulder and rotate the original forearm and shaft.
    return articulated(base,[(155,106),(165,86),(186,85),(193,221),(156,221),(148,150)],
        (157,132),[-22,74,18][phase])
atlas=Image.new('RGBA',(SIZE*6,SIZE*6))
for style in range(6):
    for back in range(2):
        for phase in range(3):
            im=art(style,back,phase)
            atlas.alpha_composite(im,((back*3+phase)*SIZE,style*SIZE))
            assert im.getchannel('A').getbbox()
work=PROJECT/'.godot/civilian_melee';work.mkdir(parents=True,exist_ok=True)
atlas.save(work/'civilian_attack.png')
preview=Image.new('RGB',atlas.size,(53,56,59))
preview.paste(atlas,(0,0),atlas)
d=ImageDraw.Draw(preview)
for i in range(6):
    d.line((0,i*SIZE,atlas.width,i*SIZE),fill=(85,85,85))
    d.line((i*SIZE,0,i*SIZE,atlas.height),fill=(85,85,85))
preview.thumbnail((960,960))
preview.save(work/'preview.jpg',quality=91)
print('36 attack frames baked from original traveler and work art; 192px cells')
