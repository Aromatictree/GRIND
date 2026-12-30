# World models: foes, places, items
Positions are Godot metres (x right, y up, z towards the camera). Yaw is `rotation.y` in degrees, for a model that faces +Z. Triangles are counted in Blender.

## Rebuild
- `realm/art/world/`: one Python script and one saved `.blend` per model. `gw.py` is the kit (palette, shapes, painted light, rig, animation, painted ground), `props.py` the shared set pieces (tree, rock, roof, window, pot, flame).
- `./build.sh foe_glitchmite town items` runs Blender 4.3 in the background: saves the `.blend`, exports the GLB, prints the size. **A rebuild overwrites the .blend**, so after editing a .blend by hand, export from it instead.
- `./imports.sh` writes the `.import` for a new GLB (palette kept inside and uncompressed), then runs Godot's import in a throwaway profile. Run it straight after a new model: whoever imports first without it gets loose `*_grind_palette.png` files.
- `look.py` with `look.gd`: small pictures of any model, animation and moment, enlarged without smoothing.
- Recolour: one line in `PAL` in `gw.py` (dark, middle, light).

## Materials
`pal` (lit) and `glow` (only its own light; fire, eyes, windows, runes). Both read the same 512 px palette. Each place also has `ground_paint`, a 512 px painted floor. Nearest filtering. Light and dark are painted in, so a soft key light is enough.

## Foes (`realm/actors/foe_<id>.glb`)
| Foe | Triangles | Height, length | idle* | attack | hit | die | spawn |
|---|---|---|---|---|---|---|---|
| glitchmite | 4,100 | 1.3, 1.4 m | 1.6 | 1.0 | 0.47 | 1.4 | 1.0 |
| off-by-one | 2,512 | 1.0, 1.6 m | 2.0 | 1.7 | 0.5 | 1.8 | 1.2 |
| cache-rat | 3,748 | 1.6, 3.05 m | 2.0 | 1.0 | 0.5 | 1.7 | 1.1 |
| memory-leak | 4,334 | 1.4, 2.0 m | 2.4 | 1.2 | 0.5 | 1.8 | 1.2 |
| race-condition | 6,664 | 1.9, 3.0 m | 1.8 | 1.1 | 0.5 | 1.6 | 1.1 |
| spaghetti-hydra | 9,616 | 2.1, 2.1 m | 2.4 | 1.1 | 0.5 | 1.7 | 1.1 |
| infinite-loop (boss) | 9,276 | 3.5, 3.3 m | 2.0 | 1.2 | 0.5 | 1.8 | 1.4 |
| legacy (boss) | 11,222 | 3.3, 3.9 m | 3.0 | 1.6 | 0.6 | 2.4 | 1.6 |
| blue-screen-wraith (boss) | 3,996 | 3.7 m, floats | 2.8 | 1.3 | 0.5 | 1.9 | 1.3 |

- Every attack lands at 0.45 s. The hydra's two high heads follow at 0.55 and 0.62; off-by-one's small slime follows at 0.65 (it is always one beat late) and goes home first.
- Attacks lunge by themselves and come back: glitchmite 0.75 m, rat 0.95, off-by-one 0.85, wraith 0.75, race condition 0.65, loop 0.45. Legacy, hydra and memory leak stay on their spot and reach, so nothing slides.
- `die` ends with nothing visible (it breaks into cubes, as in the sheets); `spawn` starts with nothing.
- infinite-loop has one extra, `roll*` (1.6 s): the ring turns, floating 0.42 m up so the horns clear the ground.
- Best yaw at +X, facing the party: about -55 to -65. infinite-loop -78, so the ring reads as a ring.

## Places (`realm/world/`)
| File | Triangles | Meshes | Flat floor (y = 0 exactly) |
|---|---|---|---|
| clearing.glb | 20,204 | 33 | x -6..6, z -3.9..4. Free of plants inside the oval (x/6)² + (z/4)² < 1 |
| camp.glb | 12,435 | 20 | about 4 m round the fire |
| town.glb | 16,013 | 24 | **walk area x -6.4..5.6, z -3.4..3.7, minus the corner x > 4.6 with z < -2.2** (checked: no mesh inside) |

- **Hide `fg_*`** when the camera turns more than about 40 degrees. `bg_*` is scenery behind.
- Views I used (fov 30): clearing look at (0, 0.9, 0), distance 15, pitch 30. Camp (0, 0.7, 0.3), 11, 30. Town (-0.4, 1.2, -1.6), 18.5, 32, at 384 x 216.

