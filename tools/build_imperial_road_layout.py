"""Rebuild the Imperial Road layout from existing complete environment sprites.

The original road ground and props remain unchanged. Cosmetic plants and worn
road shoulders are baked once; solid scenery uses the shared reveal atlas.
Run from the repository root with Pillow installed.
"""
from pathlib import Path
from PIL import Image, ImageDraw
import json, random

ROOT = Path("art/environment")
OUT = ROOT / "imperial_road"
W, H = 2600, 1440
RNG = random.Random(60317)
RESAMPLE = Image.Resampling.LANCZOS
floor = Image.open(OUT / "ground.webp").convert("RGBA").resize((W,H), RESAMPLE)
sprites = {}
placements = []
decor_count = 0

def get(path, box=None):
    im = Image.open(ROOT / path).convert("RGBA")
    if box:
        x,y,w,h=box
        im=im.crop((x,y,x+w,y+h))
    return im

def trim(im):
    return im.crop(im.getchannel("A").getbbox())

def asset(key, path, box=None, max_width=None):
    im=trim(get(path,box))
    if max_width and im.width>max_width:
        im=im.resize((max_width,round(im.height*max_width/im.width)),RESAMPLE)
    sprites[key]=im

def at(key, x, foot, width, footprint, label=None):
    im=sprites[key]
    height=round(width*im.height/im.width)
    x0=round(x-width/2); y0=round(foot-height)
    # footprint is the actual contact rectangle relative to the foot anchor.
    dx,dy,fw,fh=footprint
    rect=[round(x+dx),round(foot+dy),fw,fh]
    assert 0<=rect[0] and 0<=rect[1] and rect[0]+fw<=W and rect[1]+fh<=H, (key,rect)
    placements.append(dict(key=key,name=label or key,world=[x0,y0,width,height],footprint=rect))

def paint(im, x, y, width):
    global decor_count
    height=round(width*im.height/im.width)
    floor.alpha_composite(im.resize((width,height),RESAMPLE),(round(x-width/2),round(y-height/2)))
    decor_count+=1

# Preserve the authored central road, including its natural transition into
# cobblestones. Only small worn patches beneath the checkpoint yards are added.
earth=get("lord_gate/guard_footpath.webp")
for x,y,w in [(585,425,340),(1240,434,340),(1420,1045,330),
              (2085,437,340),(2135,1060,360)]:
    paint(earth,x,y,w)

# Complete existing sprites (cell extraction only; no structural recombination).
for key,box in {"wagon":(8,8,500,380),"barricade":(524,8,620,448),
                "banner":(1160,8,150,210),"notice":(1326,8,216,292),
                "supplies":(1558,8,380,296)}.items():
    asset(key,"imperial_road/road_props.webp",box)
asset("oak","forest_path/chopping_tree.webp",max_width=560)
asset("fern","forest_path/forest_props.webp",(666,767,542,354),max_width=250)
asset("cart","forest_path/forest_props.webp",(655,118,556,440),max_width=340)
asset("post","lord_gate/guard_post_heraldry.webp",max_width=430)
asset("chests","lord_gate/guard_supplies.webp",max_width=220)
asset("wall","lord_gate/low_wall.webp",max_width=340)
asset("palisade_a","village_entrance/entrance_structures.webp",(0,0,768,768),max_width=230)
asset("palisade_b","village_entrance/entrance_structures.webp",(0,768,768,768),max_width=230)
asset("endpost","village_entrance/entrance_structures.webp",(768,0,768,768),max_width=150)
asset("rail","village_entrance/entrance_structures.webp",(1536,0,768,768),max_width=330)
asset("barrels","village_a/village_props.webp",(0,256,256,256),max_width=220)
asset("crates","village_a/village_props.webp",(256,256,256,256),max_width=220)
asset("wood","village_a/village_props.webp",(768,256,256,256),max_width=180)
asset("hearth","village_a/cooking_hearth.webp",max_width=240)

