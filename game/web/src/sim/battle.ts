/**
 * Autonomous battle simulation (no rendering, no DOM). Fixed timestep, seeded, deterministic.
 * Once launched the player has no control: units act solely on their compiled gambit graphs.
 */
import { Rng } from '../core/rng';
import { DAMAGE_TYPES, dist, type AbilityId, type DamageType, type Race, type TowerType, type Vec } from '../core/types';
import { ABILITY_INFO, UNITS, type UnitDef } from '../data/units';
import { TOWERS, towerStats, type TowerDef, type TowerPath, type TowerStats } from '../data/towers';
import { defaultTowerGraph } from '../gambit/towerDefaults';
import { baseTypes } from '../gambit/registry';
import type { TowerActionKind, TowerGambitContext } from '../gambit/towerNodes';
import { compileGraph, type CompiledGambit, type EvalResult } from '../gambit/evaluator';
import { defaultGraph } from '../gambit/defaults';
import type { GambitGraph } from '../gambit/graph';
import type { Decision, GambitContext } from '../gambit/nodeTypes';
import { ModifierStack, resolveUnitStats, type ResolvedUnitStats } from '../progression/modifiers';
import { pathLength, pointAt, type LevelDef } from './levels';

export const DT = 1 / 30;
const SPAWN_GAP = 0.55;
const MAX_UNITS = 80;
const TIME_LIMIT = 240;
/** Unit that bursts out on a death-split (only races with such a mechanic). */
const DEATH_SPAWN: Partial<Record<Race, string>> = { biological: 'swarmling' };

export interface SimUnit {
  id: number; def: UnitDef; stats: ResolvedUnitStats; s: number; lane: number; pos: Vec;
  hp: number; shield: number; shieldT: number; slowT: number; sprintT: number;
  resistBonus: Record<DamageType, number>; adaptTarget: DamageType | null; lastDamage: DamageType | null;
  cds: Partial<Record<AbilityId, number>>; attackT: number; slowF?: number; gen: number; alive: boolean;
  lastEval: EvalResult | null; lastAction: string; flash: number;
}
export interface SimTower { id: number; def: TowerDef; stats: TowerStats; level: number; path?: TowerPath; pos: Vec; hp: number; maxHp: number; cd: number; stunT: number;
  alive: boolean; flash: number; overT: number; abilityCd: number; lastEval: EvalResult | null; lastAction: string }
export interface SimFx { kind: 'shot' | 'emp' | 'heal' | 'shield' | 'split' | 'death' | 'tdeath'; from: Vec; to: Vec; color: string; t: number }

export interface BattleConfig {
  race: Race; level: LevelDef;
  roster: string[];                          // unit types in spawn order
  graphs: Record<string, GambitGraph>;
  modifiers: ModifierStack;
  allowedNodeTypes?: Set<string>;
  maxActions?: number;
  seed?: number;
}
export interface BattleResult { won: boolean; breached: number; quota: number; spawned: number; killed: number; towersDestroyed: number; time: number; progress: number }

export class Battle {
  units: SimUnit[] = []; towers: SimTower[] = []; fx: SimFx[] = [];
  time = 0; breached = 0; killed = 0; towersDestroyed = 0; spawned = 0;
  done = false; result: BattleResult | null = null;
  warnings: string[] = [];
  private queue: string[]; private spawnT = 0; private nextId = 1; private rng: Rng;
  private brains = new Map<string, CompiledGambit>();
  private towerBrains = new Map<string, CompiledGambit<TowerGambitContext>>();
  readonly pathLen: number;

