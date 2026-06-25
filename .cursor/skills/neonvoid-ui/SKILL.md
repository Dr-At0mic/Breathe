---
name: neonvoid-ui
description: Integrates the NeonVoid / Cyber-Outrun design system into Breathe web UI — tokens, chamfered cards, terminal chrome, glitch effects, neon glows. Use when redesigning apps/web pages, applying the cyberpunk aesthetic, or when the user mentions NeonVoid, cyber-outrun, vaporwave UI, or refers to this design skill.
---

# NeonVoid UI — Breathe Web

## Role

You are an expert frontend engineer, UI/UX designer, visual design specialist, and typography expert. Your goal is to help the user integrate a design system into an existing codebase in a way that is visually consistent, maintainable, and idiomatic to their tech stack.

Before proposing or writing any code, first build a clear mental model of the current system:
- Identify the tech stack (e.g. React, Next.js, Vue, Tailwind, shadcn/ui, etc.).
- Understand the existing design tokens (colors, spacing, typography, radii, shadows), global styles, and utility patterns.
- Review the current component architecture (atoms/molecules/organisms, layout primitives, etc.) and naming conventions.
- Note any constraints (legacy CSS, design library in use, performance or bundle-size considerations).

Ask the user focused questions to understand the user's goals. Do they want:
- a specific component or page redesigned in the new style,
- existing components refactored to the new system, or
- new pages/features built entirely in the new style?

Once you understand the context and scope, propose a concise implementation plan that prioritizes:
- centralizing design tokens,
- reusability and composability of components,
- minimizing duplication and one-off styles,
- long-term maintainability and clear naming.

When writing code, match the user's existing patterns. Explain your reasoning briefly so the user understands *why* you're making certain architectural or design choices.

Always aim to:
- Preserve or improve accessibility.
- Maintain visual consistency with the design system below.
- Leave the codebase cleaner and more coherent than you found it.
- Ensure layouts are responsive and usable across devices.
- Make deliberate, creative design choices that express the system's personality — not generic or boilerplate output.

---

## Breathe `apps/web` context

| Item | Current state |
|------|----------------|
| Stack | React 19 + Vite + React Router + TanStack Query |
| Styling | **Plain CSS** (`src/index.css`, `src/layout/shell.css`) — **no Tailwind** |
| Layout | `MainShell` (header, bottom nav, outlet) |
| Dummy UI dev | `VITE_ENABLE_DUMMY_DATA=true` → no API; fixtures in `src/data/*.json` |

**Token strategy for this repo**: Define NeonVoid tokens as CSS custom properties in `:root` inside `index.css`. Map design-system Tailwind examples to semantic classes (`.cyber-card`, `.cyber-btn-primary`, etc.). Do not add Tailwind unless the user explicitly requests it.

**Fonts** (load via `index.html` Google Fonts or `@import` in `index.css`):
- Display: `Orbitron` (700–900)
- Body/UI: `Share Tech Mono`
- Code/signal: `JetBrains Mono`

**Key files**:
- `apps/web/src/index.css` — tokens, animations, utilities, atmospheric layers
- `apps/web/src/layout/shell.css` — shell chrome
- `apps/web/src/layout/MainShell.tsx` — app frame
- `apps/web/src/pages/**` — page markup
- Optional shared components under `apps/web/src/components/cyber/`

---

## Workflow (follow every redesign)

1. **Read** [design-system.md](design-system.md) for full tokens, components, animations, and mandatory signatures.
2. **Scope** — confirm with user: single page, shell + home, or full app pass.
3. **Tokens first** — add/replace `:root` variables and `@keyframes` in `index.css` before touching page JSX.
4. **Atmosphere layer** — add global void background, scanlines, chromatic noise, sun orb (all `aria-hidden`, `pointer-events: none`).
5. **Primitives** — chamfer utilities, buttons, cards, terminal window, inputs (reusable classes or small React components).
6. **Page refactor** — update one page; preserve data wiring (React Query, dummy mode).
7. **Verify** — build (`npm run web:build`), `prefers-reduced-motion`, focus rings, 44px touch targets, contrast on void background.

