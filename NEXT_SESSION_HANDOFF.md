# Next Session Handoff

Generated: 2026-06-01

## Project Path

Use this folder as the real project root:

`C:\Users\심보승\Desktop\Projects\fishing game`

Do not use this empty/obsolete context folder as the source of truth:

`C:\Users\심보승\Desktop\Obsidian Vault\fishing game`

The Obsidian Vault folder was the active shell context in one turn, but the actual Godot project, tools, reports, assets, and docs are under `Desktop\Projects\fishing game`.

## Current Truth

The work so far built a strong production pipeline and a playable systems prototype, not a visually finished game.

The current source of truth for all production deliverables is:

`docs\MASTER_PRODUCTION_DELIVERABLE_PLAN.md`

The current execution plan for all output groups is:

`docs\FULL_PRODUCTION_OUTPUT_PLAN.md`

The cleaned execution contract for every output group is:

`docs\ALL_OUTPUTS_PRODUCTION_EXECUTION_PLAN.md`

Use the `2026-06-01 실행 계약` and `2026-06-01 모든 산출물 실행 계획` sections in that file as the current execution contract. They define O1~O13 output groups and P1~P12 operating units, and require every deliverable to pass asset-plan registration, source/prompt/metadata traceability, Godot integration, correct context display, visual snapshot review, and real gameplay usefulness. A first generated asset is never the finish line.

The new cleaned plan defines A01~A13: screen shell/UI, world map, first-person fishing backgrounds, fishing gear, fishing feedback/VFX, fish set, character actions, aquarium, collection, gear/progression, data/economy, QA, and 4x regional expansion. Use that plan when deciding what to do next instead of treating any first generated asset as the target.

The execution roadmap for all deliverable groups is:

`docs\ALL_DELIVERABLES_ROADMAP.md`

Latest implementation pass:

- Pass 81 upgrades shore transitions from free-position Sprite2D overlays to layer-specific TileMapLayer data. `map_shore_transition_tiles_v01` is a 32px runtime atlas derived from the directional shore sheet, and `WorldTileMapRenderer.gd` now supports per-layer tileset paths. v24 is preserved as rejected history because `reports\visual_snapshots_generated_pass_80\02_map.png` showed isolated colored artifacts from bad placements. Runtime now uses `fishery_overworld_tilemap_v25.json` with a conservative `shore_transition_tiles` layer. Snapshot evidence: `reports\visual_snapshots_generated_pass_81\02_map.png`. QA note: `reports\tilemap_layer_specific_shore_tiles_v25.md`. Remaining map issue: the renderer is ready, but the next A02 pass should generate a true 32px terrain transition sheet rather than shrinking a free-form overlay source.

- Pass 79 generates and applies a directional shoreline overlay atlas. `map_shore_transition_overlay_v01` is preserved under `art_sources\generated\tilesets`, its prompt is saved under `art_sources\generated\prompts`, it is processed into `godot_fishing_aquarium\assets\tilesets\map_shore_transition_overlay_v01.png`, and purple spill cleanup is reported in `reports\shore_transition_overlay_spill_cleanup_v01.json`. v22 is preserved as rejected history because `reports\visual_snapshots_generated_pass_78\02_map.png` showed floating-looking green/sand chunks from high-alpha corner/foam placement. Runtime now uses `fishery_overworld_tilemap_v23.json` with 10 conservative `ShoreTransitionOverlay` placements. Snapshot evidence: `reports\visual_snapshots_generated_pass_79\02_map.png`. QA note: `reports\tilemap_directional_shore_overlay_v23.md`. Remaining map issue: overlay accents are not a full autotile solution; the next A02 pass should create a terrain-native directional edge/corner set.

- Pass 77 adds sparse transition usage and rejects the overdone v20 placement. `fishery_overworld_tilemap_v20.json` is preserved as rejected history because `reports\visual_snapshots_generated_pass_76\02_map.png` showed repeated orange stair-step shore bands. Runtime now uses `fishery_overworld_tilemap_v21.json`, preserving the v07 base tileset and adding only 13 non-collision `transition_tiles` accents. Snapshot evidence: `reports\visual_snapshots_generated_pass_77\02_map.png`. QA note: `reports\tilemap_sparse_shore_transition_v21.md`. Remaining map issue: v07 only has generic transition tiles, so the next A02 pass should generate directional shore/river corner coverage.

- Pass 75 replaces the base water/shore tileset source instead of adding more overlays. `map_tiles_fishery_v07` is preserved under `art_sources\generated\tilesets`, its prompt is saved under `art_sources\generated\prompts`, it is processed into `godot_fishing_aquarium\assets\tilesets\map_tiles_fishery_generated_v07.png`, and runtime map `fishery_overworld_tilemap_v19.json` uses it. v19 preserves v18 cells, collision, props, fishing points, and overlay groups. Snapshot evidence: `reports\visual_snapshots_generated_pass_75\02_map.png`. QA note: `reports\tilemap_water_shore_base_v19.md`. Remaining map issue: some shore/path/water edges still reveal the 32px tile grid, so the next A02 pass should add transition/corner tile coverage and placement rules.

