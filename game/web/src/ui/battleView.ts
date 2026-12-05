/** Autonomous battle playback: pause / speed / inspect / debug overlay only (both sides). */
import { Rng } from '../core/rng';
import { UNITS } from '../data/units';
import { TOWERS } from '../data/towers';
import { Battle, DT, type BattleResult } from '../sim/battle';
import { recordBattle } from '../progression/run';
import { swarmBattle } from '../opposition/swarm';
import { onCampaignBattle } from '../opposition/campaign';
import { baseTypes } from '../gambit/registry';
import { h, toast } from './dom';
import { GraphEditor } from './editor';
import { RACE_INFO, topbar } from './common';
import { drawBattle, towerAt, unitAt } from './renderer';
import { go, register } from './router';
import { app, repo, saveSwarmToLibrary } from './state';
import { getSpec, type BattleSpec } from './spec';
import { finishRunAndSummarize } from './screens';

function makeBattle(spec: BattleSpec): Battle {
  if (spec.mode === 'test' && spec.swarm) return swarmBattle(spec.level, spec.swarm, spec.rules ?? { talents: false }, spec.seed);
  const lo = spec.loadout;
  return new Battle({ race: spec.race, level: spec.level, roster: spec.roster ?? [], graphs: spec.graphs ?? {}, modifiers: lo.modifiers,
    allowedNodeTypes: lo.allowedNodeTypes, maxActions: lo.maxActions, seed: spec.seed });
}

