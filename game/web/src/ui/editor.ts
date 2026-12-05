/**
 * Visual node-graph gambit editor (DOM nodes + SVG wires).
 * The editor only mutates a GambitGraph (src/gambit/graph.ts) and re-validates it; it knows
 * nothing about the sim. Debug highlighting takes an EvalResult from the evaluator.
 */
import type { AbilityId } from '../core/types';
import {
  addNode, canConnect, cloneGraph, connect, edgeInto, nodeById, parseGraph, pruneDanglingEdges, removeEdge, removeNode,
  serializeGraph, validateGraph, type GambitGraph, type GNode, type PortRef, type ValidationResult,
} from '../gambit/graph';
import { clampInt, type NodeCategory, type NodeTypeDef, type ParamDef } from '../gambit/nodeTypes';
import { graphRegistry } from '../gambit/registry';
import type { EvalResult } from '../gambit/evaluator';
import { h, svgEl, toast } from './dom';

export interface EditorOptions {
  graph: GambitGraph;
  abilities: (AbilityId | string)[];
  allowedTypes: Set<string>;
  maxActions: number;
  readOnly?: boolean;
  onChange?: (g: GambitGraph, v: ValidationResult) => void;
  onReset?: () => GambitGraph;
  title?: string;
}

const CAT_ORDER: NodeCategory[] = ['flow', 'condition', 'logic', 'action'];
const CAT_LABEL: Record<NodeCategory, string> = { root: 'Output', flow: 'Flow', condition: 'Conditions', logic: 'Logic', action: 'Actions / targeting' };

export class GraphEditor {
  readonly el: HTMLElement;
  graph: GambitGraph;
  private viewport!: HTMLElement; private world!: HTMLElement; private wires!: SVGSVGElement; private status!: HTMLElement;
  private nodeEls = new Map<string, HTMLElement>();
  private view = { x: 20, y: 20, z: 0.8 };
  private selected: { kind: 'node' | 'edge'; id: string } | null = null;
  private tempWire: SVGPathElement | null = null;
  private highlight: EvalResult | null = null;
  private validation!: ValidationResult;
  private keyHandler = (e: KeyboardEvent) => this.onKey(e);
  private get reg(): Record<string, NodeTypeDef> { return graphRegistry(this.graph); }

  constructor(private opts: EditorOptions) {
    this.graph = opts.graph;
    this.el = h('div', { class: `ge ${opts.readOnly ? 'ge-readonly' : ''}` });
    this.build();
    window.addEventListener('keydown', this.keyHandler);
    requestAnimationFrame(() => this.fit());
  }
  destroy() { window.removeEventListener('keydown', this.keyHandler); this.el.remove(); }

  setGraph(g: GambitGraph) { this.graph = g; this.selected = null; this.renderAll(); requestAnimationFrame(() => this.fit()); }
  setHighlight(r: EvalResult | null) { this.highlight = r; this.applyHighlight(); }

