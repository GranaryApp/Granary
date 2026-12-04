"use client";

import { useEffect, useRef } from "react";

/**
 * A strip of wheat drawn stalk by stalk on a canvas. A slow wind runs through it, gusts roll across from
 * left to right, and the stalks lean away from the pointer. Stalks are ink lines in the page's text colour;
 * the grain heads are wheat gold. Paused off screen and in background tabs; one still frame when the
 * visitor prefers reduced motion.
 */

type Stalk = {
  x: number;
  length: number;
  depth: number; // 0 = far back, 1 = front
  phase: number;
  lean: number;
  grains: number;
  leaf: number; // 0 = no leaf, otherwise side and size
  bend: number;
};

const FPS = 30;

function seeded(seed: number) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

export function WheatField({ className = "" }: { className?: string }) {
  const canvasRef = useRef<HTMLCanvasElement>(null);

  useEffect(() => {
    const canvas = canvasRef.current;
    const ctx = canvas?.getContext("2d");
    if (!canvas || !ctx) return;

    const reduceMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    let width = 0;
    let height = 0;
    let stalks: Stalk[] = [];
    let ink = "42 29 22";
    let gold = "#C9982F";
    let frame = 0;
    let last = 0;
    let visible = true;
    const start = performance.now();
    const pointer = { x: -9999, active: 0 };

    const readColors = () => {
      const styles = getComputedStyle(document.documentElement);
      ink = styles.getPropertyValue("--fg").trim() || ink;
      gold = document.documentElement.classList.contains("dark") ? "#E8C872" : "#C9982F";
    };

    const build = () => {
      const rand = seeded(1871);
      const list: Stalk[] = [];
      const spacing = width < 640 ? 7 : 6;
      const count = Math.ceil(width / spacing) + 6;
      for (let i = 0; i < count; i++) {
        const depth = rand();
        list.push({
          x: (i - 3) * spacing + (rand() - 0.5) * spacing * 1.6,
          length: height * (0.42 + depth * 0.5 + rand() * 0.12),
          depth,
          phase: rand() * Math.PI * 2,
          lean: (rand() - 0.5) * 0.16,
          grains: 5 + Math.floor(rand() * 3),
          leaf: rand() < 0.35 ? (rand() < 0.5 ? -1 : 1) * (0.6 + rand() * 0.6) : 0,
          bend: 0,
        });
      }
      // Paint back to front.
      list.sort((a, b) => a.depth - b.depth);
      stalks = list;
    };

    const resize = () => {
      const dpr = Math.min(window.devicePixelRatio || 1, 2);
      const rect = canvas.getBoundingClientRect();
      width = rect.width;
      height = rect.height;
      canvas.width = Math.round(width * dpr);
      canvas.height = Math.round(height * dpr);
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      readColors();
      build();
    };

    const wind = (x: number, t: number, s: Stalk) => {
      const slow = 0.11 * Math.sin(x * 0.0055 + t * 0.8) + 0.05 * Math.sin(x * 0.019 - t * 1.7 + s.phase);
      const span = width + 900;
      const gustX = ((t * 150) % span) - 450;
      const gust = 0.3 * Math.exp(-(((x - gustX) / 200) ** 2));
      const flutter = 0.025 * Math.sin(t * 3.1 + s.phase);
      let push = 0;
      if (pointer.active > 0.01) {
        const d = x - pointer.x;
        push = pointer.active * 0.75 * Math.sign(d) * Math.exp(-((d / 80) ** 2));
      }
      return 0.06 + s.lean + slow + gust + flutter + push;
    };

    const draw = (now: number, settle = false) => {
      const t = (now - start) / 1000;
      ctx.clearRect(0, 0, width, height);
      ctx.lineCap = "round";

      for (const s of stalks) {
        const target = wind(s.x, t, s) * (0.55 + s.depth * 0.45);
        s.bend = settle ? target : s.bend + (target - s.bend) * 0.14;

        const baseX = s.x;
        const baseY = height + 4;
        const tipX = baseX + Math.sin(s.bend) * s.length;
        const tipY = baseY - Math.cos(s.bend) * s.length;
        const cpX = baseX + Math.sin(s.bend) * s.length * 0.22;
        const cpY = baseY - s.length * 0.58;

        const alpha = 0.16 + s.depth * 0.6;
        ctx.strokeStyle = `rgb(${ink} / ${alpha.toFixed(3)})`;
        ctx.lineWidth = 0.6 + s.depth * 0.9;
        ctx.beginPath();
        ctx.moveTo(baseX, baseY);
        ctx.quadraticCurveTo(cpX, cpY, tipX, tipY);
        ctx.stroke();

        // A single blade leaf on some stalks.
        if (s.leaf !== 0 && s.depth > 0.35) {
          const ly = baseY - s.length * 0.32;
          const lx = baseX + Math.sin(s.bend) * s.length * 0.08;
          const reach = 12 * s.leaf * (0.6 + s.depth);
          const rise = Math.abs(reach) * 1.9;
          ctx.beginPath();
          ctx.moveTo(lx, ly);
          ctx.quadraticCurveTo(lx + reach * 0.2 + s.bend * 6, ly - rise * 0.7, lx + reach + s.bend * 18, ly - rise);
          ctx.stroke();
        }

        // Grain head along the top of the stalk.
        const ux = tipX - cpX;
        const uy = tipY - cpY;
        const ul = Math.hypot(ux, uy) || 1;
        const dx = ux / ul;
        const dy = uy / ul;
        const angle = Math.atan2(dy, dx);
        const size = 2.2 + s.depth * 2.6;
        const headAlpha = 0.25 + s.depth * 0.7;
        ctx.fillStyle = s.depth > 0.5 ? gold : `rgb(${ink} / ${(headAlpha * 0.5).toFixed(3)})`;
        ctx.globalAlpha = s.depth > 0.5 ? headAlpha : 1;
        for (let k = 0; k < s.grains; k++) {
          const side = k % 2 === 0 ? 1 : -1;
          const gx = tipX - dx * k * size * 1.05 - dy * side * size * 0.42;
          const gy = tipY - dy * k * size * 1.05 + dx * side * size * 0.42;
          ctx.beginPath();
          ctx.ellipse(gx, gy, size * 0.62, size * 0.3, angle + side * 0.45, 0, Math.PI * 2);
          ctx.fill();
        }
        ctx.globalAlpha = 1;

        // Awns on the nearer stalks.
        if (s.depth > 0.6) {
          ctx.strokeStyle = `rgb(${ink} / ${(alpha * 0.55).toFixed(3)})`;
          ctx.lineWidth = 0.5;
          ctx.beginPath();
          for (let k = 0; k < 3; k++) {
            const spread = (k - 1) * 0.28;
            const ax = Math.cos(angle + spread);
            const ay = Math.sin(angle + spread);
            ctx.moveTo(tipX - dx * k * size, tipY - dy * k * size);
            ctx.lineTo(tipX - dx * k * size + ax * size * 4, tipY - dy * k * size + ay * size * 4);
          }
          ctx.stroke();
        }
      }
    };

    const loop = (now: number) => {
      frame = requestAnimationFrame(loop);
      if (!visible || document.hidden || now - last < 1000 / FPS) return;
      last = now;
      pointer.active *= 0.985;
      draw(now);
    };

    const onPointer = (event: PointerEvent) => {
      const rect = canvas.getBoundingClientRect();
      const inside = event.clientY > rect.top - 80 && event.clientY < rect.bottom;
      pointer.x = event.clientX - rect.left;
      pointer.active = inside ? 1 : pointer.active;
    };

    resize();
    draw(start + 2000, true);

    const resizeObserver = new ResizeObserver(() => {
      resize();
      draw(performance.now(), true);
    });
    resizeObserver.observe(canvas);

    const themeObserver = new MutationObserver(() => {
      readColors();
      if (reduceMotion) draw(start + 2000, true);
    });
    themeObserver.observe(document.documentElement, { attributes: true, attributeFilter: ["class"] });

    if (reduceMotion) {
      return () => {
        resizeObserver.disconnect();
        themeObserver.disconnect();
      };
    }

    const intersection = new IntersectionObserver(([entry]) => {
      visible = entry.isIntersecting;
    });
    intersection.observe(canvas);
    window.addEventListener("pointermove", onPointer, { passive: true });
    frame = requestAnimationFrame(loop);

    return () => {
      cancelAnimationFrame(frame);
      resizeObserver.disconnect();
      themeObserver.disconnect();
      intersection.disconnect();
      window.removeEventListener("pointermove", onPointer);
    };
  }, []);

  return <canvas ref={canvasRef} aria-hidden="true" className={`block ${className}`} />;
}