# Scatter low plants in irregular groups. No collision or per-frame nodes.
flora=get("village_entrance/wayside_flora.webp")
plants=[trim(flora.crop((i*128,0,(i+1)*128,128))) for i in (0,1,2,3,5,6,7,8,9,10,12,13,15,16,18,19,20,21)]
for side in (0,1):
    for i in range(53):
        x=RNG.uniform(22,W-22)
        y=RNG.uniform(80,520) if side==0 else RNG.uniform(940,1400)
        for j in range(RNG.randint(2,5)):
            px=x+RNG.uniform(-27,27); py=y+RNG.uniform(-15,15)
            paint(RNG.choice(plants),px,py,RNG.randint(16,38))
    for i in range(27):
        x=RNG.uniform(20,W-20)
        y=RNG.uniform(100,465) if side==0 else RNG.uniform(1000,1390)
        paint(sprites["fern"],x,y,RNG.randint(48,96))

# Preserve the original authored forest-border composition and its contiguous
# cell alignment rather than repeating disconnected cropped silhouettes.
# Repeat the complete left-to-right belt twice; the central junction is hidden
# behind the irregular tree clusters. The intact regions share the reveal atlas.
source_parts=json.loads((ROOT/"forest_path/forest_obstacles.json").read_text())["parts"]
for i,p in enumerate(source_parts):
    sprites[f"forest_edge_{i}"]=get("forest_path/forest_obstacles.webp",p["source"])
for repeat in range(2):
    scale=1300/1280
    for i,p in enumerate(source_parts):
        x,y,w,h=p["world"]
        left=round(repeat*1300+x*scale)
        right=round(repeat*1300+(x+w)*scale)
        width=right-left
        height=round(width*sprites[f"forest_edge_{i}"].height/sprites[f"forest_edge_{i}"].width)
        north=i<3
        foot=height if north else H
        depth=min(60,height)
        # Only the deep woodland edge, not the projecting crowns, is solid.
        at(f"forest_edge_{i}",(left+right)/2,foot,width,[-width/2,-depth,width,depth],
           label=("north" if north else "south")+"_woodland")

# Town-side tree belts. Irregular clusters, not a row of uniform trunks.
north=[(104,278,240),(240,346,228),(390,237,268),(520,320,202),(815,260,242),
       (969,335,212),(1100,228,255),(1235,296,222),(1340,207,272),(1510,248,258),
       (1650,320,210),(1800,238,265),(1940,303,225),(2295,260,266),(2450,335,216),(2540,218,237)]
south=[(96,1260,236),(240,1188,218),(390,1340,260),(520,1267,205),(805,1320,245),
       (950,1233,225),(1100,1380,260),(1250,1290,224),(1350,1400,270),(1510,1345,252),
       (1650,1250,220),(1800,1395,265),(1950,1325,225),(2285,1337,260),(2425,1250,220),(2540,1390,245)]
