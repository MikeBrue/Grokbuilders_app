/**
 * Stat/modifier system. Every modifier is tagged with the race that owns it, and a
 * ModifierStack is bound to exactly one race: adding a foreign-race modifier throws,
 * and resolving stats for a foreign-race unit throws. This is what enforces the
 * per-race progression silo at the sim boundary.
 */
import type { Race } from '../core/types';
import type { UnitDef } from '../data/units';

export type StatId =
  | 'maxHp' | 'hpRegen' | 'speed' | 'damage' | 'attackRate'
  | 'deathSplitChance' | 'adaptSpeed' | 'adaptCap' | 'shieldStrength' | 'empDuration' | 'healPower' | 'cooldownRate'
  | 'resistAll' | 'resistKinetic' | 'resistThermal' | 'resistEnergy' | 'resistCold'
  | 'startBudget' | 'gambitSlots' | 'essenceGain';

export const STAT_LABEL: Record<StatId, string> = {
  maxHp: 'Max HP', hpRegen: 'HP regen/s', speed: 'Speed', damage: 'Damage', attackRate: 'Attack rate',
  deathSplitChance: 'Split-on-death chance', adaptSpeed: 'Adaptation speed', adaptCap: 'Adaptation cap',
  shieldStrength: 'Shield strength', empDuration: 'EMP duration (s)', healPower: 'Heal power', cooldownRate: 'Ability cooldown rate',
  resistAll: 'All resistances', resistKinetic: 'Kinetic resist', resistThermal: 'Thermal resist', resistEnergy: 'Energy resist', resistCold: 'Cold resist',
  startBudget: 'Starting budget', gambitSlots: 'Gambit action slots', essenceGain: 'Essence gain',
};

export interface Modifier {
  race: Race;
  stat: StatId;
  /** 'add' adds flat to the base; 'mul' adds a fraction (0.1 = +10%) applied after adds. */
  op: 'add' | 'mul';
  value: number;
  /** Restrict to one unit type (must be of the same race). */
  unitType?: string;
  source: string;
}

/** Gambit action slots before talents/boons. */
export const BASE_GAMBIT_SLOTS = 4;

export class RaceIsolationError extends Error {}

export class ModifierStack {
  private mods: Modifier[] = [];
  constructor(readonly race: Race) {}
  add(m: Modifier): this {
    if (m.race !== this.race) throw new RaceIsolationError(`modifier "${m.source}" belongs to ${m.race}, stack is ${this.race}`);
    this.mods.push(m); return this;
  }
  addAll(ms: Modifier[]): this { ms.forEach((m) => this.add(m)); return this; }
  list(): readonly Modifier[] { return this.mods; }
  /** Resolve a stat: (base + Σadd) × (1 + Σmul). */
  resolve(stat: StatId, base: number, unitType?: string): number {
    let add = 0, mul = 0;
    for (const m of this.mods) {
      if (m.stat !== stat) continue;
      if (m.unitType && m.unitType !== unitType) continue;
      if (m.op === 'add') add += m.value; else mul += m.value;
    }
    return (base + add) * (1 + mul);
  }
}

export interface ResolvedUnitStats {
  maxHp: number; regen: number; speed: number; damage: number; attackCd: number;
  deathSplitChance: number; adaptSpeed: number; adaptCap: number; shieldStrength: number;
  empDuration: number; healPower: number; cooldownRate: number;
  resist: { kinetic: number; thermal: number; energy: number; cold: number };
}

/** Compute a unit's effective stats. Throws if the unit is not of the stack's race. */
export function resolveUnitStats(def: UnitDef, stack: ModifierStack): ResolvedUnitStats {
  if (def.race !== stack.race) throw new RaceIsolationError(`${def.id} (${def.race}) cannot use ${stack.race} modifiers`);
  const r = (s: StatId, base: number) => stack.resolve(s, base, def.id);
  const all = r('resistAll', 0);
  return {
    maxHp: r('maxHp', def.hp), regen: r('hpRegen', def.regen), speed: r('speed', def.speed), damage: r('damage', def.damage),
    attackCd: def.attackCd / Math.max(0.1, r('attackRate', 1)),
    deathSplitChance: r('deathSplitChance', 0), adaptSpeed: r('adaptSpeed', 1), adaptCap: r('adaptCap', 0.5),
    shieldStrength: r('shieldStrength', 40), empDuration: r('empDuration', 2), healPower: r('healPower', 25), cooldownRate: r('cooldownRate', 1),
    resist: {
      kinetic: r('resistKinetic', def.resist.kinetic ?? 0) + all,
      thermal: r('resistThermal', def.resist.thermal ?? 0) + all,
      energy: r('resistEnergy', def.resist.energy ?? 0) + all,
      cold: r('resistCold', def.resist.cold ?? 0) + all,
    },
  };
}