register('battle', (root) => {
  const spec = getSpec(); if (!spec) { go({ name: 'home' }); return; }
  const battle = makeBattle(spec); const level = spec.level; const race = spec.race;
  let speed = 1, paused = false, debug = false;
  let selected: { kind: 'unit'; id: number } | { kind: 'tower'; id: number } | null = null;
  let inspectKey: string | null = null; let inspector: GraphEditor | null = null;
  let raf = 0; let acc = 0; let last = performance.now(); let lastInspect = 0; let finished = false;
  const canvas = h('canvas', { class: 'battle-canvas' }) as HTMLCanvasElement;
  const hud = h('div', { class: 'hud' }); const inspInfo = h('div', { class: 'insp-info' }); const inspGraph = h('div', { class: 'insp-graph' });
  const overlay = h('div', { class: 'result-overlay hidden' });
  const speedBtns = [1, 2, 4, 8].map((x) => h('button', { class: `spd ${x === 1 ? 'active' : ''}`, onclick: () => { speed = x; speedBtns.forEach((b, i) => b.classList.toggle('active', [1, 2, 4, 8][i] === x)); } }, `${x}×`));
  const pauseBtn = h('button', { onclick: () => { paused = !paused; pauseBtn.textContent = paused ? '▶ Resume' : '⏸ Pause'; } }, '⏸ Pause');
  const debugBtn = h('button', { onclick: () => { debug = !debug; debugBtn.classList.toggle('active', debug); } }, '🐞 Debug overlay');

  canvas.addEventListener('click', (e) => {
    const r = canvas.getBoundingClientRect();
    const x = ((e.clientX - r.left) / r.width) * canvas.width, y = ((e.clientY - r.top) / r.height) * canvas.height;
    const u = unitAt(battle, x, y); const t = u ? null : towerAt(battle, x, y);
    if (u) { selected = { kind: 'unit', id: u.id }; openInspector(`u:${u.def.id}`); }
    else if (t) { selected = { kind: 'tower', id: t.id }; openInspector(`t:${t.def.type}`); }
    else selected = null;
  });
  const openInspector = (key: string) => {
    if (inspectKey === key && inspector) return;
    inspectKey = key; inspector?.destroy();
    const [k, id] = key.split(':');
    if (k === 'u') inspector = new GraphEditor({ graph: battle.brain(id)!.graph, abilities: UNITS[id].abilities, allowedTypes: battle.cfg.allowedNodeTypes ?? new Set(), maxActions: 99, readOnly: true });
    else inspector = new GraphEditor({ graph: battle.towerBrain(id)!.graph, abilities: TOWERS[id as keyof typeof TOWERS].abilities, allowedTypes: new Set(baseTypes('tower')), maxActions: 99, readOnly: true });
    inspGraph.replaceChildren(inspector.el);
  };

  const renderHud = () => {
    hud.replaceChildren(
      h('div', { class: 'hud-row' }, h('b', {}, `Breached ${battle.breached}/${level.quota}`), ` · alive ${battle.units.length} · queued ${battle.queued} · lost ${battle.killed} · towers down ${battle.towersDestroyed}/${battle.towers.length} · t=${battle.time.toFixed(1)}s`,
        h('span', { class: 'muted' }, ` · defender: ${spec.defenderLabel}${spec.rules ? ` · ${spec.rules.talents ? 'talents ON' : 'normalized'}` : ''}`)),
      h('div', { class: 'qbar' }, h('div', { class: 'fill', style: { width: `${Math.min(100, (100 * battle.breached) / level.quota)}%` } })),
      ...battle.warnings.map((w) => h('div', { class: 'warn small' }, w)));
  };
  const legend = h('div', { class: 'small muted' }, 'Gold = winning branch this tick · green = true · red = false · orange = rejected (infeasible) · grey = skipped');
  const renderInspector = () => {
    inspInfo.innerHTML = '';
    if (!selected) { inspInfo.append(h('p', { class: 'muted' }, 'Click a unit or a tower to inspect its live gambit path.')); inspector?.setHighlight(null); return; }
    if (selected.kind === 'unit') {
      const u = battle.unitById(selected.id);
      if (!u) { inspInfo.append(h('p', { class: 'muted' }, 'Selected unit is gone (breached or destroyed).')); return; }
      const res = Object.entries(u.stats.resist).map(([k, v]) => `${k} ${Math.round((v + u.resistBonus[k as keyof typeof u.resistBonus]) * 100)}%`).join(' · ');
      inspInfo.append(h('div', {}, h('b', {}, `${u.def.name} #${u.id}`), ` — ${u.lastAction}`),
        h('div', { class: 'small' }, `HP ${Math.ceil(u.hp)}/${Math.round(u.stats.maxHp)}${u.shield > 0 ? ` · shield ${Math.ceil(u.shield)}` : ''} · progress ${Math.round((100 * u.s) / battle.pathLen)}%`),
        h('div', { class: 'small muted' }, `Resist: ${res}${u.adaptTarget ? ` · adapting → ${u.adaptTarget}` : ''}`), legend);
      inspector?.setHighlight(u.lastEval);
    } else {
      const t = battle.towers.find((x) => x.id === selected!.id)!;
      inspInfo.append(h('div', {}, h('b', {}, `${t.def.name} T${t.level}${t.path ? ` (${t.def.paths[t.path].name})` : ''}`), ` — ${t.alive ? t.lastAction : 'destroyed'}`),
        h('div', { class: 'small' }, `HP ${Math.max(0, Math.ceil(t.hp))}/${Math.round(t.maxHp)} · dmg ${t.stats.damage.toFixed(1)} ${t.stats.damageType} · range ${t.stats.range}${t.overT > 0 ? ' · OVERCHARGED' : ''}`), legend);
      inspector?.setHighlight(t.lastEval);
    }
  };

  const finish = () => {
    if (finished) return; finished = true;
    const r = battle.result!;
    overlay.classList.remove('hidden'); overlay.innerHTML = '';
    const actions = h('div', { class: 'card-actions', style: { justifyContent: 'center' } });
    const panel = h('div', { class: 'panel' },
      h('h2', {}, r.won ? '✔ Line breached!' : '✖ Wave repelled'),
      h('p', {}, `Breached ${r.breached}/${r.quota} · spawned ${r.spawned} · lost ${r.killed} · towers destroyed ${r.towersDestroyed} · ${r.time.toFixed(1)}s`), actions);
    overlay.append(panel);
    if (r.won && spec.mode !== 'test') actions.append(h('button', { onclick: (e: Event) => {
      saveSwarmToLibrary(race, spec.roster ?? [], spec.graphs ?? {}, `${RACE_INFO[race].name}: ${level.name}`); (e.target as HTMLButtonElement).disabled = true; toast('Swarm saved to your library (usable as a defender-mode test enemy).');
    } }, '💾 Save swarm to library'));
    onFinish(spec, r, panel, actions);
  };

  const loop = (now: number) => {
    const dt = Math.min(0.1, (now - last) / 1000); last = now;
    if (!paused && !battle.done) { acc += dt * speed; while (acc >= DT && !battle.done) { battle.step(); acc -= DT; } if (battle.done) finish(); }
    drawBattle(canvas, battle, { selected: selected?.kind === 'unit' ? selected.id : null, selectedTower: selected?.kind === 'tower' ? selected.id : null, debug });
    if (now - lastInspect > 150) { renderHud(); renderInspector(); lastInspect = now; }
    raf = requestAnimationFrame(loop);
  };

  root.append(topbar(`${RACE_INFO[race].icon} ${spec.title} — autonomous battle`, pauseBtn, ...speedBtns, debugBtn,
    h('button', { class: 'ghost', title: 'Simulate to the end instantly', onclick: () => { battle.runToEnd(); finish(); } }, '⏭ Skip')),
    h('div', { class: 'battle-layout' },
      h('div', { class: 'battle-main' }, hud, h('div', { class: 'canvas-wrap' }, canvas, overlay)),
      h('aside', { class: 'side wide' }, h('div', { class: 'panel' }, h('h3', {}, 'Inspector (debug)'), inspInfo, inspGraph))));
  (window as any).__battle = battle; // exposed for debugging / e2e scripts
  raf = requestAnimationFrame(loop);
  return () => { cancelAnimationFrame(raf); inspector?.destroy(); };
});