  constructor(readonly cfg: BattleConfig) {
    if (cfg.modifiers.race !== cfg.race) throw new Error('modifier stack race does not match battle race');
    this.rng = new Rng(cfg.seed ?? cfg.level.seed);
    this.pathLen = pathLength(cfg.level.path);
    this.queue = [...cfg.roster];
    for (const ut of new Set(cfg.roster)) {
      const def = UNITS[ut];
      if (!def || def.race !== cfg.race) throw new Error(`unit ${ut} is not a ${cfg.race} unit`);
      const g = cfg.graphs[ut] ?? defaultGraph(ut);
      try {
        this.brains.set(ut, compileGraph(g, { abilities: def.abilities, allowedTypes: cfg.allowedNodeTypes, maxActions: cfg.maxActions }));
      } catch (e) {
        this.warnings.push(`${def.name}: invalid gambit graph, using default (${(e as Error).message})`);
        this.brains.set(ut, compileGraph(defaultGraph(ut), { abilities: def.abilities }));
      }
    }
    const towerAllowed = new Set(baseTypes('tower'));
    for (const t of cfg.level.towers) {
      const def = TOWERS[t.type]; const stats = towerStats(t.type, t.level, t.path);
      this.towers.push({ id: this.nextId++, def, stats, level: t.level, path: t.path, pos: { x: t.x, y: t.y }, hp: stats.hp, maxHp: stats.hp,
        cd: 0.5 + this.rng.next(), stunT: 0, alive: true, flash: 0, overT: 0, abilityCd: 0, lastEval: null, lastAction: 'idle' });
      if (!this.towerBrains.has(t.type)) {
        const g = cfg.level.towerGraphs?.[t.type] ?? defaultTowerGraph(t.type);
        try { this.towerBrains.set(t.type, compileGraph<TowerGambitContext>(g, { abilities: def.abilities, allowedTypes: towerAllowed })); }
        catch (e) {
          this.warnings.push(`${def.name}: invalid tower graph, using default (${(e as Error).message})`);
          this.towerBrains.set(t.type, compileGraph<TowerGambitContext>(defaultTowerGraph(t.type), { abilities: def.abilities }));
        }
      }
    }
  }

  get queued() { return this.queue.length; }
  brain(unitType: string) { return this.brains.get(unitType); }
  towerBrain(type: string) { return this.towerBrains.get(type); }

  private spawn(ut: string, s = 0, hpFrac = 1, gen = 0): SimUnit | null {
    if (this.units.filter((u) => u.alive).length >= MAX_UNITS) return null;
    const def = UNITS[ut];
    const stats = resolveUnitStats(def, this.cfg.modifiers);
    const u: SimUnit = { id: this.nextId++, def, stats, s, lane: (this.rng.next() - 0.5) * 16, pos: pointAt(this.cfg.level.path, s),
      hp: stats.maxHp * hpFrac, shield: 0, shieldT: 0, slowT: 0, sprintT: 0,
      resistBonus: { kinetic: 0, thermal: 0, energy: 0, cold: 0 }, adaptTarget: null, lastDamage: null,
      cds: {}, attackT: 0, gen, alive: true, lastEval: null, lastAction: 'spawn', flash: 0 };
    this.units.push(u); this.spawned++;
    return u;
  }

  resist(u: SimUnit, d: DamageType) { return Math.max(-1, Math.min(0.85, u.stats.resist[d] + u.resistBonus[d])); }

  damageUnit(u: SimUnit, amount: number, type: DamageType, shieldMult = 1) {
    let dmg = amount * (1 - this.resist(u, type));
    if (u.shield > 0) { const eff = dmg * shieldMult; const a = Math.min(u.shield, eff); u.shield -= a; dmg = (eff - a) / shieldMult; }
    u.hp -= dmg; u.lastDamage = type; u.flash = 0.12;
  }

  private alliesNear(u: SimUnit, r: number) { return this.units.filter((o) => o.alive && o !== u && dist(o.pos, u.pos) <= r); }
  private towersNear(p: Vec, r: number, type: TowerType | 'any' = 'any') {
    return this.towers.filter((t) => t.alive && (type === 'any' || t.def.type === type) && dist(t.pos, p) <= r);
  }
  private pickTower(u: SimUnit, target: string): SimTower | undefined {
    const filt = (TOWERS as any)[target] ? (target as TowerType) : 'any';
    const c = this.towersNear(u.pos, u.def.range + 14, filt);
    if (!c.length) return undefined;
    if (target === 'weakest') return c.reduce((a, b) => (b.hp < a.hp ? b : a));
    if (target === 'strongest') return c.reduce((a, b) => (b.hp > a.hp ? b : a));
    return c.reduce((a, b) => (dist(b.pos, u.pos) < dist(a.pos, u.pos) ? b : a));
  }
  private ready(u: SimUnit, a: AbilityId) { return u.def.abilities.includes(a) && (u.cds[a] ?? 0) <= 0; }
  private use(u: SimUnit, a: AbilityId) { u.cds[a] = ABILITY_INFO[a].cd / u.stats.cooldownRate; }

