/** Canvas renderer for a Battle (read-only view of sim state) and a static level preview. */
import type { Battle, SimUnit } from '../sim/battle';
import { MAP_H, MAP_W, type LevelDef } from '../sim/levels';
import { TOWERS, towerStats } from '../data/towers';
import type { TowerType } from '../core/types';

function drawPath(ctx: CanvasRenderingContext2D, lvl: LevelDef) {
  ctx.fillStyle = '#10151c'; ctx.fillRect(0, 0, MAP_W, MAP_H);
  ctx.strokeStyle = '#1a2230'; ctx.lineWidth = 1;
  for (let x = 0; x < MAP_W; x += 40) { ctx.beginPath(); ctx.moveTo(x, 0); ctx.lineTo(x, MAP_H); ctx.stroke(); }
  for (let y = 0; y < MAP_H; y += 40) { ctx.beginPath(); ctx.moveTo(0, y); ctx.lineTo(MAP_W, y); ctx.stroke(); }
  ctx.lineCap = 'round'; ctx.lineJoin = 'round';
  for (const [w, c] of [[34, '#2a2f3a'], [26, '#3a3226']] as const) {
    ctx.strokeStyle = c; ctx.lineWidth = w; ctx.beginPath();
    lvl.path.forEach((p, i) => (i ? ctx.lineTo(p.x, p.y) : ctx.moveTo(p.x, p.y))); ctx.stroke();
  }
  const a = lvl.path[0], b = lvl.path[lvl.path.length - 1];
  ctx.fillStyle = '#66bb6a'; ctx.fillRect(a.x, a.y - 22, 10, 44);
  ctx.fillStyle = '#ef5350'; ctx.fillRect(b.x - 10, b.y - 22, 10, 44);
  ctx.font = '12px system-ui'; ctx.fillStyle = '#ccc';
  ctx.fillText('SPAWN', Math.min(a.x + 14, MAP_W - 60), a.y - 26); ctx.fillText('BREACH', Math.max(0, b.x - 60), b.y - 26);
}

export function towerGlyph(ctx: CanvasRenderingContext2D, type: TowerType, x: number, y: number, r: number, color: string) {
  ctx.fillStyle = color; ctx.strokeStyle = '#000'; ctx.lineWidth = 2; ctx.beginPath();
  if (type === 'gun') ctx.rect(x - r, y - r, r * 2, r * 2);
  else if (type === 'flame') { ctx.moveTo(x, y - r * 1.2); ctx.lineTo(x + r, y + r); ctx.lineTo(x - r, y + r); ctx.closePath(); }
  else if (type === 'tesla') { for (let i = 0; i < 6; i++) { const an = (i / 6) * Math.PI * 2; ctx.lineTo(x + Math.cos(an) * r * 1.1, y + Math.sin(an) * r * 1.1); } ctx.closePath(); }
  else { ctx.moveTo(x, y - r * 1.2); ctx.lineTo(x + r, y); ctx.lineTo(x, y + r * 1.2); ctx.lineTo(x - r, y); ctx.closePath(); }
  ctx.fill(); ctx.stroke();
}

export function drawLevelPreview(canvas: HTMLCanvasElement, lvl: LevelDef, slots?: { x: number; y: number; id: number }[], highlight?: number | null) {
  const ctx = canvas.getContext('2d')!; canvas.width = MAP_W; canvas.height = MAP_H;
  drawPath(ctx, lvl);
  for (const sl of slots ?? []) {
    ctx.strokeStyle = sl.id === highlight ? '#ffd54f' : '#ffffff40'; ctx.lineWidth = sl.id === highlight ? 3 : 1.5;
    ctx.setLineDash([4, 4]); ctx.beginPath(); ctx.arc(sl.x, sl.y, 17, 0, Math.PI * 2); ctx.stroke(); ctx.setLineDash([]);
  }
  for (const t of lvl.towers) {
    const d = TOWERS[t.type]; const st = towerStats(t.type, t.level, t.path);
    ctx.strokeStyle = d.color + '55'; ctx.lineWidth = 2; ctx.beginPath(); ctx.arc(t.x, t.y, st.range, 0, Math.PI * 2); ctx.stroke();
    towerGlyph(ctx, t.type, t.x, t.y, 13 + t.level * 2, d.color);
    ctx.fillStyle = '#fff'; ctx.font = 'bold 18px system-ui'; ctx.fillText(`T${t.level}${t.path ?? ''}`, t.x + 16, t.y - 14);
  }
}

export interface RenderOpts { selected?: number | null; selectedTower?: number | null; debug?: boolean }

