// Hands the video positions to the MiMeow app on this Mac
const APP = "com.roylim.mimeow", RETRY_AFTER = 5000;
let port = null, failedAt = 0;

function connect() {
  if (port || Date.now() - failedAt < RETRY_AFTER) return port;
  port = chrome.runtime.connectNative(APP);
  port.onDisconnect.addListener(() => { console.warn("MiMeow app:", chrome.runtime.lastError?.message); port = null; failedAt = Date.now(); });
  return port;
}
const send = message => { try { connect()?.postMessage(message); } catch { port = null; } };

chrome.runtime.onMessage.addListener(({ videos, mouse, page }, sender) => {
  if (!sender.tab) return;
  Promise.all([chrome.tabs.getZoom(sender.tab.id), chrome.windows.get(sender.tab.windowId)]).then(([zoom, win]) => {
    // From the mouse if it is on the page, otherwise from the window
    const left = mouse ? -mouse.x * zoom : win.left + (win.width - page.w * zoom) / 2, top = mouse ? -mouse.y * zoom : win.top + win.height - page.h * zoom;
    send({ tab: sender.tab.id, fromMouse: !!mouse, videos: videos.map(v => ({ x: left + v.x * zoom, y: top + v.y * zoom, w: v.w * zoom, h: v.h * zoom })) });
  }).catch(() => send({ tab: sender.tab.id, fromMouse: false, videos: [] }));
});
chrome.tabs.onRemoved.addListener(tab => send({ tab, fromMouse: false, videos: [] }));