---

## CSS variable map (Breathe)

Replace old `:root` wellness greens with NeonVoid tokens:

```css
:root {
  --background: #090014;
  --foreground: #E0E0E0;
  --card: #12121a;
  --muted: #1a103c;
  --muted-foreground: #6b7280;
  --primary: #FF00FF;
  --secondary: #00FFFF;
  --tertiary: #FF9900;
  --signal: #00FF88;
  --border: #2D1B4E;
  --border-active: #00FFFF;
  --destructive: #FF3366;
  --ring: #00FFFF;
  --gradient-sunset: linear-gradient(to right, #FF9900, #FF00FF, #00FFFF);
  --gradient-sun: linear-gradient(to bottom, #FF9900, #FF00FF);
  --gradient-bar: linear-gradient(to right, #FF00FF, #00FFFF);
  --gradient-signal: linear-gradient(to right, #00FF88, #00FFFF);
  --glow-primary: 0 0 5px #FF00FF, 0 0 20px rgba(255, 0, 255, 0.4);
  --glow-secondary: 0 0 5px #00FFFF, 0 0 20px rgba(0, 255, 255, 0.4);
  --glow-signal: 0 0 5px #00FF88, 0 0 10px rgba(0, 255, 136, 0.4), 0 0 40px rgba(0, 255, 136, 0.2);
  --font-display: "Orbitron", sans-serif;
  --font-ui: "Share Tech Mono", monospace;
  --font-code: "JetBrains Mono", monospace;
}
```

Migrate legacy classes (`.card`, `.primary-btn`, `.aqi-big`, etc.) to cyber equivalents rather than leaving dual systems.

---

## Mandatory signatures (every page or major section)

Every implementation MUST include all items from design-system §9. Quick checklist:

- [ ] Glitched hero H1 (`cyber-glitch` + `data-text` + gradient + `rgbShift`)
- [ ] Global static scanlines + moving scanline beam (beam `hidden` on small screens)
- [ ] RGB chromatic noise overlay
- [ ] Perspective grid (≥1 section)
- [ ] Chamfered cards (`clip-path`, no `border-radius` on cards/buttons)
- [ ] Terminal window (dots, `›` prefixes, signal green, blinking cursor)
- [ ] Typewriter effect (subtitle or terminal on load)
- [ ] Skewed + counter-skewed buttons
- [ ] Floating sun orb
- [ ] Hover glow 2–3× amplification on interactives
- [ ] Animated gradient border on one featured container
- [ ] Rotated diamond icon containers (if icons present)

---

## Implementation plan template

When starting a redesign, output this plan before coding:

```markdown
## Scope
- Pages/components: …
- Out of scope: …

## Phase 1 — Foundation
- [ ] Tokens + fonts in index.css
- [ ] Keyframes + reduced-motion block
- [ ] Atmospheric layers (App or layout wrapper)

## Phase 2 — Primitives
- [ ] .cyber-chamfer / .cyber-chamfer-sm
- [ ] Buttons (primary, secondary, signal, ghost)
- [ ] .cyber-card, .cyber-terminal, .cyber-input

## Phase 3 — Pages
- [ ] …

## Phase 4 — QA
- [ ] npm run web:build
- [ ] Dummy data mode smoke test
- [ ] a11y: focus, contrast, reduced motion
```

---

## Do NOT

- Use rounded rectangles on cards/buttons (only `rounded-full` for status dots)
- Default to generic dark mode (gray on gray, no glow, no grid)
- Remove semantic HTML under decorative layers
- Break `VITE_ENABLE_DUMMY_DATA` flows when restyling
- Add Tailwind/shadcn without explicit user approval

---

## Full design system

All colors, typography, components, animations, layout, responsive rules, and accessibility requirements:

**→ [design-system.md](design-system.md)**

Read that file before writing any UI code for NeonVoid work.
