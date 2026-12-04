"use client";

import { useEffect, useRef, useState, type CSSProperties, type ReactNode } from "react";

import { curve, line, seeded, shape, type Pt, type Rand } from "@/lib/sketch";

/**
 * Pen-and-ink drawings for the Home page, in the manner of an old seed catalogue: single-weight lines,
 * hatching for shade, and a little wheat gold or barn red laid in like a second print colour. Each drawing
 * inks itself in once it scrolls into view.
 */

type Mark = { d: string; w?: number; delay: number; fill?: string; ink?: boolean; group?: "sun" | "cloud" | "bird" };

/* ------------------------------------------------------------------ helpers */

function ellipse(r: Rand, cx: number, cy: number, rx: number, ry: number, from = 0, to = Math.PI * 2, amp = 0.5) {
  return curve(r, (t) => [cx + rx * Math.cos(from + (to - from) * t), cy + ry * Math.sin(from + (to - from) * t)], 20, amp);
}

function ellipseShape(cx: number, cy: number, rx: number, ry: number, from = 0, to = Math.PI * 2): Pt[] {
  return Array.from({ length: 25 }, (_, i) => {
    const a = from + ((to - from) * i) / 24;
    return [cx + rx * Math.cos(a), cy + ry * Math.sin(a)] as Pt;
  });
}

function useInView<T extends Element>() {
  const ref = useRef<T>(null);
  const [inView, setInView] = useState(false);
  useEffect(() => {
    const el = ref.current;
    if (!el) return;
    // Already on screen at load: draw straight away rather than waiting for the observer.
    const box = el.getBoundingClientRect();
    if (box.top < window.innerHeight && box.bottom > 0) {
      setInView(true);
      return;
    }
    const io = new IntersectionObserver(
      ([entry]) => {
        if (entry.isIntersecting) {
          setInView(true);
          io.disconnect();
        }
      },
      { rootMargin: "0px 0px -10% 0px" },
    );
    io.observe(el);
    return () => io.disconnect();
  }, []);
  return [ref, inView] as const;
}

function Marks({ marks, only }: { marks: Mark[]; only?: Mark["group"] }) {
  return (
    <>
      {marks
        .filter((m) => m.group === only)
        .map((m, i) =>
          m.ink === false ? (
            <path key={i} d={m.d} className={`ink-fill ${m.fill ?? ""}`} style={{ "--d": `${m.delay}s` } as CSSProperties} />
          ) : (
            <path
              key={i}
              d={m.d}
              pathLength={1}
              className="ink"
              fill="none"
              stroke="currentColor"
              strokeWidth={m.w ?? 1.4}
              strokeLinecap="round"
              strokeLinejoin="round"
              style={{ "--d": `${m.delay}s` } as CSSProperties}
            />
          ),
        )}
    </>
  );
}

function Drawing({
  viewBox,
  marks,
  className = "",
  label,
  preserve = "xMidYMid meet",
  children,
}: {
  viewBox: string;
  marks: Mark[];
  className?: string;
  label?: string;
  preserve?: string;
  children?: ReactNode;
}) {
  const [ref, inView] = useInView<SVGSVGElement>();
  return (
    <svg
      ref={ref}
      viewBox={viewBox}
      preserveAspectRatio={preserve}
      className={`sketch ${inView ? "is-drawn" : ""} ${className}`}
      role={label ? "img" : undefined}
      aria-label={label}
      aria-hidden={label ? undefined : true}
    >
      <Marks marks={marks} />
      {children}
    </svg>
  );
}

/* --------------------------------------------------------------- hero scene */

const GROUND = 470;

