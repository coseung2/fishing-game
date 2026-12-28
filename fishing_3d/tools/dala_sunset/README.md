# 달아항 · 동지 일몰 시범 / Dal-a sunset pilot

**Optional real-game scene:** `godot --path fishing_3d res://maps/dala_sunset/DalaLake.tscn`. Choose play to begin at the registered viewpoint. Walk about 10 m south toward the OSM waterline, or use the normal R water-return key for the same shore: the photo point is 14.04 m inland, whereas normal game rules require ≤6 m. Coastline, player feet, camera and cast limits were not moved to make a cast look easier. Existing marine catch weights are a game setting, not a local survey. This place is not in the catalog; saves, shop and aquarium use `user://dala_sunset/`. Existing game/maps are not modified. All dimensions are metres, with no vertical exaggeration.

## What is measured, what is not

- Frozen GLO-30 tile N34E128, nominal 30 m DSM (1 arc second; here about 25 m E–W × 31 m N–S; vegetation and buildings may be included); 3600×3600 Float32, EPSG:4326, EGM2008 vertical. Exact [AWS COG](https://copernicus-dem-30m.s3.eu-central-1.amazonaws.com/Copernicus_DSM_COG_10_N34_00_E128_00_DEM/Copernicus_DSM_COG_10_N34_00_E128_00_DEM.tif): 5,970,354 bytes, SHA-256 `babf0edcea1bb270ceb3f3fb45aa095676f7555f6e9856ddb09111ac0c0e3b19`, ETag `4e2191e9356d80a8e0f74d4a0d472c39`. GLO-30 bilinear resampling at 10 m does **not** add 10 m survey accuracy.
- EPSG:32652 (WGS84 UTM52N), origin E445406, N3847522 (rounded from 34.7684 N, 128.4034 E); X=E−E0, Z=N0−N, ±450 m. Vertex centers 91×91, north row first. MapBase.ground draws 16,200 triangles and shares the mesh with walking collisions. Standard Walker uses an inscribed 449 m walk radius; corners are drawn but not walkable. Camera 34.7682 N, 128.40632 E = E445673.045057/N3847498.324599, X267.045057/Z23.675401, 1.59 m above drawn ground, azimuth 240°, pitch −0.11 rad, vertical FOV 68°, 1920×1080.
- OSM [way 22784245](https://www.openstreetmap.org/way/22784245), `natural=coastline`, `source=PGS`. Coarse vector, not a surveyed quay or an instantaneous waterline; time of high water / tide not verified. Input came from a narrow Overpass request (private.coffee, snapshot 2026-12-27T19:52:06Z; 19,799 bytes SHA-256 `6af766cf25ad48d636c439f4867ea5a71f638b0d0fbbc3f2f1e8f8eaeebc5243`):
  `[out:json][timeout:60];way["natural"="coastline"](34.760,128.396,34.777,128.421);out geom(34.755,128.390,34.783,128.427);`
  The output padding retains neighbouring vertices, not other features. Ordered vertices and source tags are shipped separately in the ODbL database `data/coast-source.json`. The local northern polygon closure is wholly outside the square and never counted as a coast segment. Checks on 51 in-square edges put land to the left and sea to the right in projected east/north coordinates.
- Y=0 is a design sea level, not a Korean tidal datum. At signed coast distance d≥10 m, land preserves the DSM; for 0<d<10 the resampled DSM height (floor 0.10 m) tapers to 0. Underwater only: `−min(0.15 × distance,18m)` is **synthetic gameplay bathymetry**, never measured depth or a navigation aid. 5,913 land and 2,368 sea vertices. Triangulated coast/height resolution and DSM–OSM disagreement limit near-shore accuracy.
- An independent 720-direction background **angular silhouette** is sampled from the same DEM, from the playable boundary to 15 km every 30 m with spherical-Earth curvature (R=6,371 km), 0.5° azimuth increments. No distant islands were hand-placed. It is a point-view horizon, not navigable terrain, bathymetry, atmospheric refraction or parallax-correct scenery away from the fixed camera.
- Proposed winter-solstice 17:10 KST lighting, clear/weak haze: approximate sun elevation +0.84°, azimuth 240.36°. No photo EXIF or same-day/actual weather claim. [Approved sunset comparison, photos 1, 2, 3, 5](https://damoat.com/spot/67a22579d854e85742983526). **Link only**, no copy, crop, downloading, embeddings or texture use. No verified same-view daylight baseline. Vegetation/buildings are not separately reconstructed from a surface raster. Actual quay materials, near-field details, and photo likeness are not verified; author cannot self-approve.

## Deterministic build

No network needed after acquiring lawful inputs. Do not run the parent terrain_rs executable (its default output is another map). From the repository root, with distinct, previously nonexistent output dirs:

```sh
P=fishing_3d/tools/dala_sunset
/usr/bin/python3 "$P/prepare.py" /sources/N34E128.tif /sources/coast.json /tmp/dala-prepared
rustc --edition=2021 -O "$P/main.rs" -o /tmp/dala-bake
/tmp/dala-bake /tmp/dala-prepared /tmp/dala-output
diff -ru /tmp/dala-output fishing_3d/maps/dala_sunset/data
rustc --edition=2021 --test "$P/main.rs" -o /tmp/dala-rust-tests && /tmp/dala-rust-tests
```

GDAL 3.10.3 + NumPy + GEOS and Rust 1.92.0 (std only). For a fresh Overpass response the exact response SHA generally changes even if the geometry has not: **do not replace the pin silently**. Use the bundled ODbL geometry and the offline replay procedure below or formally review a changed snapshot. `height.json` and `shore.json` are explicit decimal floats with canonical 33,124-byte little-endian Float32 checksums (same SHA-256 and Grid implementation as terrain_rs); readable source-control text, not binary/LFS pointers. Runtime verifies both hashes before building. No new binary assets or GLBs.

Headless actual scene regression (run on a disposable OS profile; Dummy audio):
```sh
godot --headless --audio-driver Dummy --path fishing_3d --script res://tools/dala_sunset/Verify.gd
```
Private Forward+ 1080p A/B: `--audio-driver Dummy --rendering-method forward_plus --path fishing_3d --script res://tools/dala_sunset/Capture.gd -- /absolute/new-capture-directory`. A/B keep GI off and toggle only the distant DSM silhouette. B/C keep that silhouette on and toggle Forward+ SDFGI; the candidate requests both, subject to normal graphics preferences. This is a controlled horizon contribution comparison, **not** a measured historical photo before/after. Do not compare software-renderer timing with Windows hardware performance. No GPU/RTX performance sign-off, photo parity, navigation-grade bathymetry, or production acceptance is implied. For licenses see map-local `Credits.txt`.

Offline replay: pass `fishing_3d/maps/dala_sunset/data/coast-source.json` as the second input to `prepare.py` instead of the raw Overpass HTTP response. Its ordered coordinates, metadata and SHA-256 are separately verified; outputs must be byte-identical.

Independent geometry audit: `/usr/bin/python3 fishing_3d/tools/dala_sunset/audit.py fishing_3d/maps/dala_sunset/data`. Against the input vector, the actual triangular surface's y=0 contour (1,251 samples) differs by median 1.737 m, P95 5.215 m and max 9.154 m. This describes interpolation agreement only, not survey accuracy against the real coast.

### Candidate verification and remaining gates (2026-12-28 KST)

On Godot 4.6.2.stable.official.71f334935 Linux, actual headless title → play, registered scene, private save paths, 8,281 vertices, generated-vs-mesh heights, 169 off-vertex physics rays (max error 0.000099 m), actual Walker movement (9.983 m to +4.140 m inland), blocked cast from the registered photo point, two accepted normal casts from shore (0.7/1.6 s; synthetic 1.352/3.094 m depth), touchdown/wait both: 23 checks, no failures. A comparison with the untouched base Lake shows the same exit-only CanvasItem/ObjectDB warnings (same Node3D/VBoxContainer/Object types). The shaders' resource declarations parsed; no visual shader compilation/approval claim.

No real Forward+ image or frame time was available in this cloud executor. The official 4.6.2 headless display exposes dummy rendering only; Xvfb could not open its local display socket. The GIS diagnostic is not a screenshot. Windows 4.6.2 Forward+ 1080p A/B/C, hardware frame timing, independent photo comparison and user approval remain required. No real daytime photo from this precise viewpoint or exact date/EXIF was verified. No builds, catalog changes or release were performed.
