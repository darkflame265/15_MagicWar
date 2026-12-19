"""Small, local MagicWar workbench views. No game, build, model or network calls."""
import argparse
from contextlib import closing, contextmanager
import hashlib
import json
import re
import sqlite3
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'performance_reports/ai_dev'
STAGES = dict(road='IMPERIAL_ROAD', guild='ADVENTURER_GUILD', bridge='IMPERIAL_BRIDGE',
              camp='EXPEDITION_CAMP', plain='DUEL_PLAIN')
ISSUE = re.compile(r'error|warn|fail|exception|traceback|panic|fatal|assert|오류|실패|경고', re.I)
SYMBOL = re.compile(r'^\s*(?:(?:static|async)\s+)?(?:func|def|class_name|class|enum|signal|const|struct)\s+(\w+)|^\s*[\w:*&<> ]+\s+(\w+::\w+)\s*\(')


def local(name):
    path = (ROOT / str(name).removeprefix('res://')).resolve()
    if not path.is_relative_to(ROOT):
        raise ValueError('project paths only')
    return path


@contextmanager
def cache():
    OUT.mkdir(parents=True, exist_ok=True)
    with closing(sqlite3.connect(OUT / 'local.sqlite3', timeout=2)) as db, db:
        db.execute('CREATE TABLE IF NOT EXISTS items (kind TEXT, path TEXT, digest TEXT, value TEXT, PRIMARY KEY(kind,path))')
        yield db


def memo(db, kind, path, compute):
    # Cache only pure operations on these exact bytes. Not a runtime QA result.
    data = path.read_bytes()
    digest = hashlib.sha256(data).hexdigest()
    name = path.relative_to(ROOT).as_posix()
    row = db.execute('SELECT value FROM items WHERE kind=? AND path=? AND digest=?', (kind,name,digest)).fetchone()
    if row:
        return json.loads(row[0]), True
    value = compute(data)
    db.execute('INSERT OR REPLACE INTO items VALUES (?,?,?,?)', (kind,name,digest,json.dumps(value)))
    return value, False


def symbols(data):
    result = []
    for number, line in enumerate(data.decode('utf-8-sig').splitlines(), 1):
        match = SYMBOL.match(line[:512])
        if match:
            result.append((match[1] or match[2], number))
    return result


def layout(key):
    source = (ROOT / 'battlefield/content/layout.gd').read_text(encoding='utf8')
    match = re.search(r'^\s*"'+re.escape(key)+r'"\s*:\s*(\[.*?\])', source, re.M)
    if not match:
        raise ValueError('layout key not registered')
    return json.loads(match[1])


def find(term, scope):
    if not term.strip() or '\n' in term:
        raise ValueError('one nonempty symbol or literal required')
    if term in STAGES:
        stage = next(s for s in json.loads((ROOT / 'tools/engine6_content_contract.json').read_text(encoding='utf8'))['stages'] if s['id']==STAGES[term])
        files = layout(term)
        source = files[0] if local(files[0]).exists() else files[0]+' → battlefield/content/blockouts.json'
        print(stage['id'], source, stage['setup_source'], 'tests/'+stage['fixture'])
        print('battlefield/content/layout.gd · addons/magicwar/board.gd ·', *files[1:])
    # rg prefilters current sources, including untracked files; index just the hits.
    dirs = [str(local(scope))] if scope else ['battlefield','combat','native','ui','player','systems','addons/magicwar','tools','tests']
    pattern = ['-w','-e',term,'-e',STAGES[term]] if term in STAGES else ['-e',term]
    proc = subprocess.run(['rg','-ilF','-0','-g','*.{gd,h,hpp,cpp,py,ts}',*pattern,'--',*dirs], cwd=ROOT, stdout=subprocess.PIPE)
    if proc.returncode not in (0,1):
        raise RuntimeError('rg search failed')
    paths = sorted({local(s) for s in proc.stdout.decode().split('\0') if s},
                   key=lambda p:(term.lower() not in p.stem.lower(),p.relative_to(ROOT).as_posix()))
    rows = []
    with cache() as db:
        for path in paths[:48]:
            entries,_ = memo(db,'symbols-v1',path,symbols)
            hits = [(n,i) for n,i in entries if term.lower() in n.lower()]
            hits.sort(key=lambda item:item[0].lower()!=term.lower())
            exact = bool(hits and hits[0][0].lower()==term.lower())
            rows.append((not exact,not hits,path.relative_to(ROOT).as_posix(),hits))
    for _,_,name,hits in sorted(rows)[:10]:
        print(name, ', '.join(f'{n}:{i}' for n,i in hits[:3]) or '(참조 후보)')
    print(f'일치 파일 {len(paths)}, 색인 {len(rows)}, 표시 {min(len(rows),10)} · 정의는 후보, 호출부는 rg로 확인')


def syntax(data, suffix):
    if suffix=='.py':
        compile(data,'<source>','exec',dont_inherit=True)
        return []
    doc = json.loads(data)
    if not isinstance(doc,dict) or not isinstance(doc.get('parts'),list):
        return []
    return sorted({v for obj in [doc,*doc['parts']] if isinstance(obj,dict) for k in ('floor','texture')
                   if isinstance(v:=obj.get(k),str) and v.startswith('res://')})