function silo(r: Rand, cx: number, w: number, h: number, start: number): Mark[] {
  const marks: Mark[] = [];
  const left = cx - w / 2;
  const right = cx + w / 2;
  const top = GROUND - h;
  const domeH = w * 0.42;
  let d = start;
  const step = () => (d += 0.035);

  // Paper fill so the hills do not show through, then a gold wash on the dome.
  marks.push({ d: shape([[left, GROUND], [left, top], ...ellipseShape(cx, top, w / 2, domeH, Math.PI, Math.PI * 2), [right, GROUND]]), ink: false, fill: "fill-bg", delay: d });
  marks.push({ d: shape(ellipseShape(cx, top, w / 2, domeH, Math.PI, Math.PI * 2)), ink: false, fill: "fill-wheat/45", delay: d + 0.6 });

  marks.push({ d: line(r, left, GROUND, left, top), w: 1.6, delay: step() });
  marks.push({ d: line(r, right, GROUND, right, top), w: 1.6, delay: step() });
  marks.push({ d: ellipse(r, cx, top, w / 2, domeH, Math.PI, Math.PI * 2, 0.6), w: 1.6, delay: step() });
  marks.push({ d: line(r, left - 2, top, right + 2, top), w: 1.3, delay: step() });

  // Vent cap.
  marks.push({ d: line(r, cx - 5, top - domeH - 7, cx + 5, top - domeH - 7) + line(r, cx, top - domeH - 7, cx, top - domeH + 1), w: 1.2, delay: step() });

  // Corrugated rings, sagging slightly to read as a cylinder.
  for (let y = top + 22; y < GROUND - 8; y += 24) {
    marks.push({ d: curve(r, (t) => [left + w * t, y + 3.2 * Math.sin(Math.PI * t)], 10, 0.6), w: 0.9, delay: step() });
  }

  // Shade: vertical hatching on the right, denser toward the edge.
  for (let x = cx + w * 0.12; x < right - 1.5; x += Math.max(2.6, 7 - ((x - cx) / (w / 2)) * 5)) {
    const gap = top + 10 + r() * (h - 30);
    marks.push({ d: line(r, x, top + 6 + r() * 6, x, gap, 0.5) + line(r, x, gap + 6 + r() * 10, x, GROUND - 2, 0.5), w: 0.6, delay: d + 0.4 });
  }
  // Shade on the dome.
  for (let i = 0; i < 6; i++) {
    const a0 = Math.PI * 1.62 + i * 0.07;
    marks.push({ d: ellipse(r, cx, top, w / 2 - 3 - i * 0.5, domeH - 3 - i * 0.6, a0, Math.PI * 1.97, 0.3), w: 0.6, delay: d + 0.5 });
  }

  // Ladder up the left side.
  const l1 = left + 9;
  const l2 = left + 17;
  marks.push({ d: line(r, l1, GROUND, l1, top - 4, 0.5) + line(r, l2, GROUND, l2, top - 4, 0.5), w: 0.9, delay: step() });
  let rungs = "";
  for (let y = GROUND - 8; y > top; y -= 11) rungs += line(r, l1, y, l2, y, 0.3);
  marks.push({ d: rungs, w: 0.8, delay: step() });

  return marks;
}