  // ------------------------------------------------------------ layout
  private build() {
    const o = this.opts;
    const palette = h('div', { class: 'ge-palette' });
    if (!o.readOnly) {
      palette.append(h('div', { class: 'ge-pal-title' }, 'Palette'), h('div', { class: 'ge-hint' }, 'Drag onto the canvas (or click).'));
      for (const cat of CAT_ORDER) {
        const defs = Object.values(this.reg).filter((d) => d.category === cat);
        palette.append(h('div', { class: 'ge-pal-cat' }, CAT_LABEL[cat]));
        for (const d of defs) {
          const lockedOut = !o.allowedTypes.has(d.type);
          const noAbility = !!d.ability && !o.abilities.includes(d.ability);
          const item = h('div', {
            class: `ge-pal-item cat-${cat} ${lockedOut || noAbility ? 'disabled' : ''}`, draggable: !(lockedOut || noAbility),
            title: lockedOut ? `${d.description}\n🔒 Locked — unlock via talents or in-run rewards.` : noAbility ? `${d.description}\nThis unit lacks the ${d.ability} ability.` : d.description,
          }, (lockedOut ? '🔒 ' : '') + d.label);
          if (!lockedOut && !noAbility) {
            item.addEventListener('dragstart', (e) => { e.dataTransfer!.setData('text/gambit-node', d.type); e.dataTransfer!.effectAllowed = 'copy'; });
            item.addEventListener('click', () => {
              const r = this.viewport.getBoundingClientRect();
              const p = this.freeSpot(this.toWorld(r.left + r.width / 2 - 80, r.top + r.height / 2 - 30));
              this.addNodeAt(d.type, p.x, p.y);
            });
          }
          palette.append(item);
        }
      }
    }
    this.viewport = h('div', { class: 'ge-viewport' });
    this.world = h('div', { class: 'ge-world' });
    this.wires = svgEl('svg', { class: 'ge-wires', width: 4000, height: 3000 }) as SVGSVGElement;
    this.world.append(this.wires);
    this.viewport.append(this.world);
    const toolbar = h('div', { class: 'ge-toolbar' },
      h('button', { onclick: () => this.fit(), title: 'Fit graph to view' }, '⤢ Fit'),
      h('button', { onclick: () => this.zoomBy(1.2) }, '+'),
      h('button', { onclick: () => this.zoomBy(1 / 1.2) }, '−'),
      !o.readOnly && h('button', { onclick: () => this.autoLayout(), title: 'Tidy layout' }, '⇶ Tidy'),
      !o.readOnly && h('button', { onclick: () => this.exportJson() }, 'Export JSON'),
      !o.readOnly && h('button', { onclick: () => this.importJson() }, 'Import JSON'),
      !o.readOnly && o.onReset && h('button', { class: 'warn', onclick: () => { if (confirm('Replace this graph with the default?')) { this.graph = o.onReset!(); this.changed(true); this.fit(); } } }, 'Reset to default'),
    );
    this.status = h('div', { class: 'ge-status' });
    const main = h('div', { class: 'ge-main' }, toolbar, this.viewport, this.status);
    this.el.append(palette, main);
    this.bindViewport();
    this.renderAll();
  }

  private toWorld(cx: number, cy: number) {
    const r = this.viewport.getBoundingClientRect();
    return { x: (cx - r.left - this.view.x) / this.view.z, y: (cy - r.top - this.view.y) / this.view.z };
  }
  private applyView() { this.world.style.transform = `translate(${this.view.x}px, ${this.view.y}px) scale(${this.view.z})`; }
  private zoomBy(f: number, cx?: number, cy?: number) {
    const r = this.viewport.getBoundingClientRect();
    const px = cx ?? r.left + r.width / 2, py = cy ?? r.top + r.height / 2;
    const before = this.toWorld(px, py);
    this.view.z = Math.max(0.25, Math.min(2, this.view.z * f));
    this.view.x = px - r.left - before.x * this.view.z; this.view.y = py - r.top - before.y * this.view.z;
    this.applyView();
  }
  fit() {
    const r = this.viewport.getBoundingClientRect();
    if (!r.width || !this.graph.nodes.length) { this.applyView(); return; }
    let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
    for (const n of this.graph.nodes) {
      const el = this.nodeEls.get(n.id); const w = el?.offsetWidth ?? 180, hh = el?.offsetHeight ?? 80;
      x0 = Math.min(x0, n.x); y0 = Math.min(y0, n.y); x1 = Math.max(x1, n.x + w); y1 = Math.max(y1, n.y + hh);
    }
    const pad = 30;
    this.view.z = Math.max(0.25, Math.min(1.1, Math.min((r.width - pad * 2) / (x1 - x0), (r.height - pad * 2) / (y1 - y0))));
    this.view.x = pad - x0 * this.view.z + (r.width - pad * 2 - (x1 - x0) * this.view.z) / 2;
    this.view.y = pad - y0 * this.view.z + (r.height - pad * 2 - (y1 - y0) * this.view.z) / 2;
    this.applyView();
  }

