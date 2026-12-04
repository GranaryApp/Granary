/**
 * Tiny pen-and-ink helpers. Every line is split into short segments with a little seeded jitter, so the
 * drawings read as hand-inked rather than geometric. Seeded, so server and client produce the same paths.
 */

export type Rand = () => number;
export type Pt = [number, number];

export function seeded(seed: number): Rand {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const f = (n: number) => (Math.round(n * 10) / 10).toString();

/** A wobbly straight line. */
export function line(r: Rand, x1: number, y1: number, x2: number, y2: number, amp = 0.9): string {
  const len = Math.hypot(x2 - x1, y2 - y1) || 1;
  const n = Math.max(1, Math.round(len / 16));
  const nx = -(y2 - y1) / len;
  const ny = (x2 - x1) / len;
  let d = `M${f(x1 + (r() - 0.5) * amp)} ${f(y1 + (r() - 0.5) * amp)}`;
  for (let i = 1; i <= n; i++) {
    const t = i / n;
    const j = (r() - 0.5) * amp * (i === n ? 1 : 1.6);
    d += `L${f(x1 + (x2 - x1) * t + nx * j)} ${f(y1 + (y2 - y1) * t + ny * j)}`;
  }
  return d;
}

/** A wobbly curve sampled from a parametric function on t in [0, 1]. */
export function curve(r: Rand, fn: (t: number) => Pt, steps = 16, amp = 0.8): string {
  let d = "";
  for (let i = 0; i <= steps; i++) {
    const [x, y] = fn(i / steps);
    const jx = (r() - 0.5) * amp;
    const jy = (r() - 0.5) * amp;
    d += `${i === 0 ? "M" : "L"}${f(x + jx)} ${f(y + jy)}`;
  }
  return d;
}

/** A closed outline through points (used for fills that hide what is behind). */
export function shape(points: Pt[]): string {
  return points.map(([x, y], i) => `${i === 0 ? "M" : "L"}${f(x)} ${f(y)}`).join("") + "Z";
}