function heroMarks(): Mark[] {
  const r = seeded(4663);
  const marks: Mark[] = [];

  // Far hills with sparse hatching under the ridge.
  const hill = (t: number): Pt => [300 + 700 * t, 418 - 26 * Math.sin(t * Math.PI * 1.4 + 0.4) - 10 * Math.sin(t * 9)];
  marks.push({ d: curve(r, hill, 40, 0.8), w: 1.1, delay: 0.1 });
  for (let i = 0; i < 46; i++) {
    const t = 0.03 + i * 0.021;
    const [x, y] = hill(t);
    marks.push({ d: line(r, x, y + 6 + r() * 4, x + 10 + r() * 8, y + 7 + r() * 4, 0.3), w: 0.55, delay: 0.3 });
  }

  // Ground line.
  marks.push({ d: line(r, 330, GROUND, 1000, GROUND, 1.2), w: 1.5, delay: 0.05 });

  // Fence in front of the silos.
  let posts = "";
  for (let x = 360; x <= 500; x += 28) posts += line(r, x, GROUND + 2, x + (r() - 0.5) * 2, GROUND - 34 - r() * 4, 0.5);
  marks.push({ d: posts, w: 1.3, delay: 0.5 });
  marks.push({ d: line(r, 352, GROUND - 26, 506, GROUND - 28, 0.8) + line(r, 352, GROUND - 12, 506, GROUND - 13, 0.8), w: 1, delay: 0.7 });

  // Three silos, as in the mark, rising left to right.
  marks.push(...silo(r, 572, 78, 180, 0.4));
  marks.push(...silo(r, 666, 82, 240, 0.7));
  marks.push(...silo(r, 764, 86, 300, 1.0));

  // Barn.
  const bl = 832;
  const br = 980;
  const eave = GROUND - 78;
  const roof: Pt[] = [[bl - 6, eave], [bl + 14, eave - 40], [(bl + br) / 2, eave - 62], [br - 14, eave - 40], [br + 6, eave]];
  marks.push({ d: shape([[bl, GROUND], [bl, eave], ...roof.slice(1, 4), [br, eave], [br, GROUND]]), ink: false, fill: "fill-bg", delay: 1.3 });
  marks.push({ d: shape([[bl, GROUND], [bl, eave], [br, eave], [br, GROUND]]), ink: false, fill: "fill-barn/25", delay: 1.9 });
  marks.push({ d: line(r, bl, GROUND, bl, eave) + line(r, br, GROUND, br, eave), w: 1.6, delay: 1.35 });
  marks.push({ d: roof.slice(1).reduce((acc, p, i) => acc + line(r, roof[i][0], roof[i][1], p[0], p[1], 0.7), ""), w: 1.6, delay: 1.45 });
  // Roof shingles.
  for (let i = 1; i < 6; i++) {
    const y = eave - i * 10;
    const inset = i < 4 ? 4 + i * 5 : 18 + (i - 3) * 22;
    marks.push({ d: line(r, bl + inset, y, br - inset, y, 0.5), w: 0.6, delay: 1.6 });
  }
  // Big door with a cross brace, and a hay loft.
  const dl = 880;
  const dr = 932;
  const dt = GROUND - 56;
  marks.push({ d: line(r, dl, GROUND, dl, dt) + line(r, dl, dt, dr, dt) + line(r, dr, dt, dr, GROUND), w: 1.3, delay: 1.55 });
  marks.push({ d: line(r, dl, dt, dr, GROUND, 0.6) + line(r, dr, dt, dl, GROUND, 0.6) + line(r, (dl + dr) / 2, dt, (dl + dr) / 2, GROUND, 0.5), w: 0.9, delay: 1.65 });
  marks.push({ d: line(r, 896, eave - 30, 916, eave - 30) + line(r, 916, eave - 30, 916, eave - 12) + line(r, 916, eave - 12, 896, eave - 12) + line(r, 896, eave - 12, 896, eave - 30), w: 1.1, delay: 1.7 });
  // Plank hatching on the barn wall.
  for (let x = bl + 6; x < br - 2; x += 7) {
    if (x > dl - 3 && x < dr + 3) continue;
    marks.push({ d: line(r, x, eave + 4, x, GROUND - 2, 0.4), w: 0.5, delay: 1.8 });
  }

  // Sun, with rays drawn as a separate group so they can turn slowly.
  marks.push({ d: shape(ellipseShape(905, 120, 38, 38)), ink: false, fill: "fill-wheat/55", delay: 0.2, group: "sun" });
  marks.push({ d: ellipse(r, 905, 120, 38, 38, 0, Math.PI * 2, 0.8), w: 1.4, delay: 0.15, group: "sun" });
  for (let i = 0; i < 18; i++) {
    const a = (i / 18) * Math.PI * 2;
    const r1 = 48;
    const r2 = i % 2 ? 60 : 68;
    marks.push({ d: line(r, 905 + Math.cos(a) * r1, 120 + Math.sin(a) * r1, 905 + Math.cos(a) * r2, 120 + Math.sin(a) * r2, 0.4), w: 1.1, delay: 0.3 + i * 0.02, group: "sun" });
  }

  // Two clouds.
  const cloud = (cx: number, cy: number, s: number, delay: number) => {
    const bumps: Array<[number, number, number]> = [
      [-42, 4, 14], [-22, -8, 20], [4, -14, 24], [30, -6, 18], [48, 4, 12],
    ];
    let d = "";
    for (const [bx, by, br2] of bumps) d += ellipse(r, cx + bx * s, cy + by * s, br2 * s, br2 * s * 0.85, Math.PI * 0.95, Math.PI * 2.05, 0.5);
    d += line(r, cx - 56 * s, cy + 14 * s, cx + 60 * s, cy + 14 * s, 0.6);
    marks.push({ d, w: 1.1, delay, group: "cloud" });
  };
  cloud(470, 150, 1, 0.6);
  cloud(700, 70, 0.7, 0.8);

  // A few birds.
  const bird = (x: number, y: number, s: number, delay: number) => {
    marks.push({
      d: curve(r, (t) => [x - 9 * s + 9 * s * t, y - 5 * s * Math.sin(Math.PI * t)], 6, 0.2) + curve(r, (t) => [x + 9 * s * t, y - 5 * s * Math.sin(Math.PI * t)], 6, 0.2),
      w: 1.1,
      delay,
      group: "bird",
    });
  };
  bird(600, 210, 1, 1.4);
  bird(630, 196, 0.8, 1.5);
  bird(585, 186, 0.65, 1.6);

  return marks;
}

const HERO = heroMarks();

/** The farm on the horizon behind the hero copy. */
export function HeroScene({ className = "" }: { className?: string }) {
  const [ref, inView] = useInView<SVGSVGElement>();
  return (
    <svg
      ref={ref}
      viewBox="300 0 700 500"
      preserveAspectRatio="xMaxYMax meet"
      aria-hidden="true"
      className={`sketch ${inView ? "is-drawn" : ""} ${className}`}
    >
      <g className="sun-turn">
        <Marks marks={HERO} only="sun" />
      </g>
      <g className="cloud-drift">
        <Marks marks={HERO} only="cloud" />
      </g>
      <g className="bird-drift">
        <Marks marks={HERO} only="bird" />
      </g>
      <Marks marks={HERO} />
    </svg>
  );
}

/* ----------------------------------------------------------- season sketches */

