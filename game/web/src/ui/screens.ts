import { Rng } from '../core/rng';
import { RACES, type Race } from '../core/types';
import { UNITS } from '../data/units';
import { NODE_TYPES } from '../gambit/nodeTypes';
import { SAVE_VERSION } from '../progression/save';
import { STAT_LABEL, type StatId } from '../progression/modifiers';
import { CURRENCY_NAME, TALENT_TREES, canPurchase, canRefund, purchase, refund, refundAll, talentModifiers, talentUnlocks, type TalentDef, type TalentState } from '../progression/talents';
import { applyReward, bankRun, buildLoadout, levelFor, newRun, rewardLabel, runEssence, selectableNodes, type RunState } from '../progression/run';
import { h, svgEl, toast } from './dom';
import { RACE_INFO, currencyChip, topbar } from './common';
import { go, register } from './router';
import { app, localRepo } from './state';
import { setSpec } from './spec';

// ================================================================ HOME
register('home', (root) => {
  const run = app.run;
  root.append(
    h('div', { class: 'title-block' },
      h('h1', { class: 'logo' }, 'GAMBIT SWARM'),
      h('p', { class: 'tagline' }, 'Reverse tower defense. Program your swarm with node-graph gambits, then watch it break the line.')),
    run && run.status !== 'over' ? h('div', { class: 'banner' },
      `Run in progress: ${RACE_INFO[run.race].icon} ${RACE_INFO[run.race].name} — ${run.cleared.length} level(s) cleared. `,
      h('button', { class: 'primary', onclick: () => go(run.status === 'reward' ? { name: 'reward' } : { name: 'map' }) }, 'Resume run')) : '',
    h('div', { class: 'race-grid' }, ...RACES.map((race) => raceCard(race))),
    h('div', { class: 'mode-grid' },
      h('button', { class: 'mode-card', onclick: () => go({ name: 'skirmish' }) }, h('h3', {}, '⚔ Skirmish vs AI'), h('p', { class: 'muted' }, 'Single battle against an AI defender (easy / normal / hard) with a chosen budget.')),
      h('button', { class: 'mode-card', onclick: () => go({ name: 'community' }) }, h('h3', {}, '🌐 Community Challenges'), h('p', { class: 'muted' }, 'Attack verified player-built defenses. Attempts and clears are tracked.')),
      h('button', { class: `mode-card ${app.save.defender.unlocked ? '' : 'locked'}`, onclick: () => go({ name: 'defender' }) },
        h('h3', {}, `${app.save.defender.unlocked ? '🛡' : '🔒'} Defender Mode`),
        h('p', { class: 'muted' }, app.save.defender.unlocked ? 'Build, program and verify defenses against recorded swarms, then upload them.' : 'Unlocks after you beat the swarm campaign with any race.')),
      h('button', { class: 'mode-card', onclick: () => go({ name: 'library' }) }, h('h3', {}, '🧬 Swarm Library'), h('p', { class: 'muted' }, `${app.save.library.length} recorded + ${6} sample swarm builds. Share codes.`))),
    h('footer', { class: 'home-foot' },
      h('span', { class: 'muted' }, `Save v${SAVE_VERSION} · progression is siloed per race (currency, talents, unlocks, gambits).`),
      h('button', { class: 'danger', onclick: () => {
        if (confirm('Reset ALL progression for every race? This cannot be undone.')) { app.reset(); toast('Save reset.'); go({ name: 'home' }); }
      } }, 'Reset save')),
  );
});

function raceCard(race: Race) {
  const p = app.progress(race); const info = RACE_INFO[race];
  const owned = Object.values(p.talents).reduce((a, b) => a + b, 0);
  const total = TALENT_TREES[race].reduce((a, t) => a + t.maxRank, 0);
  const lo = buildLoadout(race, p);
  const busy = !!app.run && app.run.status !== 'over';
  return h('div', { class: 'race-card', style: { borderColor: info.color } },
    h('div', { class: 'race-icon' }, info.icon), h('h2', { style: { color: info.color } }, info.name),
    h('p', { class: 'muted' }, info.flavor),
    h('div', { class: 'race-units' }, ...Object.values(UNITS).filter((u) => u.race === race).map((u) =>
      h('span', { class: `chip ${lo.unitTypes.includes(u.id) ? '' : 'locked'}`, title: u.blurb }, (lo.unitTypes.includes(u.id) ? '' : '🔒 ') + u.name))),
    h('dl', { class: 'stats' },
      h('dt', {}, CURRENCY_NAME[race]), h('dd', {}, String(p.essence)),
      h('dt', {}, 'Talent ranks'), h('dd', {}, `${owned}/${total}`),
      h('dt', {}, 'Runs / wins'), h('dd', {}, `${p.stats.runs} / ${p.stats.wins}`),
      h('dt', {}, 'Best depth'), h('dd', {}, String(p.stats.bestDepth)),
      h('dt', {}, 'Gambit slots'), h('dd', {}, String(lo.maxActions))),
    h('div', { class: 'card-actions' },
      h('button', { class: 'primary', disabled: busy, title: busy ? 'Finish or abandon the current run first' : '', onclick: () => {
        app.run = newRun(race, (Date.now() ^ (Math.random() * 1e9)) >>> 0, localRepo.listSync().filter((r) => !r.local).map((r) => r.defense)); app.persist(); go({ name: 'map' });
      } }, '▶ Start run'),
      h('button', { onclick: () => go({ name: 'talents', race }) }, '✦ Talent tree'),
      h('button', { onclick: () => go({ name: 'lab', race }) }, '⌬ Gambit lab')));
}