  private bindViewport() {
    const vp = this.viewport;
    vp.addEventListener('wheel', (e) => { e.preventDefault(); this.zoomBy(e.deltaY < 0 ? 1.1 : 1 / 1.1, e.clientX, e.clientY); }, { passive: false });
    vp.addEventListener('pointerdown', (e) => {
      const t = e.target as HTMLElement;
      if (t !== vp && t !== this.world && t !== (this.wires as unknown as HTMLElement)) return;
      this.select(null);
      const sx = e.clientX, sy = e.clientY, vx = this.view.x, vy = this.view.y;
      vp.setPointerCapture(e.pointerId); vp.classList.add('panning');
      const move = (ev: PointerEvent) => { this.view.x = vx + ev.clientX - sx; this.view.y = vy + ev.clientY - sy; this.applyView(); };
      const up = () => { vp.removeEventListener('pointermove', move); vp.removeEventListener('pointerup', up); vp.classList.remove('panning'); };
      vp.addEventListener('pointermove', move); vp.addEventListener('pointerup', up);
    });
    if (this.opts.readOnly) return;
    vp.addEventListener('dragover', (e) => { if (e.dataTransfer?.types.includes('text/gambit-node')) { e.preventDefault(); e.dataTransfer.dropEffect = 'copy'; } });
    vp.addEventListener('drop', (e) => {
      const type = e.dataTransfer?.getData('text/gambit-node'); if (!type) return;
      e.preventDefault(); const p = this.toWorld(e.clientX, e.clientY); this.addNodeAt(type, p.x - 70, p.y - 20);
    });
  }

  /** Free spot inside the visible area nearest to p (falls back to p). */
  private freeSpot(p: { x: number; y: number }) {
    const rects = this.graph.nodes.map((n) => { const el = this.nodeEls.get(n.id); return { x: n.x, y: n.y, w: el?.offsetWidth ?? 180, h: el?.offsetHeight ?? 100 }; });
    const hit = (x: number, y: number) => rects.some((r) => x < r.x + r.w + 10 && x + 180 > r.x - 10 && y < r.y + r.h + 10 && y + 110 > r.y - 10);
    const vr = this.viewport.getBoundingClientRect();
    const tl = this.toWorld(vr.left + 10, vr.top + 10), br = this.toWorld(vr.right - 190 * this.view.z, vr.bottom - 120 * this.view.z);
    let best: { x: number; y: number } | null = null, bd = Infinity;
    for (let x = tl.x; x <= br.x; x += 30) for (let y = tl.y; y <= br.y; y += 30) {
      if (hit(x, y)) continue;
      const d = Math.hypot(x - p.x, y - p.y); if (d < bd) { bd = d; best = { x, y }; }
    }
    return best ?? p;
  }

  private addNodeAt(type: string, x: number, y: number) {
    const n = addNode(this.graph, type, Math.round(x), Math.round(y));
    this.changed(true); this.select({ kind: 'node', id: n.id });
  }

  // ------------------------------------------------------------ rendering
  private renderAll() {
    for (const el of this.nodeEls.values()) el.remove();
    this.nodeEls.clear();
    for (const n of this.graph.nodes) this.renderNode(n);
    this.validate();
    requestAnimationFrame(() => this.renderWires());
    this.applyView();
  }