function springMarks(): Mark[] {
  const r = seeded(11);
  const m: Mark[] = [];
  m.push({ d: line(r, 6, 56, 74, 56, 0.8), w: 1.4, delay: 0 });
  for (let x = 10; x < 72; x += 6) m.push({ d: line(r, x, 61 + r() * 2, x + 4, 66 + r() * 3, 0.3), w: 0.7, delay: 0.2 });
  m.push({ d: shape(ellipseShape(40, 63, 5, 3)), ink: false, fill: "fill-wheat/60", delay: 0.3 });
  m.push({ d: ellipse(r, 40, 63, 5, 3, 0, Math.PI * 2, 0.3), w: 1.1, delay: 0.1 });
  m.push({ d: curve(r, (t) => [40 + 3 * Math.sin(t * 3), 60 - 34 * t], 10, 0.4), w: 1.4, delay: 0.25 });
  m.push({ d: shape([[41, 40], [30, 31], [20, 30], [27, 38], [41, 40]]), ink: false, fill: "fill-sage/40", delay: 0.6 });
  m.push({ d: curve(r, (t) => [41 - 21 * t, 40 - 10 * Math.sin(Math.PI * t * 0.9) - 2 * t], 8, 0.3) + curve(r, (t) => [41 - 21 * t, 40 - 2 * t + 4 * Math.sin(Math.PI * t)], 8, 0.3), w: 1.2, delay: 0.45 });
  m.push({ d: shape([[42, 33], [52, 22], [62, 20], [56, 30], [42, 33]]), ink: false, fill: "fill-sage/40", delay: 0.7 });
  m.push({ d: curve(r, (t) => [42 + 20 * t, 33 - 13 * t - 4 * Math.sin(Math.PI * t)], 8, 0.3) + curve(r, (t) => [42 + 20 * t, 33 - 13 * t + 3 * Math.sin(Math.PI * t)], 8, 0.3), w: 1.2, delay: 0.55 });
  return m;
}

function summerMarks(): Mark[] {
  const r = seeded(22);
  const m: Mark[] = [];
  m.push({ d: shape(ellipseShape(56, 22, 10, 10)), ink: false, fill: "fill-wheat/60", delay: 0.3 });
  m.push({ d: ellipse(r, 56, 22, 10, 10, 0, Math.PI * 2, 0.4), w: 1.2, delay: 0 });
  for (let i = 0; i < 10; i++) {
    const a = (i / 10) * Math.PI * 2;
    m.push({ d: line(r, 56 + Math.cos(a) * 14, 22 + Math.sin(a) * 14, 56 + Math.cos(a) * 19, 22 + Math.sin(a) * 19, 0.2), w: 1, delay: 0.15 });
  }
  m.push({ d: line(r, 6, 72, 74, 72, 0.8), w: 1.4, delay: 0.05 });
  for (const [x, h, lean] of [[22, 44, -3], [30, 50, 1], [38, 40, 4]] as const) {
    m.push({ d: curve(r, (t) => [x + lean * t * t, 72 - h * t], 8, 0.3), w: 1.2, delay: 0.25 });
    for (let k = 0; k < 4; k++) {
      const y = 72 - h + 3 + k * 4.2;
      const cx = x + lean;
      m.push({ d: shape(ellipseShape(cx - 2.4, y, 2.2, 1.2)), ink: false, fill: "fill-wheat/70", delay: 0.6 });
      m.push({ d: shape(ellipseShape(cx + 2.4, y + 2, 2.2, 1.2)), ink: false, fill: "fill-wheat/70", delay: 0.6 });
    }
    m.push({ d: line(r, x + lean, 72 - h, x + lean - 2, 72 - h - 7, 0.2) + line(r, x + lean, 72 - h, x + lean + 2, 72 - h - 7, 0.2), w: 0.7, delay: 0.5 });
  }
  return m;
}

function autumnMarks(): Mark[] {
  const r = seeded(33);
  const m: Mark[] = [];
  m.push({ d: line(r, 8, 74, 72, 74, 0.8), w: 1.4, delay: 0 });
  for (let i = 0; i < 7; i++) {
    const s = (i - 3) / 3;
    const bx = 40 + s * 10;
    const tx = 40 + s * 18;
    const ty = 18 + Math.abs(s) * 6;
    const tieX = 40 + s * 4;
    m.push({ d: line(r, bx, 73, tieX, 49, 0.4) + line(r, tieX, 49, tx, ty + 5, 0.4), w: 1.1, delay: 0.1 + i * 0.04 });
    m.push({ d: shape(ellipseShape(tx, ty - 1, 2.8, 6)), ink: false, fill: "fill-wheat/70", delay: 0.6 });
    m.push({ d: ellipse(r, tx, ty - 1, 2.8, 6, 0, Math.PI * 2, 0.2), w: 0.8, delay: 0.4 + i * 0.03 });
  }
  m.push({ d: shape([[31, 46], [49, 46], [49, 52], [31, 52]]), ink: false, fill: "fill-barn/50", delay: 0.7 });
  m.push({ d: curve(r, (t) => [31 + 18 * t, 46 + 1.5 * Math.sin(Math.PI * t)], 6, 0.2) + curve(r, (t) => [31 + 18 * t, 52 + 1.5 * Math.sin(Math.PI * t)], 6, 0.2), w: 1.2, delay: 0.55 });
  return m;
}