- Pass 74 adds a second, larger water-surface overlay atlas. `map_water_large_overlay_v01` is preserved under `art_sources\generated\tilesets`, its prompt is saved under `art_sources\generated\prompts`, it is processed into `godot_fishing_aquarium\assets\tilesets\map_water_large_overlay_v01.png`, and runtime map `fishery_overworld_tilemap_v18.json` places it through `water_overlay_groups`. `WorldMapOverlayRenderer.gd` now renders multiple overlay atlases, and `--tilemap-smoke` verifies at least two overlay atlases load. Snapshot evidence: `reports\visual_snapshots_generated_pass_74\02_map.png`. QA note: `reports\tilemap_large_water_overlay_v18.md`. Remaining map issue: the base water/shore tiles still show block transitions, so the next A02 pass should regenerate/rework the water/shore tile source itself.

- Pass 73 adds a separate water/shore overlay runtime layer. `map_water_overlay_v01` is preserved under `art_sources\generated\tilesets`, its prompt is saved under `art_sources\generated\prompts`, it is processed into `godot_fishing_aquarium\assets\tilesets\map_water_overlay_v01.png`, and `WorldMapOverlayRenderer.gd` renders `water_overlays` from runtime map `fishery_overworld_tilemap_v17.json`. v17 places 58 overlays and removes the purple-fringed `ripple_long` / `surface_ring` placements seen in v16. Snapshot evidence: `reports\visual_snapshots_generated_pass_73\02_map.png`. QA note: `reports\tilemap_water_overlay_v17.md`. Remaining map issue: broad water still shows tile block transitions, so the next map pass should create compatible water/shore large-surface variants or a subtle animated shimmer layer.

- Pass 72 replaced the world-map visual source with a fresh image_gen tileset. `map_tiles_fishery_v06` is preserved under `art_sources\generated\tilesets`, its prompt is saved under `art_sources\generated\prompts`, it is processed into `godot_fishing_aquarium\assets\tilesets\map_tiles_fishery_generated_v06.png`, and runtime map `fishery_overworld_tilemap_v15.json` now uses it. v15 mixes water variants in low-frequency broad patches to avoid both v13's identical wave-grid repetition and v12's checker water. Snapshot evidence: `reports\visual_snapshots_generated_pass_72\02_map.png`. QA note: `reports\tilemap_visual_source_v15.md`. Remaining map issue: broad water still shows block transitions, so the next map pass should use a water/shore-only image_gen atlas or a separate wave/detail overlay layer.

- Pass 71 advanced the A02 world-map deliverable. Runtime now uses `fishery_overworld_tilemap_v13.json`, generated by `tools/polish_tilemap_water_readability.py` from v11 after v12 visual review showed checker-like water. v13 preserves the accepted generated v05 raster tileset and separate prop atlas, calms water into larger readable surfaces, adds foam/detail coverage, and adds separate prop placements without baking props into the background. QA report: `reports\tilemap_water_readability_v13.md` with water transition ratio 0.024 -> 0.000, grass max run 27 -> 15, detail tiles 89 -> 128, props 25 -> 31. `godot_tilemap_smoke` is now included in `tools\run_verification.py`.

- Pass 70 closed the mechanical input handoff behind the pass_69 reward badge. A new `--post-catch-reward-handoff-smoke` seeds a caught-fish reward state and verifies that `V` exhibits the first bag fish directly from the fishery map, `G` sells the bag with a visible `가방 판매 완료` status, and `Tab` moves to the aquarium. This proves the reward cue is not only visible but wired to playable actions. Tests run: `tests/test_gameplay_asset_context.py`, Godot headless load, `--post-catch-reward-handoff-smoke`, and `--vertical-slice-smoke`.

- Pass 69 polished the post-catch reward handoff. The fishery map reward badge now displays a `보상 선택` header and three action chips: `Tab 수족관`, `V 전시`, and `G 판매`. This keeps the reward decision in the post-catch map context instead of relying on log/side text. Snapshot evidence is `reports\visual_snapshots_generated_pass_69\04_reward_cue_map.png`. Tests run: `python -m pytest tests -q`, `--vertical-slice-smoke`, `--screen-asset-context-smoke`, `--ui-text-fit-smoke`, `--visual-snapshot-smoke`, and `python tools\run_verification.py` -> Overall PASS.

- Pass 68 tuned controlled hold and dash line-out pressure. Releasing the reel while matching rod direction/depth can now absorb sustained high tension, dash fish start farther away, and long near-spool line-out states accumulate overdrag pressure after the warning has been visible. The same dash starting distance rule is applied in the agent/balance sim path. `reports\agent_input_pass_68_dash_distance_final_summary.md` is target PASS with 6 sessions, 66.7% catch rate, avg fight 21.23s, avg max tension 94.8, avg danger time 1.39s, and avg risk-cue time 3.20s. Remaining issue: repeated `aquarium_or_sell` reward handoff appears in 4/6 sessions and needs visible/manual review.

- Pass 67 de-noised first-person fight risk cues. `risk_cue_time` now measures actionable danger/slack/line-out/strike cues instead of the full time spent above the danger threshold, and long lower-intensity danger states shift to `버티기` copy. `reports\agent_input_pass_67_risk_cue_summary.md` is target PASS with 6 sessions, 66.7% catch rate, avg max tension 99.6, and avg risk-cue time 3.44s. This is much lower than pass_66, but avg danger time is still 7.52s, so the next fight-feel issue is whether sustained high tension itself feels tactically readable or too constant.

