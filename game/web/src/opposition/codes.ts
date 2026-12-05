/** Shareable codes: prefix + lz-string compressed JSON (URI-safe). */
import LZ from 'lz-string';
import { parseDefense, type DefenseLoadout } from './defense';
import { parseSwarm, type SwarmLoadout } from './swarm';

const DEF = 'GSD1.', SWM = 'GSS1.';
export const encodeDefense = (d: DefenseLoadout) => DEF + LZ.compressToEncodedURIComponent(JSON.stringify(d));
export const encodeSwarm = (s: SwarmLoadout) => SWM + LZ.compressToEncodedURIComponent(JSON.stringify(s));

export type Decoded = { kind: 'defense'; value: DefenseLoadout } | { kind: 'swarm'; value: SwarmLoadout };
export function decodeCode(code: string): Decoded {
  const c = code.trim();
  const body = (p: string) => {
    const json = LZ.decompressFromEncodedURIComponent(c.slice(p.length));
    if (!json) throw new Error('code is corrupt'); return JSON.parse(json);
  };
  if (c.startsWith(DEF)) return { kind: 'defense', value: parseDefense(body(DEF)) };
  if (c.startsWith(SWM)) return { kind: 'swarm', value: parseSwarm(body(SWM)) };
  throw new Error('not a Gambit Swarm code (expected GSD1. or GSS1. prefix)');
}
