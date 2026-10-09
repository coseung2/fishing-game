"""Author the harbor world at native 32px scale, with explicit terrain semantics.

Reuses raster art. Geometry, collision, habitats, object anchors and art bindings
are separate. No enlarged edge tiles, baked backgrounds, or screenshot inputs.
"""
from __future__ import annotations
from collections import deque
from copy import deepcopy
from pathlib import Path
import json
import math
import random

ROOT = Path(__file__).resolve().parents[1]
MAPS = ROOT / 'godot_fishing_aquarium/assets/maps'
WIDTH, HEIGHT, TILE = 256, 144, 32
SEED = 610032
ATLAS = 'res://assets/tilesets/map_tiles_fishery_generated_v07.png'
TREE_ATLAS = 'res://assets/props/harbor_trees_v01.png'
WATER = {7, 8, 9, 10}
DIRS = [(0,-1),(1,0),(0,1),(-1,0)]


def grid(value=0):
    return [[value for _ in range(WIDTH)] for _ in range(HEIGHT)]


def in_bounds(x, y):
    return 0 <= x < WIDTH and 0 <= y < HEIGHT


def ellipse(x, y, cx, cy, rx, ry):
    angle = math.atan2((y-cy)/ry, (x-cx)/rx)
    radius = 1 + .045*math.sin(angle*5+.7) + .025*math.cos(angle*9)
    return ((x-cx)/rx)**2 + ((y-cy)/ry)**2 < radius**2


def segment_distance(x, y, a, b):
    dx, dy = b[0]-a[0], b[1]-a[1]
    t = max(0, min(1, ((x-a[0])*dx+(y-a[1])*dy)/(dx*dx+dy*dy)))
    return math.hypot(x-a[0]-t*dx, y-a[1]-t*dy)