- Pass 66 tuned dash burst readability after pass_65. Dash now has shorter burst windows, a softer sustained pull curve, direction-match burst relief, and a dash-only low-drag line-out pressure scale. `reports\agent_input_pass_66_dash_lineout_summary.md` is target PASS with 6 sessions, 66.7% catch rate, avg max tension 100.5, and dash pattern catch rate 33.3%. The next fight-feel issue is not raw catch rate; it is long danger/risk cue visibility becoming HUD noise.

- Pass 65 tuned agent-controlled dash/overdrag fairness. Overdrag now requires a short `line_out_over_time` window instead of failing on the exact capacity frame, and high drag with matched rod direction slowly recovers line-out. `reports\agent_input_pass_65_dash_tuned_summary.md` is target PASS with 6 sessions, 66.7% catch rate, avg max tension 100.7. Repeated overdrag dropped from 2 to 1, but dash tension is still the next feel issue because 은어 failed by line_break and 대물 농어 by overdrag.

- Pass 64 added fixed first-person fishing phase snapshots. `--fishing-phase-snapshot-smoke` validates AIMING, WAITING, HOOK, near FIGHT, deep/far FIGHT, and LANDING states, including context-specific sprite visibility and near-vs-deep fish prominence. The non-fight tackle HUD was compacted and no longer overlaps text with its icon strip.
- Snapshot evidence: `reports\fishing_phase_snapshots_pass_64\03_phase_hook.png`, `reports\fishing_phase_snapshots_pass_64\04_phase_fight_near.png`, and `reports\fishing_phase_snapshots_pass_64\04_phase_fight_deep.png`.
- Tests run: `tests\test_gameplay_asset_context.py`, `--fishing-phase-snapshot-smoke`, `--ui-cue-smoke`, `--vertical-slice-smoke`, and non-headless fishing phase snapshots.
- Remaining visual/play issue: FIGHT near/deep visibility is inspectable now, but real input still needs to decide whether fish scale/opacity and danger/strike cue frequency feel fair.

- Pass 63 compacted the persistent top UI on non-fishing screens. The title/status/tabs now take a shorter top bar, and the map renderer loads `fishery_overworld_tilemap_v11.json`. v10 is intentionally rejected because stronger water variation created checker-like bands; v11 keeps stable water and adds only mild grass/detail variation.
- Snapshot evidence: `reports\visual_snapshots_generated_pass_63\02_map.png`.
- Tests run: `tests/test_tilemap_assets.py`, `tests/test_gameplay_asset_context.py`, `--tilemap-smoke`, `--vertical-slice-smoke`, `--ui-text-fit-smoke`, and visual snapshot pass_63.
- Remaining visual issue: v11 is safer than v10, but map art still has visible tile repetition. Next choice is either regenerate water/shore tiles with image_gen or move to P3/P4/P5 first-person fishing phase snapshots.

- Pass 62 replaced the fishery idle bottom HBox label row with a custom two-line mini HUD bar. It draws action, bait/bag, rod/tackle, and goal/reward cells with generated HUD frames and gear icons, fitting each text line inside its cell.
- Snapshot evidence: `reports\visual_snapshots_generated_pass_62\02_map.png` and `reports\visual_snapshots_generated_pass_62\04_reward_cue_map.png`.
- Tests run: `python -m pytest tests -q` -> 308 passed; `--vertical-slice-smoke`, `--ui-cue-smoke`, `--ui-text-fit-smoke`, `--screen-asset-context-smoke`, visual snapshot pass_62, and `python tools\run_verification.py` -> Overall PASS.
- Remaining visual issue: the map is cleaner and bottom text no longer spills, but the top tab/title stack still uses a lot of vertical space and the map tiles remain visibly repetitive.

- Pass 61 removed the fishery idle right dock from the map and folded gear/goal/reward actions into the bottom HUD. The map's right-side water/dock area is now clear of floating UI. Bottom HUD short labels carry bait, bag, rod upgrade, line, hook, float depth, tier goal, point action, and sell/exhibit cues.
- Snapshot evidence: `reports\visual_snapshots_generated_pass_61\02_map.png` and `reports\visual_snapshots_generated_pass_61\04_reward_cue_map.png`.
- Tests run: `python -m pytest tests -q` -> 308 passed; `--vertical-slice-smoke`, `--ui-cue-smoke`, `--ui-text-fit-smoke`, `--screen-asset-context-smoke`, visual snapshot pass_61, and `python tools\run_verification.py` -> Overall PASS.
- Remaining visual issue: bottom HUD is now dense. Next polish should consider icon-based HUD cells or a compact two-line bottom mini bar while keeping text inside its UI box.

- Pass 60 converted the fishery idle right panel into a compact gear dock. It uses a fixed 244x228 draw rect, 236x204 after a catch, hides RichText children before layout so they cannot force a tall panel, and keeps only bait/float/rod/bag rows while line/hook details stay in the bottom HUD.
- Snapshot evidence: `reports\visual_snapshots_generated_pass_60\02_map.png` and `reports\visual_snapshots_generated_pass_60\04_reward_cue_map.png`.
- Tests run: `python -m pytest tests -q` -> 308 passed; `--vertical-slice-smoke`, `--ui-text-fit-smoke`, `--screen-asset-context-smoke`, `--aquarium-reward-smoke`, and `python tools\run_verification.py` -> Overall PASS.
- Remaining visual issue: the dock is much smaller but still floats over the right-side water/map area. Next polish should decide whether to create a map UI-safe zone or absorb this dock into top/bottom HUD.

