# Map Type TileMapLayer Asset Contract

This is the production contract for map-type-specific terrain assets. It exists to stop placeholder generation loops and keep the next pass focused on usable Godot `TileMapLayer` art.

## Non-Negotiables

- Do not build map-type assets with procedural Pillow/vector/noise scripts.
- Do not make map types by recoloring the same atlas.
- Do not promote contact sheets without Godot-rendered test maps.
- Do not mix 16px and 32px tile art in one runtime tileset.
- Do not change collision, fish zones, or prop placement just to fit a visual experiment.

The asset source must be visual-first: an authored raster sheet, reviewed AI draft sheet, marketplace/open asset with compatible license, or hand-painted tile source. Scripts may slice, clean, validate, and package only after a source sheet is accepted.

## Current Runtime Choice

The active basemap currently uses a `16x16` visual tile grid with layered `TileMapLayer` data:

- `ground`
- `water_base`
- `shore_detail_overlay`
- `water_life_overlay`

Older 32px production notes still matter for style discipline, but new map-type assets should match the current basemap contract unless a separate migration decision says otherwise.

## Shared Layer Contract

Each map type should ship as a small family of source sheets, not one overloaded atlas:

| Layer | Purpose | Collision |
|---|---|---|
| `ground` | walkable terrain, paths, banks, cliffs | walkable by default |
| `water_base` | shallow/deep water fill and water-land masks | blocked by water rule |
| `shore_detail_overlay` | foam, wet edge, reeds, cattails, sand scum | visual only |
| `water_life_overlay` | lily pads, visible fish hints, bubbles, tiny ripples | visual only |
| `props` | trees, rocks, docks, signs, fishing markers | per-prop solid cells |

## Required Terrain Families

Every map type needs these tile families before it can be considered complete:

| Family | Required Coverage |
|---|---|
| Broad fill | at least 3 land fills and 2 water fills that do not checkerboard |
| Water-land edge | north, south, east, west, inner corners, outer corners |
| Bank/height edge | raised or eroded bank edges with corners and bottom shadow |
| Path/access | straight path, bend, junction, path-to-ground soft edge |
| Fishing edge | readable bank tile that clearly faces valid water |
| Detail overlays | sparse edge breakup that works over long repeated shorelines |
| Blockers | rocks, trees, cliff faces, dense reeds, or other clear no-walk forms |

## Map Types

### Lake

Quiet freshwater base map.

- rounded shorelines, coves, soft grass-to-water contact
- calm shallow/deep water, subtle ripple overlays
- reeds, lily pads, small docks, bank signs, gentle dirt paths
- avoid ocean-like foam and fast current streaks

### River

Directional freshwater map.

- clear left/right or top/bottom flow language
- narrow banks, gravel bars, erosion cuts, small rapids
- bridge/dock edge variants and bank access spots
- water overlay may show current, but collision stays authored by `water_base`

### Coast

Sea, harbor, breakwater, or beach map.

- sand, wet sand, rock, concrete/breakwater, sea edge
- wave foam must follow shoreline direction and corners
- fishing access should read as pier, rock edge, or breakwater lip
- avoid lake reeds as the main shoreline identity

### Marsh

Wetland and reed-field map.

- muddy ground, shallow opaque water, reed walls, submerged grass
- edges should feel soft and irregular without hiding walkability
- blockers can be dense reeds, soggy pits, fallen branches, peat clumps
- needs extra readability because land and water colors are naturally close

### Mountain Stream

Cold upstream river or valley map.

- stones, gravel, mossy banks, clear bright water, small falls/foam
- strong rock/bank forms and narrow fishable pools
- path should feel like trail or stepping-stone access
- avoid flat pond language; the map should feel sloped and channelled

## Acceptance Flow

1. Collect or create one source sheet per map type with the intended final style.
2. Slice into the shared layer contract without generating new visual pixels.
3. Author tile metadata: tile size, atlas coordinates, semantic names, layer use.
4. Build a neutral test map for each map type using the same layout pattern.
5. Render Godot snapshots at gameplay zoom.
6. Reject or approve by visual review, not by file-existence tests.

## Review Checklist

- Water, land, path, blocker, and fishing edge are readable at gameplay zoom.
- Shorelines work in straight runs, corners, coves, one-tile channels, and ponds.
- Map type identity is visible before reading labels.
- Repetition does not form a tile grid in broad fills.
- Detail overlays help edges without becoming collision ambiguity.
- The tiles still work when used by the real `WorldTileMapRenderer`.