export function drawBattle(canvas: HTMLCanvasElement, b: Battle, o: RenderOpts) {
  const ctx = canvas.getContext('2d')!;
  if (canvas.width !== MAP_W) { canvas.width = MAP_W; canvas.height = MAP_H; }
  drawPath(ctx, b.cfg.level);
  for (const t of b.towers) {
    if (!t.alive) { ctx.fillStyle = '#333'; ctx.beginPath(); ctx.arc(t.pos.x, t.pos.y, 8, 0, Math.PI * 2); ctx.fill(); continue; }
    const sel = o.selectedTower === t.id;
    if (o.debug || sel) { ctx.strokeStyle = sel ? '#ffd54f88' : t.def.color + '44'; ctx.lineWidth = sel ? 2 : 1; ctx.beginPath(); ctx.arc(t.pos.x, t.pos.y, t.stats.range, 0, Math.PI * 2); ctx.stroke(); }
    if (t.overT > 0) { ctx.fillStyle = t.def.color + '44'; ctx.beginPath(); ctx.arc(t.pos.x, t.pos.y, 18, 0, Math.PI * 2); ctx.fill(); }
    towerGlyph(ctx, t.def.type, t.pos.x, t.pos.y, 9 + t.level * 2, t.flash > 0 ? '#fff' : t.def.color);
    if (sel) { ctx.strokeStyle = '#ffd54f'; ctx.lineWidth = 2; ctx.strokeRect(t.pos.x - 18, t.pos.y - 18, 36, 36); }
    if (o.debug) { ctx.fillStyle = '#fff'; ctx.font = '10px system-ui'; ctx.fillText(t.lastAction, t.pos.x - 20, t.pos.y + 28); }
    bar(ctx, t.pos.x - 14, t.pos.y + 15, 28, t.hp / t.maxHp, '#ef5350');
    if (t.stunT > 0) { ctx.fillStyle = '#b388ff'; ctx.font = 'bold 11px system-ui'; ctx.fillText('EMP', t.pos.x - 11, t.pos.y - 15); }
    ctx.fillStyle = '#fff'; ctx.font = '10px system-ui'; ctx.fillText(`T${t.level}${t.path ?? ''}`, t.pos.x + 12, t.pos.y - 8);
  }
  for (const u of b.units) drawUnit(ctx, u, o.selected === u.id, !!o.debug);
  for (const f of b.fx) {
    ctx.globalAlpha = Math.min(1, f.t * 4);
    if (f.kind === 'shot' || f.kind === 'heal') { ctx.strokeStyle = f.color; ctx.lineWidth = f.kind === 'heal' ? 3 : 1.5; ctx.beginPath(); ctx.moveTo(f.from.x, f.from.y); ctx.lineTo(f.to.x, f.to.y); ctx.stroke(); }
    else { const r = f.kind === 'emp' ? 95 * (1 - f.t * 2) : f.kind === 'shield' ? 75 : f.kind === 'tdeath' ? 30 * (1 - f.t) + 8 : 14;
      ctx.strokeStyle = f.color; ctx.lineWidth = 2; ctx.beginPath(); ctx.arc(f.from.x, f.from.y, Math.max(2, r), 0, Math.PI * 2); ctx.stroke(); }
    ctx.globalAlpha = 1;
  }
}

function bar(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, f: number, c: string) {
  ctx.fillStyle = '#000a'; ctx.fillRect(x, y, w, 4); ctx.fillStyle = c; ctx.fillRect(x, y, w * Math.max(0, Math.min(1, f)), 4);
}

function drawUnit(ctx: CanvasRenderingContext2D, u: SimUnit, sel: boolean, debug: boolean) {
  const r = u.def.radius;
  if (sel) { ctx.strokeStyle = '#ffd54f'; ctx.lineWidth = 2; ctx.beginPath(); ctx.arc(u.pos.x, u.pos.y, r + 7, 0, Math.PI * 2); ctx.stroke();
    ctx.strokeStyle = '#ffd54f44'; ctx.beginPath(); ctx.arc(u.pos.x, u.pos.y, u.def.range, 0, Math.PI * 2); ctx.stroke(); }
  ctx.fillStyle = u.flash > 0 ? '#fff' : u.def.color; ctx.beginPath(); ctx.arc(u.pos.x, u.pos.y, r, 0, Math.PI * 2); ctx.fill();
  if (u.shield > 0) { ctx.strokeStyle = '#40c4ff'; ctx.lineWidth = 2; ctx.beginPath(); ctx.arc(u.pos.x, u.pos.y, r + 3, 0, Math.PI * 2); ctx.stroke(); }
  if (u.adaptTarget) { ctx.fillStyle = { kinetic: '#b0bec5', thermal: '#ff7043', energy: '#ffee58', cold: '#80deea' }[u.adaptTarget]; ctx.fillRect(u.pos.x - 2, u.pos.y - 2, 4, 4); }
  bar(ctx, u.pos.x - r, u.pos.y - r - 7, r * 2, u.hp / u.stats.maxHp, '#66bb6a');
  if (debug || sel) { ctx.fillStyle = '#fff'; ctx.font = '10px system-ui'; ctx.fillText(u.lastAction, u.pos.x + r + 2, u.pos.y + 3); }
}

export function unitAt(b: Battle, x: number, y: number) {
  let best: SimUnit | null = null, bd = 18;
  for (const u of b.units) { const d = Math.hypot(u.pos.x - x, u.pos.y - y) - u.def.radius; if (d < bd) { bd = d; best = u; } }
  return best;
}

export function towerAt(b: Battle, x: number, y: number) {
  let best: Battle['towers'][number] | null = null, bd = 22;
  for (const t of b.towers) { const d = Math.hypot(t.pos.x - x, t.pos.y - y); if (d < bd) { bd = d; best = t; } }
  return best;
}
