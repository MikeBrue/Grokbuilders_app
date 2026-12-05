/** Opposition screens: Skirmish vs AI, Community Challenges, Swarm Library, Defender Mode. */
import { RACES, TOWER_TYPES, type Race, type TowerType } from '../core/types';
import { MAX_TIER, TOWERS, towerCost, type TowerPath } from '../data/towers';
import { UNITS } from '../data/units';
import { baseTypes } from '../gambit/registry';
import { defaultTowerGraph } from '../gambit/towerDefaults';
import { cloneGraph, validateGraph } from '../gambit/graph';
import { buildLoadout } from '../progression/run';
import { PATHS } from '../sim/levels';
import {
  AIDefender, BUDGET_TIERS, MIN_TEST_SWARMS, buildSlots, defenseCost, defenseToLevel, validateDefense, verifyDefense,
  type AIDifficulty, type BudgetTierId, type DefenseLoadout, type VerificationReport,
} from '../opposition/defense';
import { awardVerification, defenderRank, defenderUnlocks, RANKS } from '../opposition/defenderProgress';
import { decodeCode, encodeDefense, encodeSwarm } from '../opposition/codes';
import { HttpRepository, type DefenseRecord } from '../opposition/repository';
import { NORMALIZED, resolveAttacker, type MatchRules } from '../opposition/rules';
import { SAMPLE_SWARMS, pairSeed, rosterCost, type SwarmLoadout } from '../opposition/swarm';
import { h, toast } from './dom';
import { RACE_INFO, topbar } from './common';
import { GraphEditor } from './editor';
import { drawLevelPreview } from './renderer';
import { go, register } from './router';
import { app, repo } from './state';
import { setSpec } from './spec';

const copy = (txt: string, what: string) => navigator.clipboard?.writeText(txt).then(() => toast(`${what} copied to clipboard.`), () => prompt(`${what}:`, txt)) ?? prompt(`${what}:`, txt);
const allSwarms = (): SwarmLoadout[] => [...app.save.library, ...SAMPLE_SWARMS];
const sel = (opts: [string, string][], value: string, on: (v: string) => void) => {
  const s = h('select', {}, ...opts.map(([v, l]) => h('option', { value: v, selected: v === value }, l))) as HTMLSelectElement;
  s.addEventListener('change', () => on(s.value)); return s;
};
const raceOpts = RACES.map((r) => [r, `${RACE_INFO[r].icon} ${RACE_INFO[r].name}`] as [string, string]);
const tierOpts = (Object.keys(BUDGET_TIERS) as BudgetTierId[]).map((t) => [t, `${BUDGET_TIERS[t].name} (def ${BUDGET_TIERS[t].defense} / atk ${BUDGET_TIERS[t].attack}, quota ${BUDGET_TIERS[t].quota})`] as [string, string]);
const mapOpts = PATHS.map((_, i) => [String(i), `Map ${i + 1}`] as [string, string]);

function attackerLoadout(race: Race, rules: MatchRules) {
  return rules.talents ? buildLoadout(race, app.progress(race)) : resolveAttacker(race, rules);
}

