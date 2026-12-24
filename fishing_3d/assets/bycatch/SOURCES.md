# Bycatch asset provenance and API — first visual bundle

All geometry and color data were authored procedurally in GDScript from the textual
anatomical descriptions below. No source photographs, third-party meshes, textures,
audio or licensed images were downloaded, embedded or copied. Godot built-in
SurfaceTool/ArrayMesh and standard materials only. References are for morphology,
not source art assets or permissions. All source units are meters after build.

## Common API

- `build(seed:int,size:float)->Node3D`: creates standalone art with its own seeded
  parameters; it does not consume the game RNG, add gameplay collisions, modify
  any scene/catalog/save/probability, or start animation in the background.
- `pose(t:float,vigor:float)`: callable on returned root, normalized vigor 0–1;
  root transform remains owned by the caller and hook contact at root local
  origin is preserved. Anatomical front/toward hook is +X, body extends −X.
  Exactly one Marker3D named `Hook`. No code in this folder decides catches.
- Real Forward+ capture and close-up visual approval are required separately.

## MusselClump.gd
`posmod(seed,3)`: 0 compact, 1 elongated, 2 asymmetric. Size is clump maximum span
0.12–0.20 m. Five or six Mytilus shells, closed domed valves and concave inner
walls, physical concentric growth stops, byssal attachment and small barnacles.
The returned pose is static (non-swimming snag).

