"use client";

import { useEffect, useRef } from "react";

/**
 * Wind over the fields, behind every page. Gusts are drawn as pen strokes in the manner of old engraved
 * weather maps: a long wavering line that sometimes curls into a loop, with a fading tail. The wind carries
 * loose wheat grains and bits of chaff across the page. Cards and panels sit on top with their own paper
 * colour, so the wind only shows in the open margins.
 *
 * Fixed, pointer-transparent, 30 fps, paused in background tabs, and not drawn at all when the visitor
 * prefers reduced motion.
 */

type Gust = {
  points: Float32Array; // x0, y0, x1, y1, ...
  count: number;
  head: number; // index into points, as a float
  speed: number; // points per second
  trail: number; // points
  width: number;
  alpha: number;
  echo: boolean; // draw a faint second stroke beside it
};

type Chaff = {
  x: number;
  y: number;
  speed: number;
  phase: number;
  size: number;
  rot: number;
  spin: number;
  kind: "grain" | "husk";
};

const FPS = 30;
const STEP = 6; // px between path points

function makeGust(width: number, height: number): Gust {
  const pts: number[] = [];
  const y0 = height * (0.06 + Math.random() * 0.88);
  const amp = 6 + Math.random() * 18;
  const wave = (Math.PI * 2) / (320 + Math.random() * 360);
  const phase = Math.random() * Math.PI * 2;
  const slope = (Math.random() - 0.5) * 0.06;
  const hasLoop = Math.random() < 0.55;
  const loopX = width * (0.15 + Math.random() * 0.7);
  const radius = 10 + Math.random() * 16;
  const start = -360;
  const end = width + 360;

  let looped = false;
  for (let x = start; x <= end; x += STEP) {
    const y = y0 + amp * Math.sin(x * wave + phase) + slope * x;
    if (hasLoop && !looped && x >= loopX) {
      looped = true;
      // Curl up and over, widening a touch so it reads as drawn by hand.
      const steps = Math.ceil((Math.PI * 2 * radius * 1.1) / STEP);
      for (let i = 0; i <= steps; i++) {
        const t = i / steps;
        const theta = Math.PI / 2 - t * Math.PI * 2;
        const r = radius * (0.9 + t * 0.25);
        pts.push(x + r * Math.cos(theta) + t * STEP * 2, y - radius + r * Math.sin(theta) + radius * (1 - 0.9));
      }
      continue;
    }
    pts.push(x, y);
  }

  return {
    points: Float32Array.from(pts),
    count: pts.length / 2,
    head: 0,
    speed: (230 + Math.random() * 170) / STEP,
    trail: Math.round((220 + Math.random() * 260) / STEP),
    width: 1.1 + Math.random() * 0.9,
    alpha: 0.16 + Math.random() * 0.1,
    echo: Math.random() < 0.45,
  };
}

function makeChaff(width: number, height: number, anywhere: boolean): Chaff {
  return {
    x: anywhere ? Math.random() * width : -20 - Math.random() * 200,
    y: Math.random() * height,
    speed: 18 + Math.random() * 34,
    phase: Math.random() * Math.PI * 2,
    size: 2 + Math.random() * 2,
    rot: Math.random() * Math.PI * 2,
    spin: (Math.random() - 0.5) * 2.4,
    kind: Math.random() < 0.7 ? "grain" : "husk",
  };
}