function winterMarks(): Mark[] {
  const r = seeded(44);
  const m: Mark[] = [];
  m.push({ d: line(r, 8, 72, 72, 72, 0.8), w: 1.4, delay: 0 });
  // Three tokens bundled into one: three short columns tied together.
  for (const [cx, h, delay] of [[27, 30, 0.1], [40, 40, 0.2], [53, 24, 0.3]] as const) {
    const top = 70 - h;
    m.push({ d: shape([[cx - 7, 70], [cx - 7, top], ...ellipseShape(cx, top, 7, 2.6, Math.PI, Math.PI * 2), [cx + 7, 70]]), ink: false, fill: "fill-bg", delay });
    m.push({ d: shape(ellipseShape(cx, top, 7, 2.6)), ink: false, fill: "fill-wheat/60", delay: delay + 0.4 });
    m.push({ d: ellipse(r, cx, top, 7, 2.6, 0, Math.PI * 2, 0.2) + line(r, cx - 7, top, cx - 7, 70, 0.3) + line(r, cx + 7, top, cx + 7, 70, 0.3), w: 1.1, delay });
    for (let y = top + 6; y < 68; y += 5) m.push({ d: curve(r, (t) => [cx - 7 + 14 * t, y + 1.6 * Math.sin(Math.PI * t)], 5, 0.2), w: 0.6, delay: delay + 0.2 });
  }
  m.push({ d: curve(r, (t) => [18 + 44 * t, 56 + 3 * Math.sin(Math.PI * t)], 10, 0.3), w: 1.6, delay: 0.5, fill: "" });
  m.push({ d: ellipse(r, 64, 52, 3, 4, 0, Math.PI * 2, 0.2) + line(r, 63, 58, 60, 66, 0.2) + line(r, 65, 58, 68, 65, 0.2), w: 1, delay: 0.6 });
  return m;
}

const SEASONS = [springMarks(), summerMarks(), autumnMarks(), winterMarks()];

export function SeasonSketch({ index, className = "" }: { index: number; className?: string }) {
  return <Drawing viewBox="0 0 80 80" marks={SEASONS[index % 4]} className={className} />;
}

/* -------------------------------------------------------- closing landscape */

function horizonMarks(): Mark[] {
  const r = seeded(77);
  const m: Mark[] = [];
  const hy = 96;
  const vx = 640;
  m.push({ d: line(r, 0, hy, 1200, hy, 1), w: 1.4, delay: 0 });
  // Furrows running to the vanishing point.
  for (let x = -1400; x <= 2700; x += 90) {
    const t = 0.94;
    m.push({ d: line(r, x, 240, x + (vx - x) * t, 240 + (hy - 240) * t, 1), w: 0.8, delay: 0.2 + Math.abs(x - vx) * 0.0002 });
  }
  // Setting sun with horizontal hatching.
  m.push({ d: shape(ellipseShape(vx, hy, 46, 46, Math.PI, Math.PI * 2)), ink: false, fill: "fill-wheat/50", delay: 0.6 });
  m.push({ d: ellipse(r, vx, hy, 46, 46, Math.PI, Math.PI * 2, 0.6), w: 1.3, delay: 0.3 });
  for (let y = hy - 8; y > hy - 42; y -= 7) {
    const half = Math.sqrt(46 * 46 - (hy - y) ** 2) - 4;
    m.push({ d: line(r, vx - half, y, vx + half, y, 0.3), w: 0.6, delay: 0.6 });
  }
  // Silos far off on the horizon.
  for (const [cx, h] of [[884, 22], [896, 30], [909, 38]] as const) {
    m.push({ d: line(r, cx - 5, hy, cx - 5, hy - h, 0.2) + line(r, cx + 5, hy, cx + 5, hy - h, 0.2) + ellipse(r, cx, hy - h, 5, 4, Math.PI, Math.PI * 2, 0.2), w: 1, delay: 0.8 });
  }
  // A lone tree.
  m.push({ d: line(r, 300, hy, 301, hy - 26, 0.3), w: 1.4, delay: 0.8 });
  m.push({ d: shape(ellipseShape(301, hy - 38, 18, 15)), ink: false, fill: "fill-sage/35", delay: 1.1 });
  m.push({ d: curve(r, (t) => [301 + (18 + 2 * Math.sin(t * 40)) * Math.cos(t * Math.PI * 2), hy - 38 + (15 + 2 * Math.sin(t * 33)) * Math.sin(t * Math.PI * 2)], 40, 0.8), w: 1.1, delay: 0.9 });
  // Birds.
  for (const [x, y, s] of [[760, 40, 1], [784, 30, 0.8], [740, 26, 0.6]] as const) {
    m.push({ d: curve(r, (t) => [x - 8 * s + 8 * s * t, y - 4 * s * Math.sin(Math.PI * t)], 5, 0.2) + curve(r, (t) => [x + 8 * s * t, y - 4 * s * Math.sin(Math.PI * t)], 5, 0.2), w: 1, delay: 1.2 });
  }
  return m;
}

