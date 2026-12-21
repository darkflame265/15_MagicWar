"""Review standard 128px human troop sheets against actual field art, not portraits."""
from pathlib import Path
from statistics import mean
from PIL import Image, ImageChops, ImageDraw, ImageOps, ImageStat

PEERS = ('royal_archer', 'royal_mage', 'royal_cleric')
GROUND = 'art/environment/adventurer_guild/plaza.webp'
REFERENCES = [GROUND, 'art/units/civilians/travelers.webp', 'art/units/civilians/residents.webp',
              *[f'art/units/troops/{n}_atlas.webp' for n in PEERS]]
CELL = 128
DIRECTIONS = 5
SCALE = 54 / CELL


def standard(target, cell):
    return (cell == CELL and Path(target).parent.as_posix() == 'art/units/troops'
            and target.endswith('_atlas.webp'))


def tile(sheet, col, row=0):
    return sheet.crop((CELL*col, CELL*row, CELL*(col+1), CELL*(row+1)))


def metrics(frame):
    alpha = frame.getchannel('A').point(lambda a: 255 if a >= 128 else 0)
    x, y, r, b = alpha.getbbox()
    luma = frame.convert('L')
    count = alpha.histogram()[255]
    # Top third is only a proxy: hats and raised weapons still need visual review.
    crown = alpha.crop((x, y, r, y+max(1,(b-y)//3))).getbbox()
    return dict(width=(r-x)*SCALE, height=(b-y)*SCALE, foot=(b-64)*SCALE,
                area=count*SCALE**2, upper_width_ratio=(crown[2]-crown[0])/(b-y),
                luma=ImageStat.Stat(luma, alpha).mean[0],
                saturation=ImageStat.Stat(frame.convert('HSV').getchannel('S'), alpha).mean[0],
                bright=sum(luma.histogram(alpha)[180:])/count,
                contrast=ImageStat.Stat(luma, alpha).stddev[0])


def gait(a, b):
    # Premultiply before comparing: hidden RGB in transparent pixels isn't motion.
    diff = ImageChops.difference(a.convert('RGBa'), b.convert('RGBa'))
    channels = diff.split()
    mask = ImageChops.lighter(ImageChops.lighter(channels[0], channels[1]),
                              ImageChops.lighter(channels[2], channels[3])).point(lambda x: 255 if x > 18 else 0)
    return [mask.crop((0, top, CELL, bottom)).histogram()[255] for top, bottom in ((0, 80), (80, CELL))]


def review(folder, manifest, image, errors):
    refs = {r['path']: folder/r['attachment'] for r in manifest['references']}
    peers = [Image.open(refs[path]).convert('RGBA') for path in REFERENCES[-3:]]
    frames = manifest['frames']
    if image.size != (CELL*DIRECTIONS, CELL*(frames//DIRECTIONS)):
        raise ValueError('expected a five-column troop sheet')
    cells = [tile(image, i%5, i//5) for i in range(frames)]
    data = [metrics(t) for t in cells]
    baseline = {name: metrics(tile(peer, 0)) for name, peer in zip(PEERS, peers)}
    motion = [gait(cells[c+5], cells[c+10]) for c in range(5)]
    for col, (upper, lower) in enumerate(motion):
        if upper < 24 or lower < 24:
            errors.append(f'direction {col}: walking pair lacks upper or lower body movement')
        if max(abs(data[col+r]['foot']-data[col]['foot']) for r in (5,10)) > 3:
            errors.append(f'direction {col}: walking foot drift >3 world px')
    for row in range(0,frames,DIRECTIONS):
        silhouettes = {t.getchannel('A').point(lambda v: 255 if v>=128 else 0).tobytes()
                       for t in cells[row:row+DIRECTIONS]}
        if len(silhouettes) != DIRECTIONS:
            errors.append(f'row {row//DIRECTIONS}: directions share an identical silhouette')
    # Statistics are diagnostic, not style acceptance. Show both backgrounds and
    # mixed units at the same camera scale without stretching individual sprites.
    width, top = 1320, 40 + 128*(frames//5)
    board = Image.new('RGB', (width, top+548), '#282e38')
    d = ImageDraw.Draw(board)
    d.text((14,12), 'S   /   SE   /   E   /   NE   /   N      |     idle, steps, anticipation, release', fill='white')
    for i, color in enumerate(('#282e38','#bfc5c7')):
        x=10+660*i
        d.rectangle((x,36,x+640,top-4), fill=color)
        board.paste(image,(x,36),image)
    ground = Image.open(refs[GROUND]).convert('RGB')
    ground = ImageOps.fit(ground, (width,482))
    for idx, size in enumerate((108,36)):
        for k in range(11 if not idx else 33):
            c = k%5
            sheet = image if k%2 else peers[(k//2)%3]
            x = (60+120*k if not idx else 20+40*k)-size//2
            for row,y in ([(0,4),(0,122)] if not idx else [(1,241),(2,281),(0,321)]):
                unit = tile(sheet,c if not idx or not row else 2,row).resize((size,size),Image.Resampling.LANCZOS)
                ground.paste(unit,(x,y),unit)
    # Pair each direction with a peer in the same attack orientation.
    for col in range(DIRECTIONS):
        for side, sheet in enumerate((peers[col%len(peers)], image)):
            row = min(frames//5-1, 3+col%2) if side else 3+col%2
            unit = tile(sheet,col,row).resize((108,108),Image.Resampling.LANCZOS)
            ground.paste(unit,(24+260*col+112*side,365),unit)
    ground.paste(ImageOps.grayscale(ground.crop((0,118,width,236))), (0,118))
    board.paste(ground,(0,top))
    d.text((18,top+486),'Alternating existing / candidate | 4K, grayscale, 720p (estimated, not a game capture)',fill='white')
    d.text((18,top+509),'Idle W/H %.1f/%.1f, mean area %.0f; changed pixels per step (upper/lower) %s' %
           (data[0]['width'],data[0]['height'],mean(v['area'] for v in data[:5]),motion),fill='white')
    return board, {'baseline':baseline, 'cells':data,'walk_changed_pixels':motion}
