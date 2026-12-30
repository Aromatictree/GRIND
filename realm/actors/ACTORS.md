# Heroes and the Guild Master

3D interpretations of Tonzoffun's sprites (`sprites/tonzoffun/`), AI-assisted modelling (Claude writes the Blender scripts; no generated meshes, no downloaded assets).
Tools: Blender 4.3 in the background, Python. Editable originals: `realm/art/heroes/*.py` (the source) and `realm/art/heroes/<file>.blend` (rig, meshes, all actions).
Rebuild one: `blender -b --factory-startup --python realm/art/heroes/build.py -- patch_knight`, then `realm/art/heroes/imports.sh OUT hero_patch-knight`. Check it: `check_hero.gd` (modes `facts`, `size`, `sheet`). Pictures at full size, straight from the GLB: `look.gd` (modes `turn`, `poses`, `line`); `go.sh OUT rubber_duck` builds and pictures in one go.

## The same for everybody
- 1.7 m tall, origin between the feet, faces +Z. One 512 px palette inside the GLB; the light and dark are painted through it. Materials: `<id>_paint`, `<id>_glow` (emissive).
- **Bones:** the contract's, plus `weapon.R`, `weapon.L` (the hero's own weapon: in the hand in battle, stowed otherwise) and `cape_1`, `cape_2` (cloth, already simulated into every animation).
- **grip.R / grip.L:** the handle runs along +Y, blade up. +X points past the knuckles: that's where a cutting edge goes. `back` is the same for a stowed item.
- **Meshes:** `body` always; `weapon` = the hero's own weapon. Hide `weapon` when the hand holds an item from `realm/items/`.
- **Own bones:** some have a few more: Tether (`fox`, `fox_head`, `fox_tail`, `fox_front`, `fox_hind`), Planner (`rule_1`, `rule_2`), Twin (`bits_1` to `bits_4`), Wildcard (`cart`, `wheels`). They are animated in every move; nothing to do in the game.
- **Meshes:** Tether has a third one, `fox`.
- **Role poses:** `slash`, `shoot`, `cast`, `heal` and `ready` differ per style. An archer's `shoot` (bow in grip.L, right hand draws) belongs to query, ping and the master; the others throw with the open hand or point the staff.
- **Ping** has one extra, `shoot_cannon` (lands at 0.45): use it with his own hand cannon, and `shoot` when he holds a bow.
- While sitting, a hero's own weapon lies on the ground beside them.
- The usual camera stands at a hero's right side (they face +X), so cheer and wave use the left arm and the face stays visible.

| Animation | Seconds | Lands | Note |
|---|---|---|---|
| idle* ready* run* | 2.4, 1.5, 0.467 | | run covers exactly 4.2 m/s at speed 1 (`actor.gd` RUN); scale the speed with the pace |
| slash shoot cast heal | 1.0 (0.95 one-handed), 1.0, 1.3 (1.4 two-handed), 1.27 | 0.40, 0.45, 0.50, 0.50 | start and end in `ready` |
| hit down rise | 0.6, 1.2, 1.2 | | down ends lying face down, body forward of the origin; rise starts there and ends in `ready` |
| cheer wave | 1.7, 1.5 | | end in `idle` |
| sit* eat sit_eat | 3.0, 2.4, 2.4 | | sit is on the ground; `sit_eat` is an extra: eating without standing up |
| pour* stir* hammer | 1.6, 1.2, 0.8 | hammer 0.35 | pour and stir hold their tilt; the item in grip.R does the work |