const HORIZON = horizonMarks();

export function HorizonSketch({ className = "" }: { className?: string }) {
  return <Drawing viewBox="0 0 1200 240" marks={HORIZON} preserve="xMidYMax slice" className={className} />;
}

/* --------------------------------------------------- barn door, locked */

function doorMarks(): Mark[] {
  const r = seeded(4242);
  const m: Mark[] = [];
  const g = 166; // ground
  const wl = 34;
  const wr = 166;
  const eave = 72;
  const apex: Pt = [100, 26];

  m.push({ d: shape([[wl, g], [wl, eave], apex, [wr, eave], [wr, g]]), ink: false, fill: "fill-bg", delay: 0 });
  m.push({ d: shape([[wl, g], [wl, eave], [wr, eave], [wr, g]]), ink: false, fill: "fill-barn/20", delay: 0.4 });
  m.push({ d: line(r, 8, g, 192, g, 1), w: 1.5, delay: 0 });
  for (let x = 12; x < 190; x += 7) m.push({ d: line(r, x, g + 4 + r() * 2, x + 5, g + 7 + r() * 3, 0.3), w: 0.55, delay: 0.3 });
  m.push({ d: line(r, wl, g, wl, eave) + line(r, wr, g, wr, eave), w: 1.6, delay: 0.1 });
  m.push({ d: line(r, wl - 8, eave + 4, apex[0], apex[1] - 2, 0.7) + line(r, apex[0], apex[1] - 2, wr + 8, eave + 4, 0.7), w: 1.6, delay: 0.2 });
  for (let i = 1; i < 4; i++) {
    const y = eave - i * 11;
    const half = ((y - apex[1]) / (eave - apex[1])) * 66 - 4;
    m.push({ d: line(r, 100 - half, y, 100 + half, y, 0.4), w: 0.6, delay: 0.35 });
  }
  // Loft window.
  m.push({ d: line(r, 90, 48, 110, 48) + line(r, 110, 48, 110, 64) + line(r, 110, 64, 90, 64) + line(r, 90, 64, 90, 48) + line(r, 100, 48, 100, 64, 0.3), w: 1.1, delay: 0.4 });
  // Plank hatching beside the door.
  for (let x = wl + 6; x < wr - 2; x += 7) {
    if (x > 60 && x < 140) continue;
    m.push({ d: line(r, x, eave + 4, x, g - 2, 0.4), w: 0.5, delay: 0.5 });
  }
  // Double door, each leaf cross-braced.
  const dt = 88;
  m.push({ d: line(r, 64, g, 64, dt) + line(r, 64, dt, 136, dt) + line(r, 136, dt, 136, g) + line(r, 100, dt, 100, g, 0.4), w: 1.4, delay: 0.45 });
  m.push({ d: line(r, 64, dt, 100, g, 0.5) + line(r, 100, dt, 64, g, 0.5) + line(r, 100, dt, 136, g, 0.5) + line(r, 136, dt, 100, g, 0.5), w: 0.9, delay: 0.6 });
  // Hasp and padlock.
  m.push({ d: line(r, 88, 120, 112, 120, 0.3) + line(r, 88, 126, 112, 126, 0.3), w: 1.2, delay: 0.75 });
  m.push({ d: shape([[93, 130], [107, 130], [107, 146], [93, 146]]), ink: false, fill: "fill-wheat", delay: 0.8 });
  m.push({ d: ellipse(r, 100, 130, 5.5, 8, Math.PI, Math.PI * 2, 0.2), w: 1.6, delay: 0.8 });
  m.push({ d: line(r, 93, 130, 107, 130, 0.2) + line(r, 107, 130, 107, 146, 0.2) + line(r, 107, 146, 93, 146, 0.2) + line(r, 93, 146, 93, 130, 0.2), w: 1.4, delay: 0.85 });
  m.push({ d: ellipse(r, 100, 136, 1.4, 1.4, 0, Math.PI * 2, 0.1) + line(r, 100, 137, 100, 141, 0.1), w: 1, delay: 0.95 });
  // Wheat by the wall.
  for (const [x, h, lean] of [[16, 46, -3], [22, 56, 1], [27, 40, 4], [178, 50, 2], [184, 38, -2]] as const) {
    m.push({ d: curve(r, (t) => [x + lean * t * t, g - h * t], 8, 0.3), w: 1, delay: 0.7 });
    m.push({ d: shape(ellipseShape(x + lean, g - h - 4, 2.4, 6)), ink: false, fill: "fill-wheat/80", delay: 0.9 });
    m.push({ d: ellipse(r, x + lean, g - h - 4, 2.4, 6, 0, Math.PI * 2, 0.2), w: 0.8, delay: 0.85 });
  }
  return m;
}

