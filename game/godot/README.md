# Gambit Swarm (Godot port)

This is a reverse tower defense game, ported from the TypeScript/web version in `../gambit-td`. You don't place towers. You build an attacking swarm, program each unit type with a node-graph **gambit** brain, launch it, and then watch the battle play out on its own.

* **Engine:** Godot **4.7.2 stable**. It was tested with `v4.7.2.stable.official.ed1daf0bf` and should work on any Godot 4.3 or newer.
* **Language:** GDScript with static typing. No C#.
* **Renderer:** **Forward+** (Vulkan / D3D12 / Metal) for the HD-2D battlefield, **Mobile** on mobile, with automatic fallback to **Compatibility** (OpenGL 3) when Vulkan isn't available. Effects that the active renderer can't do are switched off. See [Graphics (HD-2D)](#graphics-hd-2d).
* **Resolution:** 1600×900 base, stretch mode `canvas_items` with aspect `expand`, so it scales to the window.

## Open and run

1. Install Godot 4.3 or newer (standard build, *not* .NET). Download it from https://godotengine.org/download.
2. Open the project: Godot Project Manager → **Import** → choose `project.godot` in this folder → **Import & Edit**. Godot imports the assets on first open, which takes a few seconds.
3. Press **F5** (Run Project). The main scene is `res://scenes/main.tscn`.

You can also run it from the command line:

```bash
godot --path .                       # play
godot --path . -- --save-dir=/tmp/x  # play with a throw-away profile (your real save is untouched)
```

Saves are versioned JSON (save v3, with v1→v2→v3 migration) in `user://`. On Linux that is `~/.local/share/godot/app_userdata/Gambit Swarm/`. There are three files:

* `save.json`: per-race progression, defender progress, swarm library and settings
* `run.json`: the run in progress, which can be resumed
* `community.json`: the local challenge repository

Writes are atomic: the game writes a temp file, then renames it.

## Controls

| Where | Control |
|---|---|
| Everywhere | Mouse. **< Home** at the top-left. Toasts appear bottom-right. |
| Talent tree | Click a node to select it. **Double-click** buys a rank and **right-click** refunds one. The side panel has Buy / Refund / Refund all. |
| Run map | Click a node with a gold ring (the reachable ones). **Abandon run** banks currency at the failure rate. |
| Pre-battle setup | Use **+ / − / max** per unit (**Shift** = ±5). Spawn order has ^ / v and an *interleave* toggle. Click unit tabs to edit gambits. **Launch wave** starts the battle. |
| Gambit editor (GraphEdit) | Click a palette entry to add a node. Drag from an output port to an input to wire them. Drag a wire end away from an input to cut it, or **right-click** a wire. Select nodes and press **Delete**. Parameters are edited inline (SpinBox/OptionButton). Mouse wheel zooms, middle-drag pans, and **Fit view** reframes the graph. The status line shows validation errors, and nodes with errors get red titles. |
| Battle | **V** switches between the HD-2D diorama and the classic 2D view. **Tab** (or **Wide**) hides the inspector. HD-2D camera: **mouse wheel** zooms, **middle/right-drag** pans, a sideways **right-drag** or **Q/E** orbits slightly (±28°), and **arrows / A / W** pan. **Space** pauses. **1/2/3/4** set the speed to 1×/2×/4×/8×. **D** toggles the debug overlay (gambit decisions and tower states). **S** skips to the end. **Click a unit or tower** to inspect it: the side panel shows its gambit graph read-only, with the **live active path highlighted** (gold = chosen branch, green = true, red = false, orange = rejected, grey = skipped). |
| Defender Mode | Click a dashed build slot to build, upgrade (tier 2 picks path A/B) or sell. Edit tower gambits in archetype tabs. Tick test swarms, then **Run verification** (it runs in a worker thread). Each result has **Watch replay**. Then **Upload** or **Copy share code**. **AI suggest** applies a hard-AI layout. |
| Library / Community | **Copy share code** copies to the clipboard and also shows the code in a selectable field. Paste a `GSS1.` (swarm) or `GSD1.` (defense) code and press **Import**. |

## What is ported

Everything is **playable** unless it is listed as stubbed below.

**Priority 1, the core loop:**
* **Deterministic sim** (`scripts/sim/battle.gd`, RefCounted with no Node dependencies):
  * fixed `dt`, seeded mulberry32 RNG
  * all unit mechanics: attack, sprint, regen, adapt resistances, shields, EMP, heal, death split / death spawn
  * all 6 tower archetypes with their upgrade paths and tower gambits: Gatling, Flamer (splash), Tesla (chain), Cryo (slow), Pulse (AoE), Mortar (long-range splash), plus overcharge
* **Gambit model** (`scripts/gambit/`):
  * graph model, node registry (unit + tower domains), defaults
  * compiler/evaluator with a per-node trace
  * validation: cycles, dangling/missing inputs, ability gating, locked node types, action-slot limit
* **GraphEdit editor:**
  * palette with locked and ability-disabled entries
  * connect/disconnect, inline params, delete, reset to default
  * validation feedback
  * live highlighting during battles
* **Run flow:**
  * pre-battle setup (intel preview, composition vs budget, spawn order, per-unit gambit tabs)
  * battle with pause, speed, skip, inspect and debug overlay
  * branching run map, rewards (boon / new unit / gambit node), run summary
* **Per-race meta progression**, siloed per race (currency, talents, unlocks and gambits never leak between races). It has a visual talent tree: nodes plus prerequisite wires drawn with `_draw`, and buy/refund.
* **Versioned JSON saves** at `user://`, with migration and sanitising of untrusted data.

**Priority 2:**
* **Defender Mode**: rank/XP track separate from the race trees, build slots, budget tiers, tower graphs, verification against ≥3 swarms with a proof hash, replays, upload.
* **AI defenders**: easy, normal, and hard. Hard scouts your latest saved swarm and programs tower gambits.
* **Skirmish vs AI**: normalized rules or your own talents. It awards no currency.
* **Swarm Library**: campaign winners are auto-recorded, wins can be saved manually, samples are included, and swarms can be imported or deleted.
* **Community Challenges**:
  * local repository with attempts/clears per race
  * imported defenses are re-verified locally before they are accepted
  * imported defenses also show up as `@` community nodes in new runs
* **Share codes** (`GSD1.` / `GSS1.`, lz-string URI encoding) are **byte-identical to the web version**, so codes can be pasted between the two builds.

**Stubbed / not ported:**
* The web build's optional **HTTP dev-server repository** (`/api`, `npm run dev`). Repositories sit behind the `StrategyRepository` interface (`scripts/opposition/strategy_repository.gd`), and only `LocalRepository` (a JSON file) is implemented. An HTTP version would subclass it using `HTTPRequest`. The repository dropdown shows only "This device".
* No audio, no animations beyond the `_draw` effects, and no export presets. Add export presets yourself from *Project → Export*.

## Architecture

```
project.godot            autoloads: EventBus, Save, Progression · main scene scenes/main.tscn
data/*.json              ALL game data (units, towers, talents, boons, node catalogs, default graphs, maps, sim tuning, opposition)
scripts/core/            DB (data access), GRng (mulberry32), Util (JS-compatible round/hypot/FNV/json)
scripts/gambit/          GraphModel (+validation), NodeRegistry, CompiledGambit (evaluator), GambitDefaults, contexts
scripts/sim/             Levels (paths, procedural levels), Battle (+SimUnit/SimTower/contexts)
scripts/progression/     ModifierStack, Talents, Loadout, RunLogic (maps, rewards, payout), SaveModel (versions/migration)
scripts/opposition/      Defense, AIDefender/ScriptedDefender/HumanDefender (DefenderController), Swarms, Rules,
                         DefenderProgress, Campaign hooks, Codes + LZString, StrategyRepository/LocalRepository
autoload/                event_bus.gd (signals) · save.gd (user:// IO, atomic) · progression.gd (session state)
ui/                      main.gd (router, toasts, CLI flags) · screen.gd (base) · ui_kit.gd (theme + helpers)
ui/widgets/              FieldView (Node2D _draw renderer) + FieldHost · GambitGraphEditor (GraphEdit) · TalentTreeView · RunMapView
ui/screens/              home, talents, lab, run_map, setup, battle, reward, summary, skirmish, library, community, defender
ui/autoplay.gd           scripted end-to-end driver used for validation + screenshots (incl. --autoplay=hd2d)
autoload/graphics.gd     Graphics settings (user://graphics.cfg) + renderer capability checks
scenes/battle/           BattleView3D (+ .tscn), BattleView3DHost (SubViewport + post), TerrainBuilder, SpriteLibrary,
                         HD2DCamera, FxDirector
scenes/fx/               FxParticles (GPUParticles3D) + one .tscn per effect
shaders/                 custom .gdshader files (+ inc/*.gdshaderinc)
scripts/render/          EnvironmentPreset resource (one .tres per biome in art/environments/)
art/                     sprites/ (generated pixel art + emission maps), fx/, ui/ (9-slice frames), fonts/ (OFL), environments/
tools/art/gen_sprites.py procedural pixel-art generator (Python 3 + Pillow); writes art/sprites, art/fx, art/ui
tests/                   headless test runner + suites + TS parity fixture
tools/ts_bridge/         regenerates data/*.json and tests/fixtures/parity.json from the TS sources
```

The sim, gambits, progression and opposition code are plain `RefCounted` classes and never touch the scene tree. The UI only reads sim state and draws it.

Rendering uses `Node2D._draw`, with a distinct glyph per tower archetype and a shape per race. Units show HP/shield/slow/adapt indicators. There are per-damage-type shot effects, splash, chains, and death and split puffs.

## Graphics (HD-2D)

In 3D mode the battlefield is an HD-2D diorama in the style of Octopath Traveler / Triangle Strategy: chunky low-poly terrain built from the level, 2D pixel-art sprites billboarded into it, a tilted narrow-FOV camera, tilt-shift depth of field, bloom, soft shadows and a colour grade. The classic 2D view is still there (**V** in battle, or *Graphics settings → Battle view*), and both views read the same sim.

### How it is built

* **Decoupled.** `BattleView3D` only *reads* `Battle` state each frame (units, towers, `fx` events, `time`) and never writes to it. Sim code and data are byte-for-byte unchanged, so the tests and TS parity still hold. Map px → world: `world = ((x-480)/20, h, (y-270)/20)`, so 1 tile = 20 sim px = 1 world unit.
* **Terrain** (`TerrainBuilder`): a MultiMesh of ground tiles from the 48×27 grid, with per-tile height jitter, raised plateaus and 5 tiles of border cliffs. The path is dug out as a recessed **trench** with stepped walls. It also adds an animated flow ribbon (`path_flow`), a creep decal near the spawn (`creep_decal`), and procedural props per biome as MultiMeshes with flat-shaded low-poly meshes: rocks, bushes, trees, crystals, pipes, ice shards and emissive props with small point lights. There is a **spawn portal** (`portal` shader, swirling motes, light) and a **breach gate** with a pulsing core (`breach_core` shader; its `pressure` uniform tracks breaches against the quota) and embers.
* **Biomes:** one `EnvironmentPreset` resource per map template in `art/environments/`: *Verdant Highlands*, *Crystal Hollows* (night), *Rust Foundry* and *Frost Tundra*. Each sets terrain/prop palettes, prop kinds, sky, ambient, sun angle/colour, fog and the grade (lift/gain/saturation/contrast/vignette/glow).
* **Sprites** (`SpriteLibrary`, `sprite_billboard.gdshader`): `Sprite3D` with nearest filtering and a Y-axis billboard. The billboard follows the main camera's right axis via a uniform, so shadow passes see the same quad. The origin is snapped to the texel grid. Sprites are lit (sun and point lights) and cast shadows, with a pixel rim light and an emission map. Per-instance effects are hit flash, dissolve (deaths and breaches, with a red edge at the gate), cryo frost, burn glow, adaptable iridescence (hue shift), selection outline and tint.
  * Units are 32×32 with idle / move / attack rows × 4 frames. Towers are 40×56 with idle / attack × 4.
  * Units flip to face their screen-space direction of travel. Towers play their attack row when their shot event appears.
  * Destroyed towers slump and darken.
* **Overlays:** HP/shield bars (`hp_bar` shader) and shield bubbles (`shield_bubble`, fresnel). With the debug overlay on, `Label3D` debug text shows the gambit action. The selection ring and tower range rings are projected onto the ground: `Decal` on Forward+/Mobile, and a `range_ring` shader plane on Compatibility. Clicking picks the nearest projected unit/tower, so the inspector and debug overlay work exactly as in 2D.
* **VFX** (`FxDirector`): it is stateless per frame. It rebuilds from `battle.fx`, so 8× speed and *Skip* can't desync it.
  * Projectiles are MultiMesh glow bolts; mortar shells fly on arcs.
  * Tesla chains use `tesla_arc` ImmediateMesh ribbons, re-jittered each frame.
  * Mortar/pulse splash uses `shockwave` rings. Flamers get `heat_distortion` haze quads (screen-texture refraction).
  * A pool of 14 OmniLights is assigned to the newest shots, explosions, EMPs and firing towers.
  * New events spawn `GPUParticles3D` scenes from `scenes/fx/`: muzzle flashes, explosions, death bursts, regen sparkles, EMP rings, frost hits, sparks and flame streams. A live-particle budget scales with quality.
* **Camera** (`HD2DCamera`): 40° pitch, 26° FOV, smooth (exponentially damped) pan, zoom and orbit, clamped to the board. Tilt-shift uses `CameraAttributesPractical` near/far DOF bands around the focus point.
* **Post:** `WorldEnvironment` provides a procedural sky, Filmic tonemap, glow (bloom), depth and height fog, volumetric fog with sun light shafts, and SSAO + SSIL. On top of that, `post_hd2d.gdshader` (a CanvasLayer inside the 3D SubViewport) does the colour grade (lift/gain, split tone, saturation, contrast), vignette and film grain, plus a **screen-space tilt-shift fallback** used when real DOF is unavailable or quality is Low.
* **Menus:** a light HD-2D skin with procedurally drawn 9-slice pixel frames for panels and buttons (`art/ui/`). Titles use **Silkscreen** and body text uses **Pixelify Sans**. The layouts are unchanged.

### Shaders (`shaders/`)

| File | What it does |
|---|---|
| `sprite_billboard.gdshader` | Y-billboard + texel snap + rim light + emission; uses the `inc/` hit flash, dissolve and frost overlay |
| `inc/pixel_snap`, `inc/hit_flash`, `inc/dissolve`, `inc/frost` | Shared includes |
| `terrain.gdshader` | Tile tops with per-cell variation and pixel noise, layered cliff strata on the sides, and creep tint (MultiMesh `INSTANCE_CUSTOM`) |
| `path_flow.gdshader` | Packed dirt with ruts plus an animated energy flow (chevrons streaming toward the breach) |
| `creep_decal.gdshader` | Organic creep spread around the spawn |
| `shield_bubble.gdshader` | Fresnel shield with a hex shimmer and hit ripple |
| `heat_distortion.gdshader` | Flamer heat haze (screen-texture refraction) |
| `tesla_arc.gdshader` | Additive flickering arc ribbon |
| `shockwave.gdshader` | Expanding ground ring for mortar/pulse/EMP |
| `range_ring.gdshader` | Ground ring fallback (Compatibility) and the selection ring |
| `portal.gdshader`, `breach_core.gdshader` | Spawn portal swirl; breach core pulse driven by pressure |
| `lowpoly_prop.gdshader` | Flat-shaded props via derivative normals, with optional emission |
| `hp_bar.gdshader` | Billboarded HP + shield bar |
| `post_hd2d.gdshader` | Grade, vignette, grain and tilt-shift fallback (canvas_item) |

### Renderer requirements

| Renderer | When | What you get |
|---|---|---|
| **Forward+** (default) | Desktop GPU with Vulkan 1.0+ (Windows/Linux), D3D12 (Windows) or Metal (macOS) | Everything: soft shadows, SSAO + SSIL, volumetric fog / light shafts, real DOF, decals, glow |
| **Mobile** | `rendering_method.mobile` (Android/iOS) | No SSAO/SSIL or volumetric fog. DOF, decals, glow and shadows still work. |
| **Compatibility** | Automatic fallback when Vulkan is missing (`rendering_device/fallback_to_opengl3=true`), or `--rendering-method gl_compatibility` | No SSAO, volumetric fog or DOF: the post shader's tilt-shift is used instead, and range rings are shader planes instead of decals. Shadows, glow, particles and all custom shaders still work. |

`Graphics.supports()` reports what the running renderer can do, and *Graphics settings* shows it. Unsupported effects are turned off rather than left broken.

**Hardware notes.** Michael's GPU is unknown, so treat these as things to check:

* Volumetric fog and SSIL are the most expensive passes. Quality **Medium** drops them.
* Integrated GPUs and old drivers may prefer Medium or Low.
* Very old GPUs without Vulkan get Compatibility automatically.
* macOS needs Godot's Metal or MoltenVK build. That is standard in 4.3+.
* `GPUParticles3D` needs compute-capable drivers. On a broken driver, set quality Low, which cuts the particle budget.

### Settings

*Home → Graphics settings*. They are stored in `user://graphics.cfg`, separate from the save, and applied live.

| Setting | Values |
|---|---|
| Battle view | HD-2D diorama (3D) / Classic 2D |
| Quality | **Low**: 1k hard shadows, no SSAO, no volumetric fog, screen tilt-shift, fewer particles and lights. **Medium**: 2k soft shadows, SSAO, real DOF. **High**: 4k soft shadows, SSAO + SSIL, volumetric fog, full particle budget. |
| Toggles | Tilt-shift DOF, bloom/glow, shadows, SSAO, volumetric fog, grade + vignette + grain, camera orbit |

### Art pipeline and licenses

* All sprites, FX textures and UI frames are **procedurally generated by code**: `python3 tools/art/gen_sprites.py`, which needs Pillow. There are no third-party or copyrighted images. The script also writes the contact sheets `screenshots/hd2d_sprite_sheet_*.png`.
* Fonts in `art/fonts/` are **Silkscreen** (Jason Kottke) and **Pixelify Sans** (Stefie Justprince). Both are from Google Fonts under the **SIL Open Font License 1.1**, and the license texts sit next to the font files.
* Textures import lossless without mipmaps (`[importer_defaults]` in `project.godot`), so pixel art stays crisp even on a fresh import.

### Validation and screenshots

```bash
# headless smoke test of the 3D view (no rendering)
godot --headless --path . -- --save-dir=/tmp/x --autoplay=hd2d
# real Forward+ screenshots + perf numbers (Linux CPU Vulkan via lavapipe works too)
godot --path . --rendering-method forward_plus -- --save-dir=/tmp/x --autoplay=hd2d --screenshots=res://screenshots
```

This writes `screenshots/hd2d_*.png` and `screenshots/hd2d_perf.txt`:

* the wide battlefield and a combat close-up
* each race, the tower lineup and each biome
* the debug overlay in 3D
* quality Low
* the real battle screen, normal and wide
* the settings screen and the themed home screen
* `hd2d_before_after.png` (classic 2D on the left, HD-2D on the right)

**Measured perf** (a 1600×900 window on **llvmpipe**: software Vulkan on the CPU, with no GPU at all, so treat these as a worst-case floor):

| Scene | Frame time | Draw calls | Primitives |
|---|---|---|---|
| Wide battlefield, High | ~282 ms (3.5 fps) | 193 | 70k |
| Combat close-up, High | ~289 ms (3.5 fps) | 126 | 100k |
| Quality Low / Medium / High | 121 / 214 / 289 ms | ~193 | 70k |

On **Compatibility** (OpenGL, same llvmpipe) the same scenes run at ~104 ms High and ~81 ms Low, since the expensive passes are absent there. See `screenshots/hd2d_compat_fallback_*.png`; those captures were taken before the screen-space tilt-shift was softened. The draw-call count stays flat because terrain, props and projectiles are MultiMeshes. On any real discrete or integrated GPU this budget sits far under 16 ms. The quality tiers mainly scale the fill-rate passes: SSIL, volumetric fog, shadow size and DOF.

## Tests

```bash
godot --headless --path . --import            # first time / after adding scripts
godot --headless -s tests/run_tests.gd --path .            # all suites
godot --headless -s tests/run_tests.gd --path . -- --filter=parity
```

There are 66 tests in 6 suites. All pass and take about 65 s, mostly full-battle replays.

| Suite | Tests | Covers |
|---|---|---|
| `test_evaluator` | 11 | the evaluator |
| `test_graph` | 11 | graph validation and cycles |
| `test_progression` | 12 | talent purchase/refund, race isolation, run payout, save round trip, migration |
| `test_sim` | 10 | determinism and archetype/unit mechanics |
| `test_opposition` | 13 | defense validation, AI, verification, repository, codes |
| `test_parity` | 9 | the TS cross-check below |

**TS parity cross-check.** `tools/ts_bridge/export.sh` runs the original TypeScript (rolldown + node) to produce `tests/fixtures/parity.json`, and `test_parity` checks the Godot results against it:

| Check | Result |
|---|---|
| RNG streams | bit-exact |
| FNV / pairSeed hashes | match |
| procedural levels | match |
| run maps | match |
| build slots | match |
| campaign battles | 12/12 identical results |
| AI defenses | 9/9 identical |
| sample swarm replays | 18/18 identical |
| share codes | byte-identical |

Battle time is compared with a 1e-6 tolerance.

**Other validation:**

```bash
godot --headless --path . -- --check-scripts                       # load every UI script
godot --headless --path . -- --frames=300 --save-dir=/tmp/gs       # run the main scene N frames
godot --headless --path . -- --save-dir=/tmp/ap --autoplay=run,verify,challenge
xvfb-run -a -s "-screen 0 1600x900x24" godot --path . --rendering-driver opengl3 --resolution 1600x900 \
   -- --save-dir=/tmp/shots --autoplay=run,verify,challenge --screenshots=$PWD/screenshots
```

What the autoplay does:
1. Plays a whole biological run through the real screens: map → setup (auto-fill) → battle (skip) → reward, until the summary.
2. Unlocks Defender Mode in its throw-away profile.
3. Applies "AI suggest" and verifies against 3 sample swarms. It retries other seeds/tiers until one holds, checks that the proof is deterministic, and uploads.
4. Attacks the uploaded defense as a Community Challenge and checks that the attempt was recorded.

Screenshots of each screen are in `screenshots/`.

## Differences from the web version

* **Burn / armor:** the TS game has neither. Flamer is splash thermal damage and "armor" is per-damage-type resistance. The port keeps that behaviour exactly for parity.
* **Foreign data:** the TS `Battle` throws on foreign-race units or a foreign modifier stack. The Godot port drops or replaces them and records a `warnings` entry. Same isolation guarantee, but no crash.
* **Death-spawn bug:** in TS, a death-spawned unit type that isn't in the roster has no compiled brain, a latent crash. The port compiles brains lazily (`Battle._ensure_brain`), so it doesn't crash. Parity fixtures don't hit this case, so results are unchanged.
* **Verification speed:** GDScript runs the sim at about 0.4 ms per step, so a full verification of 3 swarms takes about 2–6 s. Defender Mode runs it on a worker `Thread` so the UI stays responsive. The practice range in the Gambit Lab runs synchronously and pauses the UI for a few seconds.
* **Proof hashes:** they use the same JSON + FNV scheme and identical inputs as the web version, so they are expected to match. That hasn't been checked directly against the web build; only the share codes have been.
