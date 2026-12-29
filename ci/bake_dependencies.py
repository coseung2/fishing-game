"""Conservative source graph audit for the map bake fingerprints.

GDScript literals and class_name references are followed even through approved
runtime-only paths; they are not execution tracing. The catalog's dispatch
list and Baked's coverage table are metadata, not edges to all the other maps.
Dynamic calls are reviewed by exact call expression and occurrence count.
Changes to variables supplying an unchanged dynamic expression require manual
review; static signatures cannot resolve arbitrary runtime value flow.
This is a source-key guard, not an execution trace: scene-attached scripts,
data-driven dispatch, and imported/binary assets still require manual review
and rebaking. A reviewed exception is not permission to stop traversing its
dependencies; revise reasons only after checking the actual callback inputs.
Use --inventory to inspect the discovered graph before reviewing new paths.
"""
from __future__ import annotations
import argparse
import collections
import json
import posixpath
from pathlib import Path
import re

TOKEN = re.compile(r'#[^\n]*|"""(?:\\.|[\s\S])*?"""|\'\'\'(?:\\.|[\s\S])*?\'\'\'|"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'|[A-Za-z_][A-Za-z_0-9]*|\S')
BAKED = 'res://maps/Baked.gd'
CATALOG = 'res://maps/MapCatalog.gd'


def tokens(source):
    return [m.group() for m in TOKEN.finditer(source) if not m.group().startswith('#')]


def string(t):
    return t[1:-1] if t[:1] in ('"', "'") and not t.startswith(('"""', "'''")) else None


def _block(ts, i):
    """Return balanced bracket tokens, including delimiters; fail closed."""
    pairs = {'(': ')', '[': ']', '{': '}'}
    if ts[i] not in pairs:
        raise ValueError('expected literal bracket block')
    stack = []
    for j in range(i, len(ts)):
        token = ts[j]
        if token in pairs:
            stack.append(pairs[token])
        elif token in pairs.values():
            if not stack or stack.pop() != token:
                raise ValueError('unbalanced literal block')
            if not stack:
                return ts[i:j + 1]
    raise ValueError('unterminated literal block')


def constant_block(ts, name):
    for i in range(len(ts)-3):
        if ts[i:i+2] == ['const', name]:
            j = i+2
            while j < len(ts) and ts[j] != '=':
                j += 1
            return _block(ts, j + 1)
    raise ValueError(f'missing constant {name}')


def literal_paths(ts):
    return {v for t in ts if (v := string(t)) and v.startswith('res://') and v.endswith('.gd') and '%' not in v}


def coverage(ts):
    shared = literal_paths(constant_block(ts, 'SHARED'))
    table = constant_block(ts, 'ALSO')
    also = {}
    i = 1
    while i < len(table)-1:
        if table[i] == ',': i += 1; continue
        map_id = string(table[i])
        if not map_id or table[i+1] != ':': raise ValueError('invalid ALSO entry')
        value = _block(table, i+2)
        if map_id in also: raise ValueError(f'duplicate ALSO key {map_id}')
        also[map_id] = literal_paths(value)
        i += 2 + len(value)
    return shared, also


def map_roots(ts):
    table = constant_block(ts, 'PLACES')
    out = {}
    i = 1
    while i < len(table)-1:
        if table[i] == ',': i += 1; continue
        entry = _block(table, i)
        fields = {}
        for j in range(len(entry)-2):
            name = string(entry[j])
            if name in ('id', 'script') and entry[j+1] == ':':
                fields[name] = string(entry[j+2])
        if not fields.get('id') or not fields.get('script') or fields['id'] in out:
            raise ValueError('bad catalog map id/script')
        out[fields['id']] = fields['script']
        i += len(entry)
    return out


# A fixed non-script suffix is proof only that this direct load does not
# target a GDScript; scene-attached scripts and imported asset recipes need
# their own review, as do code-generated paths without a fixed suffix.
ASSET_SUFFIXES = ('.glb','.gltf','.tscn','.scn','.tres','.res','.obj','.webp','.png','.jpg','.jpeg','.hdr','.exr','.ogg','.wav','.gdshader','.gdshaderinc','.import','.json','.ttf','.otf','.mp3')


def known_asset_expression(arg):
    if not arg or 'if' in arg or 'else' in arg: return False
    tail = string(arg[-1])
    if tail and tail.lower().endswith(ASSET_SUFFIXES) and '+' in arg:
        return True
    first = string(arg[0])
    return bool(first and first.lower().endswith(ASSET_SUFFIXES) and len(arg)>1 and arg[1]=='%')


def literal_constants(scan):
    out={}
    for i in range(len(scan)-3):
        if scan[i] != 'const': continue
        name=scan[i+1]
        j=i+2
        while j<min(i+8,len(scan)) and scan[j] not in ('=','const','func','var'):
            j+=1
        if j+1<len(scan) and scan[j]=='=' and (value:=string(scan[j+1])) is not None:
            if j+2==len(scan) or scan[j+2] not in ('+','%','if','else','[','.'):
                out[name]=value
    return out


def source_graph(root):
    all_tokens = {f'res://{f.relative_to(root).as_posix()}': tokens(f.read_text(encoding='utf-8'))
                  for f in root.rglob('*.gd') if not any(part.startswith('.') for part in f.relative_to(root).parts)}
    script_uids = {}
    for path in all_tokens:
        uid_file = root / (path[6:] + '.uid')
        if not uid_file.is_file(): continue
        uid = uid_file.read_text(encoding='utf-8').strip()
        if not uid.startswith('uid://'): raise ValueError(f'invalid script UID {path}')
        if uid in script_uids and script_uids[uid] != path: raise ValueError(f'duplicate script UID {uid}')
        script_uids[uid] = path
    classes = {}
    for path, ts in all_tokens.items():
        for i,t in enumerate(ts[:-1]):
            if t == 'class_name':
                name = ts[i+1]
                if name in classes and classes[name] != path: raise ValueError(f'duplicate class_name {name}')
                classes[name] = path
    edges, dynamic = {}, {}
    for path, ts in all_tokens.items():
        deps = {classes[t] for t in ts if t in classes and classes[t] != path}
        # Remove exactly metadata constant blocks, not the remainder of these files.
        scan = list(ts)
        for name in ({BAKED: ('SHARED','ALSO'), CATALOG: ('PLACES',)}.get(path, ())):
            body = constant_block(scan, name)
            for i in range(len(scan)-len(body)+1):
                if scan[i:i+len(body)] == body:
                    scan[i:i+len(body)] = ['{','}']
                    break
        deps.update(literal_paths(scan))
        # Relative script literals in extends/load/preload are resolved within
        # the owning source directory. Other relative asset strings are not
        # assumed to be script references.
        for i,t in enumerate(scan):
            v=string(t)
            if not v or not v.endswith('.gd') or v.startswith(('res://','uid://')) or '%' in v: continue
            if (i and scan[i-1]=='extends') or (i>=2 and scan[i-1]=='(' and scan[i-2] in ('load','preload','load_threaded_request')):
                relative=posixpath.normpath(posixpath.join(posixpath.dirname(path[6:]),v))
                if not relative.startswith('../') and not relative.startswith('/'):
                    deps.add('res://'+relative)
        edges[path] = deps
        dyn = collections.Counter()
        function = '(top)'
        # Plain constant aliases are known exact input strings, including
        # constants for GLB/shader paths and literal script dependencies.
        constants = literal_constants(scan)
        for i,t in enumerate(scan[:-1]):
            if t == 'extends' and (parent := string(scan[i+1])) and parent.startswith('uid://'):
                if parent in script_uids:
                    deps.add(script_uids[parent])
                else:
                    dyn[f'(top)|extends|{scan[i+1]}'] += 1
            if t == 'func' and scan[i+1] != '(': function = scan[i+1]
            if t not in ('load','preload','load_threaded_request') or scan[i+1] != '(' or (i and scan[i-1]=='func'): continue
            call = _block(scan,i+1)
            arg, depth = [], 0
            for x in call[1:-1]:
                if x == ',' and depth == 0: break
                if x in ('(','[','{'): depth += 1
                elif x in (')',']','}'): depth -= 1
                arg.append(x)
            if len(arg)==1:
                value=string(arg[0]) or constants.get(arg[0])
                if value in script_uids:
                    deps.add(script_uids[value])
                    continue
                if value and '%' not in value and not value.startswith('uid://'):
                    if value.endswith('.gd'):
                        if value.startswith('res://'):
                            deps.add(value)
                            continue
                        relative = posixpath.normpath(posixpath.join(posixpath.dirname(path[6:]), value))
                        if not relative.startswith(('../', '/')):
                            deps.add('res://'+relative)
                            continue
                    elif value.lower().endswith(ASSET_SUFFIXES):
                        continue
            if known_asset_expression(arg): continue
            # A dynamic path still needs a review even if its current suffix
            # happens to be .webp; exact expression change invalidates review.
            receiver = scan[i-2] + '.' if i>=2 and scan[i-1]=='.' else ''
            dyn[f'{function}|{receiver}{t}|'+ ' '.join(arg)] += 1
        dynamic[path] = dyn
    return all_tokens, edges, dynamic


def analyze(root):
    all_tokens, edges, dynamic = source_graph(root)
    shared, also = coverage(all_tokens[BAKED])
    maps = map_roots(all_tokens[CATALOG])
    closures = {}
    for place, script in maps.items():
        seen, todo = set(), [script]
        while todo:
            node = todo.pop()
            if node in seen: continue
            seen.add(node)
            todo.extend(edges.get(node, set())-seen)
        closures[place] = {'root':script,'reachable':sorted(seen),
                           'missing':sorted(seen-shared-also.get(place,set())-{script})}
    reachable = set().union(*(set(v['reachable']) for v in closures.values()))
    dyn = {path: dict(dynamic[path]) for path in sorted(reachable) if dynamic.get(path)}
    absent = sorted(reachable-set(all_tokens))
    return closures, dyn, absent


def audit(root, manifest):
    closures, dynamic, absent = analyze(root)
    errors = [f'missing script source: {x}' for x in absent]
    if manifest.get('version')!=1 or set(manifest)!={'version','common','maps','dynamic'}:
        return errors+['bad dependency exception manifest schema']
    common, places, reviewed = manifest['common'],manifest['maps'],manifest['dynamic']
    if not all(isinstance(x,dict) for x in (common,places,reviewed)):
        return errors+['exception sections must be objects']
    for place in sorted(set(places)-set(closures)): errors.append(f'unknown map exception: {place}')
    used_common=set()
    for place,row in closures.items():
        pending=set(row['missing']); local=places.get(place,{})
        if not isinstance(local,dict): errors.append(f'bad map exception: {place}');continue
        for path in sorted(pending-set(common)-set(local)): errors.append(f'{place}: uncovered dependency {path}')
        for path in sorted(set(local)-pending): errors.append(f'{place}: stale local exception {path}')
        for path in sorted(set(local)&set(common)): errors.append(f'{place}: duplicate common exception {path}')
        used_common.update(pending&set(common))
        for path,reason in local.items():
            if not isinstance(reason,str) or not reason.strip(): errors.append(f'{place}: missing reason {path}')
    for path in sorted(set(common)-used_common): errors.append(f'stale common exception {path}')
    for path in sorted(common):
        if any(path not in row['reachable'] for row in closures.values()): errors.append(f'common exception is not a shared reachable path: {path}')
    for path,reason in common.items():
        if not isinstance(reason,str) or not reason.strip(): errors.append(f'empty common reason {path}')
    for path,calls in dynamic.items():
        accepted=reviewed.get(path,{})
        if not isinstance(accepted,dict): errors.append(f'bad dynamic review {path}');continue
        for signature,count in calls.items():
            rec=accepted.get(signature)
            if not isinstance(rec,dict) or set(rec)!={'count','reason'} or rec['count']!=count or not isinstance(rec['reason'],str) or not rec['reason'].strip():
                errors.append(f'{path}: unreviewed dynamic load ({count}) {signature}')
        for signature in sorted(set(accepted)-set(calls)): errors.append(f'{path}: stale dynamic exception {signature}')
    for path in sorted(set(reviewed)-set(dynamic)): errors.append(f'stale dynamic path {path}')
    return errors


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--project',type=Path,default=Path(__file__).resolve().parents[1]/'fishing_3d')
    parser.add_argument('--inventory',action='store_true')
    args=parser.parse_args()
    if args.inventory:
        closures,dynamic,absent=analyze(args.project)
        print(json.dumps({'maps':closures,'dynamic':dynamic,'absent':absent},indent=2));return
    manifest=json.loads((args.project/'maps/bake_dependency_exceptions.json').read_text(encoding='utf-8'))
    errors=audit(args.project,manifest)
    if errors:
        print('\n'.join(errors));raise SystemExit(1)
    print('BAKE_DEPENDENCIES: reviewed source graph matches key coverage')


if __name__=='__main__': main()
