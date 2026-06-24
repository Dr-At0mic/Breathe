# Design System Strategy: Atmospheric Clarity

## 1. Overview & Creative North Star
The Creative North Star for this design system is **"The Living Laboratory."** 

We are moving away from the static, data-heavy dashboards of the past toward an editorial experience that feels as light and essential as the air it monitors. This system avoids the "template" look by rejecting rigid borders and standard grids in favor of **Tonal Composition**. By using intentional asymmetry—such as oversized display typography paired with compact data points—and overlapping "glass" layers, we create a sense of depth and professional precision. The interface should feel like a premium medical journal met a high-end lifestyle magazine: authoritative yet breathable.

## 2. Colors & Surface Philosophy
The palette utilizes botanical greens and atmospheric blues to create an immediate psychological connection to health and environment.

### The "No-Line" Rule
**Borders are strictly prohibited for sectioning.** To define boundaries, designers must use background color shifts. For example, a `surface-container-low` section should sit directly on a `surface` background. The eye should perceive the change in depth through color, not a 1px line.

### Surface Hierarchy & Nesting
Treat the UI as a series of physical layers. Use the `surface-container` tiers to create "nested" depth:
- **Base Layer:** `surface` (#f8fafb)
- **Secondary Content Areas:** `surface-container-low` (#f0f4f6)
- **Interactive Cards:** `surface-container-lowest` (#ffffff) to create a soft, natural lift.
- **Elevated Modals:** `surface-container-high` (#e3e9eb)

### The "Glass & Gradient" Rule
To achieve a "modern" feel that moves beyond flat design:
- **Glassmorphism:** Use `surface-container-lowest` at 60% opacity with a `24px` backdrop blur for floating navigation bars or weather overlays.
- **Signature Gradients:** For primary CTAs or Air Quality Index (AQI) hero sections, use a subtle linear gradient from `primary` (#1c6d25) to `primary-container` (#9df197). This avoids "flatness" and adds a high-end, organic vibration to the UI.

## 3. Typography
The system uses a dual-sans-serif approach to balance character with utility.

*   **Display & Headlines (Manrope):** Chosen for its wide aperture and modern geometric construction. Use `display-lg` (3.5rem) for the primary AQI number to make it a hero element.
*   **Body & Labels (Inter):** Chosen for its exceptional legibility at small scales.
*   **Editorial Contrast:** Create high visual interest by pairing a `display-md` headline with a `label-sm` in all-caps (tracking +10%) for category headers. This hierarchy directs the eye to the most critical health data first.

## 4. Elevation & Depth
We eschew traditional drop shadows for **Tonal Layering**.

*   **The Layering Principle:** Depth is achieved by stacking. A `surface-container-lowest` card placed on a `surface-container-low` background provides enough contrast to imply elevation without a single pixel of shadow.
*   **Ambient Shadows:** If a floating element (like a FAB) requires a shadow, use a custom blur: `0px 20px 40px`, color: `on-surface` at 6% opacity. This mimics natural, atmospheric light scattering.
*   **The "Ghost Border" Fallback:** If a container sits on a background of the same color, use the `outline-variant` (#acb3b6) at **15% opacity**. Never use 100% opaque borders.

## 5. Components

### Buttons
- **Primary:** `primary` background with `on-primary` text. Use `xl` (1.5rem) rounded corners.
- **Secondary:** `secondary-container` background with `on-secondary-container` text.
- **Tertiary:** No background; use `secondary` text color.

### Status Indicators (AQI Tiers)
- **Good:** Use `primary` (#1c6d25) with a soft pulse animation.
- **Moderate:** Use `tertiary` (#4b626e) to signal caution without alarm.
- **Unhealthy:** Use `error` (#a83836) with high-contrast `on-error` text.

### Cards & Lists
- **No Dividers:** Prohibit the use of 1px lines between list items. Use `spacing-4` (1.4rem) to separate content vertically.
- **Visual Grouping:** Group related air metrics (PM2.5, Humidity, CO2) inside a single `surface-container-lowest` card with `lg` (1rem) rounded corners.

### Interactive Inputs
- **Input Fields:** Use `surface-container-highest` as the fill. The active state is indicated by a 2px `primary` bottom-bar only—avoid full-box strokes to keep the "breathable" aesthetic.

### Specialized Component: The "Atmospheric Gauges"
Replace standard progress bars with wide, thin arcs using the `secondary-fixed-dim` color. The indicator should be a soft-glow dot using `secondary`.

## 6. Do's and Don'ts

### Do
- **DO** use the `24` (8.5rem) spacing token for hero section top margins to create an editorial "white space" feel.
- **DO** use `full` (9999px) roundedness for small chips and tags to make them feel friendly and organic.
- **DO** ensure all status colors meet WCAG AA contrast ratios against their respective container backgrounds.

### Don't
- **DON'T** use black (#000000) for text. Always use `on-surface` (#2c3436) to maintain the soft, professional gray-scale.
- **DON'T** use standard Material Design "Card Shadows." If the layer doesn't stand out via color shift, your hierarchy is too flat.
- **DON'T** crowd the screen. If a view feels busy, increase the spacing between containers using the `spacing-8` (2.75rem) token.