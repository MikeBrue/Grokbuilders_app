import type { Race } from '../core/types';
export type Screen =
  | { name: 'home' }
  | { name: 'talents'; race: Race }
  | { name: 'lab'; race: Race }
  | { name: 'map' }
  | { name: 'setup' }
  | { name: 'battle' }
  | { name: 'skirmish' }
  | { name: 'community' }
  | { name: 'defender' }
  | { name: 'library' }
  | { name: 'reward' }
  | { name: 'summary'; earned: number };

type Renderer = (root: HTMLElement, s: any) => (() => void) | void;
const screens = new Map<string, Renderer>();
let cleanup: (() => void) | void;
export function register(name: Screen['name'], r: Renderer) { screens.set(name, r); }
export function go(s: Screen) {
  if (cleanup) cleanup();
  const root = document.getElementById('app')!;
  root.innerHTML = ''; root.className = `screen-${s.name}`;
  cleanup = screens.get(s.name)!(root, s);
  window.scrollTo(0, 0);
}
