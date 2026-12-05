/** Pre-battle setup: intel, composition/budget, spawn order and per-unit gambit graphs. */
import type { Race } from '../core/types';
import { TOWER_TYPES } from '../core/types';
import { UNITS } from '../data/units';
import { TOWERS } from '../data/towers';
import { validateGraph } from '../gambit/graph';
import { defaultGraph } from '../gambit/defaults';
import { resolveUnitStats } from '../progression/modifiers';
import { h, toast } from './dom';
import { GraphEditor } from './editor';
import { RACE_INFO, currencyChip, topbar } from './common';
import { drawLevelPreview } from './renderer';
import { go, register } from './router';
import { app } from './state';
import { bonusSummary } from './screens';
import { getSpec } from './spec';

export interface Group { unitType: string; count: number }
const rosterMemory = new Map<Race, { groups: Group[]; interleave: boolean }>();

export function rosterSequence(groups: Group[], interleave: boolean): string[] {
  const out: string[] = [];
  if (!interleave) { for (const g of groups) for (let i = 0; i < g.count; i++) out.push(g.unitType); return out; }
  const left = groups.map((g) => g.count);
  while (left.some((n) => n > 0)) groups.forEach((g, i) => { if (left[i]-- > 0) out.push(g.unitType); });
  return out;
}