  private renderNode(n: GNode) {
    const def = this.reg[n.type];
    const ro = !!this.opts.readOnly;
    const el = h('div', { class: `ge-node cat-${def?.category ?? 'unknown'}`, 'data-id': n.id, style: { left: `${n.x}px`, top: `${n.y}px` } });
    const header = h('div', { class: 'ge-node-head', title: def?.description ?? '' }, h('span', {}, def?.label ?? `?? ${n.type}`));
    if (!ro && n.type !== 'root') header.append(h('button', { class: 'ge-del', title: 'Delete node', onclick: (e: Event) => { e.stopPropagation(); this.deleteNode(n.id); } }, '×'));
    el.append(header);
    const body = h('div', { class: 'ge-node-body' });
    const ins = h('div', { class: 'ge-ports in' }), outs = h('div', { class: 'ge-ports out' });
    for (const p of def?.inputs(n.params) ?? []) {
      const dot = h('span', { class: `ge-port kind-${p.kind}`, 'data-node': n.id, 'data-port': p.id, 'data-dir': 'in', title: `${p.kind} input${p.optional ? ' (optional)' : ''}` });
      ins.append(h('div', { class: 'ge-port-row' }, dot, h('span', { class: 'ge-port-label' }, p.label + (p.optional ? '' : '*'))));
      if (!ro) dot.addEventListener('pointerdown', (e) => this.startWireFromInput(e, n.id, p.id));
    }
    for (const p of def?.outputs ?? []) {
      const dot = h('span', { class: `ge-port kind-${p.kind}`, 'data-node': n.id, 'data-port': p.id, 'data-dir': 'out', title: `${p.kind} output` });
      outs.append(h('div', { class: 'ge-port-row' }, h('span', { class: 'ge-port-label' }, p.label), dot));
      if (!ro) dot.addEventListener('pointerdown', (e) => this.startWire(e, { node: n.id, port: p.id }));
    }
    body.append(ins, outs);
    el.append(body);
    if (def?.params.length) {
      const pr = h('div', { class: 'ge-params' });
      for (const pd of def.params) pr.append(this.paramField(n, pd, ro));
      el.append(pr);
    }
    if (n.type === 'selector' && !ro) {
      el.append(h('div', { class: 'ge-hint small' }, 'Top slot = highest priority'));
    }
    header.addEventListener('pointerdown', (e) => this.startNodeDrag(e, n, el));
    el.addEventListener('pointerdown', (e) => { if ((e.target as HTMLElement).closest('input,select,button,.ge-port')) return; this.select({ kind: 'node', id: n.id }); });
    this.world.append(el);
    this.nodeEls.set(n.id, el);
  }

  private paramField(n: GNode, pd: ParamDef, ro: boolean): HTMLElement {
    const wrap = h('label', { class: 'ge-param' }, h('span', {}, pd.label));
    if (pd.kind === 'select') {
      const sel = h('select', { disabled: ro }) as HTMLSelectElement;
      for (const o of pd.options!) sel.append(h('option', { value: o, selected: String(n.params[pd.key]) === o }, o));
      sel.addEventListener('change', () => { n.params[pd.key] = sel.value; this.changed(false); });
      wrap.append(sel);
    } else if (n.type === 'selector' && pd.key === 'slots') {
      const val = h('span', { class: 'ge-slot-val' }, String(n.params.slots));
      const bump = (d: number) => { n.params.slots = clampInt(Number(n.params.slots) + d, pd.min!, pd.max!, 3); pruneDanglingEdges(this.graph); this.changed(true); };
      wrap.append(h('span', { class: 'ge-stepper' }, !ro && h('button', { onclick: () => bump(-1) }, '−'), val, !ro && h('button', { onclick: () => bump(1) }, '+')));
    } else {
      const inp = h('input', { type: 'number', min: pd.min, max: pd.max, step: pd.step ?? 1, value: n.params[pd.key], disabled: ro }) as HTMLInputElement;
      inp.addEventListener('change', () => {
        const v = Math.max(pd.min ?? -Infinity, Math.min(pd.max ?? Infinity, Number(inp.value)));
        n.params[pd.key] = Number.isFinite(v) ? v : pd.default; inp.value = String(n.params[pd.key]); this.changed(false);
      });
      inp.addEventListener('keydown', (e) => e.stopPropagation());
      wrap.append(inp);
    }
    return wrap;
  }

