# Gambit Swarm — reverse tower defense with node-graph gambits

You're the attacker. You pick a race, compose a wave within a budget, and program each unit type's
behaviour as a **visual node graph** of gambits. Then you launch the wave, and it plays out on its own
against a tower-defended path. Get enough units through to the breach line (the **quota**) to clear
the level. Runs are roguelite: a branching map of encounters, rewards between levels, and
**per-race** meta progression through talent trees.

```bash
npm install
npm run dev        # http://localhost:5173  (also serves the optional /api dev backend)
npm test           # vitest unit tests (88 tests)
npm run build      # typecheck + production build to dist/
```

## Design changes (from Michael, applied during development)

1. **The gambit editor is a visual node-graph editor**, not an FFXII-style text list. It works like a
   blueprint editor: drag nodes from a palette, wire ports together, edit parameters inline, pan and
   zoom, and delete nodes and wires. The gambit spirit stays in the **Priority Selector** node: it
   tries its branches top to bottom, and the first valid branch wins.
2. **Roguelite meta progression.** A run is a 5-level branching map with harder levels as you go,
   and you pick 1 of 3 rewards after each win. A loss ends the run. Each race earns its own
   persistent currency, which you spend in that race's talent tree.
3. **Progression is fully siloed per race.** Biological (Biomass), Adaptable (Genes) and
   Technological (Data) each have their own currency balance, talents, unlocks, saved gambit graphs
   and stats. The data model enforces this: modifiers carry a race tag, and a `ModifierStack` is
   bound to one race, so it throws on a foreign modifier or a foreign unit.
4. **Battles are autonomous.** Most of the game happens before the battle: the gambit graphs, the
   talent trees, and the setup (composition, budget, spawn order, gambits). During a battle you can
   only pause, change speed (1–8×), skip, inspect units, and toggle the debug overlay. **Wins and
   losses both pay currency**, and a loss pays less, scaled by how far you got.
5. **Tower archetypes + tower gambits.** Six tower archetypes, each with tiers and two upgrade paths,
   and each archetype is programmed with the *same* node editor using a tower-specific node registry.
6. **Opposition is asynchronous and community-driven** (this replaced an earlier hot-seat idea, which
   was never built). Beating the campaign unlocks **Defender Mode**. There you build and program a
   defense, verify it against recorded winning swarms, and upload it as a **Community Challenge**.
   The AI defender is still used for the campaign, skirmishes and defense suggestions.

## Game loop

Home (pick race) → **Talent tree** / **Gambit Lab** / **Start run** → run map → **Pre-battle setup**
(intel, composition, budget, spawn order, per-unit gambit graphs) → autonomous battle → reward pick
(boon / new unit / gambit-node unlock) → … → boss (Citadel) → run summary (currency banked to that race only).

Home also has four mode cards: **⚔ Skirmish vs AI**, **🌐 Community Challenges**,
**🛡 Defender Mode** (🔒 until a campaign win) and **🧬 Swarm Library**.

## Gambit graphs

### Editor (`src/ui/editor.ts`)
- Palette grouped into Flow / Conditions / Logic / Actions. Drag an item onto the canvas, or click it
  to place it in a free spot. Locked node types (🔒) and actions the unit lacks the ability for are disabled.
- Drag from an **output** port (right side) to an **input** port (left side) to make a wire. While you
  drag, legal targets light up and illegal ones fade, so cycles and kind mismatches are refused up front.
  Dragging from a wired input detaches that wire so you can re-route it.
- Each node edits its parameters inline (HP %, tower type, range, N, damage type, target priority,
  selector slot count).
- Select a node or wire and press Delete/Backspace to remove it. You can also use the node's × button,
  or right-click a wire to cut it.
- Mouse wheel zooms around the cursor and dragging the background pans. There are also Fit and Tidy
  (auto-layout) buttons, plus Export/Import JSON and Reset to default.
- Validation runs live. The status bar shows errors and warnings, and nodes with errors are outlined
  in red. A graph with errors can be saved, but the unit then uses its **default brain** in battle,
  and you're warned about this before launch and in the battle HUD.