// ================================================================ TALENTS
/** Run a talent rule against ONE race's progression block and write the result back to it. */
function withTalents<T>(race: Race, fn: (ts: TalentState) => T): T {
  const p = app.progress(race);
  const ts: TalentState = { race, essence: p.essence, talents: { ...p.talents } };
  const out = fn(ts); p.essence = ts.essence; p.talents = ts.talents; return out;
}

register('talents', (root, s: { race: Race }) => {
  const race = s.race; const p = app.progress(race); const info = RACE_INFO[race];
  const tree = TALENT_TREES[race];
  let selected: TalentDef = tree[0];
  const chip = h('span', {}); const body = h('div', { class: 'talent-layout' });
  root.append(topbar(`${info.icon} ${info.name} Talent Tree`, chip,
    h('button', { class: 'warn', onclick: () => { const n = withTalents(race, (ts) => refundAll(ts)); app.persist(); toast(`Refunded ${n} ${CURRENCY_NAME[race]}.`); render(); } }, 'Refund all')), body);
  const CW = 210, RH = 130, NW = 170, NH = 78;
  const render = () => {
    chip.innerHTML = ''; chip.append(currencyChip(race));
    body.innerHTML = '';
    const cols = Math.max(...tree.map((t) => t.col)) + 1, rows = Math.max(...tree.map((t) => t.row)) + 1;
    const W = cols * CW + 40, H = rows * RH + 40;
    const wrap = h('div', { class: 'talent-tree', style: { width: `${W}px`, height: `${H}px` } });
    const svg = svgEl('svg', { width: W, height: H, class: 'talent-edges' });
    const pos = (t: TalentDef) => ({ x: 20 + t.col * CW, y: 20 + t.row * RH });
    for (const t of tree) for (const r of t.requires) {
      const src = tree.find((x) => x.id === r.id)!; const a = pos(src), b = pos(t);
      const met = (p.talents[r.id] ?? 0) >= r.rank;
      svg.append(svgEl('path', { d: `M${a.x + NW / 2},${a.y + NH} C${a.x + NW / 2},${a.y + NH + 30} ${b.x + NW / 2},${b.y - 30} ${b.x + NW / 2},${b.y}`, class: `tedge ${met ? 'met' : ''}` }));
      if (r.rank > 1) { const tx = svgEl('text', { x: (a.x + b.x) / 2 + NW / 2 + 4, y: (a.y + NH + b.y) / 2, class: 'tedge-label' }); tx.textContent = `rank ${r.rank}`; svg.append(tx); }
    }
    wrap.append(svg);
    for (const t of tree) {
      const rank = p.talents[t.id] ?? 0; const buy = canPurchase({ race, essence: p.essence, talents: p.talents }, t.id);
      const prereqOk = t.requires.every((r) => (p.talents[r.id] ?? 0) >= r.rank);
      const state = rank >= t.maxRank ? 'maxed' : rank > 0 ? 'owned' : prereqOk ? 'available' : 'locked';
      const { x, y } = pos(t);
      const el = h('div', { class: `tnode ${state} ${buy.ok ? 'affordable' : ''} ${selected.id === t.id ? 'selected' : ''}`, style: { left: `${x}px`, top: `${y}px`, width: `${NW}px`, height: `${NH}px` },
        title: t.description,
        onclick: () => { selected = t; render(); },
        oncontextmenu: (e: Event) => { e.preventDefault(); doRefund(t); },
        ondblclick: () => doBuy(t) },
        h('div', { class: 'tname' }, t.name),
        h('div', { class: 'pips' }, ...Array.from({ length: t.maxRank }, (_, i) => h('span', { class: `pip ${i < rank ? 'on' : ''}` }))),
        h('div', { class: 'tcost' }, rank >= t.maxRank ? 'MAX' : `${t.cost[rank]} ${CURRENCY_NAME[race]}`));
      wrap.append(el);
    }
    const detail = talentDetail(race, selected, doBuy, doRefund);
    body.append(h('div', { class: 'talent-scroll' }, wrap), h('aside', { class: 'side' }, detail, bonusSummary(race)));
  };
  const doBuy = (t: TalentDef) => { const r = withTalents(race, (ts) => purchase(ts, t.id)); if (!r.ok) toast(r.reason, 'error'); else { app.persist(); toast(`${t.name} → rank ${p.talents[t.id]}`); } render(); };
  const doRefund = (t: TalentDef) => { const r = withTalents(race, (ts) => refund(ts, t.id)); if (!r.ok) toast(r.reason, 'error'); else app.persist(); render(); };
  render();
});

