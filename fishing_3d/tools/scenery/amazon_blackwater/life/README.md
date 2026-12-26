# Lower Rio Negro: sound, bird flight and one submerged fish

A low-water Anavilhanas reach in October–November, in clear **14:30–15:00 daylight**. At the sandbar, water laps rather than roars. The west and east igapó sound different; the timber landing makes a short hollow impact while sand absorbs the shoe. Two yellow-billed terns pass over open water; a pair of scarlet macaws crosses higher. There is no pretend nesting colony, constant rainforest shriek, night chorus pasted into the afternoon, or visible daylight firefly swarm. This is habitat dressing, not a new source of bites. An actual listening session and game-camera RTX review are still required.

## Source rights and geographical limits

These **four** recorder-published sources, not eight simultaneous beds, were used. Each is released under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/); the source credits and the Uirapuru project's requested acknowledgement are retained. All other files in the folder are project-authored code or ordinary Godot import sidecars. The recording archives and contact sheets are **not** for inclusion in the PCK.

| Recording and author | What the player hears | What the source establishes |
|---|---|---|
| [Valparaíso, Anavilhanas (826473)](https://freesound.org/people/quehablas/sounds/826473/) — **Beatriz Filizola; Sonoteca Uirapuru (2025), supported by UFF/CNPq** | Three disjoint extracts of one actual forest: quiet overall and at two banks. No named species is assigned a voice. | The author places the source in Parque Nacional de Anavilhanas, Novo Airão, Brazil; the site's automatic location label says Barcelos. Crickets, mosquito pass-bys, birds and dry twigs are identified by the recordist. No claim this take was made in October, at 14:42, or at a map coordinate. |
| [Quiet river waves (577323)](https://freesound.org/people/TRP/sounds/577323/) — **TRP** | Separate crops for the shore and shorter-range lapping at the stationary raft. | Prince Edward Island, Canada, 2011: **a quiet-water material analogue**, not a Brazilian field recording. The existing moored-boat motor is unchanged; there is no added sailing wake. |
| [Footsteps on Sand (376797)](https://freesound.org/people/amholma/sounds/376797/) — **amholma** | Four different short contacts on the sandbar. | Real dry sand from Destin, Florida; **footfall material only**. |
| [Walk on pontoon (1845)](https://bigsoundbank.com/walk-on-pontoon-s1845.html) — **Joseph SARDIN / BigSoundBank** | Four real timber impacts on supported deck surfaces. | Wooden pontoon, **not asserted to be on the Negro**. |

Eight candidate recordings were reviewed. Excluded: another [Novo Airão afternoon recording](https://freesound.org/people/quehablas/sounds/826495/) whose author reports distant music (do not redistribute); [Tefé insects](https://freesound.org/people/felix.blume/sounds/410434/) from another municipality; [moving Amazon cargo-boat bow wash](https://freesound.org/people/edfrederick/sounds/871472/) at the wrong kind of boat; and [Portuguese boardwalk/sand footsteps](https://freesound.org/people/RFCaldas/sounds/474913/) duplicating the selected materials.

## What was made

- In the [INPA field study by Zarza, Cintra and Anciães](https://ppbio.inpa.gov.br/sites/default/files/Distribution%2C%20Abundance%20and%20Habitat%20Selection%20by%20Breeding%20Terns%20and%20Skimmers%20in%20Anavilhanas.pdf), yellow-billed terns (*Sternula superciliaris*) used exposed island beaches. Surveys ran between late October and December in 2008/2009. We put just two birds over the channel, away from the inhabited landing; the study does **not** imply that every beach has a colony.
- The [scarlet macaw (*Ara macao*)](https://parrots.org/encyclopedia/scarlet-macaw/) has a long tapering tail, hooked bill and red/yellow/blue wings. This is the named, locally appropriate replacement for the map's old colored flock, not a claim that either flying species is audible in the field take. Each model is original: tapered solid feather lofts, forked/long tails, multi-part body, eyes and closed beak; no billboard or borrow from a third-party model. The rough feather shader folds the outer primaries behind the inner wing and suppresses subpixel detail. No surface emission.
- In the scanned rendering tier only, a single 39 cm speckled peacock bass (*Cichla temensis*; [Rio Negro basin study](https://aquaticecology.tamu.edu/wp-content/uploads/sites/3/2012/07/W-etal.Cichla-Copeia97.pdf)) uses the registered species and its existing skinned GLB/Swim clip. It cruises near structure about 1.05 m below water, not as a surface target. Splashes within 2.8 m can briefly redirect its speed/depth; it never produces its own fishing signal. Kept out of the camera beyond a 13.5/17 m hysteresis and at night; no fish school, new catalog entry, tackle, progress or gameplay RNG. It will omit itself if the bank is raised into its patrol.
- **Original native calls stay in order.** Three flock builders, two drift builders, fish rises, four emitters (including the same engine) and the boto clock still consume their original draws. The third unverified flock and all 24 old firefly transforms remain hidden rather than reseeding a simulation. Rain/night suppress the daylight birds; west/east beds fade with time/weather. MapBase owns mute and visit state.
- Only ten actual support bodies get the wood metadata: original floating landing (1), each plank-ramp segment (8) and walkable veranda (1). No labels on hull, wall, rail, post or roof. The inherited physical sole ray and normal decide whether support exists; the map's actual ground-color alpha picks sand vs inland soil. Paused input, standing still and pushing into the raised lip do not create additional impacts. The same Walker gets its original soles back on exit, in both mute states. No solids, gravity or travel are modified by the habitat.

## Audio bake

Run from a repository checkout with Python 3, NumPy, SciPy and FFmpeg/libvorbis. The bake pins four URL/length/SHA-256 triples, refuses a changed input and takes public HQ Freesound MP3s/the BigSoundBank BWF rather than claiming to have four uncompressed masters. Originals stay outside the project.

~~~sh
T=fishing_3d/tools/scenery/amazon_blackwater/life
O=fishing_3d/assets/photoreal/amazon_blackwater/life
python3 "$T/bake_audio.py" --sources "$HOME/scenery-originals/amazon-life"
python3 "$T/check_audio.py"
(cd "$O" && sha256sum --check "../../../../tools/scenery/amazon_blackwater/life/SHA256SUMS")
~~~

Final audio: five mono Ogg/Vorbis loops at 32 kHz; four PCM16 deck steps and four sand steps at 32 kHz. Forest input windows start at 12.0, 73.0 and 158.0 s; output 32/34/33 s plus 2.4/2.9/2.6 s of crossfade input. Water starts at 1.3 and 30.2 s, output 24/22 s plus 1.5/1.9 s crossfade. For footsteps, exact second ranges and filters are in the bake, with 10/35 ms endpoint fades. No pitch/time-shifted identical beds. Playing volume, localization and existing step cadence/pitch variation are applied in Godot separately.

- Independent second directory, same FFmpeg/NumPy toolchain: **all 13 files byte-identical** to the manifest, **1,519,284 bytes** total.
- After real Vorbis/WAV decoding: worst 4×-oversampled true peak **−5.47 dBTP**; loops −26.17 to −23.63 dBFS RMS. Largest loop jump −51.35 dBFS (individual native-sample P95 edges −28.22 to −18.25 dBFS); start/end 0.5 s RMS mismatch at most 0.55 dB. Deck −21.8 and sand −23.4 dBFS RMS before runtime gain. These are file and seam checks, **not** a speaker or final mix approval.

## Rechecking the game without touching a user's saves

For a read-only signature, run the pinned, imported Godot 4.6.1 project with `--script res://tools/scenery/amazon_blackwater/life/AmazonLifeTrial.gd`. Add `-- --scanned` to explicitly exercise the scan branch independent of adapter; this is not RTX proof. The same script in the unmodified baseline with `-- --baseline` prints the comparison signature (copy only the validation resources for this). For game input, make a disposable, fully imported project copy as `$LAB/fishing_3d`, not a symlink/shared save path; the real-scene test deliberately refuses the normal HOME.

~~~sh
# G = absolute Godot 4.6.1 executable, LAB = absolute disposable folder
env HOME="$LAB" XDG_DATA_HOME="$LAB/data" XDG_CONFIG_HOME="$LAB/config" XDG_CACHE_HOME="$LAB/cache" \
  "$G" --headless --audio-driver Dummy --fixed-fps 60 --path "$LAB/fishing_3d" \
  --script res://tools/scenery/amazon_blackwater/life/AmazonGameLifeTrial.gd
~~~

Isolated baseline 8417d71b9700e7118fba417e4c8d9a53323111e6 vs same original map with exact habitat hooks/ten support tags, before full art integration:
- Godot ordinary + forced-scan geometry/cast/RNG checks: **24/24 each**. For both tiers, identical seeded flight data and identical 3,264 sampled cast results; complete rise lists (2235 ordinary / 2223 scan), 9 s interval, 0.30 jump, initial 14 s boto and map RNG all identical. Built state −298732743306869178, after enabling M −4032299644947284178, for both original and candidate.
- Tern: 1088 triangles, 21 separately closed components, 0.0008582192 m³ total, 0.505 m span. Macaw: 1376 triangles, 30 separately closed components, 0.0069959434 m³, 0.957 m span/0.790 m length. Per component: positive signed volume (Godot clockwise), two opposing incidences per welded edge, no inverted normals, holes or degenerates.
- **Actual Lake scene, 43/43 checks**: default mute, M on/off, weather/time, node restoration on two round trips, physical S/Space along the original raised segmented ramp (S alone stops at its nose), D/W onto sand, 10 recorded wood and 13 sand clips; no steps while standing, blocked or paused. Positions (metres): spawn (0.60,0.34,12.60), top (0.60,2.04,27.82), sand (9.85,0.28,27.79) and (14.24,0.06,25.22). This was not a camera teleport or a change to collision.
- A separate unmodified baseline travel/exit also produces the same engine teardown warnings (one CanvasItem RID and Node3D/VBoxContainer/Object). Both visits verify the new habitat and borrowed sole nodes are actually freed; the candidate does not claim a clean full-game teardown.
- Device-only close-up smoke: `godot --rendering-method forward_plus --resolution 640x480 --path fishing_3d --script res://tools/scenery/amazon_blackwater/life/AmazonBirdShaderTrial.gd`. Two directions per bird compare actual post-draw silhouette and plumage colors against the same empty frame. Missing rendering device is an explicit exit 2, not success. Only a real same-view play-camera walk, in-game mix audition and performance capture close the visual/audio/RTX gates.