- **Debug overlay:** in battle, click a unit to see its type's compiled graph. The path that won this
  tick is highlighted live (gold). Conditions that evaluated true are green, false is red, branches
  that were valid but infeasible are orange (e.g. on cooldown or no target), and skipped lower-priority
  branches are grey.

### Model and evaluator (`src/gambit/*`, no DOM)
- `graph.ts` is plain JSON-serializable data `{version, unitType, nodes[], edges[]}`. It covers
  mutation helpers, `canConnect`, `validateGraph` and `parseGraph`/`serializeGraph`. Validation
  rejects unknown types, missing or multiple roots, duplicate ids, dangling or bad ports, port-kind
  mismatches, inputs with more than one wire, missing required inputs, bad params, **cycles**, locked
  node types, actions the unit can't perform, and too many action nodes for your slot limit. Nodes
  that don't feed the brain only get a warning.
- `evaluator.ts` turns a valid graph into a fast per-tick evaluator. Its semantics:
  - An **Action** branch is valid when its optional `when` input is true (or unwired) **and** the world
    says the action is feasible.
  - A **Priority Selector** returns the first valid branch, in slot order #1..#N. Selectors can be nested,
    and a selector's `when` gates the whole selector.
  - **AND/OR** short-circuit, and conditions are memoised per tick.
  - If no branch is valid, the decision is `null` and the unit advances.
  - Each evaluation returns `activeNodes`, `activeEdges` and a per-node `trace` for the overlay.
- `defaults.ts` holds hand-made default graphs for all 9 unit types, built only from base nodes.

### Node catalog
| Category | Nodes |
|---|---|
| Flow | Priority Selector (1–8 ordered slots + `when` gate), Unit Brain (output) |
| Logic | AND, OR🔒, NOT🔒 |
| Conditions | Always, Self HP <, Self HP >, Tower in range (type, range), Last hit by (damage type), Shielded, Towers ≥ N🔒, Ally HP <🔒, Allies ≥ N🔒, Near exit🔒, Chance %🔒 |
| Actions | Advance, Attack Tower (nearest/weakest/strongest/type), Heal, Split, Project Shield, EMP, Adapt, Sprint, Retreat🔒, Hold🔒 |

🔒 nodes are unlocked by race talents (permanently, for that race only) or by an in-run reward (for that run only).
The number of action nodes is capped by **gambit slots**: 4 at base, raised by talents and boons.

## Races and units
| Race | Units (🔒 = unlock via talent or in-run reward) | Identity |
|---|---|---|
| Biological | Swarmling, Brute, Broodmother🔒 | mass, regen, death-split (Fission Sacs), weak to thermal |
| Adaptable | Morph, Splitter, Chimera🔒 | resistance adapts toward the last damage type taken (speed and cap are talent stats) |
| Technological | Drone, Aegis, Disruptor🔒 | shields, EMP (disables towers), ranged, weak to energy |

Towers: Gatling (kinetic), Flamer (thermal splash), Tesla (energy chain), Cryo (cold slow). Units can
stop and attack towers (towers have HP), or ignore them and run for the breach. That trade-off is
the main thing your graphs decide.

## Meta progression (`src/progression/*`, no DOM)
- **`talents.ts`** has data-driven trees: 11 talents per race with prerequisites (including rank
  requirements and multi-parent nodes), per-rank costs, max ranks, and effects. The effects are stat
  modifiers, `unlockNode`, and `unlockUnit`. `canPurchase`/`purchase`/`canRefund`/`refund`/`refundAll`
  are pure rules. A refund returns that rank's cost and is blocked while a dependant still needs it.
- **`modifiers.ts`** is the stat system: `(base + Σadd) × (1 + Σmul)`, optionally filtered by unit type.
  Stats include maxHp, hpRegen, speed, damage, attackRate, deathSplitChance, adaptSpeed, adaptCap,
  shieldStrength, empDuration, healPower, cooldownRate, resist*, startBudget, gambitSlots and
  essenceGain. `ModifierStack(race)` and `resolveUnitStats(def, stack)` enforce the race silo.