// ================================================================ SKIRMISH
const skirmishPrefs = { race: 'biological' as Race, difficulty: 'normal' as AIDifficulty, tier: 'standard' as BudgetTierId, map: 'random', talents: false };
register('skirmish', (root) => {
  const p = skirmishPrefs;
  const info = h('p', { class: 'muted' });
  const describe = () => {
    info.textContent = {
      easy: 'Easy: spends ~70% of its budget on random slots, tier-1 only, ignores your race.',
      normal: 'Normal: counters your race (AoE/chain vs bio, damage-type mix vs adaptable, tesla/shield-breakers vs tech), picks high-coverage slots, upgrades to tier 2.',
      hard: 'Hard: normal + scouting of your latest saved swarm of this race (swarm size, healers, shields, tanks, EMP), tier-3 upgrades and programmed tower gambits (leak defence, healer focus, shield focus).',
    }[p.difficulty];
  };
  describe();
  const go2 = () => {
    const seed = (Date.now() ^ (Math.random() * 1e9)) >>> 0;
    const scouting = app.save.library.find((s) => s.race === p.race) ?? null;
    const ai = new AIDefender(p.difficulty);
    const d = ai.defense({ attackerRace: p.race, seed, tier: p.tier, template: p.map === 'random' ? undefined : Number(p.map), scouting });
    const level = { ...defenseToLevel(d), name: `Skirmish vs AI (${p.difficulty})` };
    const rules = { talents: p.talents };
    setSpec({ mode: 'skirmish', title: level.name, race: p.race, level, seed, loadout: attackerLoadout(p.race, rules), rules,
      defenderLabel: `AI ${p.difficulty}${p.difficulty === 'hard' && scouting ? ` (scouted "${scouting.name}")` : ''}` });
    go({ name: 'setup' });
  };
  root.append(topbar('⚔ Skirmish vs AI defender'),
    h('div', { class: 'panel form' },
      h('label', {}, 'Your race ', sel(raceOpts, p.race, (v) => (p.race = v as Race))),
      h('label', {}, 'AI difficulty ', sel([['easy', 'Easy'], ['normal', 'Normal'], ['hard', 'Hard']], p.difficulty, (v) => { p.difficulty = v as AIDifficulty; describe(); })),
      h('label', {}, 'Budget ', sel(tierOpts, p.tier, (v) => (p.tier = v as BudgetTierId))),
      h('label', {}, 'Map ', sel([['random', 'Random'], ...mapOpts], p.map, (v) => (p.map = v))),
      h('label', {}, h('input', { type: 'checkbox', checked: p.talents, onchange: (e: Event) => (p.talents = (e.target as HTMLInputElement).checked) }), ' Use my race talents (off = normalized rules)'),
      info,
      h('p', { class: 'muted small' }, 'Skirmishes award no race currency (no farming) — they are for testing compositions and gambits.'),
      h('button', { class: 'primary big', onclick: go2 }, 'Generate AI defense → setup')));
});

// ================================================================ SWARM LIBRARY
register('library', (root) => {
  const list = h('div', {});
  const render = () => {
    list.replaceChildren(...allSwarms().map((s) => h('div', { class: 'row-card' },
      h('div', {}, h('b', {}, s.name), h('span', { class: 'chip' }, s.source), h('span', { class: 'chip' }, `${RACE_INFO[s.race].icon} ${RACE_INFO[s.race].name}`)),
      h('div', { class: 'small muted' }, `${s.roster.length} units (${rosterCost(s.roster)} cost): ` + Object.entries(s.roster.reduce<Record<string, number>>((a, u) => ((a[u] = (a[u] ?? 0) + 1), a), {})).map(([u, n]) => `${n}× ${UNITS[u].name}`).join(', ')),
      h('div', { class: 'small muted' }, `Talent snapshot: ${Object.keys(s.talents).length ? Object.entries(s.talents).map(([k, v]) => `${k} ${v}`).join(', ') : 'none'}${s.boons.length ? ` · boons: ${s.boons.map((b) => b.name).join(', ')}` : ''}`),
      h('div', { class: 'card-actions' },
        h('button', { onclick: () => copy(encodeSwarm(s), 'Swarm code') }, 'Copy share code'),
        s.source !== 'sample' && h('button', { class: 'danger', onclick: () => { app.save.library = app.save.library.filter((x) => x.id !== s.id); app.persist(); render(); } }, 'Delete')))));
  };
  render();
  root.append(topbar('🧬 Swarm Library'),
    h('div', { class: 'panel' }, h('p', { class: 'muted' }, 'Swarm builds (race, composition, spawn order, gambit graphs, talent snapshot). Winning campaign swarms are recorded automatically; you can also save any winning wave from its result screen. They are the test enemies for Defender Mode.'),
      importBox('Import a swarm code (GSS1.…)', (d) => { if (d.kind !== 'swarm') throw new Error('that is a defense code — import it in Community Challenges'); app.addToLibrary({ ...d.value, source: 'imported' }); render(); toast('Swarm imported.'); })),
    list);
});

