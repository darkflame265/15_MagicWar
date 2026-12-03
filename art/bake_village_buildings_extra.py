"""Prepare the AI-painted Village A extension from its unscaled source crops.

No roof or wall texture synthesis. Source cells are the individually painted
storehouse, farmhouse and shed, isolated from an AI illustration.
The source artwork is roughly 250x150 pixels per building, not native 640px.
Keep the original crops so the game atlas can be rebuilt losslessly.
"""
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / 'art/environment/village_a'
OUT = ROOT / '.godot/village_density'
OUT.mkdir(parents=True, exist_ok=True)
S = 640
source = Image.open(ART / 'village_buildings_extra_source.png').convert('RGBA')
atlas = Image.new('RGBA', (S*3, S))
masks = Image.new('RGBA', atlas.size)

# Measured from the isolated source silhouettes. Rear footprint corners
# are inferred from the visible base; editable through collision_editor.py.
ranges = [(0,322),(322,650),(650,960)]
footprints = [
    [(567,462),(268,533),(71,478),(372,406)],
    [(582,451),(195,548),(54,492),(436,392)],
    [(579,484),(274,545),(73,481),(387,407)],
]
for index,(lo,hi) in enumerate(ranges):
    crop = source.crop((lo,0,hi,163))
    bounds = crop.getchannel('A').point(lambda v:255 if v>15 else 0).getbbox()
    assert bounds
    crop = crop.crop(bounds).transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    scale = min(555/crop.width,460/crop.height)
    w,h = round(crop.width*scale), round(crop.height*scale)
    atlas.alpha_composite(crop.resize((w,h),Image.Resampling.LANCZOS),
                          (index*S+(S-w)//2,559-h))
    ImageDraw.Draw(masks).polygon([(x+index*S,y) for x,y in footprints[index]],fill='white')
    print(index, 'native crop',crop.size,'atlas silhouette',(w,h))
atlas.save(OUT/'buildings_extra.png')
masks.save(ART/'village_buildings_extra_collision.png')
print('AI painted buildings prepared; original proportions and transparent padding preserved.')