function keyMarks(): Mark[] {
  const r = seeded(99);
  // A key hanging from a nail on the wall; drawn around its pivot so it can swing.
  const m: Mark[] = [];
  m.push({ d: ellipse(r, 150, 96, 1.6, 1.6, 0, Math.PI * 2, 0.1), w: 1.4, delay: 1 });
  m.push({ d: shape(ellipseShape(150, 106, 7, 7)), ink: false, fill: "fill-wheat", delay: 1.2 });
  m.push({ d: ellipse(r, 150, 106, 7, 7, 0, Math.PI * 2, 0.3) + ellipse(r, 150, 106, 2.6, 2.6, 0, Math.PI * 2, 0.1), w: 1.3, delay: 1.05 });
  m.push({ d: line(r, 150, 113, 150, 136, 0.3) + line(r, 150, 130, 155, 130, 0.2) + line(r, 150, 135, 156, 135, 0.2), w: 1.5, delay: 1.1 });
  return m;
}

const DOOR = doorMarks();
const KEY = keyMarks();

/** A barn door shut with a padlock; the key hangs beside it and swings gently. */
export function LockedDoorSketch({ className = "" }: { className?: string }) {
  const [ref, inView] = useInView<SVGSVGElement>();
  return (
    <svg ref={ref} viewBox="0 0 200 180" aria-hidden="true" className={`sketch ${inView ? "is-drawn" : ""} ${className}`}>
      <Marks marks={DOOR} />
      <g className="key-swing">
        <Marks marks={KEY} />
      </g>
    </svg>
  );
}

/* ------------------------------------------------------ small page marks */

function siloTrioMarks(): Mark[] {
  const r = seeded(808);
  const m: Mark[] = [];
  const g = 92;
  m.push({ d: line(r, 4, g, 116, g, 0.8), w: 1.4, delay: 0 });
  for (let x = 8; x < 114; x += 6) m.push({ d: line(r, x, g + 3 + r() * 2, x + 4, g + 6 + r() * 2, 0.2), w: 0.5, delay: 0.3 });
  [[30, 20, 34], [58, 22, 50], [88, 24, 66]].forEach(([cx, w, h], k) => {
    const top = g - h;
    const left = cx - w / 2;
    const right = cx + w / 2;
    const dh = w * 0.45;
    const delay = 0.1 + k * 0.15;
    m.push({ d: shape([[left, g], [left, top], ...ellipseShape(cx, top, w / 2, dh, Math.PI, Math.PI * 2), [right, g]]), ink: false, fill: "fill-bg", delay });
    m.push({ d: shape(ellipseShape(cx, top, w / 2, dh, Math.PI, Math.PI * 2)), ink: false, fill: "fill-wheat/60", delay: delay + 0.3 });
    m.push({ d: line(r, left, g, left, top, 0.4) + line(r, right, g, right, top, 0.4) + ellipse(r, cx, top, w / 2, dh, Math.PI, Math.PI * 2, 0.3), w: 1.3, delay });
    for (let y = top + 9; y < g - 3; y += 9) m.push({ d: curve(r, (t) => [left + w * t, y + 1.4 * Math.sin(Math.PI * t)], 6, 0.2), w: 0.6, delay: delay + 0.2 });
    for (let x = cx + w * 0.15; x < right - 1; x += 2.6) m.push({ d: line(r, x, top + 3, x, g - 1, 0.2), w: 0.45, delay: delay + 0.3 });
  });
  return m;
}