export function WindBackground() {
  const canvasRef = useRef<HTMLCanvasElement>(null);

  useEffect(() => {
    const canvas = canvasRef.current;
    const ctx = canvas?.getContext("2d");
    if (!canvas || !ctx) return;
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;

    let width = 0;
    let height = 0;
    let ink = "42 29 22";
    let gold = "201 152 47";
    let gusts: Gust[] = [];
    let chaff: Chaff[] = [];
    let nextGust = 0;
    let frame = 0;
    let last = 0;

    const readColors = () => {
      ink = getComputedStyle(document.documentElement).getPropertyValue("--fg").trim() || ink;
      gold = document.documentElement.classList.contains("dark") ? "232 200 114" : "201 152 47";
    };

    const resize = () => {
      const dpr = Math.min(window.devicePixelRatio || 1, 2);
      width = window.innerWidth;
      height = window.innerHeight;
      canvas.width = Math.round(width * dpr);
      canvas.height = Math.round(height * dpr);
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      const target = Math.max(8, Math.min(26, Math.round((width * height) / 55000)));
      while (chaff.length < target) chaff.push(makeChaff(width, height, true));
      chaff.length = target;
      gusts = gusts.filter((g) => g.points[g.points.length - 2] > width * 0.5);
    };

    const strokeTrail = (g: Gust, offsetY: number, alphaScale: number) => {
      const head = Math.min(Math.floor(g.head), g.count - 1);
      const tail = Math.max(0, head - g.trail);
      if (head - tail < 2) return;
      // Fade in from the tail: draw the trail in four bands of rising strength.
      const bands = 4;
      const span = (head - tail) / bands;
      for (let b = 0; b < bands; b++) {
        const from = Math.floor(tail + span * b);
        const to = Math.min(head, Math.ceil(tail + span * (b + 1)));
        ctx.strokeStyle = `rgb(${ink} / ${(g.alpha * alphaScale * ((b + 1) / bands)).toFixed(3)})`;
        ctx.lineWidth = g.width * (0.55 + (0.45 * (b + 1)) / bands);
        ctx.beginPath();
        ctx.moveTo(g.points[from * 2], g.points[from * 2 + 1] + offsetY);
        for (let i = from + 1; i <= to; i++) ctx.lineTo(g.points[i * 2], g.points[i * 2 + 1] + offsetY);
        ctx.stroke();
      }
    };

    const step = (now: number) => {
      const dt = last ? Math.min(0.1, (now - last) / 1000) : 1 / FPS;
      const t = now / 1000;

      if (now > nextGust && gusts.length < 5) {
        gusts.push(makeGust(width, height));
        nextGust = now + 1600 + Math.random() * 3200;
      }

      ctx.clearRect(0, 0, width, height);
      ctx.lineCap = "round";
      ctx.lineJoin = "round";

      // Overall wind strength rises while gusts are crossing the page.
      let strength = 1;
      for (const g of gusts) {
        g.head += g.speed * dt;
        const hx = g.points[Math.min(Math.floor(g.head), g.count - 1) * 2];
        if (hx > 0 && hx < width) strength += 0.35;
        strokeTrail(g, 0, 1);
        if (g.echo) strokeTrail(g, 5, 0.45);
      }
      gusts = gusts.filter((g) => g.head - g.trail < g.count);

      for (const c of chaff) {
        c.x += c.speed * strength * dt;
        c.y += Math.sin(t * 1.4 + c.phase) * 14 * dt + Math.sin(t * 0.37 + c.phase) * 4 * dt;
        c.rot += c.spin * strength * dt;
        if (c.x > width + 30) Object.assign(c, makeChaff(width, height, false));

        ctx.save();
        ctx.translate(c.x, c.y);
        ctx.rotate(c.rot);
        if (c.kind === "grain") {
          ctx.fillStyle = `rgb(${gold} / 0.55)`;
          ctx.beginPath();
          ctx.ellipse(0, 0, c.size * 1.5, c.size * 0.7, 0, 0, Math.PI * 2);
          ctx.fill();
          ctx.strokeStyle = `rgb(${ink} / 0.22)`;
          ctx.lineWidth = 0.6;
          ctx.beginPath();
          ctx.moveTo(-c.size * 1.2, 0);
          ctx.lineTo(c.size * 1.2, 0);
          ctx.stroke();
        } else {
          ctx.strokeStyle = `rgb(${ink} / 0.24)`;
          ctx.lineWidth = 0.8;
          ctx.beginPath();
          ctx.moveTo(-c.size * 2.4, 0);
          ctx.quadraticCurveTo(0, -c.size * 1.6, c.size * 2.4, 0);
          ctx.quadraticCurveTo(0, c.size * 0.4, -c.size * 2.4, 0);
          ctx.stroke();
        }
        ctx.restore();
      }
    };

    const loop = (now: number) => {
      frame = requestAnimationFrame(loop);
      if (document.hidden || now - last < 1000 / FPS) return;
      step(now);
      last = now;
    };

    readColors();
    resize();
    // Start with one gust already on its way so the page is not empty at first glance.
    const first = makeGust(width, height);
    first.head = first.count * 0.35;
    gusts.push(first);

    const themeObserver = new MutationObserver(readColors);
    themeObserver.observe(document.documentElement, { attributes: true, attributeFilter: ["class"] });
    window.addEventListener("resize", resize);
    frame = requestAnimationFrame(loop);

    return () => {
      cancelAnimationFrame(frame);
      themeObserver.disconnect();
      window.removeEventListener("resize", resize);
    };
  }, []);

  return <canvas ref={canvasRef} aria-hidden="true" className="pointer-events-none fixed inset-0 -z-10 h-full w-full" />;
}