function onFinish(spec: BattleSpec, r: BattleResult, panel: HTMLElement, actions: HTMLElement) {
  const btn = (label: string, fn: () => void) => actions.append(h('button', { class: 'primary', onclick: fn }, label));
  if (spec.mode === 'run') {
    const run = app.run!; const node = run.map.nodes.find((n) => n.id === spec.nodeId)!;
    panel.insertBefore(h('p', { class: 'muted' }, r.won ? (node.kind === 'boss' ? 'The Citadel falls. Run complete!' : 'Choose a reward next.') : 'The run ends here — you still earn currency scaled by progress.'), actions);
    btn('Continue', () => {
      recordBattle(run, node.id, r.won, r.progress, app.progress(run.race), new Rng(node.seed ^ 0x5eed));
      if (node.defenseId) void repo().recordResult(node.defenseId, { cleared: r.won, race: run.race, talents: true }).catch(() => {});
      const out = onCampaignBattle(app.save, run, node.id, r.won, spec.roster ?? [], spec.graphs ?? {}, Date.now());
      if (out.unlockedNow) toast('🛡 Defender Mode unlocked! Your winning swarm was saved as a test enemy.');
      app.persist();
      if (run.status === 'reward') go({ name: 'reward' }); else finishRunAndSummarize(run);
    });
  } else if (spec.mode === 'challenge') {
    panel.insertBefore(h('p', { class: 'muted' }, r.won ? 'Challenge cleared! The clear has been recorded.' : 'The defense held. Attempt recorded.'), actions);
    void repo().recordResult(spec.challengeId!, { cleared: r.won, race: spec.race, talents: !!spec.rules?.talents }).catch((e) => toast(`Could not record result: ${e.message}`, 'error'));
    btn('Back to Community Challenges', () => go({ name: 'community' }));
  } else if (spec.mode === 'skirmish') {
    btn('Back to Skirmish', () => go({ name: 'skirmish' }));
  } else {
    panel.insertBefore(h('p', { class: 'muted' }, r.won ? 'This swarm broke your defense.' : 'Your defense held against this swarm.'), actions);
    btn('Back to Defender Mode', () => go({ name: 'defender' }));
  }
}