- Pass 58 compacted the post-catch fishery idle right panel. After a caught fish, the panel switches to reward compact mode, shrinks to 276x306, avoids repeating the full caught status line, and leaves the bottom `Tab/V/G` reward badge as the primary action cue.
- Snapshot evidence: `reports\visual_snapshots_generated_pass_58\04_reward_cue_map.png`.
- Tests run: `python -m pytest tests -q` -> 308 passed; `--vertical-slice-smoke`, `--ui-text-fit-smoke`, and `--screen-asset-context-smoke` all printed OK with the correct Godot user-arg format after `--`.
- Remaining visual issue: the right fishery panel still floats over water/map objects. Next UI polish should consider a more collapsed idle gear drawer, lower opacity, or a position that competes less with the map.

Do not treat the first generated image, first sprite sheet, or first tilemap pass as the goal. The goal is to close every major deliverable group: main menu, world map, first-person fishing, aquarium, collection, gear/upgrade, fish sprite set, VFX, UI/UX, static image pipeline, LTX/RunPod animation pipeline, Godot integration, and play-review gates.

Latest planning correction:

- The next target is not "make the first output." The target is the full deliverable portfolio.
- Use P1~P12 in `docs\FULL_PRODUCTION_OUTPUT_PLAN.md` to decide work: screen shell, world map, first-person points, fishing gear, fishing feedback, fish set, aquarium, collection, progression, data/telemetry, verification, and 4x region expansion.
- Current priority is P1/P2: compact the map screen top navigation/title/status stack and assess map tile repetition. After that, verify P3/P4/P5 with phase-specific fishing snapshots.

Completed pipeline/system work:

- LTX/RunPod workflow inspection, patching, and handoff reports.
- Raw PNG frame workflow instead of extracting sprite frames from MP4 previews.
- Sprite sheet postprocessing tools and presets.
- Godot asset metadata manifest.
- `AssetDB.gd` and `SpriteSheetAnimator.gd` for loading sprite sheets.
- Godot smoke tests and Python verification tools.
- Fishing systems: first-person casting, depth model, bait/depth/fish preference, fight tension/slack/distance/stamina, aquarium/reward loop, telemetry.

Not actually solved yet:

- Generated assets do not yet look naturally integrated into the game.
- Some asset usage was forced into the wrong context, especially `char_player_cast` being shown as a map/player sprite.
- The game still visually reads like a prototype because many screens are `_draw()` shapes with thin sprite overlays.
- The next pass must focus on art direction, screen composition, sprite placement, scale, alignment, and whether an asset belongs in that gameplay context.

## Important Correction From Last Session

The user correctly pointed out that the visible result looked like an old/prototype version and that the generated assets were inserted awkwardly.

Do not claim the game is visually complete just because verification passes.

Verification currently proves:

- files exist,
- metadata matches,
- Godot can load assets,
- smoke paths can show sprite nodes,
- telemetry and review gates can run.

Verification does not prove:

- the assets look good,
- the assets are the right perspective,
- the assets are readable in context,
- the game screen feels polished.

## Immediate Next Priority

Make a real visual integration pass, not another pipeline pass.

Current implementation policy changed on 2026-05-31: use every generated asset in the real Godot game, but only in its correct gameplay context.

Implemented in the latest pass:

