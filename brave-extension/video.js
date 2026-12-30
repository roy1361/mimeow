// Looks for a playing video on this page and reports only its position (never what it is)
const CHECK_EVERY = 500, KEEP_ALIVE = 1000, SMALLEST = 140, VISIBLE_PART = 0.35;
let mouse = null, last = "", lastSent = 0;

// Brave gives pages false screen positions, so everything is measured from the mouse, which the app knows exactly
addEventListener("mousemove", e => { mouse = { x: e.clientX, y: e.clientY }; }, { passive: true, capture: true });
document.documentElement.addEventListener("mouseleave", () => { mouse = null; });

function playingVideos() {
  if (document.visibilityState !== "visible") return [];
  return [...document.querySelectorAll("video")].filter(v => !v.paused && !v.ended && v.readyState > 2).map(v => {
    const r = v.getBoundingClientRect(), x = Math.max(0, r.left), y = Math.max(0, r.top);
    return { x, y, w: Math.min(innerWidth, r.right) - x, h: Math.min(innerHeight, r.bottom) - y, whole: r.width * r.height };
  }).filter(b => b.w > SMALLEST && b.h > SMALLEST * 0.6 && b.w * b.h > b.whole * VISIBLE_PART).map(({ x, y, w, h }) => ({ x, y, w, h }));
}
function report() {
  if (!chrome.runtime?.id) return clearInterval(timer);            // the extension was updated: this old copy stops
  const message = { videos: playingVideos(), mouse, page: { w: innerWidth, h: innerHeight } }, text = JSON.stringify(message), now = Date.now();
  if (text === last && (!message.videos.length || now - lastSent < KEEP_ALIVE)) return;
  if (!message.videos.length && last.startsWith('{"videos":[]')) return;                    // nothing plays, nothing to say
  last = text; lastSent = now;
  chrome.runtime.sendMessage(message).catch(() => {});
}
const timer = setInterval(report, CHECK_EVERY);
document.addEventListener("visibilitychange", report);
addEventListener("pagehide", () => { try { chrome.runtime.sendMessage({ videos: [], mouse: null, page: { w: 0, h: 0 } }); } catch {} });