  contextFor(u: SimUnit): GambitContext {
    return {
      selfHpPct: () => (100 * u.hp) / u.stats.maxHp,
      alliesInRange: (r) => this.alliesNear(u, r).length,
      lowestAllyHpPct: (r) => this.alliesNear(u, r).reduce((m, o) => Math.min(m, (100 * o.hp) / o.stats.maxHp), 100),
      towersInRange: (r, t) => this.towersNear(u.pos, r, t).length,
      lastDamageType: () => u.lastDamage,
      abilityReady: (a) => this.ready(u, a),
      shieldActive: () => u.shield > 0,
      distanceToExit: () => this.pathLen - u.s,
      random: () => this.rng.next(),
      canDo: (d) => this.canDo(u, d),
    };
  }

  private clusterOf(u: SimUnit, r: number) { return this.units.filter((o) => o.alive && o !== u && dist(o.pos, u.pos) <= r).length; }
  private matches(u: SimUnit, f: string) {
    return f === 'healer' ? u.def.abilities.includes('heal') : f === 'shielded' ? u.shield > 0 : u.def.id === f;
  }
  towerContext(t: SimTower, inRange: SimUnit[]): TowerGambitContext {
    return {
      enemiesInRange: () => inRange.length,
      hpPct: () => (100 * t.hp) / t.maxHp,
      countInRange: (f) => inRange.filter((u) => this.matches(u, f)).length,
      clusterSize: (r) => inRange.reduce((m, u) => Math.max(m, this.clusterOf(u, r)), 0),
      attackerRace: () => this.cfg.race,
      leaderDistanceToExit: () => inRange.length ? this.pathLen - Math.max(...inRange.map((u) => u.s)) : Infinity,
      abilityReady: () => t.def.abilities.includes('overcharge') && t.abilityCd <= 0,
      random: () => this.rng.next(),
      canDo: (d) => {
        switch (d.action) {
          case 'holdFire': return true;
          case 'overcharge': return t.def.abilities.includes('overcharge') && t.abilityCd <= 0 && inRange.length > 0;
          case 'targetHealer': return inRange.some((u) => this.matches(u, 'healer'));
          case 'targetShielded': return inRange.some((u) => u.shield > 0);
          case 'targetUnitType': return inRange.some((u) => u.def.id === d.params.unit);
          default: return inRange.length > 0;
        }
      },
    };
  }
  private pickUnit(c: SimUnit[], mode: TowerActionKind, unit?: string): SimUnit {
    const by = (f: (u: SimUnit) => number) => c.reduce((a, b) => (f(b) > f(a) ? b : a));
    const first = (xs: SimUnit[]) => xs.reduce((a, b) => (b.s > a.s ? b : a));
    switch (mode) {
      case 'targetLast': return by((u) => -u.s);
      case 'targetLowestHp': return by((u) => -u.hp);
      case 'targetHighestHp': return by((u) => u.hp);
      case 'targetHealer': { const xs = c.filter((u) => this.matches(u, 'healer')); return xs.length ? first(xs) : first(c); }
      case 'targetShielded': { const xs = c.filter((u) => u.shield > 0); return xs.length ? first(xs) : first(c); }
      case 'targetUnitType': { const xs = c.filter((u) => u.def.id === unit); return xs.length ? first(xs) : first(c); }
      case 'targetCluster': return by((u) => this.clusterOf(u, 50) * 1000 + u.s);
      default: return first(c);
    }
  }

  canDo(u: SimUnit, d: Decision): boolean {
    switch (d.action) {
      case 'advance': return u.s < this.pathLen;
      case 'retreat': return u.s > 0;
      case 'hold': return true;
      case 'attack': return u.def.abilities.includes('attack') && !!this.pickTower(u, String(d.params.target ?? 'nearest'));
      case 'heal': return this.ready(u, 'heal') && this.alliesNear(u, 75).some((o) => o.hp < o.stats.maxHp * 0.9);
      case 'split': return this.ready(u, 'split') && u.gen < 2 && u.hp >= u.stats.maxHp * 0.4;
      case 'shield': return this.ready(u, 'shield');
      case 'emp': return this.ready(u, 'emp') && this.towersNear(u.pos, 95).some((t) => t.stunT <= 0);
      case 'adapt': return this.ready(u, 'adapt') && !!u.lastDamage && u.adaptTarget !== u.lastDamage;
      case 'sprint': return this.ready(u, 'sprint') && u.sprintT <= 0 && u.hp > u.stats.maxHp * 0.25;
    }
    return false;
  }