function talentDetail(race: Race, t: TalentDef, buy: (t: TalentDef) => void, ref: (t: TalentDef) => void) {
  const p = app.progress(race); const rank = p.talents[t.id] ?? 0;
  const st = { race, essence: p.essence, talents: p.talents };
  const b = canPurchase(st, t.id), r = canRefund(st, t.id);
  return h('div', { class: 'panel' },
    h('h3', {}, t.name), h('p', {}, t.description),
    h('p', { class: 'muted' }, `Rank ${rank}/${t.maxRank} · costs ${t.cost.join(' / ')}`),
    t.requires.length ? h('p', { class: 'muted' }, 'Requires: ' + t.requires.map((q) => `${TALENT_TREES[race].find((x) => x.id === q.id)?.name} ${q.rank}`).join(', ')) : null,
    h('div', { class: 'card-actions' },
      h('button', { class: 'primary', disabled: !b.ok, title: b.ok ? '' : b.reason, onclick: () => buy(t) }, rank >= t.maxRank ? 'Maxed' : `Buy rank ${rank + 1}`),
      h('button', { disabled: !r.ok, title: r.ok ? '' : r.reason, onclick: () => ref(t) }, 'Refund rank')),
    !b.ok && rank < t.maxRank ? h('p', { class: 'reason' }, b.reason) : null,
    h('p', { class: 'hint' }, 'Tip: double-click a node to buy, right-click to refund.'));
}

export function bonusSummary(race: Race, run?: RunState | null) {
  const p = app.progress(race);
  const mods = talentModifiers({ race, essence: p.essence, talents: p.talents });
  const agg = new Map<string, number>();
  for (const m of mods) agg.set(`${m.stat}|${m.op}`, (agg.get(`${m.stat}|${m.op}`) ?? 0) + m.value);
  for (const b of run?.boons ?? []) for (const m of b.mods) agg.set(`${m.stat}|${m.op}`, (agg.get(`${m.stat}|${m.op}`) ?? 0) + m.value);
  const un = talentUnlocks({ race, essence: p.essence, talents: p.talents });
  const nodes = [...un.nodeTypes, ...(run?.unlockedNodes ?? [])], units = [...un.unitTypes, ...(run?.unlockedUnits ?? [])];
  return h('div', { class: 'panel' }, h('h3', {}, run ? 'Active bonuses (talents + boons)' : 'Active talent bonuses'),
    agg.size ? h('ul', { class: 'bonus-list' }, ...[...agg].map(([k, v]) => {
      const [stat, op] = k.split('|');
      const val = op === 'mul' ? `+${Math.round(v * 100)}%` : stat.startsWith('resist') || stat === 'deathSplitChance' || stat === 'adaptCap' ? `+${Math.round(v * 100)}%` : `+${+v.toFixed(2)}`;
      return h('li', {}, `${STAT_LABEL[stat as StatId]} ${val}`);
    })) : h('p', { class: 'muted' }, 'None yet.'),
    nodes.length ? h('p', {}, 'Gambit nodes: ' + [...new Set(nodes)].map((n) => NODE_TYPES[n].label).join(', ')) : null,
    units.length ? h('p', {}, 'Units: ' + [...new Set(units)].map((u) => UNITS[u].name).join(', ')) : null);
}

