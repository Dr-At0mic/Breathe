# NeonVoid / Cyber-Outrun Design System

## 1. Design Philosophy

**"A synthetic dystopia where the grid never ends and the neon never dies."**

This is the collision of two aesthetics: the dreamy, retro-futurist excess of Vaporwave/Outrun — infinite grids, sunset gradients, warm analog nostalgia — and the cold, dangerous brutalism of Cyberpunk/Glitch — chromatic aberration, hacked terminals, industrial chamfers, corrupted data streams. The result is maximalist dark fantasy. Everything glows, everything could corrupt at any moment, and every interface element feels stolen from a rogue terminal in a neon-drenched megacity that somehow also exists in 1987.

### Core Aesthetic DNA

**Visual Language**: High-contrast maximalism. Dense layers of glows, scanlines, grids, and perspective transforms. Elements feel physical — they emit light, cast colored shadows, pulse with voltage. The background is an absolute void. Everything floating against it must justify its presence with light.

**Emotional Tone**: Simultaneously nostalgic and threatening. Outrun sunset warmth bleeds into the cold menace of cyberpunk infrastructure. Late-night drive through a rain-soaked megacity where the sky is pink and the streets are wireframe.

**Design Pillars**:
1. **The Void** — Background is near-black with a purple undertone. Not just dark: absent. Light matters because the void consumes everything else.
2. **Neon Duality** — Hot magenta (#FF00FF) and electric cyan (#00FFFF) are the twin primaries. Acid green (#00FF88) is the tertiary hacker signal — terminal output, live status, system data.
3. **The Infinite Grid** — Perspective-transformed wireframe grids recede to the horizon in magenta.
4. **Chromatic Corruption** — RGB color splitting (chromatic aberration via pseudo-elements), scanlines, glitch clip-path animations, and signal noise are features, not bugs. The UI is struggling to render. That is the aesthetic.
5. **Chamfered Brutalism** — 45-degree corner cuts via clip-path polygon. No rounded rectangles. Shapes are angular, militaristic, schematic.
6. **Terminal Presence** — At least one major section must feel like a hacked terminal: monospace fonts, `›` prefixes, blinking cursors, window chrome, colored status dots.
7. **Gradient Mania** — Multi-stop gradients for text fills, atmospheric backgrounds, glows, and borders.

### What This Is NOT
- Not rounded, friendly, or approachable
- Not minimal, flat, or muted
- Not corporate or brand-safe
- Not smooth or organic in motion — everything snaps and glitches
- Not any single existing design system — this is a synthesis

---

## 2. Design Token System

### Colors
background:          #090014      // Near-black with purple tint — the void

foreground:          #E0E0E0      // Silver-gray — readable, retro

card:                #12121a      // Deep purple-black panels

muted:               #1a103c      // Elevated surfaces, card backgrounds

mutedForeground:     #6b7280      // Secondary/disabled text
primary:             #FF00FF      // Hot magenta — hero accent, CTAs, highlights

secondary:           #00FFFF      // Electric cyan — links, focus, borders, glows

tertiary:            #FF9900      // Sunset orange — warmth, the sun, attention spikes

signal:              #00FF88      // Acid green — terminal output, live status, hacker UI
border:              #2D1B4E      // Dark purple — inactive borders

borderActive:        #00FFFF      // Cyan — hovered/focused borders (or #FF00FF)

destructive:         #FF3366      // Error red-pink

ring:                #00FFFF      // Focus ring

**Gradient Signatures**:
```css
--gradient-sunset:  linear-gradient(to right, #FF9900, #FF00FF, #00FFFF);
--gradient-sun:     linear-gradient(to bottom, #FF9900, #FF00FF);
--gradient-bar:     linear-gradient(to right, #FF00FF, #00FFFF);
--gradient-signal:  linear-gradient(to right, #00FF88, #00FFFF);
```

### Typography

**Font Stack**:
- **Display/Headings**: `"Orbitron", sans-serif` — Geometric, futuristic, wide. All-caps preferred. Weight 900 at hero sizes.
- **Body/UI**: `"Share Tech Mono", monospace` — Fixed-width, terminal-authentic. Used for body text, buttons, labels, inputs, all UI chrome.
- **Code/Signal/Data**: `"JetBrains Mono", monospace` — For terminal output, code blocks, live data feeds, typewriter effects.

**Type Scale**:
- Hero H1: `text-5xl` (mobile) → `text-9xl` (desktop). Gradient fill + chromatic aberration. Multiple lines for drama.
- Section headings: `text-3xl` → `text-6xl`. Bold/black weight. With text glow drop-shadow.
- Card titles: `text-2xl`. Cyan with `drop-shadow-[0_0_5px_rgba(0,255,255,0.8)]`.
- Body: `text-lg` to `text-xl`. Generous line-height. `leading-relaxed`.
- UI labels/buttons: `text-sm` to `text-lg`. All-caps. `tracking-wider` to `tracking-widest`.
- Code/terminal: `text-sm`. `tracking-[0.2em]`. Uppercase for labels.

**Text Effects**:

```css
/* Sunset gradient fill — hero headlines */
background: linear-gradient(to right, #FF9900, #FF00FF, #00FFFF);
-webkit-background-clip: text;
-webkit-text-fill-color: transparent;
filter: drop-shadow(0 0 30px rgba(255, 0, 255, 0.6));

/* Signal glow — terminal/status text */
color: #00FF88;
text-shadow: 0 0 10px rgba(0, 255, 136, 0.5), 0 0 20px rgba(0, 255, 136, 0.3);

/* Cyan card title glow */
color: #00FFFF;
text-shadow: 0 0 5px rgba(0, 255, 255, 0.8);
```

**Chromatic Aberration — Full Pseudo-Element Implementation**:

This is the signature text glitch effect. It requires `position: relative` on the parent and uses `::before` / `::after` pseudo-elements with `clip-path` animations to simulate RGB color splitting and data corruption:

```css
.cyber-glitch {
  position: relative;
}

.cyber-glitch::before,
.cyber-glitch::after {
  content: attr(data-text);   /* mirrors the element's text content */
  position: absolute;
  top: 0;
  left: 0;
  width: 100%;
  height: 100%;
  pointer-events: none;
}

/* Magenta channel — offset left */
.cyber-glitch::before {
  color: #FF00FF;
  text-shadow: -1px 0 #FF00FF;
  clip-path: inset(10% 0 80% 0);    /* reveals only a horizontal slice */
  animation: glitch-before 3s infinite linear;
  opacity: 0.8;
}

/* Cyan channel — offset right */
.cyber-glitch::after {
  color: #00FFFF;
  text-shadow: 1px 0 #00FFFF;
  clip-path: inset(60% 0 20% 0);    /* different slice */
  animation: glitch-after 3s infinite linear;
  opacity: 0.8;
}

@keyframes glitch-before {
  0%, 100% { clip-path: inset(10% 0 80% 0); transform: translate(-2px, 0); }
  20%       { clip-path: inset(40% 0 50% 0); transform: translate(-1px, 1px); }
  40%       { clip-path: inset(70% 0 10% 0); transform: translate(-3px, -1px); }
  60%       { clip-path: inset(20% 0 65% 0); transform: translate(1px, 0); }
  80%       { clip-path: inset(55% 0 30% 0); transform: translate(-2px, 1px); }
}

@keyframes glitch-after {
  0%, 100% { clip-path: inset(60% 0 20% 0); transform: translate(2px, 0); }
  20%       { clip-path: inset(20% 0 60% 0); transform: translate(3px, -1px); }
  40%       { clip-path: inset(80% 0 5% 0);  transform: translate(1px, 1px); }
  60%       { clip-path: inset(5% 0 85% 0);  transform: translate(2px, -1px); }
  80%       { clip-path: inset(40% 0 45% 0); transform: translate(-1px, 0); }
}
```

**Usage**: Apply `.cyber-glitch` + `data-text="Your Headline"` to hero H1 and major CTA buttons. The `data-text` attribute must mirror the element's visible text so the pseudo-elements can replicate it.

---

## 3. Design Token — Borders & Shape Language

**Primary Shape**: Chamfered via `clip-path`. No `border-radius` on cards or buttons except `rounded-full` for dots/circles only.

```css
/* Standard card chamfer */
.cyber-chamfer {
  clip-path: polygon(
    0 12px, 12px 0,
    calc(100% - 12px) 0, 100% 12px,
    100% calc(100% - 12px), calc(100% - 12px) 100%,
    12px 100%, 0 calc(100% - 12px)
  );
}

/* Smaller chamfer — buttons, inputs, badges */
.cyber-chamfer-sm {
  clip-path: polygon(
    0 6px, 6px 0,
    calc(100% - 6px) 0, 100% 6px,
    100% calc(100% - 6px), calc(100% - 6px) 100%,
    6px 100%, 0 calc(100% - 6px)
  );
}
```

**Border Widths**: `border-2` standard. `border-t-2` for laser top accents on cards. `border-4` for outer emphasis containers.

**Dual-Border Pattern** (cards): Bright cyan/magenta `border-t-2` top border + subtle `#2D1B4E` side/bottom borders. Creates the neon tube layer effect.

---

## 4. Shadows & Glow Effects

**Everything emits light. Shadows are colored glows, never neutral gray drops.**

```css
--glow-primary:    0 0 5px #FF00FF, 0 0 20px rgba(255, 0, 255, 0.4);
--glow-secondary:  0 0 5px #00FFFF, 0 0 20px rgba(0, 255, 255, 0.4);
--glow-signal:     0 0 5px #00FF88, 0 0 10px rgba(0,255,136,0.4), 0 0 40px rgba(0,255,136,0.2);
--glow-signal-lg:  0 0 10px #00FF88, 0 0 20px rgba(0,255,136,0.6), 0 0 40px rgba(0,255,136,0.3);
--glow-area:       0 0 50px rgba(0, 255, 255, 0.2);

/* Hover amplification: always 2–3× base glow intensity */
--glow-hover:      0 0 20px #00FFFF, 0 0 40px rgba(0, 255, 255, 0.6);
```

**Animated Gradient Border** (optional, high-drama containers):
```css
@keyframes hue-rotate-border {
  0%   { filter: hue-rotate(0deg); }
  100% { filter: hue-rotate(360deg); }
}

/* Apply to a border element using gradient background */
.animated-border {
  background: linear-gradient(#090014, #090014) padding-box,
              linear-gradient(to right, #FF00FF, #00FFFF) border-box;
  border: 2px solid transparent;
  animation: hue-rotate-border 4s linear infinite;
}
```

---

## 5. Textures & Background Patterns

**The void is never empty. These layers are mandatory for atmospheric depth.**

**Layer stack (back to front, all pointer-events: none)**:

**1. Perspective Grid Floor** (section backgrounds, fixed or absolute):
```css
background-image:
  linear-gradient(transparent 95%, #FF00FF 95%),
  linear-gradient(90deg, transparent 95%, #FF00FF 95%);
background-size: 40px 40px;
transform: perspective(500px) rotateX(60deg) translateY(-100px) scale(2);
transform-origin: top center;
mask-image: linear-gradient(to bottom, transparent, black);
```

**2. Circuit/Grid Texture** (section-level, subtle):
```css
background-image:
  linear-gradient(rgba(0, 255, 136, 0.03) 1px, transparent 1px),
  linear-gradient(90deg, rgba(0, 255, 136, 0.03) 1px, transparent 1px);
background-size: 50px 50px;
```

**3. Floating Sun Orb** (fixed, atmospheric warmth):
```css
/* 600×600px div, fixed position, centered or offset */
background: radial-gradient(circle, #FF9900, #FF00FF);
filter: blur(100px);
opacity: 0.15;
z-index: 0;
```

**4. Static Scanlines** (fixed overlay, full viewport):
```css
background: repeating-linear-gradient(
  0deg,
  transparent,
  transparent 2px,
  rgba(0, 0, 0, 0.25) 2px,
  rgba(0, 0, 0, 0.25) 4px
);
position: fixed; inset: 0;
pointer-events: none;
z-index: 50;
```

**5. Moving Scanline Beam** (single bright line scrolling top to bottom, layered above static):
```css
.scanline-beam {
  position: fixed;
  top: 0; left: 0;
  width: 100%;
  height: 4px;
  background: linear-gradient(
    to bottom,
    transparent,
    rgba(0, 255, 255, 0.06),
    transparent
  );
  animation: scanline-scroll 8s linear infinite;
  pointer-events: none;
  z-index: 51;
}

@keyframes scanline-scroll {
  0%   { transform: translateY(-100vh); }
  100% { transform: translateY(100vh); }
}
```

**6. RGB Chromatic Noise** (layered under scanlines):
```css
background: linear-gradient(90deg,
  rgba(255, 0, 0, 0.04),
  rgba(0, 255, 0, 0.02),
  rgba(0, 0, 255, 0.04)
);
position: fixed; inset: 0;
pointer-events: none;
z-index: 49;
```

**Z-Index Stack** (back to front):
1. Perspective grid / circuit texture (z-0)
2. Sun orb (z-0)
3. Section content (z-10)
4. Navigation (z-40)
5. RGB chromatic noise (z-49)
6. Static scanlines (z-50)
7. Moving scanline beam (z-51)

---

## 6. Component Stylings

### Buttons

All buttons: monospace font, uppercase, wide letter-spacing, `clip-path: .cyber-chamfer-sm`, `transition-all duration-150 ease-linear`. Minimum height 44px (`h-12`).

**Primary** (cyan outline, skewed, un-skews on hover):
```tsx
// Outer wrapper — skewed
className="-skew-x-12 border-2 border-[#00FFFF] bg-transparent text-[#00FFFF]
           uppercase tracking-wider font-mono transition-all duration-200 ease-linear"

// Inner span — counter-skewed so text reads straight
<span className="inline-block skew-x-12 group-hover:skew-x-0 transition-transform">
  {children}
</span>

// Hover state on outer wrapper
hover:skew-x-0 hover:bg-[#00FFFF] hover:text-black
hover:shadow-[0_0_10px_#00FFFF,_0_0_20px_rgba(0,255,255,0.6)]
```

**Secondary** (magenta fill, skewed):
```tsx
className="-skew-x-12 border-2 border-[#FF00FF] bg-[#FF00FF] text-white
           uppercase tracking-wider font-mono"
hover:skew-x-0 hover:scale-105
hover:shadow-[0_0_10px_#FF00FF,_0_0_20px_rgba(255,0,255,0.6)]
```

**Signal/CTA Glitch** (acid green, chamfered, with `.cyber-glitch` chromatic aberration):
```tsx
// Add data-text attribute mirroring button label for pseudo-element glitch
<button className="cyber-chamfer-sm cyber-glitch bg-[#00FF88] text-[#090014]
                   font-bold uppercase tracking-widest font-mono"
        data-text="GET ACCESS">
  GET ACCESS
</button>

hover:brightness-110
hover:shadow-[0_0_10px_#00FF88,_0_0_20px_rgba(0,255,136,0.6)]
```

**Ghost**:
```tsx
className="text-[#E0E0E0] font-mono uppercase tracking-wider"
hover:bg-[rgba(0,255,255,0.08)] hover:text-[#00FFFF]
```

**Outline**:
```tsx
className="border border-[#2D1B4E] bg-transparent text-[#E0E0E0] font-mono uppercase"
hover:border-[#00FFFF] hover:text-[#00FFFF]
hover:shadow-[0_0_8px_rgba(0,255,255,0.4)]
```

### Cards / Containers

**Standard Card** (chamfered, dual border, hover lift):
```tsx
className="cyber-chamfer border border-[#FF00FF]/30 border-t-2 border-t-[#00FFFF]
           bg-[#1a103c]/80 backdrop-blur-md p-6
           transition-all duration-200 ease-linear"

// Hover — lift + glow amplification + border brightens
hover:-translate-y-1
hover:border-[#00FFFF]/70
hover:shadow-[0_0_20px_rgba(0,255,255,0.25)]

// Optional: subtle hover glitch on card title
hover:.cyber-glitch (applied to title span only, not whole card)

// Card title
className="text-[#00FFFF] font-heading text-2xl font-semibold
           drop-shadow-[0_0_5px_rgba(0,255,255,0.8)]"

// Card description
className="font-mono text-[#E0E0E0]/70 text-sm leading-relaxed"
```

**Terminal Window** (full hacker UI container):
```tsx
// Outer shell
className="cyber-chamfer border-2 border-[#00FFFF] bg-black/80
           shadow-[0_0_20px_rgba(0,255,255,0.2)]"

// Title bar (traffic light chrome)
className="flex items-center gap-2 bg-[#00FFFF]/10
           border-b border-[#00FFFF] px-4 py-2"

// Status dots
<div className="h-3 w-3 rounded-full bg-[#FF3366]" />   {/* red — close */}
<div className="h-3 w-3 rounded-full bg-[#FF9900]" />   {/* orange — minimize */}
<div className="h-3 w-3 rounded-full bg-[#00FF88]" />   {/* green — maximize */}

// Window title text
<span className="ml-2 font-mono text-xs text-[#00FFFF]/70 uppercase tracking-widest">
  SYSTEM://TERMINAL_01
</span>

// Body — terminal content lines
<div className="p-4 font-mono text-sm text-[#00FF88] leading-relaxed">
  {/* Each line: */}
  <div className="flex items-start gap-2">
    <span className="text-[#FF00FF] select-none flex-shrink-0">›</span>
    <span>initializing connection...</span>
  </div>
  {/* Blinking cursor at end of last line */}
  <span className="inline-block w-2 h-4 bg-[#00FF88] ml-1
                   animate-[blink_1s_step-end_infinite]" />
</div>

// Optional status bar at bottom
className="border-t border-[#00FFFF]/30 bg-[#090014]
           px-4 py-1 font-mono text-xs text-[#E0E0E0]/50 uppercase tracking-widest"
```

**Holographic Panel** (glassmorphic, hero HUD elements):
```tsx
className="cyber-chamfer bg-[#1c1c2e]/30 backdrop-blur
           border border-[#00FFFF]/30
           shadow-[0_0_20px_rgba(0,255,255,0.15)]"

// 4 corner accent overlays (absolute positioned L-shapes at each corner)
// Each is an 8×8px element with 2px border in cyan on two sides
<div className="absolute top-0 left-0 w-3 h-3
                border-t-2 border-l-2 border-[#00FFFF]" />
<div className="absolute top-0 right-0 w-3 h-3
                border-t-2 border-r-2 border-[#00FFFF]" />
<div className="absolute bottom-0 left-0 w-3 h-3
                border-b-2 border-l-2 border-[#00FFFF]" />
<div className="absolute bottom-0 right-0 w-3 h-3
                border-b-2 border-r-2 border-[#00FFFF]" />
```

**File Explorer / Benefits Window**:
```tsx
className="cyber-chamfer border-2 border-[#E0E0E0]/20
           bg-[#1a103c]/90 backdrop-blur"

// Title bar
className="bg-[#E0E0E0]/10 border-b-2 border-[#E0E0E0]/20 px-4 py-2"

// Status bar
className="border-t-2 border-[#E0E0E0]/20 bg-[#090014]
           px-4 py-1 text-[#E0E0E0]/50 text-xs font-mono uppercase"
```

### Inputs

```tsx
// Wrapper — relative for prefix icon
<div className="relative">

  {/* Terminal prefix */}
  <span className="absolute left-3 top-1/2 -translate-y-1/2
                   text-[#FF00FF] font-mono select-none">›</span>

  {/* Input */}
  <input className="cyber-chamfer-sm w-full
                    border-b-2 border-[#FF00FF] bg-black
                    text-[#00FFFF] font-mono text-lg
                    pl-8 pr-3 py-2
                    placeholder:text-[#FF00FF]/50
                    focus-visible:border-[#00FFFF]
                    focus-visible:shadow-[0_0_15px_#00FFFF]
                    focus-visible:outline-none
                    transition-all duration-200 ease-linear" />
</div>
```

---

## 7. Animations & Motion — Complete Specification

**Philosophy**: Mechanical. Snappy. Digital. Nothing flows organically — everything snaps, glitches, flickers. Like a CRT warming up or a terminal rendering under memory pressure.

**Default Transitions**:
```css
transition: all 150ms cubic-bezier(0.4, 0, 0.2, 1);

/* More digital feel — stepped */
transition: all 100ms steps(4);
```

**Complete Keyframe Library** (define in global CSS / `globals.css`):

```css
/* ── Blinking cursor ─────────────────────────────────────── */
@keyframes blink {
  0%, 100% { opacity: 1; }
  50%       { opacity: 0; }
}
/* Usage: animate-[blink_1s_step-end_infinite] */

/* ── Element glitch (position corruption) ────────────────── */
@keyframes glitch {
  0%, 100% { transform: translate(0, 0); }
  20%       { transform: translate(-2px, 2px); }
  40%       { transform: translate(2px, -2px); clip-path: inset(10% 0 80% 0); }
  60%       { transform: translate(-1px, -1px); clip-path: inset(60% 0 20% 0); }
  80%       { transform: translate(1px, 1px); }
}
/* Usage: hover:animate-[glitch_0.3s_ease-in-out] — on card/button hover */

/* ── Pseudo-element glitch slices (before channel) ──────── */
@keyframes glitch-before {
  0%, 100% { clip-path: inset(10% 0 80% 0); transform: translate(-2px, 0); }
  20%       { clip-path: inset(40% 0 50% 0); transform: translate(-1px, 1px); }
  40%       { clip-path: inset(70% 0 10% 0); transform: translate(-3px, -1px); }
  60%       { clip-path: inset(20% 0 65% 0); transform: translate(1px, 0); }
  80%       { clip-path: inset(55% 0 30% 0); transform: translate(-2px, 1px); }
}

/* ── Pseudo-element glitch slices (after channel) ───────── */
@keyframes glitch-after {
  0%, 100% { clip-path: inset(60% 0 20% 0); transform: translate(2px, 0); }
  20%       { clip-path: inset(20% 0 60% 0); transform: translate(3px, -1px); }
  40%       { clip-path: inset(80% 0 5%  0); transform: translate(1px, 1px); }
  60%       { clip-path: inset(5%  0 85% 0); transform: translate(2px, -1px); }
  80%       { clip-path: inset(40% 0 45% 0); transform: translate(-1px, 0); }
}

/* ── RGB chromatic shift (continuous, hero headline) ─────── */
@keyframes rgbShift {
  0%, 100% { text-shadow: -2px 0 #FF00FF, 2px 0 #00FFFF; }
  50%       { text-shadow:  2px 0 #FF00FF, -2px 0 #00FFFF; }
}
/* Usage: animation: rgbShift 2s ease-in-out infinite — on hero H1 */

/* ── Moving scanline beam ────────────────────────────────── */
@keyframes scanline-scroll {
  0%   { transform: translateY(-100vh); }
  100% { transform: translateY(100vh); }
}

/* ── Animated gradient border hue rotation ───────────────── */
@keyframes hue-rotate-border {
  0%   { filter: hue-rotate(0deg); }
  100% { filter: hue-rotate(360deg); }
}
/* Usage: animation: hue-rotate-border 4s linear infinite
   on elements using gradient border via background-clip trick */

/* ── Pulse glow (attention/trust indicators) ─────────────── */
@keyframes pulse-glow {
  0%, 100% { box-shadow: 0 0 10px #00FFFF; }
  50%       { box-shadow: 0 0 25px #00FFFF, 0 0 50px rgba(0, 255, 255, 0.4); }
}

/* ── Typewriter cursor (subtitle / terminal) ─────────────── */
/* Use trailing ▋ or | character with blink animation */
/* Or implement via JS: setInterval adding chars from string */
```

**Typewriter / Typing Effect**:
Implement on subtitles or terminal content to simulate mid-type rendering. Either:
- CSS: trailing cursor character with `blink` animation, reveal via `width: 0 → 100%` with `overflow: hidden` and `steps()` easing
- JS: character-by-character append via `setInterval` at ~40ms/char

```css
/* CSS-only typewriter */
.typewriter {
  overflow: hidden;
  white-space: nowrap;
  border-right: 2px solid #00FF88;   /* cursor */
  animation:
    typing 3s steps(40, end),
    blink 0.75s step-end infinite;
  width: 0;
}
@keyframes typing {
  from { width: 0; }
  to   { width: 100%; }
}
```

**Animation Usage Map**:
| Element | Animation | Duration | Trigger |
|---|---|---|---|
| Hero H1 | `rgbShift` | 2s infinite | Always on |
| Hero H1 `.cyber-glitch` | `glitch-before` + `glitch-after` on pseudos | 3s infinite | Always on |
| CTA button `.cyber-glitch` | `glitch` | 0.3s | On hover |
| Card (hover) | `translateY(-4px)` + glow amplification | 200ms | On hover |
| Terminal cursor `▋` | `blink` | 1s step-end infinite | Always on |
| Subtitle | Typewriter | 3s on load | Page load |
| Gradient border | `hue-rotate-border` | 4s infinite | Always on (featured) |
| Trust indicators | `pulse-glow` | 2s infinite | Always on |
| Scanline beam | `scanline-scroll` | 8s infinite | Always on |

**`prefers-reduced-motion` — Required**:
```css
@media (prefers-reduced-motion: reduce) {
  /* Disable all motion animations */
  .cyber-glitch::before,
  .cyber-glitch::after    { animation: none; }
  .typewriter             { animation: none; width: 100%; border-right: none; }
  .scanline-beam          { animation: none; opacity: 0; }

  /* Keep static chromatic aberration — it's a texture, not a motion effect */
  .cyber-glitch::before   { clip-path: inset(10% 0 80% 0); transform: translate(-2px, 0); }
  .cyber-glitch::after    { clip-path: inset(60% 0 20% 0); transform: translate(2px, 0); }

  /* Keep glow effects — they're static appearance, not motion */
  /* Remove transform transitions */
  * { transition-duration: 0.01ms !important; }
}
```

**GPU Performance Notes**:
- Use `will-change: transform` sparingly — only on elements actively animating transform (hero glitch, hover-lifted cards). Remove after animation completes where possible.
- Multiple stacked `box-shadow` glows are GPU-intensive. Reduce layer count on mobile.
- Prefer `transform` and `opacity` for animations over `box-shadow` changes (avoid repaints).
- Scanline overlay and chromatic noise are CSS-only — zero JS overhead.

---

## 8. Iconography

**Library**: Lucide Icons (or equivalent SVG icon set)

**Configuration**:
```tsx
strokeWidth={1.5}     // Thin, technical feel — not chunky
size={20}             // h-5 w-5 default, h-6 w-6 for feature icons
color="currentColor"  // Inherits from text color
```

**Icon Glow on Hover**:
```css
.icon-hover:hover svg {
  filter: drop-shadow(0 0 4px currentColor);
  transition: filter 150ms ease-linear;
}
```

**Icon Containers** (feature icons, section icons):
```tsx
// Rotated diamond container — un-rotates on hover
<div className="rotate-45 border-2 border-[#FF00FF] p-3
                transition-transform duration-200 ease-linear
                hover:rotate-90 hover:border-[#00FFFF]
                hover:shadow-[0_0_15px_rgba(0,255,255,0.6)]">
  <Icon className="-rotate-45 text-[#FF00FF] group-hover:text-[#00FFFF]"
        strokeWidth={1.5} size={20} />
</div>
```

---

## 9. Non-Generic Mandatory Signatures

Every implementation MUST include all of these. They prevent the system from sliding into generic dark-mode territory:

1. **Glitched Hero H1** — gradient text fill + `rgbShift` continuous animation + `.cyber-glitch` pseudo-element chromatic aberration with `glitch-before`/`glitch-after` keyframes + `data-text` attribute
2. **Global Static Scanlines** — fixed, full viewport, CSS `repeating-linear-gradient`
3. **Moving Scanline Beam** — single scrolling bright line (separate from static texture)
4. **RGB Chromatic Noise Overlay** — fixed, full viewport
5. **Perspective Grid** — at least one section with the receding magenta grid floor
6. **Chamfered Cards Throughout** — `clip-path` polygon, never `border-radius`
7. **Terminal Window Component** — colored dots, `›` prefixes, signal-green monospace, blinking cursor
8. **Typewriter Effect** — subtitle or terminal content appears to type in on load
9. **Skewed + Counter-Skewed Buttons** — `-skew-x-12` outer / inner `skew-x-12` pattern
10. **Blinking Cursor** — in terminal component, always on
11. **Floating Sun Orb** — atmospheric warmth background element
12. **Neon Glow on Hover — 2–3× Amplification** — all interactive elements dramatically increase glow intensity, not just color change
13. **Animated Gradient Border** — at least one featured container (pricing highlight, hero panel) with `hue-rotate-border` animation
14. **Rotated Diamond Icon Containers** — feature section icons in `rotate-45` wrappers

---

## 10. Layout & Spacing

**Container Widths**: `max-w-7xl` main · `max-w-6xl` pricing · `max-w-4xl` narrow/FAQ
**Section Padding**: `py-20 sm:py-32`
**Component Gaps**: `gap-8` grids · `gap-12` larger spacing
**Card Inner**: `p-6` standard · `p-8` featured

**Grid Patterns**:
- Features/Blog: `grid-cols-1 md:grid-cols-2 lg:grid-cols-3`
- Pricing: `grid-cols-1 md:grid-cols-3` (center card featured + scaled)
- Stats: `grid-cols-1 md:grid-cols-2 lg:grid-cols-4`
- Hero: 60/40 asymmetric split

**Structural Quirks** (mandatory for non-genericness):
- At least one section container uses `-skew-y-1` transform
- Alternating left/right timeline or how-it-works layout
- At least one element uses overlapping / negative margin layering
- Feature grid with `skew-y-1` on the container (cards inside counter-skew)

---

## 11. Responsive Strategy

**Mobile-first**. The full aesthetic survives on mobile — neon, chamfers, grids, glows are non-negotiable.

**Typography**:
- Hero: `text-5xl` (mobile) → `text-8xl` (lg). Maintain gradient fill + chromatic aberration at all sizes.
- Section headings: `text-3xl` → `text-6xl`. Keep uppercase and tracking.
- All UI labels: maintain monospace + uppercase + tracking at all breakpoints.

**Mobile Adaptations**:
- Single column layout throughout
- Perspective grid kept (atmosphere critical) but simplified
- Glow shadow layers reduced (fewer stacked box-shadows) for mobile GPU
- Holographic HUD panels hidden on mobile (`lg:block`), replaced with standard card
- Terminal window maintained — core to the aesthetic
- Moving scanline beam: disable on mobile for performance (`hidden sm:block`)
- Full-width CTAs in hero, stacked vertically
- Minimum touch target: 44px (`h-12` minimum)
- Glitch animations: disable on mobile for performance, keep static chromatic aberration via static pseudo-element clip-paths

---

## 12. Accessibility

- All primary text on `#090014` background: exceeds WCAG AA minimum
  - Cyan `#00FFFF` on void: ~7:1 ✓
  - Acid green `#00FF88` on void: ~7.5:1 ✓
  - Silver `#E0E0E0` on void: ~12:1 ✓
- **Focus states**: `focus-visible:ring-2 focus-visible:ring-[#00FFFF] focus-visible:ring-offset-2 focus-visible:ring-offset-[#090014]` + matching glow shadow
- **`prefers-reduced-motion`**: Disable `glitch`, `rgbShift`, `scanline-scroll`, `hue-rotate-border`, typewriter animations. Keep static chromatic aberration. Keep glow effects (static, not motion).
- **Decorative elements**: All background patterns, sun orb, scanlines, chromatic overlays must have `aria-hidden="true"` and `pointer-events: none`
- **Semantic HTML**: Maintained beneath all visual decoration. The aesthetic is CSS-layer only.
- **FAQ/Accordions**: Full-width click targets, keyboard navigable
- **Contrast on glitch effects**: Ensure base text remains readable independent of pseudo-element overlays (pseudo-elements are decorative, base text must pass contrast alone)