def build(seed=SEED):
    rng = random.Random(seed)
    old = json.loads((MAPS / 'fishery_overworld_tilemap_v29.json').read_text(encoding='utf-8'))
    ground, depth, habitat = grid(), grid(-1), grid('')
    path = grid(False)
    for y in range(HEIGHT):
        for x in range(WIDTH):
            coast = 188 + 7*math.sin(y/17) + 3*math.sin(y/5.7)
            river = 111 + 9*math.sin(y/19) + 3*math.sin(y/7)
            lake = ellipse(x,y,62,65,24,20) or ellipse(x,y,52,23,10,8)
            river_water = abs(x-river) < 3.5
            outlet = 79 <= x <= 118 and abs(y-(64+2*math.sin(x/9))) < 2.5
            estuary = 109 <= x <= coast+1 and abs(y-(105+5*math.sin(x/18))) < 4
            if x > coast:
                habitat[y][x] = 'sea'
            elif lake:
                habitat[y][x] = 'lake'
            elif river_water or outlet or estuary:
                habitat[y][x] = 'river'
            ground[y][x] = 7 if habitat[y][x] else (1 if rng.random() < .075 else 0)

    # Breadth-first distance from land keeps the depth contours coherent.
    distance = grid(999)
    queue = deque()
    for y in range(HEIGHT):
        for x in range(WIDTH):
            if not habitat[y][x]:
                distance[y][x] = 0
                queue.append((x,y))
    while queue:
        x,y = queue.popleft()
        for dx,dy in DIRS:
            nx,ny = x+dx,y+dy
            if in_bounds(nx,ny) and distance[ny][nx] > distance[y][x]+1:
                distance[ny][nx] = distance[y][x]+1
                queue.append((nx,ny))
    for y in range(HEIGHT):
        for x in range(WIDTH):
            if habitat[y][x]:
                d = distance[y][x]
                ground[y][x] = 7 if d < 4 else 8 if d < 7 else 9
                depth[y][x] = round(min(7.8, .8+d*.45), 2)

    routes = [
        [(16,65),(28,65),(39,65)],
        [(26,65),(26,55),(20,52)],
        [(26,65),(22,78),(32,89),(60,91),(90,91),(105,85),(130,85),(157,82),(185,83)],
        [(26,55),(30,43),(35,34),(42,29),(46,27)],
        [(35,34),(67,34),(82,40),(100,40),(130,40),(162,48),(181,55)],
        [(162,48),(160,66),(157,82)],
    ]
    for route in routes:
        for a,b in zip(route,route[1:]):
            for y in range(max(1,min(a[1],b[1])-3),min(HEIGHT-1,max(a[1],b[1])+4)):
                for x in range(max(1,min(a[0],b[0])-3),min(WIDTH-1,max(a[0],b[0])+4)):
                    if segment_distance(x,y,a,b) <= 1.25:
                        # Short river crossings use planks, lake routes stay on land.
                        if habitat[y][x] == 'lake':
                            continue
                        ground[y][x] = 13 if habitat[y][x] else 3
                        path[y][x] = True
    for x0,y0,x1,y1 in [(35,64,46,66),(41,26,47,28),(181,82,198,84)]:
        for y in range(y0,y1+1):
            for x in range(x0,x1+1):
                ground[y][x] = 13
                path[y][x] = True

    # One-cell shoreline accents. They never replace the semantic water grid.
    shore, transforms = grid(-1), grid()
    for y in range(1,HEIGHT-1):
        for x in range(1,WIDTH-1):
            if ground[y][x] not in WATER:
                continue
            land = [ground[y+dy][x+dx] not in WATER and ground[y+dy][x+dx] != 13 for dx,dy in DIRS]
            if land[0]:
                shore[y][x] = 11
            elif land[2]:
                shore[y][x],transforms[y][x] = 11,8192
            elif land[3]:
                shore[y][x] = 12
            elif land[1]:
                shore[y][x],transforms[y][x] = 12,4096

    props = deepcopy(old['props'])
    props['items'] = []
    # Independent atlas entries allow real trees instead of shrub aliases.
    props['asset_sources'] = {kind:{'texture':TREE_ATLAS,'region':rect} for kind,rect in {
        'oak':[0,0,627,627], 'spruce':[627,0,627,627],
        'maple':[0,627,627,627], 'willow':[627,627,627,627]}.items()}
    blocked = set()
    occupied = []
    def prop(kind,x,y,scale=1.0,solid=False):
        props['items'].append({'kind':kind,'position':[round(x*TILE+16),round(y*TILE+16)],'scale':scale})
        if solid:
            blocked.add((round(x),round(y)))

    # A readable lakeside village, short walk from spawn to the first pier.
    for kind,x,y,scale in [
        ('tackle_stall',23,60,1.8),('tackle_stall',18,69,1.35),
        ('fishing_sign',35,62,.9),('bait_bucket',25,61,.7),
        ('barrel_crate',20,60,.8),('net_stand',20,69,.85),
        ('dock_lantern',38,63,.9),('dock_lantern',46,66,.9),
        ('fish_crate',40,65,.7),('mooring_rope',43,66,.6),
        ('fishing_sign',42,25,.8),('dock_lantern',46,25,.8),
        ('dock_lantern',184,81,1),('dock_lantern',197,84,1),
        ('barrel_crate',182,85,.9),('tackle_stall',179,79,1.6),
    ]:
        prop(kind,x,y,scale,kind == 'tackle_stall')
        occupied.append((x,y))

    for _ in range(7000):
        x,y = rng.randrange(3,186),rng.randrange(4,HEIGHT-3)
        if ground[y][x] not in (0,1) or (15<x<37 and 54<y<75):
            continue
        if any(path[ny][nx] or ground[ny][nx] in WATER for nx,ny in [(x+dx,y+dy) for dx in range(-2,3) for dy in range(-2,3)] if in_bounds(nx,ny)):
            continue
        if any((x-px)**2+(y-py)**2 < 11 for px,py in occupied):
            continue
        # Dense groves frame open trails; no prop scales are changed by map extent.
        kind = rng.choices(['oak','spruce','maple','willow'],[45,30,15,10])[0]
        prop(kind,x,y,rng.choice([.25,.28125,.3125]),True)
        occupied.append((x,y))
        if len(occupied) >= 620:
            break
    for _ in range(2400):
        x,y = rng.randrange(2,WIDTH-2),rng.randrange(2,HEIGHT-2)
        if path[y][x]:
            continue
        if ground[y][x] in (0,1) and any(ground[y+dy][x+dx] in WATER for dx,dy in DIRS):
            prop(rng.choice(['reed_cluster','boulder']),x,y,.55)
        elif ground[y][x] in (0,1) and rng.random() < .17:
            prop('small_shrub',x,y,.4)

    # Keep gameplay anchors out of prop collision.
    anchors = {'spawn':[28,65],'lake_pier':[45,65],'forest_pond':[46,27],'sea_pier':[196,83],'river_bridge':[110,40]}
    for ax,ay in anchors.values():
        for y in range(ay-1,ay+2):
            for x in range(ax-1,ax+2):
                blocked.discard((x,y))

    result = {
        'name':'물빛 항구','tile_size':TILE,'width':WIDTH,'height':HEIGHT,
        'tileset':ATLAS,'tile_index':old['tile_index'],
        'tile_visual_overrides':{'3':17,'8':7,'9':7,'10':7},
        'spawn':{'x':28,'y':65},'seed':seed,'navigation_anchors':anchors,
        'layers':[
            {'name':'ground','z_index':-245,'cells':ground},
            {'name':'shore_transition_tiles','z_index':-240,'tileset':ATLAS,'cells':shore,'transforms':transforms},
            {'name':'detail_tiles','z_index':-238,'cells':grid(-1)},
        ],
        'props':props,'collision':old['collision'],
        'blocked_cells':[list(p) for p in sorted(blocked)],
        'depth_layer':depth,'habitat_layer':habitat,
        'hotspot_zones':[
            {'id':'village_lake','kind':'lake','x':38,'y':44,'w':50,'h':44,'interest_radius_px':192,'spawn_rate_mult':2,'max_duration':180,'weight':1},
            {'id':'forest_pond','kind':'lake','x':41,'y':14,'w':22,'h':20,'interest_radius_px':160,'spawn_rate_mult':1.5,'max_duration':180,'weight':1},
            {'id':'right_sea','kind':'sea','x':190,'y':0,'w':66,'h':144,'interest_radius_px':256,'spawn_rate_mult':2.5,'max_duration':180,'weight':1.5},
        ],
        'water_overlays':deepcopy(old['water_overlays']),
        'water_overlay_groups':[],
        'source_map':'fishery_overworld_tilemap_v29.json',
        'polish_notes':['Native-scale terrain; no nearest-neighbor enlargement.','Terrain IDs, water/depth/habitat and collisions remain independent of visual shoreline overlays.'],
    }
    result['water_overlays']['items'] = []
    for x,y in [(50,56),(61,70),(72,60),(51,22),(201,79),(204,96)]:
        keys = list(result['water_overlays']['atlas_regions'])
        result['water_overlays']['items'].append({'kind':keys[0],'position':[x*TILE,y*TILE],'alpha':.16})
    validate(result)
    return result


def validate(data):
    ground = data['layers'][0]['cells']
    blocked = set(map(tuple,data['blocked_cells']))
    start = tuple(data['navigation_anchors']['spawn'])
    seen,queue = {start},deque([start])
    while queue:
        x,y = queue.popleft()
        for dx,dy in DIRS:
            p = x+dx,y+dy
            if in_bounds(*p) and p not in seen and p not in blocked and ground[p[1]][p[0]] not in WATER:
                seen.add(p)
                queue.append(p)
    for label,pos in data['navigation_anchors'].items():
        assert tuple(pos) in seen, f'unreachable {label}: {pos}'
    assert len(seen) > 18000
    assert ground[start[1]][start[0]] not in WATER
    print(f'HARBOR_WORLD_VALID seed={data["seed"]} connected={len(seen)} props={len(data["props"]["items"])}')


if __name__ == '__main__':
    result = build()
    destination = MAPS / 'fishery_overworld_tilemap_v30.json'
    destination.write_text(json.dumps(result,ensure_ascii=False,separators=(',',':'))+'\n',encoding='utf-8')
    print(destination)