- **`run.ts`** covers the run map (5 layers, 1-3 nodes per layer, battle/elite/boss), `buildLoadout`
  (one race's talents plus that race's run boons and unlocks), reward rolls, and the payout. A win pays
  per level cleared (scaled by depth, with elite and boss bonuses). A loss pays 75% of that plus partial
  credit for the failed level's breach progress. The payout is multiplied by `essenceGain` and banked
  **only** into the run's race.
- **`save.ts`** is a versioned save in localStorage (`gambit-td.save`), keyed by race:
  `{version: 2, races: {biological|adaptable|technological: {essence, talents, graphs, stats}}}`.
  On load the data is sanitised: talents and graphs that belong to another race are dropped and ranks
  are clamped. **The v1 to v2 migration** handles the legacy shared pool: each talent moves into the
  tree that owns it, and the shared essence is split evenly across the three races. Corrupt or
  unknown-version data falls back to a fresh save. The home screen has a **Reset save** button.
  The active run is stored separately (`gambit-td.run`) so you can resume it after a reload.

## Tower archetypes (`src/data/towers.ts`)
Every archetype has 3 tiers. Each tier adds +20% to stats; tier 2 costs +80% of the base price and
tier 3 costs +120%. At tier 2 you choose one of two paths, which changes how the tower plays.

| Archetype | Cost | Role | Path A | Path B | Overcharge |
|---|---|---|---|---|---|
| Gatling (gun) | 50 | kinetic single-target | Minigun (fire rate) | Railgun (range, damage) | ✔ |
| Flamer (flame) | 60 | thermal cone/AoE vs swarms | Napalm (burn) | Inferno (damage) | — |
| Tesla | 70 | energy chain lightning | Storm Coil (more chains) | Arc Lance (damage) | ✔ |
| Cryo (frost) | 45 | slows | Permafrost (stronger slow) | Shatter (damage vs slowed) | — |
| Shield Breaker (pulse) | 65 | ×3 vs shields | Disruptor Array (×5 vs shields) | Ion Burst (splash) | ✔ |
| Mortar | 80 | long-range splash, slow shells | Cluster (wider splash) | Heavy (damage) | ✔ |

**Tower gambits** use their own registry (`src/gambit/towerNodes.ts`). They share the editor,
validator and evaluator with unit graphs, and a graph's `domain: 'unit' | 'tower'` selects the
registry, so a unit node in a tower graph is `UNKNOWN_NODE_TYPE` and vice versa.
- Conditions: Always, Enemies ≥ N, Tower HP <, Healer in range, Shielded in range, Cluster ≥ N,
  Attacker race is, Leak imminent, Unit type in range, Chance %.
- Actions (targeting modes): Target First / Last, Focus Lowest HP / Highest HP, Prioritise Healers,
  Prioritise Shielded, Target Unit Type, Target Densest, **Overcharge** (3 s at half cooldown,
  12 s cooldown) and Hold Fire.

A tower evaluates its graph whenever it is ready to fire. The first valid branch wins; a targeting
action whose filter matches nothing is "invalid" and falls through to the next branch. Default graphs
(`towerDefaults.ts`): for example, Gatling overcharges at ≥4 enemies and Flamer targets the densest
cluster. In the battle the inspector shows a clicked tower's live graph path, and the debug overlay
labels every tower with its current action.

Campaign (scripted) towers use a plain "shoot the leader" brain until depth 5, where they switch to
the archetype defaults. Programmed towers are much stronger, and that is the skill Defender Mode tests.

## Opposition: Defender Mode and Community Challenges (`src/opposition/*`, no DOM)