  private portCenter(nodeId: string, port: string, dir: 'in' | 'out') {
    const el = this.nodeEls.get(nodeId); const n = nodeById(this.graph, nodeId);
    const dot = el?.querySelector<HTMLElement>(`.ge-port[data-port="${port}"][data-dir="${dir}"]`);
    if (!el || !n || !dot) return null;
    let x = dot.offsetWidth / 2, y = dot.offsetHeight / 2; let cur: HTMLElement | null = dot;
    while (cur && cur !== el) { x += cur.offsetLeft; y += cur.offsetTop; cur = cur.offsetParent as HTMLElement | null; }
    return { x: n.x + x, y: n.y + y };
  }
  private curve(a: { x: number; y: number }, b: { x: number; y: number }) {
    const dx = Math.max(40, Math.abs(b.x - a.x) * 0.5);
    return `M${a.x},${a.y} C${a.x + dx},${a.y} ${b.x - dx},${b.y} ${b.x},${b.y}`;
  }
  private renderWires() {
    this.wires.querySelectorAll('.ge-wire').forEach((p) => p.remove());
    const bad = new Set(this.validation.errors.map((e) => e.edgeId).filter(Boolean));
    for (const e of this.graph.edges) {
      const a = this.portCenter(e.from.node, e.from.port, 'out'), b = this.portCenter(e.to.node, e.to.port, 'in');
      if (!a || !b) continue;
      const kind = this.reg[nodeById(this.graph, e.from.node)!.type]?.outputs.find((p) => p.id === e.from.port)?.kind ?? 'bool';
      const sel = this.selected?.kind === 'edge' && this.selected.id === e.id;
      const hit = svgEl('path', { d: this.curve(a, b), class: 'ge-wire ge-wire-hit', 'data-edge': e.id });
      const path = svgEl('path', { d: this.curve(a, b), class: `ge-wire kind-${kind} ${sel ? 'selected' : ''} ${bad.has(e.id) ? 'bad' : ''}`, 'data-edge': e.id });
      if (!this.opts.readOnly) {
        hit.addEventListener('pointerdown', (ev) => { ev.stopPropagation(); this.select({ kind: 'edge', id: e.id }); });
        hit.addEventListener('contextmenu', (ev) => { ev.preventDefault(); removeEdge(this.graph, e.id); this.changed(false); this.renderWires(); });
      }
      this.wires.append(path, hit);
    }
    this.applyHighlight();
  }

  // ------------------------------------------------------------ interactions
  private startNodeDrag(e: PointerEvent, n: GNode, el: HTMLElement) {
    if ((e.target as HTMLElement).closest('button')) return;
    e.stopPropagation(); this.select({ kind: 'node', id: n.id });
    if (this.opts.readOnly) return;
    const sx = e.clientX, sy = e.clientY, nx = n.x, ny = n.y;
    el.setPointerCapture(e.pointerId);
    const move = (ev: PointerEvent) => {
      n.x = Math.round(nx + (ev.clientX - sx) / this.view.z); n.y = Math.round(ny + (ev.clientY - sy) / this.view.z);
      el.style.left = `${n.x}px`; el.style.top = `${n.y}px`; this.renderWires();
    };
    const up = () => { el.removeEventListener('pointermove', move); el.removeEventListener('pointerup', up); this.emit(); };
    el.addEventListener('pointermove', move); el.addEventListener('pointerup', up);
  }

  /** Dragging from a connected input detaches the wire and lets you re-route it. */
  private startWireFromInput(e: PointerEvent, node: string, port: string) {
    e.stopPropagation();
    const ex = edgeInto(this.graph, node, port);
    if (!ex) { toast('Drag from an output port (right side) to an input port (left side).'); return; }
    removeEdge(this.graph, ex.id); this.renderWires();
    this.startWire(e, ex.from, true);
  }

