import type { Config } from "tailwindcss";

const config: Config = {
  darkMode: ["class"],
  content: ["./src/**/*.{ts,tsx}"],
  theme: {
    extend: {
      colors: {
        // Existing names keep working (bg-wheat, text-barn, ...); the shades are additions.
        wheat: {
          DEFAULT: "#E8C872",
          50: "#FDF8EA",
          100: "#FAEFCF",
          200: "#F4DFA2",
          300: "#EDCF7F",
          400: "#E8C872",
          500: "#D9AE45",
          600: "#B88A2B",
          700: "#8F6A22",
          800: "#664B1A",
          900: "#3F2E11",
        },
        barn: {
          DEFAULT: "#A23E2F",
          400: "#BC5544",
          500: "#A23E2F",
          600: "#873225",
          700: "#6B271D",
        },
        loam: {
          DEFAULT: "#3B2A20",
          700: "#2E2019",
          800: "#231812",
        },
        oat: "#F6EFE1",
        sage: {
          DEFAULT: "#7A9A6B",
          600: "#5F7D52",
        },
        bg: "rgb(var(--bg) / <alpha-value>)",
        fg: "rgb(var(--fg) / <alpha-value>)",
        card: "rgb(var(--card) / <alpha-value>)",
        muted: "rgb(var(--muted) / <alpha-value>)",
        line: "rgb(var(--line) / <alpha-value>)",
      },
      fontFamily: {
        display: ["var(--font-sans)", "system-ui", "sans-serif"],
        sans: ["var(--font-sans)", "system-ui", "sans-serif"],
        mono: ["var(--font-mono)", "ui-monospace", "monospace"],
      },
      boxShadow: {
        // Soft, warm shadows tinted with loam instead of neutral grey.
        granary: "0 1px 2px rgb(59 42 32 / 0.06), 0 10px 30px -14px rgb(59 42 32 / 0.28)",
        "granary-lg": "0 2px 4px rgb(59 42 32 / 0.08), 0 22px 44px -18px rgb(59 42 32 / 0.38)",
        ember: "0 1px 0 rgb(246 239 225 / 0.22) inset, 0 8px 20px -8px rgb(162 62 47 / 0.55)",
      },
      backgroundImage: {
        "harvest-gradient": "linear-gradient(90deg, #E8C872 0%, #D9AE45 45%, #A23E2F 100%)",
        "barn-gradient": "linear-gradient(180deg, #B44A39 0%, #A23E2F 55%, #8B3427 100%)",
      },
      keyframes: {
        sprout: {
          "0%": { transform: "scaleY(0)", opacity: "0" },
          "60%": { transform: "scaleY(1.08)", opacity: "1" },
          "100%": { transform: "scaleY(1)", opacity: "1" },
        },
        "fade-up": {
          "0%": { transform: "translateY(8px)", opacity: "0" },
          "100%": { transform: "translateY(0)", opacity: "1" },
        },
        sway: {
          "0%, 100%": { transform: "rotate(-1.5deg)" },
          "50%": { transform: "rotate(1.5deg)" },
        },
        glean: {
          "0%": { backgroundPosition: "-200% 0" },
          "100%": { backgroundPosition: "200% 0" },
        },
      },
      animation: {
        sprout: "sprout 900ms ease-out both",
        "fade-up": "fade-up 400ms ease-out both",
        sway: "sway 6s ease-in-out infinite",
        glean: "glean 1.6s linear infinite",
      },
    },
  },
  plugins: [],
};

export default config;