for x,y,w in north+south:
    fw=round(w*.28); fh=round(w*.15)
    at("oak",x,y,w,[-fw//2,-fh,fw,fh],label="woodland_oak")

# Thin vertical palisade sections across the shoulders. Existing fortification
# sprites retain the original oblique camera angle.
def palisade(x,feet):
    for i,y in enumerate(feet):
        at("palisade_a" if i%2==0 else "palisade_b",x,y,64,[-19,-57,38,57],label="palisade")
def banner(x,y,w=62):
    at("banner",x,y,w,[-9,-13,18,13],label="imperial_standard")
def barricade(x,y,w=210):
    at("barricade",x,y,w,[-round(w*.43),-35,round(w*.86),35],label="road_barricade")
def wall(x,y,w=165):
    at("wall",x,y,w,[-round(w*.47),-28,round(w*.94),28],label="stone_wall")
def post(x,y,w=155):
    at("post",x,y,w,[-round(w*.43),-round(w*.31),round(w*.86),round(w*.31)],label="guard_post")
def cargo(key,x,y,w):
    at(key,x,y,w,[-round(w*.39),-round(w*.27),round(w*.78),round(w*.27)],label="logistics_"+key)

# 1. Arrival warning and first roadblock, open central lane.
at("notice",410,582,95,[-10,-15,20,15],label="wanted_notice")
banner(625,562); banner(625,980)
palisade(745,[380,437,494,551]); palisade(745,[1000,1057,1114,1171])
barricade(850,560,207); barricade(850,945,207)
at("wagon",545,432,207,[-83,-38,166,38],label="supply_wagon")
cargo("barrels",620,480,88)

# 2. Reinforced inner post / supply yard.
post(1240,459,181); post(1425,1048,170)
wall(1035,546,160); wall(1190,546,160); wall(1350,546,160)
wall(1100,964,160); wall(1255,964,160); wall(1415,964,160)
banner(1425,554); banner(1040,977)
cargo("crates",1350,430,104); cargo("chests",1160,445,105)
cargo("wood",1320,1110,80); cargo("hearth",1555,1090,106)
at("cart",1110,1110,148,[-53,-34,106,34],label="patrol_cart")
barricade(1580,560,196); barricade(1580,940,196)

# 3. Last military checkpoint: paired guards and thick, staggered defenses.
post(2050,443,190); post(2135,1060,190)
palisade(1900,[370,427,484,541]); palisade(1900,[1010,1067,1124,1181])
barricade(2040,560,245); barricade(2040,950,245)
banner(2185,568,69); banner(2210,989,69)
wall(2250,495,154); wall(2340,1050,154)
cargo("supplies",2190,435,133); cargo("chests",2250,1120,104)
cargo("barrels",2000,1040,86)
at("wagon",1705,1110,205,[-84,-40,168,40],label="supply_wagon")
at("rail",1740,427,145,[-68,-22,136,22],label="supply_yard_rail")
at("notice",2375,580,83,[-9,-13,18,13],label="checkpoint_notice")

# Atlas pack: each unique complete sprite only once, padded shelves. 4096 is
# a bounded static texture size; repeat placements merely reference regions.
# A Y sort by physical contact keeps overlapping authored parts coherent.
placements.sort(key=lambda p:(p["footprint"][1]+p["footprint"][3],p["world"][0]))
keys=sorted({p["key"] for p in placements},key=lambda k:(-sprites[k].height,k))
atlas_w=2048; atlas=Image.new("RGBA",(atlas_w,4096)); regions={}
x=y=8; row=0
for k in keys:
    im=sprites[k]
    if x+im.width+8>atlas_w:
        x=8; y+=row+16; row=0
    assert y+im.height+8<=atlas.height
    atlas.alpha_composite(im,(x,y))
    regions[k]=[x,y,im.width,im.height]
    x+=im.width+16; row=max(row,im.height)
atlas_h=((y+row+8+63)//64)*64
atlas=atlas.crop((0,0,atlas_w,atlas_h))

parts=[]
for i,p in enumerate(placements):
    parts.append({"foundation_index":i,"name":p["name"],"source":regions[p["key"]],"world":p["world"],"footprint":p["footprint"]})
    fx,fy,fw,fh=p["footprint"]
    assert fy+fh<=600 or fy>=880, (p["name"],p["footprint"])
# Existing references are retained in the repo; these are new map layout files.
floor.save(OUT/"road_floor_dressed.webp",lossless=True,exact=True,method=5)
atlas.save(OUT/"road_defenses.webp",lossless=True,exact=True,method=5)
(OUT/"road_obstacles.json").write_text(json.dumps({"parts":parts},indent=2)+"\n",encoding="utf-8")

# Full map composite: debug aid only, not runtime asset and not a Godot render.
preview=floor.copy()
for p in placements:
    x,y,w,h=p["world"]
    preview.alpha_composite(sprites[p["key"]].resize((w,h),RESAMPLE),(x,y))
preview.thumbnail((1300,720),RESAMPLE)
preview.convert("RGB").save(".design/imperial_road_layout_preview.jpg",quality=88)
print(f"parts={len(parts)} atlas={atlas.size} floor={floor.size} decor={decor_count}")