  private startWire(e: PointerEvent, from: PortRef, rerouting = false) {
    e.stopPropagation(); e.preventDefault();
    const a = this.portCenter(from.node, from.port, 'out'); if (!a) return;
    this.tempWire = svgEl('path', { class: 'ge-wire temp' }) as SVGPathElement;
    this.wires.append(this.tempWire);
    const valid = (t: HTMLElement) => canConnect(this.graph, from, { node: t.dataset.node!, port: t.dataset.port! });
    this.world.querySelectorAll<HTMLElement>('.ge-port[data-dir="in"]').forEach((p) => p.classList.add(valid(p).ok ? 'can-drop' : 'no-drop'));
    const move = (ev: PointerEvent) => { const b = this.toWorld(ev.clientX, ev.clientY); this.tempWire!.setAttribute('d', this.curve(a, b)); };
    const up = (ev: PointerEvent) => {
      window.removeEventListener('pointermove', move); window.removeEventListener('pointerup', up);
      this.tempWire?.remove(); this.tempWire = null;
      this.world.querySelectorAll('.ge-port').forEach((p) => p.classList.remove('can-drop', 'no-drop'));
      const t = (document.elementFromPoint(ev.clientX, ev.clientY) as HTMLElement | null)?.closest<HTMLElement>('.ge-port[data-dir="in"]');
      if (t) {
        const r = connect(this.graph, from, { node: t.dataset.node!, port: t.dataset.port! });
        if (!r.ok) toast(`Can't connect: ${r.reason}`, 'error');
      }
      this.changed(false); this.renderWires();
      void rerouting;
    };
    window.addEventListener('pointermove', move); window.addEventListener('pointerup', up);
    move(e);
  }

  private deleteNode(id: string) {
    if (nodeById(this.graph, id)?.type === 'root') { toast('The Brain node cannot be deleted.', 'error'); return; }
    removeNode(this.graph, id); this.selected = null; this.changed(true);
  }

  private onKey(e: KeyboardEvent) {
    if (this.opts.readOnly || !this.selected || !document.body.contains(this.el)) return;
    if ((e.target as HTMLElement)?.closest?.('input,select,textarea')) return;
    if (e.key === 'Delete' || e.key === 'Backspace') {
      e.preventDefault();
      if (this.selected.kind === 'node') this.deleteNode(this.selected.id);
      else { removeEdge(this.graph, this.selected.id); this.selected = null; this.changed(false); this.renderWires(); }
    }
  }

  private select(s: { kind: 'node' | 'edge'; id: string } | null) {
    this.selected = s;
    this.nodeEls.forEach((el, id) => el.classList.toggle('selected', s?.kind === 'node' && s.id === id));
    this.wires.querySelectorAll<SVGPathElement>('.ge-wire:not(.ge-wire-hit)').forEach((p) => p.classList.toggle('selected', s?.kind === 'edge' && p.dataset.edge === s.id));
  }

  private autoLayout() {
    // columns by longest distance to root
    const depth = new Map<string, number>();
    const root = this.graph.nodes.find((n) => n.type === 'root'); if (!root) return;
    const visit = (id: string, d: number) => {
      if ((depth.get(id) ?? -1) >= d || d > 50) return; depth.set(id, d);
      for (const e of this.graph.edges) if (e.to.node === id) visit(e.from.node, d + 1);
    };
    visit(root.id, 0);
    const maxD = Math.max(...depth.values());
    const cols = new Map<number, GNode[]>();
    for (const n of this.graph.nodes) { const d = depth.get(n.id) ?? maxD + 1; (cols.get(d) ?? cols.set(d, []).get(d)!).push(n); }
    for (const [d, ns] of cols) {
      ns.sort((a, b) => a.y - b.y);
      ns.forEach((n, i) => { n.x = (maxD + 1 - d) * 250; n.y = i * 150; });
    }
    this.changed(true); this.fit();
  }