- P0 fish swim pass 38 added `fish_minnow_swim_v01`: a generated 2x2 same-direction minnow swim sheet copied from `C:\Users\심보승\.codex\generated_images\019e5d02-a437-7383-8e5f-6f69a6119cd9\ig_0db8fac89ec352f6016a1c38fd06bc81919338ec1bcf22340c.png`, preserved under `art_sources\generated\fish`, processed into `godot_fishing_aquarium\assets\sprites\fish\fish_minnow_swim_96x64_4f_v01.png`, and registered as `fish_minnow_swim`.
- The 송사리 catalog entry now uses `fish_minnow_swim` instead of the static `fish_minnow_icon`. Asset review shows it as a 96x64, 4 frame, 6fps aquarium/fight visibility asset.
- P0 fish swim pass 39 added `fish_catfish_swim_v01`, `fish_bass_swim_v01`, and `fish_tuna_swim_v01`. The 메기, 대물 농어, and 황금참치 catalog entries now use generated swim sheets instead of static icon fallback.
- Asset review now uses a 3x3 compact grid and hides the side helper panel in ASSET_REVIEW, so all 9 current manifest assets fit on screen.
- P0 turn pass 40 added `fish_bass_turn_v01`, processed into `godot_fishing_aquarium\assets\sprites\fish\fish_bass_turn_128x96_8f_v01.png`. The 대물 농어 catalog entry now has `turn_asset_key = fish_bass_turn`.
- Aquarium fish movement now patrols left/right instead of wrapping one-way. Fish with `turn_asset_key` use turn frames at tank edges. `SpriteSheetAnimator.gd` now has `apply_frame_index()` for deterministic turn-frame selection.
- `tools\process_static_generated_assets.py` now supports per-asset `fit_scale`; `fish_bass_turn_v01` uses it to keep turn frames padded inside cells.
- P0 fish swim/pulse pass 41 added `fish_sea_bream_swim_v01`, `fish_ayu_swim_v01`, and `fish_jellyfish_pulse_v01`. 청줄돔, 은어, and 야광해파리 now use generated runtime sheets instead of static icon fallback.
- Current-catalog fish now have primary swim/pulse runtime coverage instead of relying on static icon fallback. The icon atlas remains useful for collection silhouettes/history, but it is no longer the main runtime fish display path for active catalog entries.
- Asset review now uses a 4-column compact grid so all 13 current manifest assets fit on screen.
- Latest accepted visual snapshots are under `reports\visual_snapshots_generated_pass_41`.
- Dedicated turn verification now exists: `--aquarium-turn-smoke` freezes 대물 농어 at the tank edge, verifies `fish_bass_turn` texture/region usage, and can save `reports\visual_snapshots_generated_pass_42\08_aquarium_turn.png`.
- Pass 42 fixed the left-edge turn direction after the first snapshot showed the bass facing out of the tank. Latest dedicated turn snapshot is under `reports\visual_snapshots_generated_pass_42`.
- P0 turn pass 44 added `fish_catfish_turn_v01`, `fish_tuna_turn_v01`, `fish_sea_bream_turn_v01`, `fish_ayu_turn_v01`, and `fish_jellyfish_turn_v01`. 메기, 황금참치, 청줄돔, 은어, and 야광해파리 now have generated turn sheets connected through `turn_asset_key`.
- Asset review now uses a 5-column compact grid and shows 18 current manifest assets in `reports\visual_snapshots_generated_pass_44\07_asset_review.png`.
- P0 turn pass 45 added `fish_minnow_turn_v01`, `fish_carp_turn_v02`, and `fish_golden_carp_turn_v01`. 송사리, 붕어, and 비단잉어 now also have generated turn sheets connected through `turn_asset_key`.
- Current fish catalog primary swim/pulse/turn runtime coverage is now closed. Asset review shows 21 current manifest assets in `reports\visual_snapshots_generated_pass_45\07_asset_review.png`.
- Pass 46 added `--aquarium-patrol-smoke`, which stages all 9 current catalog fish, validates swim/turn assets, keeps sprites inside the tank, and writes `09_aquarium_patrol_left_turn.png`, `10_aquarium_patrol_mid_swim.png`, and `11_aquarium_patrol_right_turn.png` under `reports\visual_snapshots_generated_pass_46`.
- Multi-fish aquarium review now uses up to 6 lanes with density scaling. Asset review cards now use `fit_text_to_width()` for long key/label text so compact UI cards do not spill text outside their boxes.
- Pass 47 broadened the text-fit audit to player-facing surfaces: top/status/bottom Label HUD, menu option/hint/status text, cast aim prompt, tackle HUD, context cue, aquarium reward summary, and collection row text. `--ui-text-fit-smoke` now verifies representative Korean/English strings, and latest snapshots are under `reports\visual_snapshots_generated_pass_47`.
- Pass 48 polished collection composition: the right-page runtime list now uses `collection_content_rect()`, sits farther from the book spine, and draws over a translucent paper panel so row text does not compete directly with painted book details. `--collection-layout-smoke` verifies the content/list/card geometry, and latest snapshots are under `reports\visual_snapshots_generated_pass_48`.
- Pass 49 generated and integrated `ui_collection_parts_v04` for collection rows. The original image_gen output is preserved under `art_sources\generated\ui`, the prompt is saved under `art_sources\generated\prompts`, the Godot runtime now points `ui_collection_parts_generated` to v04, and locked rows use the shorter `발견 후 단서 공개` cue instead of repeated centered `단서 잠김`.
- Pass 50 tuned live aquarium patrol depth. Multi-fish displays now use up to 7 lanes, lane-depth scale/opacity, per-species phase/speed offsets, and lane-based z-index. Latest patrol snapshots are under `reports\visual_snapshots_generated_pass_50`.
- Pass 51 hid the aquarium right-side operation panel so the tank remains the primary display surface. Aquarium reward/storage cues now rely on the tank-bottom summary, and latest visual snapshots are under `reports\visual_snapshots_generated_pass_51`.
- Pass 52 compacted the aquarium bottom reward summary. The source reward data still exposes four logical lines, but the player-facing tank-bottom overlay now uses `aquarium_reward_summary_lines()` and a 62px-high rect so it stays a support cue instead of a heavy panel. Latest visual snapshots are under `reports\visual_snapshots_generated_pass_52`.
- Pass 53 reduced first-person fight HUD density and line over-emphasis. FIGHT no longer repeats the long control manual in the tackle HUD, tension/line/depth are combined into one compact row, and `line_feedback_width()` keeps the line thin unless the state is danger or strike. Latest visual snapshots are under `reports\visual_snapshots_generated_pass_53`.
- Pass 54 added `--fight-line-state-smoke` so neutral, danger, and slack first-person line states are now fixed-reviewable. Visible runs save `04_fight_line_neutral.png`, `04_fight_line_danger.png`, and `04_fight_line_slack.png`; headless runs validate line width/color behavior. It also fixes the neutral pressure cue percent formatting issue. Latest snapshots are under `reports\visual_snapshots_generated_pass_54`.
- Pass 55 compacted the first-person FIGHT tackle HUD to four rows or fewer. Gear setup is collapsed into one summary row, fight-only icons are reduced to tension/slack/distance/depth, and `--ui-cue-smoke` guards against the long control manual returning during FIGHT. Latest visual snapshots are under `reports\visual_snapshots_generated_pass_55`.
- Next visual target is real-input review for the same neutral/danger/slack line transitions with the compact HUD, then compact aquarium summary exhibit/sell input, then expanded regional fish/map sets.
- Fish species static raster coverage pass 36 added `fish_species_icons_v01`: a generated 3x3 fish icon atlas copied from `C:\Users\심보승\.codex\generated_images\019e5d02-a437-7383-8e5f-6f69a6119cd9\ig_0db8fac89ec352f6016a1c32ae21b88191b7ec3bf1bd4d4a98.png`, preserved under `art_sources\generated\fish`, processed into `godot_fishing_aquarium\assets\sprites\fish\fish_species_icons_v01.png`, and mapped into `AssetDB` by `cells`/`frame_offset`.
- Fish catalog entries for minnow, sea bream, ayu, catfish, jellyfish, bass, and tuna now use species-specific raster icons; collection locked rows show species silhouettes instead of one generic unknown mark.
- Latest accepted collection visual snapshots are under `reports\visual_snapshots_generated_pass_36`.
- First-person fishing pass 34 strengthened direct input feedback: tension/slack line curve, line color/thickness, rod tip pressure pull, rod load arc, fish pressure wake, and always-visible hookset timing ring.
- Latest accepted first-person visual snapshots are under `reports\visual_snapshots_generated_pass_34`.
- Fishery idle gear/upgrade UI now uses a compact icon-row preparation panel instead of a long RichText helper block.
- The panel keeps bait, line, hook, float depth, rod tier upgrade status, and bag sell value in the fishing-preparation context.
- Previous accepted gear-panel visual snapshots are under `reports\visual_snapshots_generated_pass_33`.
- Production raster UI asset pack exists under `godot_fishing_aquarium/assets/ui/production`.
- Game boot now starts at a PNG-backed main menu with `새게임`, `이어하기`, `에셋 보기`, and `종료`.
- Save/load exists through `user://nakksigwang_save.json`; `--main-menu-smoke` verifies new game, save creation, continue load, and asset-review entry.
- First-person fishing and aquarium screens now use raster PNG backgrounds instead of only procedural flat rectangles.
- Map and collection screens now use raster PNG backgrounds instead of only procedural flat rectangles.
- `--visual-snapshot-smoke` now writes seven screenshots: menu, map, casting, fight, aquarium, collection, and asset review.
- Fishery side panel no longer exposes playtest/debug instructions during normal gameplay.
- Runtime bobber, character cast, and aquarium plant were replaced with transparent v02 raster sheets to remove white-box artifacts.
- `reports/visual_snapshots` contains non-headless rendered screenshots for menu, casting, fight, aquarium, and asset review.
- `char_player_cast` no longer replaces the map player.
- `char_player_cast` appears only during `AIMING` / `CASTING` as a first-person casting action cut-in.
- `bobber_basic_bite` is used in `WAITING` / `HOOK`.
- fish sprites are used in aquarium display and fight visibility states.
- `aquarium_plant_idle` is used as a tank prop behind fish.
- View 4 / `ASSET_REVIEW` shows all current generated assets, frame metadata, guides, and intended runtime use.
- Right-side fight mini gauges were added for tension, line-out, and distance.