def check(names):
    from ai_workbench import plan
    paths = [local(n) for n in names]
    advice = plan([p.relative_to(ROOT).as_posix() for p in paths])
    print('검사 후보(미실행):', ','.join(advice['quick_cases']) or '직접 선정',
          'native='+str(advice['native_build_required']), 'visual='+str(advice['rendered_review_recommended']))
    with cache() as db:
        for path in paths:
            if path.suffix not in ('.py','.json') or not path.is_file():
                print(path.name, '별도 검사 필요'); continue
            kind = 'parse-v1:'+path.suffix+sys.version+str(sys.flags.optimize)
            try:
                refs,hit = memo(db,kind,path,lambda b:syntax(b,path.suffix))
            except (ValueError,SyntaxError) as exc:
                raise ValueError(f'{path.relative_to(ROOT)}: {exc}') from exc
            for ref in refs:  # never cache dependency existence
                if not local(ref).is_file():
                    raise FileNotFoundError(ref)
            print(path.name,'구문 OK'+(' (캐시)' if hit else ''),f'명시 텍스처 {len(refs)}개 존재 확인' if refs else '')


def log(path):
    count = n = 0
    tail = []
    with local(path).open(encoding='utf-8-sig', errors='replace') as stream:
        for n,line in enumerate(stream,1):
            line = line.strip()
            if not line: continue
            text = f'{n}: {line[:220]}' + ('…' if len(line)>220 else '')
            if ISSUE.search(line):
                count += 1
                if count<=5: print(text)
            tail = tail[-1:]+[text]
    print(f'{n}행 · 진단 후보 {count}건 (성공 판정 아님) · 원본 {path}')
    print(*tail,sep='\n')


def art(name, collision):
    from PIL import Image
    if name in STAGES:
        source,ground,atlas = layout(name)
    else:
        source,ground,atlas = name,'',''
    data = json.loads(local(source).read_text(encoding='utf8'))
    if not data.get('floor',ground) or 'fallback' in data:
        raise ValueError('no painted layout; check blockouts')
    if any('block' in part and part['block'] != '#00000000' for part in data['parts']):
        raise ValueError('no floor; blockout only')
    floor = render_layout(data,ground,atlas,collision)
    OUT.mkdir(parents=True,exist_ok=True)
    dest = Path(tempfile.mkdtemp(dir=OUT,prefix='preview-'))
    floor.save(dest/'world.png'); floor.thumbnail((960,540),Image.Resampling.LANCZOS);floor.save(dest/'small.png')
    print('원정 JSON 정적 합성 · 런타임 확장/승인 아님',dest.relative_to(ROOT).as_posix()+'/small.png',len(data['parts']),'parts')


def render_layout(data,ground,atlas,collision):
    from PIL import Image, ImageDraw
    images = {}
    def texture(path):
        if path not in images:
            with Image.open(local(path)) as src: images[path] = src.convert('RGBA')
        return images[path]
    path = data.get('floor',ground)
    floor = (texture(path).resize((2600,1440),Image.Resampling.LANCZOS) if path
             else Image.new('RGBA',(2600,1440),'#676952'))
    polygons = []
    for part in data['parts']:
        if 'block' in part:
            if part['block'] != '#00000000':
                x,y,w,h = part['world']
                ImageDraw.Draw(floor).rectangle((x,y,x+w,y+h),fill=part['block'])
        else:
            x,y,w,h = map(round,part['source']); a,b,c,d = map(round,part['world'])
            image = texture(part.get('texture',atlas))
            if min(w,h,c,d)<=0 or max(c,d)>8192 or min(x,y)<0 or x+w>image.width or y+h>image.height:
                raise ValueError(f'invalid part: {part.get("name")}')
            floor.alpha_composite(image.crop((x,y,x+w,y+h)).resize((c,d),Image.Resampling.LANCZOS),(a,b))
        if collision and part.get('solid',True):
            a,b,c,d = part['footprint']
            polygons.append([(a+u*c,b+v*d) for u,v in part.get('shape',[(0,0),(1,0),(1,1),(0,1)])])
    for points in polygons: ImageDraw.Draw(floor).polygon(points,outline='#ff4980',width=4)
    return floor


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    cmds = ap.add_subparsers(dest='cmd',required=True)
    q=cmds.add_parser('find');q.add_argument('term');q.add_argument('scope',nargs='?')
    cmds.add_parser('check').add_argument('paths',nargs='+')
    cmds.add_parser('log').add_argument('path')
    q=cmds.add_parser('art');q.add_argument('name');q.add_argument('--collision',action='store_true')
    a=ap.parse_args()
    if a.cmd=='find': find(a.term,a.scope)
    elif a.cmd=='check': check(a.paths)
    elif a.cmd=='log': log(a.path)
    elif a.cmd=='art': art(a.name,a.collision)


if __name__=='__main__':
    for stream in (sys.stdout, sys.stderr):
        stream.reconfigure(encoding='utf-8')
    try: main()
    except (OSError,ValueError,KeyError,SyntaxError,RuntimeError,sqlite3.Error) as exc:
        sys.exit(f'mw: {exc}')