### Defender controllers
`DefenderController` turns a request (attacker race, seed, tier, map, scouting) into a defense.
- `ScriptedLevelDefender`: the campaign's seeded procedural levels.
- `AIDefender('easy' | 'normal' | 'hard')`: used for skirmish, for Defender Mode's "AI suggest", and
  for the tests.
  - **Easy** spends ~70% of the budget on random slots, tier 1 only, and ignores your race.
  - **Normal** weights archetypes against your race: flame/tesla/mortar vs Biological; a damage-type
    mix vs Adaptable (repeats are penalised because they adapt); tesla/shield-breakers vs
    Technological. It picks the slots that cover the most path (weighted toward the exit), keeps
    ~25% of the budget for upgrades up to tier 2, chooses paths by race, and fills leftovers with
    cheap towers.
  - **Hard** does what Normal does, plus **scouting** of a swarm loadout (swarm size, healers,
    shields, tanks, EMP) to bias archetypes. It upgrades to tier 3 and **programs tower gambits**:
    leak defence first, then healer focus / shield focus / highest-HP focus depending on the scouting,
    then the archetype defaults.
- `HumanDefender(loadout)`: a player-built `DefenseLoadout`, from Defender Mode or a community code.

### Defender Mode, step by step
1. **Unlock** it by clearing a run's boss (Citadel) with any race (`onCampaignBattle`). That winning
   swarm is recorded automatically into the **Swarm Library** as a test enemy. Saves from before v3
   that already have a win unlock on migration.
2. **Build.** Pick a map and a budget tier:

   | Tier | Defense budget | Attack budget | Quota |
   |---|---|---|---|
   | Skirmish | 480 | 260 | 6 |
   | Standard | 640 | 380 | 8 |
   | Siege | 760 | 520 | 10 |

   Click a dashed build slot (slots are fixed per map) to build an archetype, upgrade it, pick or
   switch its tier-2 path, or sell it. "🤖 AI suggest" drops in a Hard-AI build that respects your rank.
3. **Program.** Each archetype you placed gets a tab with the node editor and tower nodes. All towers
   of an archetype share that archetype's graph.
