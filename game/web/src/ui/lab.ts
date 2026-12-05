/** Gambit Lab: edit a race's saved graphs outside a run and test them on a practice range. */
import type { Race } from '../core/types';
import { UNITS, unitsOfRace } from '../data/units';
import { defaultGraph } from '../gambit/defaults';
import { Battle } from '../sim/battle';
import { generateLevel } from '../sim/levels';
import { buildLoadout } from '../progression/run';
import { h } from './dom';
import { GraphEditor } from './editor';
import { RACE_INFO, currencyChip, topbar } from './common';
import { register } from './router';
import { app } from './state';

register('lab', (root, s: { race: Race }) => {
  const race = s.race; const lo = buildLoadout(race, app.progress(race));
  const tabs = h('div', { class: 'tabs' }); const host = h('div', { class: 'editor-host tall' }); const out = h('div', { class: 'lab-out' });
  let editor: GraphEditor | null = null; let cur = unitsOfRace(race)[0].id;
  const open = (ut: string) => {
    cur = ut; editor?.destroy();
    editor = new GraphEditor({ graph: app.graphFor(ut), abilities: UNITS[ut].abilities, allowedTypes: lo.allowedNodeTypes, maxActions: lo.maxActions,
      onChange: (g) => app.setGraph(ut, g), onReset: () => defaultGraph(ut) });
    host.replaceChildren(editor.el); renderTabs(); out.innerHTML = '';
  };
  const renderTabs = () => tabs.replaceChildren(...unitsOfRace(race).map((u) => h('button', { class: `tab ${u.id === cur ? 'active' : ''}`, onclick: () => open(u.id) },
    h('span', { class: 'dot', style: { background: u.color } }), ` ${u.name}${lo.unitTypes.includes(u.id) ? '' : ' 🔒'}`)));
  const test = (depth: number) => {
    const rows: string[] = [];
    for (let seed = 1; seed <= 5; seed++) {
      const lvl = generateLevel(seed * 101, depth, 'battle');
      const n = Math.max(1, Math.floor(lvl.budget / UNITS[cur].cost));
      const b = new Battle({ race, level: lvl, roster: Array(n).fill(cur), graphs: { [cur]: app.graphFor(cur) }, modifiers: lo.modifiers, allowedNodeTypes: lo.allowedNodeTypes, maxActions: lo.maxActions });
      const r = b.runToEnd();
      rows.push(`${r.won ? '✔' : '✖'} range ${seed}: ${r.breached}/${r.quota} breached with ${n}× ${UNITS[cur].name}, ${r.towersDestroyed} towers down${b.warnings.length ? ' (graph invalid → default used)' : ''}`);
    }
    out.replaceChildren(h('h4', {}, `Practice range, difficulty ${depth + 1} (mono-unit, full budget)`), ...rows.map((r) => h('div', { class: 'small' }, r)));
  };
  root.append(topbar(`${RACE_INFO[race].icon} ${RACE_INFO[race].name} Gambit Lab`, currencyChip(race)),
    h('div', { class: 'panel' },
      h('p', { class: 'muted' }, `Graphs are saved per unit type in your ${RACE_INFO[race].name} profile and used in every run. Locked node types unlock via this race's talents (or temporarily via in-run rewards).`),
      tabs, host,
      h('div', { class: 'card-actions' }, h('b', {}, 'Practice range: '), ...[0, 1, 2, 3].map((d) => h('button', { onclick: () => test(d) }, `Test vs difficulty ${d + 1}`))),
      out));
  open(cur);
  return () => editor?.destroy();
});
