"""Bake a real mountain's elevation into a small heightmap for the photoreal tier.

    python -I tools/scenery/dem_bake.py fuji

Downloads Terrarium elevation tiles (AWS Open Data "Terrain Tiles", built from
SRTM, GMTED2010, ETOPO1 and national DEMs; see the attribution line printed at
the end) around a summit, resamples them onto a square grid centred on the
summit and writes:

  assets/photoreal/<name>_dem.bin   uint16 little endian, N*N heights in
                                    decimetres above BASE (row-major, north
                                    first, west to east)
  assets/photoreal/<name>_dem.json  grid size, metres per cell, base and
                                    summit heights, source and attribution

Tiles are cached in ~/Sanbit-originals/dem. Pure Python + Pillow.
"""
import io, json, math, pathlib, sys, urllib.request
from PIL import Image

HERE = pathlib.Path(__file__).resolve().parent
OUT = HERE.parent.parent / 'assets' / 'photoreal'
CACHE = pathlib.Path.home() / 'Sanbit-originals' / 'dem'
URL = 'https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png'
ATTRIBUTION = ('Elevation: AWS Open Data Terrain Tiles (Mapzen/Tilezen), from SRTM (NASA), '
               'GMTED2010 (USGS), ETOPO1 (NOAA) and national DEMs; '
               'https://github.com/tilezen/joerd/blob/master/docs/attribution.md')

PLACES = {
    # Mt Fuji: summit (Kengamine), a 28 km square around it, 30 m tiles.
    'fuji': {'lat': 35.36072, 'lon': 138.72743, 'span_m': 28000.0, 'grid': 385, 'zoom': 12, 'base_m': 700.0},
}


def tile_xy(lat, lon, z):
    n = 2 ** z
    x = (lon + 180.0) / 360.0 * n
    y = (1.0 - math.asinh(math.tan(math.radians(lat))) / math.pi) / 2.0 * n
    return x, y


def fetch(z, x, y):
    CACHE.mkdir(parents=True, exist_ok=True)
    f = CACHE / f'terrarium_{z}_{x}_{y}.png'
    if not f.exists():
        req = urllib.request.Request(URL.format(z=z, x=x, y=y), headers={'User-Agent': 'scenery-engine/1.0'})
        f.write_bytes(urllib.request.urlopen(req, timeout=60).read())
    return Image.open(f).convert('RGB')


def main(name):
    p = PLACES[name]
    z = p['zoom']
    lat0, lon0 = p['lat'], p['lon']
    half = p['span_m'] / 2
    m_per_deg_lat = 111320.0
    m_per_deg_lon = 111320.0 * math.cos(math.radians(lat0))
    north, south = lat0 + half / m_per_deg_lat, lat0 - half / m_per_deg_lat
    west, east = lon0 - half / m_per_deg_lon, lon0 + half / m_per_deg_lon
    x0, y0 = tile_xy(north, west, z)
    x1, y1 = tile_xy(south, east, z)
    tx0, ty0, tx1, ty1 = int(x0), int(y0), int(x1), int(y1)
    W, H = (tx1 - tx0 + 1) * 256, (ty1 - ty0 + 1) * 256
    mosaic = Image.new('RGB', (W, H))
    for ty in range(ty0, ty1 + 1):
        for tx in range(tx0, tx1 + 1):
            mosaic.paste(fetch(z, tx, ty), ((tx - tx0) * 256, (ty - ty0) * 256))
    px = mosaic.load()

    def height_at(fx, fy):
        # Bilinear over decoded Terrarium heights (R*256 + G + B/256 - 32768).
        ix, iy = int(fx), int(fy)
        ax, ay = fx - ix, fy - iy
        def h(i, j):
            r, g, b = px[min(max(i, 0), W - 1), min(max(j, 0), H - 1)]
            return r * 256.0 + g + b / 256.0 - 32768.0
        return (h(ix, iy) * (1 - ax) + h(ix + 1, iy) * ax) * (1 - ay) + (h(ix, iy + 1) * (1 - ax) + h(ix + 1, iy + 1) * ax) * ay

    N = p['grid']
    cell = p['span_m'] / (N - 1)
    base = p['base_m']
    heights = []
    top = -1e9
    for j in range(N):
        lat = north - (j * cell) / m_per_deg_lat
        for i in range(N):
            lon = west + (i * cell) / m_per_deg_lon
            fx, fy = tile_xy(lat, lon, z)
            v = height_at((fx - tx0) * 256.0, (fy - ty0) * 256.0)
            top = max(top, v)
            heights.append(max(0, min(65535, int(round((v - base) * 10.0)))))
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / f'{name}_dem.bin').write_bytes(b''.join(h.to_bytes(2, 'little') for h in heights))
    meta = {'grid': N, 'cell_m': cell, 'base_m': base, 'summit_m': round(top, 1), 'lat': lat0, 'lon': lon0,
            'zoom': z, 'source': URL, 'attribution': ATTRIBUTION}
    (OUT / f'{name}_dem.json').write_text(json.dumps(meta, indent=1), encoding='utf8')
    print(json.dumps(meta, ensure_ascii=False))


if __name__ == '__main__':
    main(sys.argv[1] if len(sys.argv) > 1 else 'fuji')
