// The see-through window with the cat, and everything that tells the cat where the mouse is.
const path = require("node:path");
const { BrowserWindow, screen } = require("electron");
const native = require("./native");
const { asidePlace } = require("./place");

const TICK = 11, FULL_SCREEN_CHECK = 1000, VIDEO_CHECK = 700, CARRY_CHECK = 40;            // milliseconds
const ROLL_AFTER = 1.2, SCROLL_PAUSE = 350, TELL_EVERY = 50;                                // wheel clicks that start a roll; then milliseconds
const same = (a, b) => !!a && !!b && a.x === b.x && a.y === b.y && a.width === b.width && a.height === b.height;
const covers = (a, b) => a.x <= b.x && a.y <= b.y && a.x + a.width >= b.x + b.width && a.y + a.height >= b.y + b.height;

class Follower {
  constructor(settings) {
    this.settings = settings; this.ready = this.atHome = this.fullScreen = this.buttonDown = this.carrying = false;
    this.timer = this.display = this.mouse = this.grabbed = null;
    this.last = { moved: Date.now(), video: 0, full: 0, carry: 0, scroll: 0, roll: 0 }; this.scrolled = 0;
    this.window = new BrowserWindow({
      show: false, frame: false, transparent: true, hasShadow: false, resizable: false, movable: false, minimizable: false, maximizable: false, focusable: false, skipTaskbar: true, title: "MiMeow",
      webPreferences: { preload: path.join(__dirname, "cat-preload.js"), contextIsolation: false, sandbox: true, backgroundThrottling: false },
    });
    this.window.setIgnoreMouseEvents(true);                   // every click goes to the window below
    this.window.setAlwaysOnTop(true, "screen-saver");
    this.window.webContents.on("did-finish-load", () => this.begin());
    this.window.webContents.on("render-process-gone", () => { this.ready = false; this.window.reload(); });      // if the page ever ends, load the cat again
    native.listen(this.window, (side, down) => this.button(side, down), clicks => this.wheel(clicks));
    this.window.loadURL("mimeow://app/cat.html");
  }
  tell(name, ...values) { if (this.ready && !this.window.isDestroyed()) this.window.webContents.send("cat", name, ...values); }
  begin() {
    this.ready = true; this.apply();
    const p = screen.getCursorScreenPoint(); this.tell("start", p.x, p.y);
    if (this.wanted) this.resume();
  }
  apply() {
    const s = this.settings.now;
    this.tell("coat", s.coat); this.tell("size", s.size); this.tell("times", s.sitAfter, s.sleepAfter, s.bedAfter); this.sendBed();
  }
  sendBed() { this.tell("bed", this.settings.now.bed, !this.fullScreen); }
  heard(home) { this.atHome = home; this.mouse = null; }       // the cat says when it goes to bed and when it is back

  resume() {
    this.wanted = true; if (!this.ready || this.timer) return;
    this.display = this.mouse = null; this.tick(); this.window.showInactive();
    this.timer = setInterval(() => this.tick(), TICK);
  }
  pause() { this.wanted = false; clearInterval(this.timer); this.timer = null; this.letGo(); this.window.hide(); }
  letGo() { this.buttonDown = this.carrying = false; this.tell("release"); }

  button(side, down) {
    if (!this.timer) return;
    if (!down) return this.letGo();
    if (side === "right") return this.tell("press", 2);
    this.buttonDown = true; this.carrying = false;
    const window = native.windowAt(screen.dipToScreenPoint?.(screen.getCursorScreenPoint()) ?? screen.getCursorScreenPoint());
    this.grabbed = window && { id: window.id, frame: native.windowRect(window.id) };
    this.tell("press", 0);
  }
  wheel(clicks) {                                             // scrolling = roll
    if (!this.timer) return;
    const now = Date.now(), last = this.last; last.moved = now;
    if (now - last.scroll > SCROLL_PAUSE) this.scrolled = 0;
    last.scroll = now; this.scrolled += clicks;
    if (this.scrolled >= ROLL_AFTER && now - last.roll > TELL_EVERY) { last.roll = now; this.tell("scroll"); }
  }
  due(what, every) { const now = Date.now(); if (now - this.last[what] < every) return false; this.last[what] = now; return true; }

  tick() {
    if (this.buttonDown && native.leftIsDown() === false) this.letGo();                      // some drags hide the "button up" from us
    if (this.buttonDown && !this.carrying && this.due("carry", CARRY_CHECK) && this.isCarrying()) { this.carrying = true; this.tell("carry"); }
    if (this.display && this.due("full", FULL_SCREEN_CHECK)) this.checkFullScreen();
    const p = screen.getCursorScreenPoint();
    if (this.mouse && p.x === this.mouse.x && p.y === this.mouse.y) return this.checkVideo(p);
    if (this.mouse) this.last.moved = Date.now();
    this.mouse = p;
    if (!this.atHome || !this.display) this.moveTo(screen.getDisplayNearestPoint(p));        // while it sleeps, the cat stays on its own screen
    this.tell("move", p.x, p.y);
  }
  moveTo(display) {
    if (this.display && same(this.display.bounds, display.bounds) && same(this.display.workArea, display.workArea)) return;
    this.display = display; const b = display.bounds;
    this.window.setBounds(b); this.window.setBounds(b);       // twice: the first one can use the scale of the old screen
    const area = this.area(); this.tell("area", b.x, b.y, area.width, area.height);
  }
  // The bed stands on top of the taskbar
  area() { const b = this.display.bounds, w = this.display.workArea; return { x: b.x, y: b.y, width: w.x + w.width - b.x, height: w.y + w.height - b.y }; }
  screensChanged() { this.display = this.mouse = null; }

  // Apps with their own title bar may not say that they move, but their place changes
  isCarrying() { const w = this.grabbed; return native.fileIsDragged() || (!!w && (native.isMoving(w.id) || !same(w.frame, native.windowRect(w.id)))); }
  // The bed would be in the way of a full-screen film, so it hides there
  checkFullScreen() {
    const front = native.front(), now = !!front && covers(screen.screenToDipRect(null, front.frame), this.display.bounds);
    if (now !== this.fullScreen) { this.fullScreen = now; this.sendBed(); this.window.moveTop(); }
  }
  checkVideo(point) {
    const { videoAfter, size, bed } = this.settings.now;
    if (this.atHome || this.buttonDown || Date.now() - this.last.moved < videoAfter * 1000 || !this.due("video", VIDEO_CHECK) || !native.videoPlays()) return;
    const window = native.windowAt(screen.dipToScreenPoint(point)); if (!window || window.id !== native.front()?.id) return;
    const place = asidePlace({ point, frame: screen.screenToDipRect(null, window.frame), area: this.area(), size, bed, fullScreen: this.fullScreen });
    if (place.kind === "nap") this.tell("nap"); else this.tell("aside", place.x, place.y, place.angle, place.edge);
  }
}
module.exports = { Follower };
