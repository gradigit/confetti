// confetti launch video: the real effects, recorded from a scripted desktop scene (LaunchFootage),
// filmed on a tilted plane with the ui-perspective-shots kit. The "page" is the footage itself; each
// shot plays a stretch of it. See ../README.md for the full pipeline.

/* ---------- the one page: the recorded desktop, 1707×1110 (1710×1112 pt screen) ---------- */
const PAGE = { desk: [1707, 1110] };
const FPS = 60;
const frameSrc = (t) => `frames/f${String(Math.min(window.NFRAMES, Math.max(1, Math.round(t * FPS) + 1))).padStart(4, "0")}.jpg`;
let shownSrc = "";
function footage(t) {
  const src = frameSrc(t);
  if (src === shownSrc) return;
  shownSrc = src;
  setAll("frame", (el) => (el.src = src));
}

function cleanChrome(root) {}
const BUILD = {};

const LOGO = `<svg class="lockup" viewBox="0 0 96 64" xmlns="http://www.w3.org/2000/svg">
  <rect x="6" y="20" width="26" height="13" rx="3" fill="#ff5d73" transform="rotate(-24 19 26)"/>
  <path d="M48 8 L62 34 L34 34 Z" fill="#ffc53d" transform="rotate(12 48 24)"/>
  <circle cx="76" cy="30" r="9" fill="#4fa8ff"/>
  <rect x="40" y="44" width="22" height="11" rx="3" fill="#5ee0a0" transform="rotate(18 51 49)"/>
</svg>`;

function afterBuild() {
  setAll("end-title", (el) => (el.textContent = "confetti"));
  setAll("end-url", (el) => (el.textContent = "brew install gradigit/tap/confetti"));
  setAll("end-logo", (el) => (el.innerHTML = LOGO));
}

/* ---------- aim points: the markers in capture/data.js, in scene coordinates ---------- */
function mark(name) {
  return withSceneShown("desk", () => {
    const el = LAYERS[0].el.querySelector(`#m-${name}`);
    return { x: (el.offsetLeft + 1) * Z, y: (el.offsetTop + 1) * Z };
  });
}

/* ---------- the launch reel: one angle, pans left to right, hard cuts ---------- */
const CUT = { xfade: 0 };
// One angle for the whole reel; a gentler tilt than the kit's page default so the particles read.
const LOOK = { rx: 46, rz: -38, p: 1550, dz: 600 };
const up = (at, pts) => ({ x: at.x, y: at.y - pts * Z });          // move an aim point up by screen points
const pan = (at, dur, dz, from = 130, to = -130) =>
  track({ scene: "desk", ...LOOK, dz, tx: at.x, ty: at.y, oy: 20, fx: at.x, fy: at.y, band: 240, r1: 640, r2: 1300, b1: 2.0, b2: 6.0 }, { ox: from }, { ox: to }, dur);

// Footage timeline (s, after retiming): 2.82 the pop is visible (fired 2.6; a new window's first
// frame adds ~0.2 s) · 2.6 done toast · 5.6 question: snow + toast · 8.35 click the toast ·
// 8.9 "yes" · 10.0 full cannons. Re-measure these after re-recording: shots must open on motion.
function launchShots() {
  const cursor = mark("cursor"), toast = mark("toast"), right = mark("right");
  const toastAt = { x: toast.x, y: toast.y + 45 };
  return [
    { ...CUT, ...pan(up(cursor, 110), 1.8, 760), state: (t) => footage(2.86 + t) },             // the pop leaves the cursor (also the thumbnail)
    { ...CUT, ...pan(toastAt, 2.6, 820), state: (t) => footage(2.62 + t) },                     // "Claude finished" grows out of the notch
    { ...CUT, ...pan(up(cursor, 70), 2.4, 860), state: (t) => footage(5.7 + t) },               // a question: the snow cannon
    { ...CUT, ...pan(toastAt, 1.35, 820), state: (t) => footage(7.4 + t) },                     // the question toast, clicked
    { ...CUT, ...pan(up(right, 260), 3.4, 480, 150, -150), state: (t) => footage(10.05 + t) }, // the full cannons
    { ...CUT, dur: 3.0, end: true },
  ];
}

let REELS = { launch: [] };
let STILLS = [];
const SPEEDS = {};

// run.js reads REELS/STILLS after afterBuild(); fill them once the layers exist.
const _afterBuild = afterBuild;
afterBuild = function () {
  _afterBuild();
  REELS.launch.push(...launchShots());
  const cursor = mark("cursor"), toast = mark("toast");
  const still = (at, t, extra = {}) => ({
    cam: { scene: "desk", ...LOOK, tx: at.x, ty: at.y, ox: 0, oy: 20, ...extra },
    focus: { x: at.x, y: at.y, band: 230, r1: 620, r2: 1300, b1: 2, b2: 6 },
    state: () => footage(t),
  });
  STILLS.push(
    still(up(cursor, 110), 2.95, { dz: 760 }),                 // pop mid-burst
    still({ x: toast.x, y: toast.y + 45 }, 3.4, { dz: 820 }),  // done toast out of the notch
    still(up(cursor, 70), 6.3, { dz: 860 }),                   // snow cannon
    still({ x: toast.x, y: toast.y + 45 }, 6.7, { dz: 820 }),  // question toast
    still(up(mark("right"), 260), 10.9, { dz: 480 }),          // full cannons, right side
    still(up(mark("left"), 300), 11.6, { dz: 420 }),           // full cannons, left side (two black corners)
  );
};

const FLAT_STATE = { desk: () => footage(3.0) };