Recommended P0 sequence:

1. Play the visible Godot build and judge scale/placement.
   - The assets are now applied, but still need eye-based layout polish.
   - Start with the 1st-person fishing screen, not reports.

2. Tune per-context placement.
   - `bobber_basic_bite`: tune scale/pulse/ring readability.
   - `fish_golden_carp_swim` / `fish_carp_swim`: tune fight alpha/brightness/scale by depth and distance.
   - `aquarium_plant_idle`: tune bottom placement and size.
   - `char_player_cast`: tune cut-in position/scale/opacity during casting only.

3. Use View 4 as the inspection surface.
   - Check each sprite sheet, first frame, cell size, frame count, fps, center/baseline feel.
   - Do not confuse View 4 with production gameplay UI.

4. Improve actual game screen composition.
   - First-person fishing should prioritize water, bobber, line, rod, tension, and fish readability.
   - Aquarium should become the first polished sprite-heavy screen.
   - Map player needs a separate walk/top-down/side-view sprite, not the cast asset.

5. After visual pass, rerun:
   - `python tools\verify_godot_asset_integration.py`
   - `python tools\run_verification.py --strict-assets --assert-targets`
   - Godot headless smoke with `--vertical-slice-smoke`

## Known Assets

Manifest:

`godot_fishing_aquarium\assets\sprites\ASSET_MANIFEST.json`

Current asset keys:

- `fish_golden_carp_swim`
- `fish_carp_swim`
- `bobber_basic_bite`
- `aquarium_plant_idle`
- `char_player_cast`

Asset scripts:

