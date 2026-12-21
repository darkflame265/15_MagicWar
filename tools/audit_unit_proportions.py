from pathlib import Path
import argparse, csv
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
# (name, project-relative atlas, cell, idle row, columns, runtime draw rect).
# Keep these rectangles in sync with the corresponding Pose constants.
SPECS = [
 ("Traveler", "art/units/civilians/travelers.webp",128,0,[0],(-24,-30,48,48)),
 ("Elder", "art/units/civilians/residents.webp",192,0,[0],(-24,-30,48,48)),
 ("Elder woman", "art/units/civilians/residents.webp",192,1,[0],(-24,-30,48,48)),
 ("Shopper", "art/units/civilians/shopper_basket.webp",192,0,[0],(-24,-30,48,48)),
 ("Woodcutter", "art/units/civilians/forest_work.webp",160,1,[0],(-24,-30,48,48)),
 ("Royal archer", "art/units/troops/royal_archer_atlas.webp",128,0,list(range(5)),(-27,-27,54,54)),
 ("Skeleton archer", "art/units/troops/skeleton_archer_atlas.webp",128,0,list(range(5)),(-27,-27,54,54)),
 ("Royal shield", "art/units/troops/shield_infantry_atlas.webp",128,4,list(range(5)),(-27,-27,54,54)),
 ("Skeleton shield", "art/units/troops/skeleton_shield_atlas.webp",128,0,list(range(5)),(-27,-27,54,54)),
 ("Royal mage", "art/units/troops/royal_mage_atlas.webp",128,0,list(range(5)),(-27,-27,54,54)),
 ("Royal cleric", "art/units/troops/royal_cleric_atlas.webp",128,0,list(range(5)),(-27,-27,54,54)),
 ("Chain hunter", "art/units/troops/chain_hunter_atlas.webp",128,0,list(range(5)),(-27,-27,54,54)),
 ("Alchemist", "art/units/troops/alchemist_atlas.webp",128,0,list(range(5)),(-27,-27,54,54)),
 ("War drummer", "art/units/troops/war_drummer_atlas.webp",128,0,list(range(5)),(-27,-27,54,54)),
 ("Royal knight", "art/units/troops/royal_knight_atlas.webp",192,0,list(range(4)),(-34,-51,68,68)),
 ("Weak skeleton", "art/units/troops/skeleton_infantry_atlas.webp",128,0,list(range(4)),(-20.5,-25,41,41)),
 ("Archlich", "art/units/player/archmage_gold_atlas.webp",192,0,[2],(-27,-27.5625,54,54)),
 # GiantSkeletonPose applies FOOT_OFFSET 33 to the body draw.
 ("Giant skeleton", "art/units/troops/giant_skeleton_atlas.webp",640,0,[0,1,2,3],(-70,-86.22,140,140)),
]

def audit(out):
    out.mkdir(parents=True,exist_ok=True)
    rows=[]
    tiles=[]
    for name,path,cell,row,cols,rect in SPECS:
        atlas=Image.open(ROOT/path).convert("RGBA")
        assert atlas.width>=cell*(max(cols)+1) and atlas.height>=cell*(row+1), path
        sprites=[]
        for col in cols:
            tile=atlas.crop((col*cell,row*cell,(col+1)*cell,(row+1)*cell))
            bbox=tile.getchannel("A").point(lambda x:255 if x>=128 else 0).getbbox()
            assert bbox is not None,(name,col)
            h=(bbox[3]-bbox[1])*rect[3]/cell
            w=(bbox[2]-bbox[0])*rect[2]/cell
            foot=rect[1]+bbox[3]*rect[3]/cell
            rows.append([name,path,row,col,round(w,3),round(h,3),round(foot,3)])
            sprites.append((tile,bbox))
        tiles.append((name,rect,cell,sprites))
    with (out/"measurements.csv").open("w",newline="",encoding="utf-8") as f:
        writer=csv.writer(f);writer.writerow(["unit","atlas","row","column","silhouette_width_world","silhouette_height_world","alpha_bottom_world"]);writer.writerows(rows)
    # The same 2x world scale for ALL units, no automatic fit or head crop.
    # Align opaque bottoms for anatomical comparison; CSV preserves actual
    # renderer-relative bottom offsets for separate pivot review.
    width=360; height=330; ncols=5
    im=Image.new("RGB",(width*ncols,height*((len(tiles)+ncols-1)//ncols)),(53,60,48))
    d=ImageDraw.Draw(im)
    for i,(name,rect,cell,sprites) in enumerate(tiles):
        tile,bbox=sprites[0]
        x=(i%ncols)*width;y=(i//ncols)*height
        z=tile.resize((round(rect[2]*2),round(rect[3]*2)),Image.Resampling.LANCZOS)
        b=z.getchannel("A").point(lambda a:255 if a>=128 else 0).getbbox()
        im.paste(z,(x+width//2-(b[0]+b[2])//2,y+270-b[3]),z)
        d.line((x+20,y+271,x+width-20,y+271),fill=(118,131,103))
        d.text((x+20,y+280),name,fill="white")
        d.text((x+20,y+296),f"height {(bbox[3]-bbox[1])*rect[3]/cell:.1f} world px",fill=(210,217,197))
    im.save(out/"lineup.png")
    # Direction sheet: each column is the same runtime scale, not resized to fit.
    combat=[a for a in tiles if len(a[3])>1]
    sheet=Image.new("RGB",(5*300,len(combat)*305),(53,60,48)); d=ImageDraw.Draw(sheet)
    for i,(name,rect,cell,sprites) in enumerate(combat):
        for col,(tile,bbox) in enumerate(sprites):
            z=tile.resize((round(rect[2]*2),round(rect[3]*2)),Image.Resampling.LANCZOS)
            b=z.getchannel("A").point(lambda a:255 if a>=128 else 0).getbbox()
            x=col*300;y=i*305
            sheet.paste(z,(x+150-(b[0]+b[2])//2,y+268-b[3]),z)
            d.line((x+5,y+269,x+295,y+269),fill=(118,131,103))
            d.text((x+5,y+278),f"{name} / {col}",fill="white")
    sheet.save(out/"directions.png")
    for name,_,_,_ in tiles:
        h=[r[5] for r in rows if r[0]==name]
        print(f"{name:20s} {min(h):5.2f}..{max(h):5.2f} world px")
    print(f"Audited {len(rows)} idle cells; {out}")
    return rows

if __name__=="__main__":
    p=argparse.ArgumentParser(description="Compare real MagicWar sprite atlases at runtime draw scale")
    p.add_argument("--out",type=Path,default=ROOT/".godot/unit_audit")
    audit(p.parse_args().out)
