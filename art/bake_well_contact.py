from pathlib import Path
from PIL import Image, ImageDraw, ImageChops, ImageFilter
import numpy as np, math, json
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'.godot/well_contact'; OUT.mkdir(parents=True,exist_ok=True)
ART=ROOT/'art/environment/village_a'
src=Image.open(ROOT/'art/units/civilians/source/life_portraits.png').convert('RGBA').crop((576,0,768,192))
def mask(poly,size=(192,192)):
    m=Image.new('L',size);ImageDraw.Draw(m).polygon(poly,fill=255);return m
def cut(im,poly):
    a=im.copy();a.putalpha(ImageChops.multiply(im.getchannel('A'),mask(poly,im.size)));return a
def erase(im,poly):
    im.putalpha(ImageChops.multiply(im.getchannel('A'),ImageChops.invert(mask(poly,im.size))))
# Remove the carried bucket from the original painted portrait. Preserve the
# hand and reconstruct only the skirt previously occluded by the bucket.
body=src.copy()
erase(body,[(55,115),(62,111),(69,115),(84,115),(94,116),(95,141),(85,151),(57,151)])
erase(body,[(57,146),(74,146),(72,152),(57,153)])
patch=src.crop((96,113,119,148)).transpose(Image.Transpose.FLIP_LEFT_RIGHT)
body.alpha_composite(patch,(79,113))
# Retain the original painted forearms and hands in a new articulated pose.
left_poly=[(69,79),(82,79),(83,93),(80,101),(82,110),(77,116),(69,115),(66,108),(67,93)]
right_poly=[(115,81),(123,82),(125,95),(130,105),(130,112),(125,116),(119,111),(116,101)]
left=cut(body,left_poly);right=cut(body,right_poly)
erase(body,left_poly);erase(body,right_poly)
# Shoulder sleeves remain attached to the original upper body. Recover their
# interior edge with original torso colors; no global recolor or scaling.
body.alpha_composite(src.crop((79,76,89,97)),(75,77))
body.alpha_composite(src.crop((108,77,117,96)),(113,78))
angles=[(25,50),(42,70),(58,90)]
atlas=Image.new('RGBA',(576,192))
sockets=[]
def rotated(point,pivot,angle):
    x,y=point[0]-pivot[0],point[1]-pivot[1]
    a=math.radians(angle)
    return [round(pivot[0]+x*math.cos(a)+y*math.sin(a),3),round(pivot[1]-x*math.sin(a)+y*math.cos(a),3)]
for i,(la,ra) in enumerate(angles):
    frame=body.copy()
    frame.alpha_composite(right.rotate(ra,Image.Resampling.BICUBIC,center=(119,84)))
    frame.alpha_composite(left.rotate(la,Image.Resampling.BICUBIC,center=(76,82)))
    atlas.alpha_composite(frame,(i*192,0))
    sockets.append([rotated((75,110),(76,82),la),rotated((126,109),(119,84),ra)])
atlas.save(OUT/'well_worker.png')
# Keep all of the original painted well except the baked rope and bucket.
well=Image.open(ART/'village_props.webp').convert('RGBA').crop((0,0,256,256))
clean=well.copy()
# The right half of the interior gives the original stone and dark opening
# texture; mirror a narrow region over the old suspended bucket.
def replace_region(poly,source_dx):
    m=mask(poly,(256,256)).filter(ImageFilter.GaussianBlur(1.1))
    sample=Image.new('RGBA',(256,256))
    sample.paste(well,(-source_dx,0))
    clean.paste(sample,(0,0),m)
replace_region([(117,115),(138,115),(139,141),(115,141)],20)
# Sample only the unobstructed right interior, not a translated copy that
# could accidentally include the far edge of the old bucket.
m=mask([(111,138),(145,138),(150,148),(147,170),(111,170),(109,149)],(256,256)).filter(ImageFilter.GaussianBlur(1.0))
sample=well.copy()
sample.paste(well.crop((145,136,169,172)).resize((46,36),Image.Resampling.BICUBIC),(107,136))
clean.paste(sample,(0,0),m)
clean.save(OUT/'well_clean.png')
# Exact original foreground stone lip and front wall. Redrawn above the
# dynamic rope/bucket, never over the worker.
front=clean.copy()
front.putalpha(ImageChops.multiply(clean.getchannel('A'),mask([(54,159),(71,157),(89,168),(112,173),(145,173),(170,165),(190,155),(203,158),(211,187),(209,222),(46,227),(45,179)],(256,256))))
front.save(OUT/'well_front.png')
rear=clean.copy()
rear.putalpha(ImageChops.multiply(clean.getchannel('A'),ImageChops.invert(mask([(54,159),(71,157),(89,168),(112,173),(145,173),(170,165),(190,155),(203,158),(211,187),(209,222),(46,227),(45,179)],(256,256)))))
rear.save(OUT/'well_rear.png')
# Shopper idle with the original painted basket permanently in hand.
shopper=Image.open(ROOT/'art/units/civilians/source/life_portraits.png').convert('RGBA').crop((384,0,576,192))
shopper.save(OUT/'shopper_basket.png')
preview=Image.new('RGB',(1088,384),(52,55,52))
preview.paste(atlas,(0,0),atlas)
preview.paste(clean,(576,0),clean)
preview.paste(front,(832,0),front)
preview.paste(shopper,(0,192),shopper)
preview.save(OUT/'preview.jpg',quality=95)
print(json.dumps(sockets))
