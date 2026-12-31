// MiMeow for Windows: a small cat that follows the mouse over the whole screen. The cat itself lives in cat.html.
const fs = require("node:fs/promises"), path = require("node:path");
const { app, BrowserWindow, Menu, Tray, ipcMain, nativeImage, protocol, screen, shell } = require("electron");
const choices = require("./choices"), { Store } = require("./store"), { Follower } = require("./follower");

const SHARED = app.isPackaged ? process.resourcesPath : path.join(__dirname, "../..");      // cat.html and the icon are shared with the Mac app
const PAGES = { "/cat.html": SHARED, "/preview.html": SHARED, "/settings.html": __dirname, "/settings.js": __dirname };
const TYPES = { ".html": "text/html; charset=utf-8", ".js": "text/javascript; charset=utf-8" };
const RULES = "default-src 'none'; script-src 'self' 'unsafe-inline' 'unsafe-eval'; style-src 'self' 'unsafe-inline'; img-src data: blob:; frame-src 'self'";      // nothing may go to the internet
const EDITABLE = new Set(["coat", "bed", "size", ...Object.keys(choices.TIMES)]);

let store, follower, tray, settingsWindow = null, hidden = false;
protocol.registerSchemesAsPrivileged([{ scheme: "mimeow", privileges: { standard: true, secure: true } }]);

async function page(request) {
  const name = new URL(request.url).pathname, folder = PAGES[name]; if (!folder) return new Response("Not found", { status: 404 });
  let text = await fs.readFile(path.join(folder, name === "/preview.html" ? "cat.html" : name), "utf8");
  // The small cat in the settings gets the mouse from its own page
  if (name === "/preview.html") text = text.replace("<style>", "<script>window.MIMEOW_APP = true;</script><style>").replace("cursor: none !important", "cursor: default");
  return new Response(text, { headers: { "content-type": TYPES[path.extname(name)], "content-security-policy": RULES } });
}

const forSettings = () => ({
  now: store.now, real: choices.realAnimals(store.now), more: choices.MORE, titles: { [choices.FRIEND]: choices.title(choices.FRIEND) }, moves: choices.movesFor(store.now.coat), friend: choices.FRIEND,
  times: choices.TIMES, never: choices.NEVER, normalSize: choices.NORMAL_SIZE, sizeRange: choices.SIZE_RANGE, opensAtLogin: app.getLoginItemSettings().openAtLogin,
});
function hiddenFriend(data) { return data.now.friendIsHere ? data : { ...data, titles: {} }; }

// The big cat stays away while the settings are open, so it is never in front of them
function showSettings() {
  if (settingsWindow) { settingsWindow.show(); return settingsWindow.focus(); }
  follower.pause();
  settingsWindow = new BrowserWindow({ width: 960, height: 720, minWidth: 800, minHeight: 560, title: "MiMeow Settings", icon: path.join(SHARED, "mimeow.png"), autoHideMenuBar: true, webPreferences: { preload: path.join(__dirname, "settings-preload.js"), sandbox: true } });
  settingsWindow.setMenu(null);
  settingsWindow.webContents.setWindowOpenHandler(() => ({ action: "deny" }));
  settingsWindow.webContents.on("will-navigate", event => event.preventDefault());
  settingsWindow.on("closed", () => { settingsWindow = null; if (!hidden) follower.resume(); });
  settingsWindow.loadURL("mimeow://app/settings.html");
}

function menu() {
  const { now } = store, coat = name => ({ label: choices.title(name), type: "radio", checked: name === now.coat, click: () => store.change({ coat: name }) });
  const canSleep = !settingsWindow && !hidden && (follower.atHome || (now.bed !== "none" && !follower.fullScreen));
  return Menu.buildFromTemplate([
    { label: "Settings…", click: showSettings }, { type: "separator" },
    { label: "Coat", submenu: [...choices.realAnimals(now), ...choices.MORE].map(coat) },
    { label: follower.atHome ? "Wake Up" : "Go to Bed", visible: canSleep, click: () => follower.tell(follower.atHome ? "wake" : "goHome") },
    { label: hidden ? "Show MiMeow" : "Hide MiMeow", click: () => { hidden = !hidden; if (hidden) follower.pause(); else if (!settingsWindow) follower.resume(); } },
    { type: "separator" }, { label: "MiMeow Website", click: () => shell.openExternal("https://heyhalo.tech/mimeow/") }, { label: "Quit MiMeow", click: () => app.quit() },
  ]);
}
function makeTray() {
  tray = new Tray(nativeImage.createFromPath(path.join(SHARED, "mimeow.png")).resize({ width: 32, height: 32, quality: "best" }));
  tray.setToolTip("MiMeow"); tray.on("click", showSettings); tray.on("right-click", () => tray.popUpContextMenu(menu()));
}

function listen() {
  const fromSettings = event => settingsWindow && event.sender === settingsWindow.webContents;
  ipcMain.on("home", (event, home) => { if (event.sender === follower.window.webContents) follower.heard(home === true); });
  ipcMain.handle("settings", event => fromSettings(event) ? hiddenFriend(forSettings()) : null);
  ipcMain.handle("set", (event, key, value) => { if (fromSettings(event) && EDITABLE.has(key)) store.change({ [key]: value }); });
  ipcMain.handle("code", (event, text) => fromSettings(event) && store.use(text) ? choices.title(choices.FRIEND) : null);
  ipcMain.handle("login", (event, on) => { if (fromSettings(event)) app.setLoginItemSettings({ openAtLogin: on === true }); return app.getLoginItemSettings().openAtLogin; });
}

if (!app.requestSingleInstanceLock()) app.quit();
else {
  app.on("second-instance", () => { if (follower) showSettings(); });      // opening the app a second time shows the settings
  app.on("window-all-closed", () => {});                                   // it lives in the taskbar corner
  app.setAppUserModelId("tech.heyhalo.mimeow");
  app.whenReady().then(() => {
    protocol.handle("mimeow", page);
    store = new Store(path.join(app.getPath("userData"), "settings.json"), () => { follower.apply(); settingsWindow?.webContents.send("changed", hiddenFriend(forSettings())); });
    follower = new Follower(store); listen(); makeTray();
    for (const change of ["display-added", "display-removed", "display-metrics-changed"]) screen.on(change, () => follower.screensChanged());
    follower.resume();
    if (process.env.MIMEOW_TEST) return require("../test/on-screen").run({ app, follower, store, showSettings, settings: () => settingsWindow });
    if (!store.now.welcomed) { store.change({ welcomed: true }); showSettings(); }          // new users would not know where to look
  }).catch(problem => { console.error(problem); app.exit(1); });
}