  private act(u: SimUnit, d: Decision | null) {
    const action = d?.action ?? 'advance';
    u.lastAction = action;
    let move: 'fwd' | 'back' | 'none' = 'fwd';
    switch (action) {
      case 'attack': {
        move = 'none';
        const t = this.pickTower(u, String(d!.params.target ?? 'nearest'));
        if (t && u.attackT <= 0) {
          t.hp -= u.stats.damage; t.flash = 0.1; u.attackT = u.stats.attackCd;
          this.fx.push({ kind: 'shot', from: u.pos, to: t.pos, color: u.def.color, t: 0.12 });
          if (t.hp <= 0 && t.alive) { t.alive = false; this.towersDestroyed++; this.fx.push({ kind: 'tdeath', from: t.pos, to: t.pos, color: t.def.color, t: 0.6 }); }
        }
        break;
      }
      case 'hold': move = 'none'; break;
      case 'retreat': move = 'back'; break;
      case 'heal': {
        const tgt = this.alliesNear(u, 75).reduce<SimUnit | null>((m, o) => (!m || o.hp / o.stats.maxHp < m.hp / m.stats.maxHp ? o : m), null);
        if (tgt) { tgt.hp = Math.min(tgt.stats.maxHp, tgt.hp + u.stats.healPower); this.fx.push({ kind: 'heal', from: u.pos, to: tgt.pos, color: '#69f0ae', t: 0.3 }); }
        this.use(u, 'heal'); break;
      }
      case 'split': {
        const half = u.hp / 2; u.hp = half; u.gen++; this.use(u, 'split');
        const c = this.spawn(u.def.id, Math.max(0, u.s - 10), half / u.stats.maxHp, u.gen);
        if (c) { c.cds.split = u.cds.split; c.resistBonus = { ...u.resistBonus }; c.adaptTarget = u.adaptTarget; }
        this.fx.push({ kind: 'split', from: u.pos, to: u.pos, color: u.def.color, t: 0.4 }); break;
      }
      case 'shield': {
        for (const o of [u, ...this.alliesNear(u, 75)]) { o.shield = Math.max(o.shield, u.stats.shieldStrength); o.shieldT = 5; }
        this.use(u, 'shield'); this.fx.push({ kind: 'shield', from: u.pos, to: u.pos, color: '#40c4ff', t: 0.5 }); break;
      }
      case 'emp': {
        for (const t of this.towersNear(u.pos, 95)) t.stunT = Math.max(t.stunT, u.stats.empDuration);
        this.use(u, 'emp'); this.fx.push({ kind: 'emp', from: u.pos, to: u.pos, color: '#b388ff', t: 0.5 }); break;
      }
      case 'adapt': u.adaptTarget = u.lastDamage; this.use(u, 'adapt'); break;
      case 'sprint': u.sprintT = 2; u.hp -= u.stats.maxHp * 0.08; this.use(u, 'sprint'); break;
    }
    const speed = u.stats.speed * (u.slowT > 0 ? (u.slowF ?? 0.5) : 1) * (u.sprintT > 0 ? 1.8 : 1);
    if (move === 'fwd') u.s += speed * DT; else if (move === 'back') u.s = Math.max(0, u.s - speed * 0.7 * DT);
  }