- `godot_fishing_aquarium\scripts\assets\AssetDB.gd`
- `godot_fishing_aquarium\scripts\assets\SpriteSheetAnimator.gd`

Main game script:

- `godot_fishing_aquarium\scripts\Main.gd`

## Reports To Read First

Start the next session by reading these in order:

1. `NEXT_SESSION_HANDOFF.md`
2. `TODO.md`
3. `reports\goal_state_card.md`
4. `reports\next_goal_action.md`
5. `reports\godot_asset_integration.md`
6. `reports\sprite_quality_report.md`
7. `PLAYTEST_REPORT.md`

## Good Commands

From `C:\Users\심보승\Desktop\Projects\fishing game`:

```powershell
python tools\verify_godot_asset_integration.py
python tools\run_verification.py --strict-assets --assert-targets
python -m pytest tests\test_verify_godot_asset_integration.py tests\test_verify_vertical_slice_assets.py -q
```

Godot headless smoke:

```powershell
& 'C:\Users\심보승\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.6.2-stable_win64_console.exe' --headless --path godot_fishing_aquarium -- --vertical-slice-smoke
```

Visible Godot run:

```powershell
Start-Process -FilePath 'C:\Users\심보승\AppData\Local\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.6.2-stable_win64_console.exe' -ArgumentList @('--path', 'C:\Users\심보승\Desktop\Projects\fishing game\godot_fishing_aquarium') -WorkingDirectory 'C:\Users\심보승\Desktop\Projects\fishing game\godot_fishing_aquarium'
```

## Tone For Next Session

Be direct with the user:

- The pipeline is useful, but the user is asking for game feel and screen quality now.
- Stop spending most effort on reports unless they support a concrete gameplay/visual change.
- Show visible improvements in Godot first, then verify.
## 2026-05-31 Static Production Asset Update

- Work from `C:\Users\심보승\Desktop\Projects\fishing game`; an earlier app cwd can point at the Obsidian vault, but the active Godot project is under `Desktop\Projects`.
- Static production asset plan: `art_sources\PRODUCTION_ASSET_PLAN.json`.
- Generated source PNGs: `art_sources\generated\tilesets`, `props`, `backgrounds`, `ui`, and `icons`.
- Postprocessor: `tools\process_static_generated_assets.py`.
- Generated Godot static manifest: `godot_fishing_aquarium\assets\PRODUCTION_ASSET_MANIFEST.json`.
- Runtime map now uses `godot_fishing_aquarium\assets\maps\fishery_overworld_tilemap_v03.json`, which points to generated tiles and props.
- First-person fishing backgrounds are wired by habitat in `Main.gd`: river, lake, sea.
- Aquarium background now prefers `bg_aquarium_room_v01.png`.
- Passed checks:
  - `python -m pytest tests\test_process_static_generated_assets.py tests\test_tilemap_assets.py tests\test_gameplay_asset_context.py -q`
  - Godot: `--headless --path godot_fishing_aquarium -- --tilemap-smoke`
- Additional 2026-05-31 pass:
  - Generated and applied `rod_parts_first_person_v01.png`.
  - Active fishing HUD now uses generated `icons_fishing_gear_v01.png`.
  - Generated and applied `ui_hud_parts_v01.png` and `bobber_hookset_vfx_v01.png`.
  - Visual snapshot smoke now includes `03_hookset.png`.
  - Generated and applied `bg_main_menu_lake_v01.png` and `bg_collection_book_v01.png`.
  - Collection cards now sit on the right-hand book page instead of covering the generated illustrated page.
  - Generated and applied `ui_menu_parts_v01.png` for menu buttons/focus/status UI.
  - Generated and applied `ui_collection_parts_v04.png` for collection row frames, unknown silhouette, and clue markers. Earlier v01/v02/v03 collection UI attempts remain as source history, with v03 kept as the v04 fallback.
  - `tools\process_static_generated_assets.py` now supports `preserve_aspect` for mixed UI cells.
  - Generated and applied `ui_global_chrome_v01.png` for top navigation, right helper panel, and bottom bar chrome.
  - Generated and applied `aquarium_tank_parts_v01.png` for subtle aquarium water/surface/bubble/reward bar overlay.
  - Aquarium fish and prop sprites are now constrained to the visible tank bounds.
- Latest visible snapshots: `reports\visual_snapshots_generated_pass_24`.
- Visual review: `reports\production_asset_visual_review.md`.
- Additional map pass:
  - Generated/applied `map_player_walk_v01` as the top-down overworld player sprite.
  - Generated/applied `map_tiles_fishery_v02` from image_gen and preserved the v01 tile index order.
  - Promoted the runtime map through v04/v09. `fishery_overworld_tilemap_v05.json` is preserved as rejected QC history because alternating water variants produced checkerboard water; v08 is preserved as rejected QC history because averaging every broad tile made the map too flat.
  - `WorldTileMapRenderer.gd` now loads `fishery_overworld_tilemap_v09.json`; `map_tiles_fishery_generated_v05.png` is the accepted runtime tileset and `map_tiles_fishery_generated_v03.png` remains fallback.
  - Fishery idle right panel is now compact so the world view is less covered.
  - Verified with targeted Python tests (`11 passed`), Godot `--tilemap-smoke`, Godot `--screen-asset-context-smoke`, and visual snapshot pass 23.