4. **Verify.** Tick at least 2 test swarms: your recorded winners, imported swarm codes, and 6 bundled
   samples. Each swarm attacks with its recorded roster (trimmed in order to the tier's attack budget),
   spawn order and gambit graphs, under **normalized rules**, with seed `pairSeed(defense.seed, swarm.id)`.
   - The defense is **verified** only if it holds against every one of them.
   - The report gives breaches per swarm, a **Watch replay** button (the identical battle, played
     back) and a `proof` hash of the inputs and outcomes.
   - Any edit clears the verification.
5. **Upload.** Upload to the selected repository and/or copy a **share code** (`GSD1.` + lz-string;
   swarms use `GSS1.`). The repository rejects unverified uploads.
6. **Community Challenges.** Uploaded defenses are listed with their verification, map and tier. Pick
   "attack as" race, run the normal pre-battle setup (composition, spawn order, your gambits) against
   the defense, and play an autonomous battle. **Attempts and clears** are recorded overall and per race.
   - Importing a defense code re-verifies it locally against the 3 default sample swarms before
     accepting it, because codes carry no trusted verification.
   - Imported (non-local) defenses also show up as **🌐 community nodes** at depth 2 in new campaign
     runs, which pay like an elite node and record an attempt or clear.

**Scouting rule.** Attackers see tower positions, archetypes, tiers and paths, but never the tower graphs.

**Talents in PvP.** There is a per-match toggle. The default is **normalized**: no talent or boon
stats, every gambit node available, and 6 action slots. Verification always uses normalized rules,
so a defense is judged the same way for everyone. With the toggle on, your race's talents apply
(and a recorded swarm uses its **talent snapshot**). Skirmishes and challenges pay no race currency,
so there's nothing to farm.

**Defender progression** is its own silo, separate from the race trees. Verifying a *new* defense
pays 20 + 5 XP per test swarm, once per defense id.
- Rank 1: gun, flame, tesla and frost; max tier 2.
- Rank 2 (40 XP): + Shield Breaker; tier 3.
- Rank 3 (120 XP): + Mortar.

### Determinism and loadouts
Both sides are plain JSON. `SwarmLoadout` holds race, roster in spawn order, graphs, talent snapshot
and boons. `DefenseLoadout` holds map, tier, seed, placements with tier and path, and tower graphs.
The sim uses a seeded RNG and a fixed 1/30 s timestep, so the same loadouts and seed always give the
same result. Tests assert identical replays, identical verification reports and proofs, and the same
result after a share-code round trip.

### Repository
`StrategyRepository` (`list / get / upload / recordResult`):
- `LocalRepository` keeps records in localStorage (`gambit-td.community`).
- `HttpRepository('/api')` talks to the optional **dev backend**, a Vite middleware plugin
  (`src/opposition/devBackend.ts`) that stores `.data/defenses.json`. Endpoints:
  `GET /api/defenses`, `POST /api/defenses`, `POST /api/defenses/:id/result`, `GET /api/health`.
  It runs automatically under `npm run dev`; choose "Dev server" in Community Challenges.

The same contract test suite runs against both, and the HTTP one runs through the real middleware.
**Real hosting is future work**: auth/identity, server-side re-verification (the server would re-run
`verifyDefense` and check `proof` instead of trusting the client), moderation, rate limits and
matchmaking/ranking.

## Architecture
```
src/core      types, seeded RNG
src/data      unit + tower definitions
src/gambit    node registry, graph model/validation/serialization, evaluator, default graphs   (pure)
src/progression modifiers, talents, run/rewards/payout, save + migration                       (pure)
src/sim       level generation, fixed-timestep deterministic battle sim                       (pure)
src/opposition match rules, swarm/defense loadouts, defender controllers (AI), verification,
              share codes, repository (local/http), dev backend, defender progression           (pure)
src/ui        DOM/SVG node editor, talent tree view, run map, setup, canvas battle renderer,
              skirmish / library / community / defender screens
tests/        vitest: graph validation & cycles, evaluation order & active path, serialization,
              talent rules, modifiers, cross-race isolation, save/migration, run flow & payout, sim,
              tower archetypes & tower gambits, AI builds (valid/in budget/race+scouting aware),
              verification determinism, swarm replay, share codes, repository contract, unlock gating
```
The sim never imports UI code, and the editor never imports the sim. The sim only talks to the
evaluator through the `GambitContext` interface, and the tests use a fake one.

## Playable vs stubbed
**Playable:** all of the above. That includes:
- 3 races, 9 units, and 6 tower archetypes with tiers and paths
- the full node editor for units and towers, with the debug overlay
- 3 talent trees with purchase and refund
- runs with rewards and community nodes
- per-race currency, plus save (v3), migration and reset
- the Gambit Lab
- skirmish vs AI (3 difficulties × 3 budgets × map × talents toggle)
- the swarm library (record, save-from-win, import/export codes)
- Defender Mode (build / upgrade / paths / program / verify / replay / upload) with its own rank progression
- Community Challenges on the local or dev-server repository, with attempts and clears

Verified end-to-end in headless Chrome (puppeteer-core).

**Simplified or stubbed:**
- Balance is a first pass, tuned with headless auto-play scripts (campaign and AI-vs-samples).
  Fresh profiles reliably clear the early levels; bosses need good graphs, rewards and talents.
- Art is primitive canvas shapes, and there is no audio.
- **No real online service.** "Community" means this browser's localStorage or the local Vite dev
  backend (single machine, no accounts, no moderation). Sharing between people works by
  copying and pasting share codes. Hosting, identity and server-side verification are future work.
- The dev backend trusts the client's verification report (it only checks `held`). A real server
  would re-run verification.
- Defender Mode keeps a single draft. The test-swarm pool is your recorded winners, imports and 6
  bundled samples; there's no global "recent winning swarms" feed.
- Hard vs Normal AI is a modest gap on small budgets; it widens on Siege, where programmed gambits matter more.
- Rank-1 defenders find Skirmish/Standard verification hard against the Brood Wall sample (healers);
  Siege is the easiest tier to verify first.
- Run-only node unlocks stay in your saved graphs after the run. Once the run ends those graphs fail
  validation (NODE_LOCKED) and the unit falls back to its default brain until you edit the graph.
- There is one wave per level, and no mid-run shop or healing. Meta progression covers only the
  talent trees (no cosmetics or achievements).
