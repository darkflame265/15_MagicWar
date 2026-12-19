"""Offline expedition layout review. Requires Pillow, NumPy, SciPy and the project Godot build."""
import argparse
import json
import math
import subprocess
import sys
import tempfile
from pathlib import Path
from collections import defaultdict

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd

import mw

STEP = 2  # world pixels per sample; widths are estimates, not physics verdicts
W, H = 2600, 1440


def snapshot(key, dest):
    log = dest / 'godot.log'
    cmd = [sys.executable, 'tools/run_quiet.py', '--low-priority', '--isolate-user-data',
           '--timeout', '25', '--log', str(log), 'godot', '--script',
           'res://tests/expedition_layout_audit.gd', '--', '--dev-maps', key, dest.name]
    result = subprocess.run(cmd, cwd=mw.ROOT, stdout=subprocess.DEVNULL)
    path = dest / 'layout.json'
    if result.returncode or not path.exists() or 'ERROR:' in log.read_text(encoding='utf8', errors='replace'):
        raise SystemExit(f'Godot audit failed: {log}')
    return json.loads(path.read_text(encoding='utf8'))


def repetitions(parts):
    # Connected groups of nearby copies. Structural repetitions require visual review only.
    copies = defaultdict(dict)
    for i, p in enumerate(parts):
        if 'source' in p and 'block' not in p:
            copies[p.get('texture'), tuple(p['source'])][i] = p['world']
    groups = []
    for boxes in copies.values():
        while boxes:
            i, box = boxes.popitem()
            ids, queue = [i], [box]
            while queue:
                x,y,w,h = queue.pop()
                for j, (a,b,c,d) in list(boxes.items()):
                    gap = math.hypot(max(0,a-x-w,x-a-c), max(0,b-y-h,y-b-d))
                    if gap <= 0.25 * min(w,h,c,d):
                        ids.append(j)
                        queue.append(boxes.pop(j))
            if len(ids) >= 3:
                groups.append(sorted(ids))
    return groups


def gaps(distance, indices, ids, limit, minimum):
    # Adjacent Voronoi regions of different footprints identify potential pinch points.
    # Retain one narrowest passable sample per pair, including the outer boundary (-1).
    nearest = ids[tuple(indices)]
    result = {}
    for axis in (0,1):
        a,b = [slice(None)]*2, [slice(None)]*2
        a[axis],b[axis] = slice(None,-1),slice(1,None)
        a,b = tuple(a),tuple(b)
        width = distance[a]+distance[b]+STEP
        mask = (nearest[a]!=nearest[b]) & (width<limit) & (width>=minimum)
        for y,x in zip(*np.nonzero(mask)):
            y2,x2 = y+(axis==0),x+(axis==1)
            pair = tuple(sorted((int(nearest[y,x])-2,int(nearest[y2,x2])-2)))
            # A shared corner or seam is not a passage: require opposing contact points.
            span = math.dist(indices[:,y,x],indices[:,y2,x2])*STEP
            if span < max(minimum,0.9*width[y,x]) or span >= limit:continue
            sample = (round(span,1),int(x*STEP),int(y*STEP))
            if pair not in result or sample < result[pair]:
                result[pair] = sample
    return [dict(parts=pair,width=w,at=[x,y]) for pair,(w,x,y) in sorted(result.items())]