## Who
| File | Triangles | Style | Reads by |
|---|---|---|---|
| master | 6,614 + one outfit (3,690 coat, 3,146 apron, 2,516 cloak) | plain (one hand, any item) | brown hair with a tail, shirt and vest; the outfit |
| hero_patch-knight | 11,962 | heavy (two hands) | rose shoulder, crimson cape, blue patch, slab sword |
| hero_redline | 9,024 | twin (two daggers) | wild hair, red scarf falling into pixels, one red and one green blade |
| hero_voidcast | 6,356 | staff | empty hood with two cyan lights, jagged violet hem, shepherd's crook |
| hero_saint-failsafe | 8,694 | wand | white hood with red brackets, blonde hair, stepped red hem, gold ring wand |
| hero_query | 9,610 | bow (in grip.L) | teal hood edged in gold, gold feathers, long coat, white trousers |
| hero_ping | 9,794 | cannon | goggles, lime trim and cape, big gloves, hand cannon |
| hero_lady-latency | 9,218 | staff | wine gown with a train, long plait in gold rings, staff of two discs |
| hero_rubber-duck | 11,062 | wand | the duck: yellow hood with a bill and wings, blue coat edged in yellow, round tail; wooden wand with a hole |
| hero_restore-point | 10,684 | wand | deep teal hood with gold crosses, long silver hair, clock on the coat; her save disk hangs from her hand as a lantern |
| hero_tether | 11,954 with the fox | wand | side tail with drumsticks, fur collar, green trousers, rope; steel hook, and the fox on his right shoulder |

**Helpers** (`s:finder` finds `hero_finder.glb`): no turnaround exists, so their backs are our own.

| File | Triangles | Style | Reads by |
|---|---|---|---|
| hero_finder | 10,098 | staff | wide crooked hat with rolled maps, charcoal coat, a lit lantern on a tall staff |
| hero_worker | 10,444 | wand | orange cap, brown beard, blue dungarees, pack with a bedroll; hammer |
| hero_planner | 11,368 | wand | dark blue bowl cut, round glasses, blueprint cape; brass rule that folds on his chest and opens in his hand |
| hero_twin | 10,344 | wand | all pale, hair and cape going teal and breaking into pixels; a sword of light that only shows when he holds it |
| hero_wildcard | 11,311 | wand | ball of red fur with a cart full of things; picks a potion from the cart |

- **Tether's fox** leaps ahead in `slash` (1.2 m), `shoot` (1.45 m) and `cast` (0.8 m) and lands with the blow, then climbs back; in `down` it sits by his head; in `hammer`, `pour` and `stir` it watches from the ground.
- **Wildcard** is about 1.9 m long: the cart reaches 1.2 m behind the origin. The wheels turn with `run`.
- References: Tonzoffun's v2 sheets and, for the ten heroes, his v3 turnarounds (looked at, never shipped).

## Known differences from Tonzoffun's v3 turnarounds (the first seven)
Colours that were clearly off are fixed (Redline's hair and trousers, Voidcast's crook, Ping's eyes and shorts, Saint Failsafe's eyes and red hood edge, Lady Latency's staff). Still different, and a rebuild rather than a fix:
- **Patch Knight:** the cape should hang from his right shoulder only and reach the shins; stitched seams and a second plate on the left thigh; the sword is longer, pointed, with a thorn guard and bramble wraps.
- **Redline:** the turnaround has one steel sword and one green scabbard on his left hip; ours has the red and the green dagger of the v2 sheet. The scarf should blow to his right; the belt has a buckle.
- **Voidcast:** a wide pointed hood whose tip bends to his right, a diamond-shaped opening, a thick scarf with one end on his right, even zigzag hems.
- **Query:** long wavy hair down her back, gold feathers as shoulder pieces with bare shoulders above, white puffed sleeves, dark bracers, a longer coat with a split hem, baggy white trousers.
- **Ping:** bigger hair, the goggle strap visible behind, a hooded jacket without lime edges, a lime sash with a round clasp, a pouch on the right hip, bare upper arms, a grey buckle.
- **Saint Failsafe:** hood lower and rounder with a red stepped band at its back, bigger bracket marks, fuller hair, the wand shorter and hung on the right front of the belt.
- **Lady Latency:** loose wavy hair held by one wide gold band instead of the plait, collar open in a V, longer sleeves, larger discs in one gold frame.

## The Guild Master's outfits (`master.glb`)
Our own design, no sprite to follow. `body` alone is complete ("Plain clothes"). Each outfit is one mesh on top; show one at a time, `dress("")` hides all three.

| Mesh | Id | Name | What it is |
|---|---|---|---|
| `outfit_guild-coat` | guild-coat | Guild Coat | navy coat to the knee, gold edges, red lining, high collar, epaulettes |
| `outfit_forge-apron` | forge-apron | Forge Apron | leather apron, heavy gloves, red neckerchief, goggles in the hair |
| `outfit_road-cloak` | road-cloak | Road Cloak | wide hat with a feather, long green cloak, orange scarf, satchel |