| Place | Empties: position, yaw |
|---|---|
| clearing | spot_party (-3.2, 0, 0) 90 · spot_foe (3.2, 0, 0) -90 · spot_enter_party (-9, 0, 2.6) 90 · spot_enter_foe (5.6, 0, -5.6) 0 |
| camp | spot_fire (0, 0.12, 0) · spot_pot (2.85, 0.51, 0.6) soup level · spot_cook (3.38, 0, 0.6) -90, right for `stir` with the ladle · spot_seat_1..4 on the logs, for `sit` (use their y 0.43): (-1.75, -0.25) 82, (1.75, -0.25) -82, (-1.05, -1.55) 34, (1.05, -1.55) -34 · spot_floor_1..4 on the ground, back against the log, same yaws: (-1.33, -0.19), (1.33, -0.19), (-0.81, -1.2), (0.81, -1.2) · spot_stand_1 (-1.2, 0, 1.3) 138 · spot_enter (-4.4, 0, 1.2) 90 |
| town | spot_start (-0.2, 0, 1.6) 0 · spot_guild (-3.9, 0, -3.2) 180 · spot_kitchen (3.5, 0, -3.1) 180 · spot_forge (5.35, 0, -1.55) 125 · spot_gate (-6.2, 0, 0.1) -90 · spot_anvil (6.64, 0, -2.43) 142, inside the forge · spot_d20 (-0.35, 1.95, -4.35) |

- **`sway*` (6.0 s, all three places):** trees lean about 1 degree, the kitchen smokes, and in camp the fire burns along with it. Play it looped when motion is allowed. **Reduced motion: don't play it** (trees stand, the smoke is a still plume); in camp play `burn*` (1.0 s, fire only) or nothing. One step costs about 0.007 ms of CPU here (animation only, measured headless; not the redraw it causes).
- Camp: the flame is the skinned mesh `fire`. Town: `d20` is its own node, so it can turn.
- There are no lights in the files. Night lamps I tried: fire (0, 1, 0) range 7 energy 2.2 `ff9a40`; kitchen (3.6, 1.6, -3.6) 5, 1.6 `ffb050`; furnace (7.2, 1.2, -1.6) 5, 2.2 `ff8030`; d20 (-0.35, 2, -3.8) 5, 1.4 `66b0ff`; Guild (-3.9, 1.8, -3.2) 4, 1.2 `ffc060`.

## Items (`realm/items/<id>.glb`)
Origin at the grip, +Y along the blade, cutting edge or front at +X, flat sides ±Z.

| Item | Reaches (y) | Triangles | Note |
|---|---|---|---|
| sword-iron | -0.26..1.22 | 212 | straight, bright steel |
| sword-ember | -0.34..1.44 | 496 | hooked black blade, burning toothed edge: outline and colour both differ |
| bow | -0.86..0.86 | 424 | string at -X, shoots towards +X. For the left hand: `hold("bow", "L")` |
| arrow (extra) | 0..0.93 | 64 | origin at the nock, flies along +Y |
| staff | -0.72..1.07 | 412 | crook with a violet light |
| lantern-staff | -0.72..1.16 | 296 | lamp hangs at +X |
| wrench | -0.37..0.86 | 252 | |
| ladle | -0.18..0.56 | 300 | cup opens towards +X |
| jug | -0.24..0.22 | 530 | handle at the origin, belly and lip towards **+Z**: the heroes' `pour` tips it forward |
| bowl | 0..0.15 | 412 | origin under the foot, soup inside |
| treat | -0.11..0.14 | 176 | star bun, origin in the middle, iced on both flat faces (±Z) |

## Checked in the game's own stage (2026-12-28)
`stage.py` films `actor.gd` on `stage3d.gd` at an exact 30 steps a second. All nine foes: every move, every second frame (idle every fourth). Camp, town and items: stills, and Patch Knight using them.
- Fixed from those frames: the rat's tail went under the floor and its paws slid on the way back (it hops now); a race-condition head went into the ground; the loop's horns cut the floor while rolling; bodies jumped to a small ball of cubes when they died.

## What looks weak
- Legacy looks a little like a bear at game size; its sad eyes are only a few pixels.
- The wraith's tail is short, so its curl mostly shows when it moves.
- Patch Knight's own `shoot` is not an archer's: with the bow in the left hand the limbs lie flat. Query has a bow and pose of its own.
- Patch Knight's `cast` drives a sword into the ground, so a staff ends upside down in his hands.
- The forge is partly cut off at the right edge in the full town view; the camera has to follow the hero.

## Sources and credits
- Foe designs: the monster sheets by **Tonzoffun** (`sprites/tonzoffun/`; his notes say the 2D originals are AI-generated and the licence line is his to confirm).
- Models, rigs, animations, palette and painted floors: made for GRIND by Claude (Claude) as Python scripts, 2026-12-28. No downloaded models, textures or generated images.
- Tools: Blender 4.3.2, Godot 4.8. Editable originals and replacements: `realm/art/world/*.blend` and `*.py`.
