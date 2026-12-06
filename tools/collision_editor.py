from pathlib import Path
import argparse
import math
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "art" / "environment" / "village_a"
GROUPS = [
    ("buildings", 1024, 3, ("Timber house", "Thatched house", "Forge")),
    ("buildings_extra", 1024, 3, ("Stone storehouse", "Farm cottage", "Open storage shed")),
    ("props", 256, 4, ("Well", "Market stall", "Anvil", "Hearth", "Barrels", "Crates", "Haystack", "Firewood")),
    ("entrance_structures", 768, 3, ("Entrance palisade A", "Entrance end post", "Stable rail", "Entrance palisade B", "Entrance cottage")),
    ("roadside_stall", 768, 1, ("Entrance roadside stall",)),
    ("entrance_stable", 768, 1, ("Entrance stable",)),
    ("entrance_thatched_house", 768, 1, ("Entrance thatched house",)),
    ("entrance_haystack", 384, 1, ("Entrance haystack",)),
    ("entrance_haybale", 384, 1, ("Entrance hay bale",)),
    ("low_wall", 768, 1, ("Lord's gate low wall",)),
    ("cooking_hearth", 256, 1, ("Cooking hearth",)),
]

def asset_paths(name):
    if name == "cooking_hearth":
        return ASSETS / "cooking_hearth.webp", ASSETS / "cooking_hearth_collision.png"
    if name == "low_wall":
        root = ASSETS.parent / "lord_gate"
        return root / "low_wall.webp", root / "low_wall_collision.png"
    if name in ("entrance_structures", "roadside_stall", "entrance_stable", "entrance_thatched_house", "entrance_haystack", "entrance_haybale"):
        root = ASSETS.parent / "village_entrance"
        return root / f"{name}.webp", root / f"{name}_collision.png"
    return ASSETS / f"village_{name}.webp", ASSETS / f"village_{name}_collision.png"

def hull(points):
    points = sorted(set(points))
    if len(points) < 3:
        return points
    def cross(o, a, b):
        return (a[0]-o[0])*(b[1]-o[1]) - (a[1]-o[1])*(b[0]-o[0])
    lower, upper = [], []
    for p in points:
        while len(lower) >= 2 and cross(lower[-2], lower[-1], p) <= 0:
            lower.pop()
        lower.append(p)
    for p in reversed(points):
        while len(upper) >= 2 and cross(upper[-2], upper[-1], p) <= 0:
            upper.pop()
        upper.append(p)
    return lower[:-1] + upper[:-1]

def segment_distance(p, a, b):
    dx, dy = b[0]-a[0], b[1]-a[1]
    denom = dx*dx + dy*dy
    t = max(0, min(1, ((p[0]-a[0])*dx + (p[1]-a[1])*dy)/denom)) if denom else 0
    return math.hypot(p[0]-a[0]-t*dx, p[1]-a[1]-t*dy)

def simplify(points, size):
    points = list(points)
    while len(points) > 4:
        distance, idx = min((segment_distance(p, points[i-1], points[(i+1)%len(points)]), i)
                            for i,p in enumerate(points))
        if len(points) <= 10 and distance > size * .004:
            break
        points.pop(idx)
    return points

def alpha_points(alpha):
    width,height = alpha.size
    pixels = alpha.load()
    points = []
    for y in range(height):
        row = [x for x in range(width) if pixels[x,y] >= 128]
        if row:
            points.extend(((row[0],y),(row[-1],y)))
    return points