function importBox(label: string, onCode: (d: ReturnType<typeof decodeCode>) => void) {
  const ta = h('textarea', { rows: 2, placeholder: label, class: 'code-input' }) as HTMLTextAreaElement;
  return h('div', { class: 'import-box' }, ta, h('button', { onclick: () => { try { onCode(decodeCode(ta.value)); ta.value = ''; } catch (e) { toast((e as Error).message, 'error'); } } }, 'Import'));
}

// ================================================================ COMMUNITY CHALLENGES
const challengePrefs = { race: 'biological' as Race, talents: false };
register('community', (root) => {
  const list = h('div', {}, h('p', { class: 'muted' }, 'Loading…'));
  const repoSel = sel([['local', 'This device (localStorage)'], ['dev-server', 'Dev server (/api, npm run dev)']], app.save.settings.repository, async (v) => {
    if (v === 'dev-server' && !(await HttpRepository.available())) { toast('Dev server API not reachable — run `npm run dev`.', 'error'); repoSel.value = 'local'; return; }
    app.save.settings.repository = v as 'local' | 'dev-server'; app.persist(); load();
  });
  const load = async () => {
    try { render(await repo().list()); } catch (e) { list.replaceChildren(h('p', { class: 'bad' }, `Could not load: ${(e as Error).message}`)); }
  };
  const render = (recs: DefenseRecord[]) => {
    if (!recs.length) { list.replaceChildren(h('p', { class: 'muted' }, 'No community defenses yet. Build & verify one in Defender Mode, or import a defense code.')); return; }
    list.replaceChildren(...recs.map((r) => {
      const d = r.defense; const t = BUDGET_TIERS[d.tier];
      const rate = r.attempts ? Math.round((100 * r.clears) / r.attempts) : 0;
      return h('div', { class: 'row-card' },
        h('div', {}, h('b', {}, d.name), ` by ${d.author}`, r.local ? h('span', { class: 'chip' }, 'yours') : '', h('span', { class: 'chip ok' }, `✔ verified vs ${r.verification.entries.length} swarms · proof ${r.verification.proof}`)),
        h('div', { class: 'small muted' }, `Map ${d.template + 1} · ${t.name} (attack budget ${t.attack}, quota ${t.quota}) · ${d.towers.length} towers · ${Object.keys(d.graphs).length} programmed archetypes`),
        h('div', { class: 'small' }, `Attempts ${r.attempts} · clears ${r.clears} (${rate}%)` + (Object.keys(r.byRace).length ? ' · ' + Object.entries(r.byRace).map(([k, v]) => `${RACE_INFO[k as Race].icon} ${v.clears}/${v.attempts}`).join(' ') : '')),
        h('div', { class: 'card-actions' },
          h('button', { class: 'primary', onclick: () => attack(r) }, `⚔ Attack as ${RACE_INFO[challengePrefs.race].name}`),
          h('button', { onclick: () => copy(encodeDefense(d), 'Defense code') }, 'Copy share code')));
    }));
  };
  const attack = (r: DefenseRecord) => {
    const rules = { talents: challengePrefs.talents }; const level = defenseToLevel(r.defense);
    setSpec({ mode: 'challenge', title: `🌐 ${r.defense.name}`, race: challengePrefs.race, level, seed: pairSeed(r.defense.seed, `challenge:${challengePrefs.race}`),
      loadout: attackerLoadout(challengePrefs.race, rules), rules, defenderLabel: `${r.defense.author} (community)`, challengeId: r.id });
    go({ name: 'setup' });
  };
  root.append(topbar('🌐 Community Challenges'),
    h('div', { class: 'panel form' },
      h('label', {}, 'Repository ', repoSel),
      h('label', {}, 'Attack as ', sel(raceOpts, challengePrefs.race, (v) => { challengePrefs.race = v as Race; load(); })),
      h('label', {}, h('input', { type: 'checkbox', checked: challengePrefs.talents, onchange: (e: Event) => (challengePrefs.talents = (e.target as HTMLInputElement).checked) }), ' Use my talents (default off: normalized, fair rules)'),
      h('p', { class: 'muted small' }, 'Imported (non-local) defenses also appear as 🌐 community nodes in new campaign runs.'),
      importBox('Import a defense code (GSD1.…)', async (dc) => {
        if (dc.kind !== 'defense') throw new Error('that is a swarm code — import it in the Swarm Library');
        // verify locally before accepting (codes carry no trusted verification)
        const report = verifyDefense(dc.value, SAMPLE_SWARMS.slice(0, 3));
        try { await repo().upload(dc.value, report, { local: false }); toast(`Imported "${dc.value.name}".`); load(); }
        catch (e) { toast(`Rejected: ${(e as Error).message}`, 'error'); }
      })),
    list);
  load();
});