def analyze(data, floor, dest):
    raster = Image.new('I',(W//STEP+1,H//STEP+1))
    draw = ImageDraw.Draw(raster)
    for i,p in enumerate(data['parts']):
        if 'audit_polygon' in p:
            draw.polygon([(round(x/STEP),round(y/STEP)) for x,y in p['audit_polygon']],fill=i+2)
    draw.rectangle((0,0,W//STEP,H//STEP),outline=1)
    ids = np.asarray(raster)
    dist,indices = nd.distance_transform_edt(ids==0,sampling=STEP,return_indices=True)
    radius = data['radius']
    diameter = radius*2
    labels,n = nd.label(dist>radius)  # four-neighbour flood; never squeeze diagonally
    def region(grid, point):
        x,y = point
        if not (0<=x<=W and 0<=y<=H):return 0
        return int(grid[round(y/STEP),round(x/STEP)])
    home = region(labels,data['start'])
    points = dict(start=data['start'],exit=data['exit'])
    if data.get('combat',True):
        points.update({f'squad{i}':[s['x'],s['y']] for i,s in enumerate(data.get('squads',[]))})
    blocked = [name for name,p in points.items() if not home or region(labels,p)!=home]
    routes = {}
    for r in [data['large_radius'],1.25*diameter,2*diameter,3*diameter,5*diameter]:
        grid,_ = nd.label(dist>r)
        # Test the main lane, not the depth of the spawn/exit pad at the field edge.
        def approach(point):
            x,y = point
            inset = r+STEP
            p = (min(max(x,inset),W-inset),min(max(y,inset),H-inset))
            if not home or region(labels,p)!=home:return 0
            return region(grid,p)
        start = approach(data['start'])
        routes[str(2*r)] = bool(start and approach(data['exit'])==start)
    narrow = gaps(dist,indices,ids,2.5*diameter,diameter)
    areas = np.bincount(labels.ravel())*STEP**2
    islands = [int(areas[i]) for i in range(1,n+1) if i!=home]
    core = dist[H//(4*STEP):3*H//(4*STEP),W//(4*STEP):3*W//(4*STEP)]
    core_blocked = round(100*float(np.mean(core<=radius)),1)
    colors = np.zeros((*dist.shape,3),dtype=np.uint8)
    colors[ids!=0] = (71,61,70)
    colors[dist>radius] = (194,62,83)
    if home:
        colors[labels==home] = (62,141,119)
        colors[(labels==home)&(dist<1.25*diameter)] = (189,144,60)
    view = Image.blend(floor.convert('RGB'),Image.fromarray(colors).resize((W,H),Image.Resampling.NEAREST),0.69)
    pen = ImageDraw.Draw(view)
    for item in narrow:
        x,y = item['at']; pen.ellipse((x-9,y-9,x+9,y+9),outline='#ffda66',width=3)
    for name,(x,y) in points.items():
        pen.ellipse((x-radius,y-radius,x+radius,y+radius),outline='white',width=3)
        pen.text((x,y+radius),name,fill='white',stroke_width=2,stroke_fill='black')
    view.save(dest/'walk.png')
    view.thumbnail((960,540));view.save(dest/'walk_small.png')
    return dict(blocked=blocked,isolated_areas_px2=islands,route_by_width_px=routes,
                center_unwalkable_percent=core_blocked,
                narrow_candidates=narrow,repeat_groups=repetitions(data['parts']),
                shots=data['shots'],edges=data['edges'],grid_px=STEP)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('key',choices=mw.STAGES)
    args = parser.parse_args()
    mw.OUT.mkdir(exist_ok=True,parents=True)
    dest = Path(tempfile.mkdtemp(prefix='audit-',dir=mw.OUT))
    data = snapshot(args.key,dest)
    _,ground,atlas = mw.layout(args.key)
    floor = mw.render_layout(data,ground,atlas,False)
    floor.save(dest/'world.png')
    report = analyze(data,floor,dest)
    pen = ImageDraw.Draw(floor)
    for part in data['parts']:
        if 'audit_polygon' in part:
            pen.polygon([tuple(pt) for pt in part['audit_polygon']],outline='#ff4980',width=3)
    floor.save(dest/'collision.png')
    unit = Image.open(mw.ROOT/'art/units/troops/miniature_atlas.webp').convert('RGBA').crop((0,0,112,80)).resize((70,50),Image.Resampling.LANCZOS)
    for y in range(100,H,300):
        for x in range(120,W,400):floor.alpha_composite(unit,(x-35,y-25))
    floor.save(dest/'scale.png')
    (dest/'report.json').write_text(json.dumps(report,ensure_ascii=False,indent=2),encoding='utf8')
    print(dest.relative_to(mw.ROOT), 'blocked:',report['blocked'],'islands:',len(report['isolated_areas_px2']),
          'gaps:',len(report['narrow_candidates']),'repeats:',len(report['repeat_groups']),
          'shots:',report['shots'],'edges:',report['edges'],'widths:',report['route_by_width_px'])
    if report['blocked'] or (data['edges'] and not data['shots']):raise SystemExit(1)


if __name__=='__main__':
    main()