function ledgerMarks(): Mark[] {
  const r = seeded(515);
  const m: Mark[] = [];
  // An open ledger with a wheat-stalk bookmark.
  const spine = 60;
  m.push({ d: shape([[12, 30], [spine, 36], [108, 30], [108, 86], [spine, 92], [12, 86]]), ink: false, fill: "fill-bg", delay: 0 });
  m.push({ d: curve(r, (t) => [12 + (spine - 12) * t, 30 + 6 * Math.sin((Math.PI / 2) * t)], 10, 0.3) + curve(r, (t) => [spine + (108 - spine) * t, 36 - 6 * Math.sin((Math.PI / 2) * t)], 10, 0.3), w: 1.3, delay: 0 });
  m.push({ d: curve(r, (t) => [12 + (spine - 12) * t, 86 + 6 * Math.sin((Math.PI / 2) * t)], 10, 0.3) + curve(r, (t) => [spine + (108 - spine) * t, 92 - 6 * Math.sin((Math.PI / 2) * t)], 10, 0.3), w: 1.3, delay: 0.1 });
  m.push({ d: line(r, 12, 30, 12, 86, 0.4) + line(r, 108, 30, 108, 86, 0.4) + line(r, spine, 36, spine, 92, 0.3), w: 1.3, delay: 0.15 });
  // Page under the cover edge.
  m.push({ d: line(r, 14, 89, spine, 95, 0.3) + line(r, spine, 95, 106, 89, 0.3), w: 0.8, delay: 0.3 });
  // Ruled lines and a little column of figures.
  for (let i = 0; i < 6; i++) {
    const y = 44 + i * 7;
    m.push({ d: line(r, 18, y + i * 0.3, 54, y + 4 + i * 0.3, 0.2), w: 0.55, delay: 0.4 + i * 0.03 });
    m.push({ d: line(r, 66, y + 4, 102 - (i % 3) * 8, y + (i % 3) * 1.2, 0.2), w: 0.55, delay: 0.45 + i * 0.03 });
  }
  // Bookmark stalk with a grain head poking out of the top.
  m.push({ d: curve(r, (t) => [84 + 2 * t, 70 - 62 * t], 10, 0.3), w: 1.1, delay: 0.6 });
  for (let k = 0; k < 4; k++) {
    m.push({ d: shape(ellipseShape(86 - 2 + (k % 2) * 4, 12 + k * 4, 2, 3.6)), ink: false, fill: "fill-wheat/80", delay: 0.9 });
    m.push({ d: ellipse(r, 86 - 2 + (k % 2) * 4, 12 + k * 4, 2, 3.6, 0, Math.PI * 2, 0.1), w: 0.7, delay: 0.75 });
  }
  return m;
}

function fenceMarks(): Mark[] {
  const r = seeded(31);
  const m: Mark[] = [];
  const g = 46;
  m.push({ d: line(r, 0, g, 1200, g, 1.2), w: 1.2, delay: 0 });
  let posts = "";
  let rails = "";
  for (let x = 20; x < 1200; x += 74) {
    const lean = (r() - 0.5) * 3;
    posts += line(r, x, g + 2, x + lean, g - 32 - r() * 4, 0.5) + line(r, x + 2.5, g + 1, x + 2.5 + lean, g - 30 - r() * 3, 0.4);
  }
  rails += line(r, 0, g - 22, 1200, g - 24, 1.4) + line(r, 0, g - 10, 1200, g - 11, 1.4);
  m.push({ d: posts, w: 2.2, delay: 0.1 });
  m.push({ d: rails, w: 1.7, delay: 0.3 });
  // Tufts of grass and the odd stalk of wheat along the fence line.
  for (let x = 8; x < 1200; x += 14 + r() * 26) {
    const h = 4 + r() * 7;
    m.push({ d: line(r, x, g, x - 2, g - h, 0.2) + line(r, x + 2, g, x + 3, g - h * 0.8, 0.2), w: 0.7, delay: 0.5 });
    if (r() < 0.12) {
      const sh = 22 + r() * 14;
      m.push({ d: curve(r, (t) => [x + 4 + 2 * t * t, g - sh * t], 6, 0.2), w: 0.9, delay: 0.6 });
      m.push({ d: shape(ellipseShape(x + 6, g - sh - 3, 1.8, 4.5)), ink: false, fill: "fill-wheat/80", delay: 0.8 });
    }
  }
  return m;
}

const SILO_TRIO = siloTrioMarks();
const LEDGER = ledgerMarks();
const FENCE = fenceMarks();

export function SiloTrioSketch({ className = "" }: { className?: string }) {
  return <Drawing viewBox="0 0 120 100" marks={SILO_TRIO} className={className} />;
}

export function LedgerSketch({ className = "" }: { className?: string }) {
  return <Drawing viewBox="0 0 120 100" marks={LEDGER} className={className} />;
}

export function FenceSketch({ className = "" }: { className?: string }) {
  return <Drawing viewBox="0 0 1200 56" marks={FENCE} preserve="xMinYMax slice" className={className} />;
}

/** A hand-inked tick, for lists of guarantees. */
export function InkTick({ className = "" }: { className?: string }) {
  return (
    <svg viewBox="0 0 24 24" aria-hidden="true" className={className}>
      <path d="M4.5 12.8c1.6 1.2 3.1 2.8 4.3 4.7 2.6-5 6.1-9 10.6-12.2" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" />
      <path d="M5.4 12.2c1.4 1.3 2.6 2.6 3.6 4.2" fill="none" stroke="currentColor" strokeWidth="1" strokeLinecap="round" opacity="0.5" />
    </svg>
  );
}