  private exportJson() {
    const txt = serializeGraph(this.graph);
    navigator.clipboard?.writeText(txt).then(() => toast('Graph JSON copied to clipboard.'), () => prompt('Graph JSON:', txt));
  }
  private importJson() {
    const txt = prompt('Paste gambit graph JSON:'); if (!txt) return;
    try {
      const g = parseGraph(txt);
      if (g.unitType !== this.graph.unitType) { toast(`That graph is for ${g.unitType}, not ${this.graph.unitType}.`, 'error'); return; }
      this.graph = g; this.changed(true); this.fit();
    } catch (err) { toast(`Invalid JSON: ${(err as Error).message}`, 'error'); }
  }

  // ------------------------------------------------------------ validation / status
  private validate() {
    const o = this.opts;
    this.validation = validateGraph(this.graph, { abilities: o.abilities, allowedTypes: o.allowedTypes, maxActions: o.maxActions });
    const errNodes = new Map<string, string[]>();
    for (const e of this.validation.errors) if (e.nodeId) (errNodes.get(e.nodeId) ?? errNodes.set(e.nodeId, []).get(e.nodeId)!).push(e.message);
    const warnNodes = new Set(this.validation.warnings.map((w) => w.nodeId));
    this.nodeEls.forEach((el, id) => {
      el.classList.toggle('has-error', errNodes.has(id)); el.classList.toggle('has-warning', warnNodes.has(id));
      el.title = errNodes.get(id)?.join('\n') ?? '';
    });
    const actions = this.graph.nodes.filter((n) => this.reg[n.type]?.category === 'action').length;
    this.status.innerHTML = '';
    this.status.append(
      h('span', { class: `ge-badge ${this.validation.ok ? 'ok' : 'bad'}` }, this.validation.ok ? '✔ Graph compiles' : `✖ ${this.validation.errors.length} error(s) — unit will fall back to its default brain`),
      o.readOnly ? '' : h('span', { class: `ge-badge ${actions > o.maxActions ? 'bad' : ''}` }, `Action slots ${actions}/${o.maxActions}`),
      h('span', { class: 'ge-badge' }, `${this.graph.nodes.length} nodes · ${this.graph.edges.length} wires`),
      o.readOnly ? '' : h('span', { class: 'ge-hint' }, 'Drag ports to wire · drag input to re-route · Del removes selection · right-click wire to cut · wheel zoom · drag background to pan'),
    );
    if (this.validation.errors.length || this.validation.warnings.length) {
      const ul = h('ul', { class: 'ge-issues' });
      for (const e of this.validation.errors.slice(0, 6)) ul.append(h('li', { class: 'err' }, e.message));
      for (const w of this.validation.warnings.slice(0, 4)) ul.append(h('li', { class: 'warn' }, w.message));
      this.status.append(ul);
    }
  }

  private changed(structural: boolean) {
    if (structural) this.renderAll(); else { this.validate(); this.renderWires(); }
    this.emit();
  }
  private emit() { this.opts.onChange?.(this.graph, this.validation); }

  private applyHighlight() {
    const r = this.highlight;
    const an = new Set(r?.activeNodes ?? []), ae = new Set(r?.activeEdges ?? []);
    this.nodeEls.forEach((el, id) => {
      el.classList.toggle('active', an.has(id));
      for (const s of ['true', 'false', 'rejected', 'skipped', 'invalid']) el.classList.toggle(`tr-${s}`, !an.has(id) && r?.trace[id] === s);
    });
    this.wires.querySelectorAll<SVGPathElement>('.ge-wire:not(.ge-wire-hit)').forEach((p) => p.classList.toggle('active', ae.has(p.dataset.edge!)));
    this.el.classList.toggle('debugging', !!r);
  }
}

export function copyGraph(g: GambitGraph) { return cloneGraph(g); }