class Asset:
    def __init__(self, group, index):
        self.group, self.cell, self.columns, names = group
        self.index = index
        self.name = names[index]
        self.art_path, self.mask_path = asset_paths(self.group)
        x,y = index%self.columns*self.cell, index//self.columns*self.cell
        self.box = (x,y,x+self.cell,y+self.cell)
        self.art = Image.open(self.art_path).convert("RGBA").crop(self.box)
        self.load()

    def load(self):
        mask = Image.open(self.mask_path).convert("RGBA")
        self.mask = mask.crop(self.box)
        self.points = simplify(hull(alpha_points(self.mask.getchannel("A"))), self.cell)
        if len(self.points) < 3:
            raise ValueError(f"Empty mask: {self.name}")

    def estimate(self, band):
        # Proposal only: alpha has no depth semantics. User must review hidden rear corners.
        alpha = self.art.getchannel("A").point(lambda a: 255 if a >= 145 else 0)
        bounds = alpha.getbbox()
        if not bounds:
            return []
        y = round(bounds[3] - (bounds[3]-bounds[1])*band)
        ImageDraw.Draw(alpha).rectangle((0,0,self.cell,y),fill=0)
        return simplify(hull(alpha_points(alpha)), self.cell)

    def save(self, points):
        points = simplify(hull(points), self.cell)
        if len(points) < 3:
            raise ValueError("A collision mask needs at least three non-collinear points.")
        if any(not (0 <= x < self.cell and 0 <= y < self.cell) for x,y in points):
            raise ValueError("Points must stay inside the source cell.")
        tile = Image.new("RGBA", (self.cell,self.cell))
        ImageDraw.Draw(tile).polygon(points, fill=(255,255,255,255))
        atlas = Image.open(self.mask_path).convert("RGBA")
        atlas.paste(tile, self.box[:2])
        temp = self.mask_path.with_suffix(".tmp.png")
        atlas.save(temp)
        temp.replace(self.mask_path)
        self.load()

def validate():
    total = 0
    for group in GROUPS:
        name, cell, cols, names = group
        art_path, mask_path = asset_paths(name)
        art = Image.open(art_path)
        mask = Image.open(mask_path)
        assert art.size == mask.size, f"Atlas layout mismatch: {name}"
        for index in range(len(names)):
            asset = Asset(group,index)
            assert 3 <= len(asset.points) <= 10
            print(f"PASS {asset.name}: {len(asset.points)} vertices, mask {asset.mask.getbbox()}")
            total += 1
    print(f"Validated {total} masks")