// ================================================================ RUN MAP
const KIND_ICON = { battle: '⚔', elite: '☠', boss: '♛', community: '🌐' } as const;
register('map', (root) => {
  const run = app.run; if (!run) { go({ name: 'home' }); return; }
  const info = RACE_INFO[run.race];
  const sel = new Set(selectableNodes(run).map((n) => n.id));
  const depth = Math.max(...run.map.nodes.map((n) => n.depth)) + 1;
  const W = 900, H = 380;
  const pos = (id: string) => {
    const n = run.map.nodes.find((m) => m.id === id)!; const layer = run.map.nodes.filter((m) => m.depth === n.depth);
    const i = layer.indexOf(n); return { x: 70 + (n.depth * (W - 140)) / (depth - 1), y: ((i + 1) * H) / (layer.length + 1) };
  };
  const svg = svgEl('svg', { width: W, height: H, class: 'runmap' });
  for (const n of run.map.nodes) for (const nx of n.next) {
    const a = pos(n.id), b = pos(nx);
    const lit = (run.cleared.includes(n.id) && (run.cleared.includes(nx) || sel.has(nx)));
    svg.append(svgEl('line', { x1: a.x, y1: a.y, x2: b.x, y2: b.y, class: `medge ${lit ? 'lit' : ''}` }));
  }
  for (const n of run.map.nodes) {
    const { x, y } = pos(n.id);
    const state = run.cleared.includes(n.id) ? 'cleared' : sel.has(n.id) ? 'selectable' : 'future';
    const g = svgEl('g', { class: `mnode ${state} kind-${n.kind}`, transform: `translate(${x},${y})` });
    g.append(svgEl('circle', { r: n.kind === 'boss' ? 30 : 24 }));
    const t = svgEl('text', { 'text-anchor': 'middle', dy: 7 }); t.textContent = KIND_ICON[n.kind]; g.append(t);
    const l = svgEl('text', { 'text-anchor': 'middle', dy: 46, class: 'mlabel' }); l.textContent = `${n.kind} · L${n.depth + 1}`; g.append(l);
    if (state === 'selectable') g.addEventListener('click', () => {
      const level = levelFor(n, run.race);
      setSpec({ mode: 'run', title: level.name, race: run.race, level, seed: n.seed, loadout: buildLoadout(run.race, app.progress(run.race), run),
        defenderLabel: n.defense ? `community (${n.defense.author})` : 'scripted campaign', nodeId: n.id });
      go({ name: 'setup' });
    });
    svg.append(g);
  }
  root.append(
    topbar(`${info.icon} ${info.name} Run`, currencyChip(run.race),
      h('button', { class: 'danger', onclick: () => {
        if (!confirm('Abandon this run? You will still bank essence for levels cleared (at the failure rate).')) return;
        run.status = 'over'; run.won = false; run.lastProgress = 0;
        const earned = bankRun(run, app.progress(run.race)); app.run = null; app.persist(); go({ name: 'summary', earned, run } as any);
      } }, 'Abandon run')),
    h('div', { class: 'map-layout' },
      h('div', { class: 'panel' }, h('h3', {}, 'Choose your next encounter'),
        h('p', { class: 'muted' }, '⚔ battle · ☠ elite (more towers, +essence) · ♛ citadel boss. Losing any battle ends the run.'), svg),
      h('aside', { class: 'side' },
        h('div', { class: 'panel' }, h('h3', {}, 'Run status'),
          h('p', {}, `Cleared ${run.cleared.length}/${depth}`),
          h('p', { class: 'muted' }, `Essence if the run ended now: ~${runEssence({ ...run, won: false, lastProgress: 0 })} ${CURRENCY_NAME[run.race]} (more for winning).`)),
        bonusSummary(run.race, run))));
});

// ================================================================ REWARD
register('reward', (root) => {
  const run = app.run; if (!run || run.status !== 'reward') { go({ name: 'map' }); return; }
  root.append(topbar('Victory — choose a reward', currencyChip(run.race)),
    h('div', { class: 'reward-grid' }, ...run.pendingRewards.map((r) => {
      const l = rewardLabel(r);
      return h('button', { class: `reward-card kind-${r.kind}`, onclick: () => { applyReward(run, r); app.persist(); go({ name: 'map' }); } },
        h('div', { class: 'reward-kind' }, r.kind === 'boon' ? 'BOON' : r.kind === 'unit' ? 'NEW UNIT' : 'GAMBIT NODE'),
        h('h3', {}, l.title), h('p', {}, l.text));
    })));
});

// ================================================================ SUMMARY
register('summary', (root, s: { earned: number; run: RunState }) => {
  const run = s.run; const p = app.progress(run.race);
  root.append(topbar(run.won ? 'Run complete — Citadel breached!' : 'Run over'),
    h('div', { class: 'panel summary' },
      h('h2', {}, run.won ? '🏆 Victory' : '☠ Defeat'),
      h('p', {}, `Levels cleared: ${run.cleared.length}`),
      h('p', { class: 'big' }, `+${s.earned} ${CURRENCY_NAME[run.race]}`),
      h('p', { class: 'muted' }, `Credited only to ${RACE_INFO[run.race].name}. Balance: ${p.essence}.${run.won ? '' : ' Failure pays 75% plus partial credit for the failed level.'}`),
      h('div', { class: 'card-actions' },
        h('button', { class: 'primary', onclick: () => go({ name: 'talents', race: run.race }) }, '✦ Spend in talent tree'),
        h('button', { onclick: () => go({ name: 'home' }) }, 'Home'))));
});

export function finishRunAndSummarize(run: RunState) {
  const earned = bankRun(run, app.progress(run.race)); app.run = null; app.persist();
  go({ name: 'summary', earned, run } as any);
}
export const _rng = (seed: number) => new Rng(seed);