- Naturalis, [Mytilus galloprovincialis](https://ns-mollusca.linnaeus.naturalis.nl/linnaeus_ng/app/views/species/nsr_taxon.php?id=121662): pointed beaks, triangular/pear shell, blue-purple-black appearance.
- National Museum Wales, [Mytilus galloprovincialis](https://naturalsciences.museumwales.ac.uk/BritishBivalves/browserecord.php?-recid=161): dark periostracum.
- MarLIN, [Mytilus edulis](https://www.marlin.ac.uk/species/detail/1421): asymmetric shell, concentric growth lines and attachment by byssus.

## Crab.gd
`posmod(seed,2)`: 0 칠게 (Macrophthalmus japonicus), 1 민꽃게
(Charybdis japonica). Size is carapace width on its local Z axis in meters
(example .04 and .12 m). Chil-ge has more rectangular carapace, longer eye
stalks and eight slender legs; swimming crab has lateral teeth, robust claws
and two flattened rear paddles. All major legs and pincers have real moving
links; Hook is the actual closed cap vertex at fixed finger tip.

- National Institute of Biological Resources, [Invertebrate Fauna of Korea 21(15)](https://www.nibr.go.kr/aiibook/catImage/261/Invertebrate%20fauna%20of%20korea%2021_15.pdf): crab morphology.
- [Taean County species page 칠게](https://www.taean.go.kr/prog/forgnAmplt/tour/sub02_07_01_07/view.do?cntno=125&pageIndex=1): rectangular carapace and long eyes.
- Naturalis Crabs of Japan, [Charybdis japonica](https://crabs-japan.linnaeus.naturalis.nl/linnaeus_ng/app/views/species/nsr_taxon.php?cat=TAB_DESCRIPTION&epi=32&id=33825): lateral teeth and swimming-leg morphology.

## Turtle.gd
`posmod(seed,3)`: 0 common snapping turtle, 1 red-eared slider, 2 tracaja.
Size is shell length in meters 0.20–0.40. Separate actual head, neck, body,
four upper legs/four feet and tail, species-specific shell plates/head
markings/keel. `set_lifted(bool)` switches water vs suspended posture before
the same pose(t,vigor). Hook is fixed to the actual mouth cap.

- Shape references (text morphology only, no photographs downloaded or reused): Massachusetts Division of Fisheries & Wildlife [snapper](https://www.mass.gov/info-details/learn-about-snapping-turtles) (long tail with dorsal sawlike keels); NPS [common snapping turtle](https://www.nps.gov/deso/learn/nature/reptiles.htm) (large hooked jaws/rough upper shell, small underside); California DFW [red-eared slider](https://wildlife.ca.gov/Conservation/Invasives/Species/Redeared-Slider) and USGS [slider ID](https://nas.er.usgs.gov/queries/greatLakes/FactSheet.aspx?Species_ID=1261) (postocular red marking, yellow striping); Smithsonian [yellow-spotted Amazon turtle](https://www.nationalzoo.si.edu/animals/yellow-spotted-amazon-river-turtle) and Cleveland Metroparks [tracaja](https://resourcelibrary.clevelandmetroparks.com/animals/145) (yellow face spots, broad domed turtle). These are stylized species representations, not scientific scan reproductions.

## SeaweedClump.gd
`posmod(seed,3)`: 0 미역 wakame (Undaria pinnatifida), 1 파래 Ulva, 2
민물 붕어마름 hornwort (Ceratophyllum demersum). Size .15–.45 m clump max resting
span. True closed thickness ribbons with corrugated edges, thick stipes and basal
sporophyll for wakame; crinkled sheet for Ulva, not a false vascular vein; rootless
whorled forked leaflets for hornwort. Ulva render thickness is slightly exaggerated
for readable wet silhouettes, not a biological two-cell thickness claim.
4–5 independent branch pivots plus a local curved GPU displacement (with normal
derivative), hook origin unchanged. Optional DripTip_0–2 markers track the same
deformation for future Local-owned dripping; no particles emitted.
- Australian [NIMPIS Undaria pinnatifida](https://nimpis.marinepests.gov.au/species/species/50): midrib, basal sporophyll.
- US [NPS seaweeds](https://www.nps.gov/cabr/learn/nature/seaweeds.htm): Ulva sheet morphology.
- Washington Department of Ecology [Ceratophyllum demersum](https://fortress.wa.gov/ecy/gisresources/lakes/AquaticPlantGuide/descriptions/cerdem.html): forked leaves in whorls, no roots.
- Bishop Museum [Ceratophyllum](https://www.plantsofhawaii.org/detail/%7B8A435299-286E-484D-8A2F-B3599AD41139%7D): branching stems/leaflets.

## Starfish.gd
`posmod(seed,2)`: 0 아무르불가사리 Asterias amurensis, 1 별불가사리 Patiria pectinifera.
Size is maximum resting tip-to-tip width in metres (examples .20 and .16).
Continuous closed five-arm body, actual surface-sampled dorsal ossicles and
oral tube feet, distinct elongated-arm and broad pentagonal forms, no collisions.
Hook on actual tip. Root-local orientation shifts passively; free-arm GPU bending
is shader-only, the hooked arm protected from displacement. RTX shader/visual
validation required, not proven by headless geometry tests.
- MBRIS [아무르불가사리](https://www.mbris.kr/pub/marine/tsearch/tsearchDetail.do?spcTxnId=270000001673), [별불가사리](https://www.mbris.kr/pub/marine/tsearch/tsearchDetail.do?spcTxnId=270000013091): shape, spines, pigmentation.
- Australia [NIMPIS Asterias](https://nimpis.marinepests.gov.au/species/species/105): long arms and upturned tips.
- [NOAA life history](https://repository.library.noaa.gov/view/noaa/4688/noaa_4688_DS1.pdf#page=43) and [NIWA echinoderm guide](https://webstatic.niwa.co.nz/static/web/MarineIdentificationGuidesandFactSheets/Extraordinary_Echinoderms_Vers2.0_2017.pdf#page=5): oral tube-foot row distinctions.

## FreshwaterMussel.gd
Nodularia douglasiae (말조개), three deterministic seed morphology/age variations.
Size .05–.12 m actual shell length. Individually watertight thick paired valves,
true growth ridges and eroded umbo, concave pearly interior, no marine byssus or
barnacles. Passive rocking at fixed actual lip contact.
Morphology sources: NIBR [Invertebrate Fauna of Korea, Bivalvia III, pp. 22–23](https://www.nibr.go.kr/aiibook/catImage/245/Invertebrate%20fauna%20of%20korea%2019_7E.pdf#page=22) — equivalve, moderately thick, elongate, concentric striae, worn anterior beak, modest posterior keel. [Bolotov et al., Scientific Reports 2020](https://www.nature.com/articles/s41598-020-59867-7) — elongated shell, relatively straight dorsal edge, variable worn umbonal sculpture. [2018 Scientific Reports comparative morphology](https://pmc.ncbi.nlm.nih.gov/articles/PMC6030202/) — oval, narrower posterior, anterior-half umbo and nodulose sculpture. Text descriptions informed original procedural shape; no image/model was copied.