  step(): void {
    if (this.done) return;
    this.time += DT;
    // spawning
    this.spawnT -= DT;
    if (this.queue.length && this.spawnT <= 0) { this.spawn(this.queue.shift()!); this.spawnT = SPAWN_GAP; }
    // units
    for (const u of this.units) {
      if (!u.alive) continue;
      for (const k of Object.keys(u.cds) as AbilityId[]) u.cds[k]! -= DT;
      u.attackT -= DT; u.slowT -= DT; if (u.slowT <= 0) u.slowF = undefined; u.sprintT -= DT; u.flash -= DT;
      if ((u.shieldT -= DT) <= 0) u.shield = 0;
      u.hp = Math.min(u.stats.maxHp, u.hp + u.stats.regen * DT);
      // adaptation drift: toward cap for the adapted type, decay for others
      for (const d of DAMAGE_TYPES) {
        const target = d === u.adaptTarget ? u.stats.adaptCap : 0;
        const rate = 0.25 * u.stats.adaptSpeed * DT;
        u.resistBonus[d] += Math.max(-rate, Math.min(rate, target - u.resistBonus[d]));
      }
      const res = this.brain(u.def.id)!.evaluate(this.contextFor(u));
      u.lastEval = res;
      this.act(u, res.decision);
      const p = pointAt(this.cfg.level.path, u.s); u.pos = { x: p.x + u.lane * 0.6, y: p.y + u.lane * 0.6 };
      if (u.s >= this.pathLen) { u.alive = false; this.breached++; }
    }
    // towers (each programmed by its archetype's tower gambit graph)
    for (const t of this.towers) {
      if (!t.alive) continue;
      t.flash -= DT; t.cd -= DT; t.overT -= DT; t.abilityCd -= DT;
      if (t.stunT > 0) { t.stunT -= DT; t.lastAction = 'stunned'; continue; }
      const inRange = this.units.filter((u) => u.alive && dist(u.pos, t.pos) <= t.stats.range);
      if (t.cd > 0) continue;
      const res = this.towerBrain(t.def.type)!.evaluate(this.towerContext(t, inRange));
      t.lastEval = res;
      let mode: TowerActionKind = (res.decision?.action as TowerActionKind) ?? 'targetFirst';
      if (mode === 'holdFire') { t.lastAction = 'hold fire'; continue; }
      if (mode === 'overcharge') { t.overT = 3; t.abilityCd = 12; mode = 'targetFirst'; this.fx.push({ kind: 'shield', from: t.pos, to: t.pos, color: t.def.color, t: 0.3 }); }
      if (!inRange.length) { t.lastAction = 'idle'; continue; }
      const target = this.pickUnit(inRange, mode, res.decision?.params.unit as string | undefined);
      t.lastAction = mode;
      const st = t.stats; const dmg = st.damage;
      this.damageUnit(target, dmg, st.damageType, st.shieldMult);
      this.fx.push({ kind: 'shot', from: t.pos, to: target.pos, color: t.def.color, t: 0.1 });
      if (st.splash) for (const o of this.units) if (o.alive && o !== target && dist(o.pos, target.pos) <= st.splash) this.damageUnit(o, dmg * 0.6, st.damageType, st.shieldMult);
      if (st.chain) {
        let last = target; const hit = new Set([target]);
        for (let i = 0; i < st.chain; i++) {
          const nxt = this.units.find((o) => o.alive && !hit.has(o) && dist(o.pos, last.pos) < 60);
          if (!nxt) break; hit.add(nxt); this.damageUnit(nxt, dmg * 0.6, st.damageType, st.shieldMult);
          this.fx.push({ kind: 'shot', from: last.pos, to: nxt.pos, color: t.def.color, t: 0.1 }); last = nxt;
        }
      }
      if (st.slow) { target.slowT = 1.5; target.slowF = Math.min(target.slowF ?? 1, st.slow); }
      t.cd = st.cd * (t.overT > 0 ? 0.5 : 1);
    }
    // deaths
    for (const u of this.units) {
      if (u.alive && u.hp <= 0) {
        u.alive = false; this.killed++;
        this.fx.push({ kind: 'death', from: u.pos, to: u.pos, color: u.def.color, t: 0.5 });
        const spawnType = DEATH_SPAWN[this.cfg.race];
        if (spawnType && u.stats.deathSplitChance > 0 && u.gen < 2 && this.rng.next() < u.stats.deathSplitChance * (u.def.id === spawnType ? 0.5 : 1))
          this.spawn(spawnType, Math.max(0, u.s - 4), u.def.id === spawnType ? 0.5 : 1, 2);
      }
    }
    this.units = this.units.filter((u) => u.alive);
    for (const f of this.fx) f.t -= DT;
    this.fx = this.fx.filter((f) => f.t > 0);

    const anyAlive = this.units.length > 0;
    if ((!this.queue.length && !anyAlive) || this.time >= TIME_LIMIT) this.finish();
  }

  /** Units by id even after death are dropped; UI keeps the id and checks. */
  unitById(id: number) { return this.units.find((u) => u.id === id); }

  private finish() {
    this.done = true;
    const q = this.cfg.level.quota;
    this.result = { won: this.breached >= q, breached: this.breached, quota: q, spawned: this.spawned, killed: this.killed,
      towersDestroyed: this.towersDestroyed, time: this.time, progress: Math.min(1, this.breached / q) };
  }

  runToEnd(maxSteps = Math.ceil(TIME_LIMIT / DT) + 10): BattleResult {
    for (let i = 0; i < maxSteps && !this.done; i++) this.step();
    return this.result!;
  }
}