// ================================================================ DEFENDER MODE
const blankDraft = (): DefenseLoadout => ({ kind: 'defense', version: 1, id: `def-${Date.now().toString(36)}`, name: 'My defense', author: app.save.settings.author,
  template: 0, tier: 'standard', seed: (Math.random() * 1e9) >>> 0, towers: [], graphs: {}, createdAt: Date.now() });

let lastReport: { draftJson: string; report: VerificationReport } | null = null;
const selectedTests = new Set<string>(SAMPLE_SWARMS.slice(0, 3).map((s) => s.id));

register('defender', (root) => {
  const dp = app.save.defender;
  if (!dp.unlocked) {
    root.append(topbar('🛡 Defender Mode'), h('div', { class: 'panel summary' }, h('h2', {}, '🔒 Locked'),
      h('p', {}, 'Beat the swarm campaign (clear a run’s Citadel boss with any race) to unlock Defender Mode.'),
      h('p', { class: 'muted' }, 'Then build defenses, test them against recorded winning swarms, and upload verified ones as Community Challenges.')));
    return;
  }
  const draft: DefenseLoadout = dp.drafts[0] ?? (dp.drafts[0] = blankDraft());
  const persist = () => { app.persist(); };
  let selectedSlot: number | null = null; let editor: GraphEditor | null = null; let editType: TowerType | null = null;
  const canvas = h('canvas', { class: 'preview big' }) as HTMLCanvasElement;
  const side = h('div', { class: 'panel' }); const budgetEl = h('div', { class: 'budget' }); const errEl = h('div', { class: 'launch-issues' });
  const tabs = h('div', { class: 'tabs' }); const host = h('div', { class: 'editor-host' }); const testEl = h('div', {}); const resultEl = h('div', {});
  const rk = defenderRank(dp); const un = defenderUnlocks(dp);
  const changed = () => { lastReport = null; persist(); renderAll(); };

  const renderMap = () => drawLevelPreview(canvas, defenseToLevel(draft), buildSlots(draft.template), selectedSlot);
  canvas.addEventListener('click', (e) => {
    const r = canvas.getBoundingClientRect(); const x = ((e.clientX - r.left) / r.width) * 960, y = ((e.clientY - r.top) / r.height) * 540;
    const s = buildSlots(draft.template).find((sl) => Math.hypot(sl.x - x, sl.y - y) < 22);
    selectedSlot = s ? s.id : null; renderMap(); renderSide();
  });
  const renderBudget = () => {
    const cost = defenseCost(draft), b = BUDGET_TIERS[draft.tier].defense;
    budgetEl.replaceChildren(h('div', { class: 'budget-bar' }, h('div', { class: 'fill', style: { width: `${Math.min(100, (100 * cost) / b)}%`, background: cost > b ? 'var(--bad)' : '' } })), h('span', {}, `Defense budget ${cost} / ${b}`));
    const errs = validateDefense(draft, un);
    errEl.replaceChildren(...errs.map((x) => h('span', { class: 'bad' }, x)));
  };
  const renderSide = () => {
    side.innerHTML = '';
    if (selectedSlot === null) { side.append(h('h3', {}, 'Build'), h('p', { class: 'muted' }, 'Click a dashed build slot on the map to place or upgrade a tower.')); return; }
    const t = draft.towers.find((x) => x.slot === selectedSlot);
    const left = BUDGET_TIERS[draft.tier].defense - defenseCost(draft);
    if (!t) {
      side.append(h('h3', {}, `Slot ${selectedSlot}: build`), ...TOWER_TYPES.map((type) => {
        const d = TOWERS[type]; const locked = !un.archetypes.has(type);
        return h('button', { class: 'build-btn', disabled: locked || d.cost > left, title: locked ? `Unlocks at defender rank ${RANKS.find((r) => r.archetypes.includes(type))!.rank}` : d.role,
          onclick: () => { draft.towers.push({ slot: selectedSlot!, type, level: 1 }); changed(); } },
          h('span', { class: 'dot', style: { background: d.color } }), ` ${locked ? '🔒 ' : ''}${d.name} — ${d.cost}`, h('div', { class: 'small muted' }, d.role));
      }));
      return;
    }
    const d = TOWERS[t.type];
    const up = t.level < Math.min(MAX_TIER, un.maxTier) ? towerCost(t.type, t.level + 1) - towerCost(t.type, t.level) : null;
    side.append(h('h3', {}, `${d.name} — tier ${t.level}${t.path ? ` · ${d.paths[t.path].name}` : ''}`), h('p', { class: 'muted small' }, d.role),
      h('p', { class: 'small' }, `Invested ${towerCost(t.type, t.level)}. Upgrade paths unlock at tier 2:`),
      ...(['a', 'b'] as TowerPath[]).map((pth) => h('div', { class: `path-card ${t.path === pth ? 'active' : ''}` }, h('b', {}, d.paths[pth].name), ` — ${d.paths[pth].description}`,
        t.level >= 2 && t.path !== pth ? h('button', { class: 'small', onclick: () => { t.path = pth; changed(); } }, 'switch') : '')),
      h('div', { class: 'card-actions' },
        up !== null ? (t.level === 1
          ? h('span', {}, ...(['a', 'b'] as TowerPath[]).map((pth) => h('button', { class: 'primary', disabled: up > left, onclick: () => { t.level = 2; t.path = pth; changed(); } }, `Tier 2 ${d.paths[pth].name} (${up})`)))
          : h('button', { class: 'primary', disabled: up > left, onclick: () => { t.level++; changed(); } }, `Upgrade to tier ${t.level + 1} (${up})`))
          : h('span', { class: 'muted small' }, t.level >= MAX_TIER ? 'Max tier' : `Tier ${t.level + 1} needs defender rank 2`),
        h('button', { class: 'danger', onclick: () => { draft.towers = draft.towers.filter((x) => x !== t); changed(); } }, 'Sell')));
  };
  const renderTabs = () => {
    const types = [...new Set(draft.towers.map((t) => t.type))];
    if (editType && !types.includes(editType)) { editType = null; editor?.destroy(); editor = null; host.replaceChildren(h('p', { class: 'muted' }, 'Pick an archetype tab to program it.')); }
    tabs.replaceChildren(...types.map((type) => {
      const g = draft.graphs[type]; const ok = !g || validateGraph(g, { abilities: TOWERS[type].abilities, allowedTypes: new Set(baseTypes('tower')) }).ok;
      return h('button', { class: `tab ${type === editType ? 'active' : ''}`, onclick: () => openEditor(type) },
        h('span', { class: 'dot', style: { background: TOWERS[type].color } }), ` ${TOWERS[type].name}${g ? ' ✎' : ''} `, ok ? '' : h('span', { class: 'bad' }, '⚠'));
    }));
    if (!types.length) host.replaceChildren(h('p', { class: 'muted' }, 'Place towers to program them. Every tower of an archetype shares that archetype’s graph.'));
    else if (!editType) host.replaceChildren(h('p', { class: 'muted' }, 'Pick an archetype tab to program it. Every tower of an archetype shares that archetype’s graph.'));
  };
  const openEditor = (type: TowerType) => {
    editType = type; editor?.destroy();
    editor = new GraphEditor({ graph: cloneGraph(draft.graphs[type] ?? defaultTowerGraph(type)), abilities: TOWERS[type].abilities, allowedTypes: new Set(baseTypes('tower')), maxActions: 8,
      onChange: (g) => { draft.graphs[type] = cloneGraph(g); lastReport = null; persist(); renderTabs(); renderBudget(); renderVerifyState(); },
      onReset: () => { delete draft.graphs[type]; return defaultTowerGraph(type); } });
    host.replaceChildren(editor.el); renderTabs();
  };
  const renderTests = () => {
    testEl.replaceChildren(h('h3', {}, 'Test swarms'), h('p', { class: 'small muted' }, `Pick at least ${MIN_TEST_SWARMS}. Rules: normalized (no talent stats, all gambit nodes) — the same rules community attackers use by default. Rosters are trimmed to the tier's attack budget.`),
      ...allSwarms().map((s) => h('label', { class: 'test-row' }, h('input', { type: 'checkbox', checked: selectedTests.has(s.id), onchange: (e: Event) => { (e.target as HTMLInputElement).checked ? selectedTests.add(s.id) : selectedTests.delete(s.id); lastReport = null; renderVerifyState(); } }),
        ` ${RACE_INFO[s.race].icon} ${s.name} `, h('span', { class: 'chip' }, s.source))),
      h('div', { class: 'card-actions' }, h('button', { class: 'primary', onclick: runVerify }, '▶ Run verification')));
  };
  const runVerify = () => {
    const swarms = allSwarms().filter((s) => selectedTests.has(s.id));
    if (swarms.length < MIN_TEST_SWARMS) { toast(`Select at least ${MIN_TEST_SWARMS} test swarms.`, 'error'); return; }
    const errs = validateDefense(draft, un); if (errs.length) { toast(errs[0], 'error'); return; }
    const report = verifyDefense(draft, swarms, NORMALIZED);
    lastReport = { draftJson: JSON.stringify(draft), report };
    if (report.held) { const xp = awardVerification(dp, draft.id, report.entries.length); if (xp) toast(`Verified! +${xp} defender XP`); persist(); }
    renderVerifyState();
  };
  const renderVerifyState = () => {
    resultEl.innerHTML = '';
    if (!lastReport || lastReport.draftJson !== JSON.stringify(draft)) { resultEl.append(h('p', { class: 'muted' }, 'Not verified (any change resets verification).')); return; }
    const rep = lastReport.report;
    resultEl.append(h('h3', {}, rep.held ? '✔ Verified — the defense held' : '✖ Not verified — breached'),
      h('table', { class: 'results' }, ...rep.entries.map((e) => h('tr', {}, h('td', {}, e.swarmName), h('td', { class: e.attackerWon ? 'bad' : 'ok' }, e.attackerWon ? 'BREACHED' : 'held'),
        h('td', {}, `${e.breached}/${e.quota}`), h('td', {}, h('button', { class: 'small', onclick: () => watch(e.swarmId) }, 'Watch replay'))))),
      h('p', { class: 'small muted' }, `Proof ${rep.proof} — anyone can re-run the same loadouts + seeds and must get this exact hash.`),
      rep.held ? h('div', { class: 'card-actions' },
        h('button', { class: 'primary', onclick: async () => {
          try { await repo().upload(JSON.parse(lastReport!.draftJson), rep, { local: true }); toast(`Uploaded to ${repo().name}.`); } catch (e) { toast((e as Error).message, 'error'); }
        } }, `⬆ Upload to ${repo().name}`),
        h('button', { onclick: () => copy(encodeDefense(draft), 'Defense code') }, 'Copy share code')) : '');
  };
  const watch = (swarmId: string) => {
    const s = allSwarms().find((x) => x.id === swarmId)!; const level = defenseToLevel(draft);
    setSpec({ mode: 'test', title: `Test: ${s.name}`, race: s.race, level, seed: pairSeed(draft.seed, s.id), loadout: resolveAttacker(s.race, NORMALIZED), rules: NORMALIZED,
      defenderLabel: 'your draft', swarm: s });
    go({ name: 'battle' });
  };
  const renderAll = () => { renderMap(); renderBudget(); renderSide(); renderTabs(); renderVerifyState(); };

  const nameIn = h('input', { value: draft.name, class: 'name-input', onchange: (e: Event) => { draft.name = (e.target as HTMLInputElement).value.slice(0, 60) || 'My defense'; changed(); } });
  root.append(
    topbar('🛡 Defender Mode', h('span', { class: 'chip currency' }, `Rank ${rk.rank} ${rk.label} · ${dp.xp} XP`),
      h('button', { onclick: () => { if (confirm('Start a new blank defense? (the current draft is replaced)')) { dp.drafts[0] = blankDraft(); lastReport = null; persist(); go({ name: 'defender' }); } } }, 'New'),
      h('button', { onclick: () => {
        const target = allSwarms().find((x) => selectedTests.has(x.id)) ?? SAMPLE_SWARMS[0];
        const ai = new AIDefender('hard').defense({ attackerRace: target.race, seed: draft.seed, template: draft.template, tier: draft.tier, scouting: target,
          limits: { archetypes: un.archetypes, maxTier: un.maxTier } });
        draft.towers = ai.towers; draft.graphs = ai.graphs; selectedSlot = null; changed();
        if (draft.towers[0]) openEditor(draft.towers[0].type);
        toast(`Hard-AI suggestion vs ${target.name} applied (within your rank). Tweak it, program it, verify it.`);
      } }, '🤖 AI suggest')),
    h('div', { class: 'panel form' }, h('label', {}, 'Name ', nameIn),
      h('label', {}, 'Map ', sel(mapOpts, String(draft.template), (v) => { draft.template = Number(v); draft.towers = []; selectedSlot = null; changed(); })),
      h('label', {}, 'Budget tier ', sel(tierOpts, draft.tier, (v) => { draft.tier = v as BudgetTierId; changed(); })),
      h('span', { class: 'small muted' }, `Defender progression (separate from race trees): rank ${rk.rank}. Next: ${RANKS.find((r) => r.xp > dp.xp) ? `${RANKS.find((r) => r.xp > dp.xp)!.xp} XP → ${RANKS.find((r) => r.xp > dp.xp)!.archetypes.map((a) => TOWERS[a].name).join(', ')}` : 'max rank'}. XP comes from verifying new defenses.`)),
    h('div', { class: 'setup-top' }, h('div', { class: 'panel', style: { flex: '1' } }, budgetEl, canvas, errEl), h('aside', { class: 'side' }, side)),
    h('div', { class: 'panel gambits' }, h('h3', {}, 'Tower gambit graphs', h('span', { class: 'muted small' }, ' — targeting modes, healer/shield focus, overcharge triggers')), tabs, host),
    h('div', { class: 'setup-top' }, h('div', { class: 'panel', style: { flex: '1' } }, testEl), h('div', { class: 'panel', style: { flex: '1' } }, resultEl)));
  renderTests(); renderAll();
  const first = draft.towers[0]?.type; if (first) openEditor(first);
  return () => editor?.destroy();
});
