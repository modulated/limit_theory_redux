// Renders the Meridian cursor set to PNG strips in res/tex2d/cursor/, and
// the orbit spinner's layers beside them.
//
//   node tools/cursors/make_cursors.js
//
// Each strip is a row of square frames, 32 px (1x) and 64 px (2x), drawn
// from the same 32-unit shapes. script/Input/CursorManager.lua loads them
// with Window:addCursorImages(name, frames, hotX, hotY).
//
// The pointer is a slim symmetrical teardrop: curved sides taper to the tip
// and flow into a round base. It is drawn pointing straight down from the
// tip at 0,0 and leaned 30 degrees, so the tip (the click point) sits at
// 4,3. A moon rests on its axis below the base (interact) and orbits the
// base, passing behind the arrow (busy).

const path = require("path");
const { chromium } = require("playwright");

const OUT = path.join(__dirname, "..", "..", "res", "tex2d", "cursor");

const FILL = "#F3EBDD";
const KEY = "#07080c";
const ACCENT = "#E8A55A";

const POSE = "translate(4 3) rotate(-30) scale(1.08)";
const ARROW = "M0 0 C1.2 6 3.6 11.4 5.15 16.38 A5.4 5.4 0 1 1 -5.15 16.38 C-3.6 11.4 -1.2 6 0 0 Z";
const CENTRE = 18;    // the base's centre on the axis
const ORBIT = 8.5;    // the moon's orbit round it; it rests at the bottom
const MOON = 2.1;

const arrow = () => `<path d="${ARROW}" fill="${FILL}" stroke="${KEY}" stroke-width="1.4" stroke-linejoin="miter"/>`;
const moon = (x, y, r) => `<circle cx="${x}" cy="${y}" r="${r}" fill="${ACCENT}" stroke="${KEY}" stroke-width="0.9"/>`;
const ring = (alpha) =>
    `<circle cx="0" cy="${CENTRE}" r="${ORBIT}" fill="none" stroke="${KEY}" stroke-opacity="${0.55 * alpha}" stroke-width="1.6"/>` +
    `<circle cx="0" cy="${CENTRE}" r="${ORBIT}" fill="none" stroke="${FILL}" stroke-opacity="${0.55 * alpha}" stroke-width="0.7"/>`;
const posed = (body) => `<g transform="${POSE}">${body}</g>`;

const range = (n) => [...Array(n).keys()];

const STRIPS = {
    // The pointer
    meridian_pointer: [posed(arrow())],
    // The moon rising into place: the interact cursor is the last frame
    meridian_moon: range(6).map((i) => posed(arrow() + moon(0, CENTRE + ORBIT, MOON * (i + 1) / 6))),
    // The orbit fading in round the resting moon, before it turns
    meridian_orbit_in: range(4).map((i) => posed(ring((i + 1) / 5) + moon(0, CENTRE + ORBIT, MOON) + arrow())),
    // Busy: a full turn from rest, the moon behind the arrow where they cross
    meridian_busy: range(32).map((i) => {
        const a = (i / 32) * 2 * Math.PI;
        const x = (-ORBIT * Math.sin(a)).toFixed(3);
        const y = (CENTRE + ORBIT * Math.cos(a)).toFixed(3);
        return posed(ring(1) + moon(x, y, MOON) + arrow());
    }),
    // Aiming in flight; click point at the centre
    meridian_target: [
        `<circle cx="16" cy="16" r="8" fill="none" stroke="${KEY}" stroke-width="3"/>` +
        `<path d="M16 3.5 V7.5 M16 24.5 V28.5 M3.5 16 H7.5 M24.5 16 H28.5" stroke="${KEY}" stroke-width="3.2" stroke-linecap="round"/>` +
        `<circle cx="16" cy="16" r="8" fill="none" stroke="${FILL}" stroke-width="1.3" stroke-dasharray="9.5 3.07" stroke-dashoffset="4.75"/>` +
        `<path d="M16 3.5 V7.5 M16 24.5 V28.5 M3.5 16 H7.5 M24.5 16 H28.5" stroke="${FILL}" stroke-width="1.3" stroke-linecap="round"/>` +
        `<circle cx="16" cy="16" r="1.6" fill="${ACCENT}" stroke="${KEY}" stroke-width="0.8"/>`,
    ],
    // Text fields: an I-beam whose caps curve like the base; click point at the centre
    meridian_text: [
        `<path d="M12.5 5.5 Q16 7.2 19.5 5.5 M16 6.6 V25.4 M12.5 26.5 Q16 24.8 19.5 26.5" fill="none" stroke="${KEY}" stroke-width="3.4" stroke-linecap="round"/>` +
        `<path d="M12.5 5.5 Q16 7.2 19.5 5.5 M16 6.6 V25.4 M12.5 26.5 Q16 24.8 19.5 26.5" fill="none" stroke="${FILL}" stroke-width="1.4" stroke-linecap="round"/>`,
    ],
};

// The orbit spinner's layers (script/UI/OrbitSpinner.lua): the busy
// cursor's orbit and moon without the pointer, large enough to scale down
// anywhere. The ring is centred in a box 22 units across (the orbit plus
// the moon), the moon on its own (6 units across, centred); the spinner
// moves the moon round the ring itself.
const SPAN = 22;
const LAYERS = {
    meridian_spinner_ring: [
        `<circle cx="0" cy="0" r="${ORBIT}" fill="none" stroke="${KEY}" stroke-opacity="0.55" stroke-width="1.6"/>` +
        `<circle cx="0" cy="0" r="${ORBIT}" fill="none" stroke="${FILL}" stroke-opacity="0.55" stroke-width="0.7"/>`,
        256, `${-SPAN / 2} ${-SPAN / 2} ${SPAN} ${SPAN}`],
    meridian_spinner_moon: [moon(0, 0, MOON), 64, "-3 -3 6 6"],
};

(async () => {
    const browser = await chromium.launch();
    const page = await browser.newPage({ deviceScaleFactor: 1 });
    for (const [name, [body, size, box]] of Object.entries(LAYERS)) {
        await page.setContent(
            `<html><body style="margin:0;background:transparent">` +
            `<svg id="layer" width="${size}" height="${size}" viewBox="${box}" style="display:block">${body}</svg>` +
            `</body></html>`);
        const file = path.join(OUT, `${name}.png`);
        await page.locator("#layer").screenshot({ path: file, omitBackground: true });
        console.log(`${file}: ${size} px`);
    }
    for (const [name, frames] of Object.entries(STRIPS)) {
        for (const size of [32, 64]) {
            const svgs = frames
                .map((f) => `<svg width="${size}" height="${size}" viewBox="0 0 32 32" style="display:block">${f}</svg>`)
                .join("");
            await page.setContent(
                `<html><body style="margin:0;background:transparent">` +
                `<div id="strip" style="display:flex;width:${size * frames.length}px;height:${size}px">${svgs}</div>` +
                `</body></html>`);
            const file = path.join(OUT, `${name}_${size}.png`);
            await page.locator("#strip").screenshot({ path: file, omitBackground: true });
            console.log(`${file}: ${frames.length} frame(s)`);
        }
    }
    await browser.close();
})();
