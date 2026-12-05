import type { Race } from '../core/types';
import { CURRENCY_NAME } from '../progression/talents';
import { app } from './state';
import { h } from './dom';
import { go } from './router';

export const RACE_INFO: Record<Race, { name: string; icon: string; flavor: string; color: string }> = {
  biological: { name: 'Biological', icon: '🧬', color: '#66bb6a', flavor: 'Overwhelm with mass, regeneration and death-splitting. Burns easily.' },
  adaptable: { name: 'Adaptable', icon: '🦠', color: '#ba68c8', flavor: 'Resistances drift toward whatever is hurting you. Patient and resilient.' },
  technological: { name: 'Technological', icon: '⚙️', color: '#4fc3f7', flavor: 'Shields, EMP pulses and ranged fire. Shorts out near tesla coils.' },
};

export function currencyChip(race: Race) {
  return h('span', { class: 'chip currency', style: { borderColor: RACE_INFO[race].color } }, `${RACE_INFO[race].icon} ${app.progress(race).essence} ${CURRENCY_NAME[race]}`);
}

export function topbar(title: string, ...right: (Node | string | null | false)[]) {
  return h('header', { class: 'topbar' },
    h('button', { class: 'ghost', onclick: () => go({ name: 'home' }) }, '◀ Home'),
    h('h1', {}, title), h('div', { class: 'topbar-right' }, ...right));
}