def run(smoke=False):
    import tkinter as tk
    from tkinter import ttk, messagebox
    from PIL import ImageTk
    root = tk.Tk()
    root.title("MagicWar | Collision Mask Editor")
    root.geometry("1030x760")
    root.minsize(950,700)
    assets = [Asset(group,i) for group in GROUPS for i in range(len(group[3]))]
    asset = assets[0]
    points = list(asset.points)
    selected = None
    dirty = False
    image_ref = None
    scale = 1
    origin = (0,0)
    sidebar = ttk.Frame(root, padding=12)
    sidebar.pack(side="left",fill="y")
    ttk.Label(sidebar,text="Ground collision masks",font=("Segoe UI",13,"bold")).pack(anchor="w",pady=(0,8))
    listbox = tk.Listbox(sidebar,exportselection=False,width=25,height=15)
    listbox.pack(fill="x")
    for a in assets:
        listbox.insert("end", a.name)
    listbox.selection_set(0)
    status = tk.StringVar()
    band = tk.DoubleVar(value=.35)
    overlay = tk.BooleanVar(value=True)
    ttk.Label(sidebar,text="Alpha proposal: bottom band").pack(anchor="w",pady=(14,0))
    ttk.Scale(sidebar,from_=.15,to=.65,variable=band).pack(fill="x")
    canvas = tk.Canvas(root,bg="#24282e",highlightthickness=0)
    canvas.pack(side="right",fill="both",expand=True,padx=(0,12),pady=12)

    def draw(event=None):
        nonlocal image_ref,scale,origin
        canvas.delete("all")
        w,h = max(canvas.winfo_width(),2),max(canvas.winfo_height(),2)
        side = max(1,min(w-40,h-66))
        scale = side/asset.cell
        origin = ((w-side)/2,(h-side)/2-8)
        base = Image.new("RGBA",(side,side),(44,48,54,255))
        checker = ImageDraw.Draw(base)
        for yy in range(0,side,24):
            for xx in range(0,side,24):
                if (xx//24+yy//24)%2==0:
                    checker.rectangle((xx,yy,xx+23,yy+23),fill=(56,61,67,255))
        base.alpha_composite(asset.art.resize((side,side),Image.Resampling.LANCZOS))
        if overlay.get() and len(points)>=3:
            shade = Image.new("RGBA",(side,side))
            ImageDraw.Draw(shade).polygon([(round(x*scale),round(y*scale)) for x,y in points],fill=(55,205,167,85))
            base.alpha_composite(shade)
        image_ref = ImageTk.PhotoImage(base)
        canvas.create_image(*origin,image=image_ref,anchor="nw")
        screen = [(origin[0]+x*scale,origin[1]+y*scale) for x,y in points]
        if overlay.get() and len(screen)>=3:
            canvas.create_line(*[v for p in screen+[screen[0]] for v in p],fill="#78efd0",width=2)
            for i,(x,y) in enumerate(screen):
                canvas.create_rectangle(x-5,y-5,x+5,y+5,fill="#f7dc91" if i==selected else "#d4fff0",outline="#285a4c")
        canvas.create_text(w/2,h-16,text=f"{asset.name} | source {asset.cell} x {asset.cell} px | {len(points)} vertices",fill="#e1e7ee")
        status.set(("Unsaved changes" if dirty else "Saved mask") + f"  |  {len(points)} vertices")

    def load(index):
        nonlocal asset,points,selected,dirty
        if dirty and not messagebox.askyesno("Discard edits?", "Discard the unsaved changes?"):
            listbox.selection_clear(0,"end")
            listbox.selection_set(assets.index(asset))
            return
        asset = assets[index]
        asset.load()
        points = list(asset.points)
        selected = None
        dirty = False
        draw()

    def to_source(event):
        return (round(max(0,min(asset.cell-1,(event.x-origin[0])/scale))),
                round(max(0,min(asset.cell-1,(event.y-origin[1])/scale))))

    def nearest(p):
        return min(range(len(points)), key=lambda i:math.dist(points[i],p)) if points else None

    def press(event):
        nonlocal selected,dirty
        p = to_source(event)
        idx = nearest(p)
        if idx is not None and math.dist(points[idx],p)*scale<=12:
            selected = idx
        elif len(points)>=2:
            edge = min(range(len(points)),key=lambda i:segment_distance(p,points[i],points[(i+1)%len(points)]))
            if segment_distance(p,points[edge],points[(edge+1)%len(points)])*scale<=22:
                selected = edge+1
                points.insert(selected,p)
                dirty=True
            else:
                selected=None
        draw()

    def drag(event):
        nonlocal dirty
        if selected is not None and selected<len(points):
            points[selected] = to_source(event)
            dirty = True
            draw()

    def remove(event):
        nonlocal selected,dirty
        p=to_source(event)
        idx=nearest(p)
        if len(points)>3 and idx is not None and math.dist(points[idx],p)*scale<=15:
            points.pop(idx)
            selected=None
            dirty=True
            draw()

    def estimate():
        nonlocal points,selected,dirty
        proposal=asset.estimate(band.get())
        if len(proposal)>=3:
            points=proposal
            selected=None
            dirty=True
            draw()

    def save():
        nonlocal points,dirty,selected
        try:
            asset.save(points)
            points=list(asset.points)
            dirty=False
            selected=None
            draw()
        except (OSError,ValueError) as exc:
            messagebox.showerror("Cannot save mask",str(exc))

    def close():
        if not dirty or messagebox.askyesno("Discard edits?", "Close without saving?"):
            root.destroy()

    ttk.Button(sidebar,text="Estimate from alpha (review)",command=estimate).pack(fill="x",pady=4)
    ttk.Checkbutton(sidebar,text="Show collision overlay",variable=overlay,command=draw).pack(anchor="w",pady=4)
    ttk.Button(sidebar,text="Save collision mask",command=save).pack(fill="x",pady=(12,4))
    ttk.Button(sidebar,text="Reload saved mask",command=lambda:load(assets.index(asset))).pack(fill="x")
    ttk.Label(sidebar,textvariable=status,wraplength=200).pack(anchor="w",pady=12)
    ttk.Label(sidebar,text="Drag vertices to adjust.\nClick an edge to add a vertex.\nRight-click a vertex to remove it.\n\nThe saved shape is convex.\nReview rear corners manually.\nRestart the game after saving.",wraplength=205,justify="left").pack(anchor="w")
    listbox.bind("<<ListboxSelect>>",lambda e:load(listbox.curselection()[0]) if listbox.curselection() else None)
    canvas.bind("<Configure>",draw)
    canvas.bind("<Button-1>",press)
    canvas.bind("<B1-Motion>",drag)
    canvas.bind("<Button-3>",remove)
    root.protocol("WM_DELETE_WINDOW",close)
    if smoke:
        root.update()
        draw()
        root.after(250,root.destroy)
    root.mainloop()

if __name__ == "__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--validate",action="store_true",help="Check all mask atlases without opening a window")
    parser.add_argument("--smoke",action="store_true",help="Open and close the editor for a GUI smoke test")
    args = parser.parse_args()
    if args.validate:
        validate()
    else:
        run(args.smoke)