register('setup', (root) => {
  const spec = getSpec(); if (!spec) { go({ name: 'home' }); return; }
  const run = spec.mode === 'run' ? app.run : null;
  const race = spec.race; const level = spec.level;
  const lo = spec.loadout;
  const budget = level.budget + lo.budgetBonus;
  const mem = rosterMemory.get(race) ?? { groups: [], interleave: true };
  mem.groups = mem.groups.filter((g) => lo.unitTypes.includes(g.unitType));
  rosterMemory.set(race, mem);
  const spent = () => mem.groups.reduce((a, g) => a + g.count * UNITS[g.unitType].cost, 0);

  const budgetEl = h('div', { class: 'budget' }); const compEl = h('div', { class: 'units-grid' }); const orderEl = h('div', { class: 'order' });
  const launchBtn = h('button', { class: 'primary big', onclick: () => launch() }, '▶ Launch wave');
  const issuesEl = h('div', { class: 'launch-issues' });

  const renderComp = () => {
    const sp = spent();
    budgetEl.innerHTML = '';
    budgetEl.append(h('div', { class: 'budget-bar' }, h('div', { class: 'fill', style: { width: `${Math.min(100, (100 * sp) / budget)}%` } })),
      h('span', {}, `Budget ${sp} / ${budget}`), lo.budgetBonus ? h('span', { class: 'muted' }, ` (incl. +${lo.budgetBonus} from talents/boons)`) : '');
    compEl.innerHTML = '';
    for (const ut of lo.unitTypes) {
      const def = UNITS[ut]; const st = resolveUnitStats(def, lo.modifiers);
      const g = mem.groups.find((x) => x.unitType === ut); const count = g?.count ?? 0;
      const add = (n: number) => {
        let grp = mem.groups.find((x) => x.unitType === ut);
        if (n > 0) { const can = Math.floor((budget - spent()) / def.cost); n = Math.min(n, can); if (n <= 0) { toast('Not enough budget.', 'error'); return; } }
        if (!grp) { grp = { unitType: ut, count: 0 }; mem.groups.push(grp); }
        grp.count = Math.max(0, grp.count + n); if (!grp.count) mem.groups = mem.groups.filter((x) => x !== grp);
        renderComp();
      };
      const res = Object.entries(st.resist).filter(([, v]) => Math.abs(v) > 0.001).map(([k, v]) => `${k} ${v > 0 ? '+' : ''}${Math.round(v * 100)}%`).join(', ') || 'none';
      compEl.append(h('div', { class: 'unit-card', style: { borderColor: def.color } },
        h('div', { class: 'unit-head' }, h('span', { class: 'dot', style: { background: def.color } }), h('b', {}, def.name), h('span', { class: 'cost' }, `${def.cost}`)),
        h('p', { class: 'muted small' }, def.blurb),
        h('div', { class: 'small' }, `HP ${Math.round(st.maxHp)} · SPD ${Math.round(st.speed)} · DMG ${st.damage.toFixed(1)} · RNG ${def.range}`),
        h('div', { class: 'small muted' }, `Regen ${st.regen.toFixed(1)}/s · Resist: ${res}`),
        h('div', { class: 'small muted' }, `Abilities: ${def.abilities.join(', ')}`),
        h('div', { class: 'stepper' },
          h('button', { onclick: (e: MouseEvent) => add(e.shiftKey ? -5 : -1) }, '−'), h('span', { class: 'count' }, String(count)),
          h('button', { onclick: (e: MouseEvent) => add(e.shiftKey ? 5 : 1) }, '+'),
          h('button', { class: 'ghost small', title: 'Spend remaining budget on this unit', onclick: () => add(999) }, 'max'))));
    }
    orderEl.innerHTML = '';
    orderEl.append(h('div', { class: 'order-head' }, h('b', {}, 'Spawn order'),
      h('label', { class: 'small' }, h('input', { type: 'checkbox', checked: mem.interleave, onchange: (e: Event) => { mem.interleave = (e.target as HTMLInputElement).checked; renderComp(); } }), ' interleave groups'),
      h('button', { class: 'ghost small', onclick: () => { mem.groups = []; renderComp(); } }, 'clear')));
    if (!mem.groups.length) orderEl.append(h('p', { class: 'muted small' }, 'Add units above. Groups spawn top to bottom.'));
    mem.groups.forEach((g, i) => orderEl.append(h('div', { class: 'order-row' },
      h('span', { class: 'dot', style: { background: UNITS[g.unitType].color } }), `${UNITS[g.unitType].name} × ${g.count}`,
      h('button', { class: 'ghost small', disabled: i === 0, onclick: () => { [mem.groups[i - 1], mem.groups[i]] = [mem.groups[i], mem.groups[i - 1]]; renderComp(); } }, '▲'),
      h('button', { class: 'ghost small', disabled: i === mem.groups.length - 1, onclick: () => { [mem.groups[i + 1], mem.groups[i]] = [mem.groups[i], mem.groups[i + 1]]; renderComp(); } }, '▼'))));
    const seq = rosterSequence(mem.groups, mem.interleave);
    orderEl.append(h('div', { class: 'seq' }, ...seq.slice(0, 60).map((u) => h('span', { class: 'dot', title: UNITS[u].name, style: { background: UNITS[u].color } }))));
    checkIssues();
  };

  // ---- gambit editor tabs
  const tabs = h('div', { class: 'tabs' }); const editorHost = h('div', { class: 'editor-host' });
  let editor: GraphEditor | null = null; let current = lo.unitTypes[0];
  const openEditor = (ut: string) => {
    current = ut; editor?.destroy();
    const def = UNITS[ut];
    editor = new GraphEditor({ graph: app.graphFor(ut), abilities: def.abilities, allowedTypes: lo.allowedNodeTypes, maxActions: lo.maxActions,
      onChange: (g) => { app.setGraph(ut, g); renderTabs(); checkIssues(); },
      onReset: () => defaultGraph(ut) });
    editorHost.innerHTML = ''; editorHost.append(editor.el); renderTabs();
  };
  const graphOk = (ut: string) => validateGraph(app.graphFor(ut), { abilities: UNITS[ut].abilities, allowedTypes: lo.allowedNodeTypes, maxActions: lo.maxActions }).ok;
  const renderTabs = () => {
    tabs.innerHTML = '';
    for (const ut of lo.unitTypes) tabs.append(h('button', { class: `tab ${ut === current ? 'active' : ''}`, onclick: () => openEditor(ut) },
      h('span', { class: 'dot', style: { background: UNITS[ut].color } }), ` ${UNITS[ut].name} `, graphOk(ut) ? '' : h('span', { class: 'bad' }, '⚠')));
  };
  const checkIssues = () => {
    const used = new Set(mem.groups.map((g) => g.unitType));
    const bad = [...used].filter((u) => !graphOk(u));
    issuesEl.innerHTML = '';
    if (!mem.groups.length) issuesEl.append(h('span', { class: 'bad' }, 'No units in the wave.'));
    for (const u of bad) issuesEl.append(h('span', { class: 'warn' }, `${UNITS[u].name}: gambit graph has errors — default brain will be used.`));
    (launchBtn as HTMLButtonElement).disabled = !mem.groups.length;
  };

  const launch = () => {
    spec.roster = rosterSequence(mem.groups, mem.interleave);
    spec.graphs = Object.fromEntries([...new Set(spec.roster)].map((u) => [u, app.graphFor(u)]));
    go({ name: 'battle' });
  };

  const preview = h('canvas', { class: 'preview' }) as HTMLCanvasElement;
  drawLevelPreview(preview, level);
  const towerCounts = TOWER_TYPES.map((t) => [t, level.towers.filter((x) => x.type === t)] as const).filter(([, xs]) => xs.length);
  root.append(
    topbar(`${RACE_INFO[race].icon} Pre-battle setup — ${spec.title}`, currencyChip(race), launchBtn),
    h('div', { class: 'setup-top' },
      h('div', { class: 'panel intel' }, h('h3', {}, `Intel: ${level.name}${spec.mode === 'run' ? ` (${level.kind})` : ''}`), h('p', { class: 'small muted' }, `Defender: ${spec.defenderLabel}. Scouting shows tower positions, archetypes, tiers and upgrade paths — never the defender's tower gambit graphs.${spec.rules ? (spec.rules.talents ? ' Rules: your talents apply.' : ' Rules: normalized (no talent stats; all gambit nodes; ' + lo.maxActions + ' slots).') : ''}`), preview,
        h('p', {}, h('b', {}, `Breach quota: ${level.quota}`), ' units must reach the red breach line. Once launched the battle is fully autonomous.'),
        h('ul', { class: 'tower-list' }, ...towerCounts.map(([t, xs]) => h('li', {}, h('span', { class: 'dot', style: { background: TOWERS[t].color } }),
          ` ${xs.length}× ${TOWERS[t].name} (${TOWERS[t].damageType}) · tiers ${xs.map((x) => `T${x.level}${x.path ? ' ' + TOWERS[t].paths[x.path].name : ''}`).join(', ')}`)))),
      h('div', { class: 'panel comp' }, h('h3', {}, 'Composition'), budgetEl, compEl, orderEl, issuesEl),
      h('aside', { class: 'side' }, spec.rules && !spec.rules.talents ? h('div', { class: 'panel' }, h('h3', {}, 'Normalized rules'), h('p', { class: 'muted' }, 'Talent and boon stats are off for fairness. Every gambit node is available.')) : bonusSummary(race, run))),
    h('div', { class: 'panel gambits' }, h('h3', {}, 'Gambit graphs', h('span', { class: 'muted small' }, ` — edits are saved to your ${RACE_INFO[race].name} profile`)), tabs, editorHost));
  renderComp(); openEditor(current);
  return () => editor?.destroy();
});