- First-person visual pass:
  - Generated rod/hand/reel parts now render lower/right and smaller, keeping bobber/water/fish feedback more readable.
  - Hookset VFX usage was retuned for a clearer but still compact bite/timing cue.
  - Verified with targeted Python tests (`11 passed`), Godot `--screen-asset-context-smoke`, `--ui-cue-smoke`, `--vertical-slice-smoke`, and visual snapshot pass 24.
- Aquarium visual pass:
  - Right-side aquarium management is now compact and no longer repeats the full bottom reward summary.
  - Aquarium fish swim lower and farther inside the tank at smaller scale/opacity.
  - Aquarium plant prop is reduced and sits less aggressively on the foreground.
  - Verified with targeted Python tests (`11 passed`), Godot `--screen-asset-context-smoke`, `--vertical-slice-smoke`, and visual snapshot pass 26.
- Latest map visual pass:
  - Added `tools/polish_tileset_noise.py`.
  - Runtime map now uses `fishery_overworld_tilemap_v09.json` with `map_tiles_fishery_generated_v05.png`.
  - Prop dressing increased from 15 to 25 items with calmer scale.
  - Verified with targeted Python tests (`11 passed`), Godot `--tilemap-smoke`, `--screen-asset-context-smoke`, and visual snapshot pass 29.
- Collection visual pass:
  - Collection now hides the side helper panel and uses the generated book page as the full primary surface.
  - Fish rows show thumbnail/fallback silhouette plus habitat, depth, rarity, and bait clue when discovered.
  - Verified with targeted Python tests (`11 passed`), Godot `--screen-asset-context-smoke`, `--vertical-slice-smoke`, and visual snapshot pass 32.
- Updated objective expansion:
  - After the current production asset/gameplay polish process is complete, repeat the same pipeline for larger regional content.
  - New expansion scope: 4x larger equatorial, mid-latitude, and polar maps plus matching fish species and point-specific gameplay rules.
- Next visual task: tune overworld prop composition/y-sort and aquarium/list density, then use real input to review first-person rod bend, line tension, and hookset timing feel. Do not generate script-drawn replacement art.

## 2026-06-01 Pass 56 Agent Input Handoff

- Latest gameplay-validation pass: agent-controlled real-input fight review.
- Files to inspect:
  - `reports\agent_input_pass_56_final_sessions.jsonl`
  - `reports\agent_input_pass_56_final_sessions.csv`
  - `reports\agent_input_pass_56_final_summary.md`
  - `reports\agent_input_pass_56_final_csv.md`
- Final pass 56 metrics: 6 real-input tagged agent sessions, 3 caught, 3 failed, catch rate 50.0%, average fight duration 14.83s, average max tension 99.13, average rod lift time 2.13s, drag adjustments 62.
- Important interpretation:
  - The previous issue "agent never uses rod lift" is fixed for validation purposes.
  - The agent now also uses drag adjustment through the runtime `adjust_drag()` path.
  - Do not over-tune the fight numbers from this pass alone; target checks pass.
  - Next human-facing risk is S3 reward cue clarity: `aquarium_or_sell` appears in 3/6 sessions, so check if the post-catch `Tab,V,G` cue is noticed quickly enough.
- Verified commands:
  - `python -m pytest tests\test_production_ui_assets.py tests\test_process_static_generated_assets.py tests\test_gameplay_asset_context.py tests\test_tilemap_assets.py -q` -> `25 passed`.
  - Godot `--ui-cue-smoke` -> PASS.
  - Godot `--vertical-slice-smoke` -> PASS.
  - Godot `--balance-sim-smoke` -> PASS.
  - Godot `--screen-asset-context-smoke` -> PASS.
  - Godot `--fight-line-state-smoke` -> PASS.
  - Godot `--agent-input-batch` with final telemetry path -> `AGENT_INPUT_BATCH_OK real_input=6 caught=3 failed=3`.

## 2026-06-01 Pass 57 Reward Cue Handoff

- Latest visual/UI polish pass: post-catch reward cue.
- What changed:
  - After a catch, the map now draws a compact bottom-center badge: `Tab 수족관 · V 전시 +...G/s · G 판매 ...G`.
  - The top status line is shorter and no longer exposes internal `result/aquarium/reward` review wording.
  - Visual snapshot smoke now saves `04_reward_cue_map.png`.
- Evidence:
  - `reports\visual_snapshots_generated_pass_57\04_reward_cue_map.png`
  - `reports\verification_summary.md` generated at 2026-06-01T03:31:02, Overall PASS.
- Verified commands:
  - `python -m pytest tests -q` -> `308 passed`.
  - Godot `--vertical-slice-smoke` -> PASS.
  - Godot `--aquarium-reward-smoke` -> PASS.
  - Godot `--screen-asset-context-smoke` -> PASS.
  - Godot `--ui-text-fit-smoke` -> PASS.
  - Non-headless Godot `--visual-snapshot-smoke --snapshot-dir=reports\visual_snapshots_generated_pass_57` -> PASS.
  - `python tools\run_verification.py` -> Overall PASS.
- Next review:
  - Visible/manual play should judge whether this new post-catch badge is noticed before the player reads the side panel.
  - If players still miss the reward handoff, adjust badge placement/contrast before touching fight balance.
