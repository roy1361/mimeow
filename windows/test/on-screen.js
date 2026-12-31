// Runs the real app and acts like a person: moves, clicks, scrolls, drags a window. Start with MIMEOW_TEST=<folder for pictures>.
const fs = require("node:fs"), path = require("node:path"), { execFile } = require("node:child_process"), { promisify } = require("node:util");
const { BrowserWindow, powerSaveBlocker, screen } = require("electron");
const WINDOWS = process.platform === "win32", OUT = process.env.MIMEOW_TEST, wait = ms => new Promise(done => setTimeout(done, ms));
const LEFT_DOWN = 2, LEFT_UP = 4, WHEEL = 0x800, results = [];

function hand() {
  const user = require("koffi").load("user32.dll"), set = user.func("bool __stdcall SetCursorPos(int x, int y)"), event = user.func("void __stdcall mouse_event(uint flags, uint x, uint y, int data, uintptr_t extra)");
  return { to: p => { const q = screen.dipToScreenPoint({ x: Math.round(p.x), y: Math.round(p.y) }); set(q.x, q.y); }, do: (flags, data = 0) => event(flags, 0, 0, data, 0) };
}
const check = (name, ok, info = "") => { results.push({ name, ok: !!ok, info }); console.log(`${ok ? "ok  " : "FAIL"} ${name} ${info}`); };
async function picture(name) {
  if (!WINDOWS) return;
  const file = path.join(OUT, name + ".png"), code = `Add-Type -AssemblyName System.Windows.Forms,System.Drawing; $b=[System.Windows.Forms.Screen]::PrimaryScreen.Bounds; $i=New-Object System.Drawing.Bitmap $b.Width,$b.Height; [System.Drawing.Graphics]::FromImage($i).CopyFromScreen($b.Location,[System.Drawing.Point]::Empty,$b.Size); $i.Save('${file}')`;
  await promisify(execFile)("powershell", ["-NoProfile", "-Command", code]);
}
async function until(test, ms = 5000) { const end = Date.now() + ms; while (Date.now() < end) { if (await test()) return true; await wait(40); } return false; }

async function onWindows({ follower, store, ask }) {
  const mouse = hand(), native = require("../src/native"), area = screen.getPrimaryDisplay().workArea;
  const other = new BrowserWindow({ x: 120, y: 80, width: 560, height: 420, title: "Another app", backgroundColor: "#ffffff" });
  await other.loadURL("data:text/html,<title>Another app</title><body style='font:20px sans-serif' onclick='document.title=\"clicked\"'>Another app"); other.show(); other.focus();
  mouse.to({ x: 200, y: 300 }); await wait(300); mouse.to({ x: 420, y: 330 });
  check("runs to the mouse", await until(async () => { const s = JSON.parse(await ask("mimeow.state()")); return Math.hypot(s.x - 420, s.y - 330) < 90; }), await ask("mimeow.state()")); await picture("1-follow");
  mouse.do(LEFT_DOWN); await wait(60); mouse.do(LEFT_UP);
  check("taps on a click", await until(() => ask("!!cat.action"), 1500));
  check("the click reaches the app below", await until(() => other.getTitle() === "clicked", 1500), other.getTitle());
  await until(async () => !(await ask("!!cat.action")));
  for (let i = 0; i < 6; i++) { mouse.do(WHEEL, -120); await wait(60); }
  check("rolls while you scroll", await until(() => ask("cat.rolling || cat.action === MOVES.Roll"), 1500));
  await wait(1500);
  const from = other.getBounds(); mouse.to({ x: from.x + 200, y: from.y + 14 }); await wait(500); mouse.do(LEFT_DOWN);
  for (let i = 1; i <= 25; i++) { mouse.to({ x: from.x + 200 + i * 5, y: from.y + 14 + i * 3 }); await wait(25); }
  check("both paws when you move a window", await ask("cat.carrying"), JSON.stringify(other.getBounds())); await picture("2-carry"); mouse.do(LEFT_UP); await wait(300);
  check("lets go again", !(await ask("!!cat.held")));
  check("no video at first", !native.videoPlays());
  const film = powerSaveBlocker.start("prevent-display-sleep"); check("notices a playing video", await until(() => native.videoPlays(), 3000));
  other.focus(); mouse.to({ x: other.getBounds().x + 200, y: other.getBounds().y + 200 });
  check("steps aside for a video", await until(() => ask("!!cat.aside"), 6000)); await wait(2500); await picture("3-aside"); powerSaveBlocker.stop(film);
  other.setFullScreen(true); check("hides the bed in full screen", await until(() => follower.fullScreen, 4000)); await picture("4-full"); other.setFullScreen(false); check("and brings it back", await until(() => !follower.fullScreen, 4000));
  mouse.to({ x: 300, y: 300 }); await wait(1200); follower.tell("goHome");
  check("goes to bed", await until(() => follower.atHome && ask("cat.home && cat.home.phase === 'curl'"), 12000)); await wait(500); await picture("5-bed");
  const bed = JSON.parse(await ask("JSON.stringify({ x: bed.x, y: bed.y })")); check("the bed is above the taskbar", bed.y < area.y + area.height && bed.x < area.x + area.width, JSON.stringify([bed, area]));
  other.destroy();
}
async function settingsWork({ store, showSettings, settings }) {
  showSettings(); const w = settings(), inside = code => w.webContents.executeJavaScript(code);
  check("settings open", await until(() => inside("document.body?.dataset.ready === 'yes'").catch(() => false), 8000));
  check("12 coats with pictures", await inside("[...document.querySelectorAll('.coats img')].filter(i => i.naturalWidth > 0).length") === 12);
  await inside("[...document.querySelectorAll('.coats button')].find(b => b.textContent === 'Calico').click()"); check("choosing a coat", await until(() => store.now.coat === "Calico") && await until(() => inside("document.querySelector('.coats [aria-pressed=true]').textContent === 'Calico'")));
  // Pictures first: they are public on GitHub, and the friend must stay a secret
  fs.writeFileSync(path.join(OUT, "6-settings.png"), (await w.webContents.capturePage()).toPNG());
  await inside("document.querySelector('main').scrollTo(0, 9999)"); await wait(200); fs.writeFileSync(path.join(OUT, "7-settings-end.png"), (await w.webContents.capturePage()).toPNG());
  const type = text => inside(`document.getElementById("code").value = ${JSON.stringify(text)}; document.getElementById("secret").requestSubmit(); new Promise(r => setTimeout(() => r(document.getElementById("answer").textContent), 400))`);
  check("a wrong code", (await type("dog")).startsWith("Nobody") && store.now.coat === "Calico"); await type(require("../src/choices").title("Friend")); check("the right code", store.now.coat === "Friend" && await inside("document.querySelectorAll('.coats img').length") === 13);
  await inside("document.getElementById('moves').value = 'Stretch'; document.getElementById('moves').onchange()"); await wait(700); check("trying a move", await inside("!!frame.contentWindow.eval('cat.action')"));
  store.change({ coat: "MiMeow", friendIsHere: false }); w.close(); await wait(300);
}
async function run(parts) {
  const { app, follower, store } = parts, errors = []; fs.mkdirSync(OUT, { recursive: true });
  follower.window.webContents.on("console-message", e => { if (e.level === "error") errors.push(e.message); });
  const ask = code => follower.window.webContents.executeJavaScript(code);
  try {
    check("the cat starts", await until(() => follower.ready && follower.window.isVisible(), 10000)); store.change({ coat: "MiMeow", friendIsHere: false, videoAfter: 1, bedAfter: 1_000_000 }); await wait(500);
    if (WINDOWS) await onWindows({ ...parts, ask }); else fs.writeFileSync(path.join(OUT, "1-cat.png"), (await follower.window.webContents.capturePage()).toPNG());
    await settingsWork(parts);
    check("the cat is back after the settings", await until(() => follower.window.isVisible())); check("no errors in the page", !errors.length, errors.join(" | "));
  } catch (problem) { check("no crash", false, problem.stack); }
  fs.writeFileSync(path.join(OUT, "results.json"), JSON.stringify(results, null, 2)); app.exit(results.every(r => r.ok) ? 0 : 1);
}
module.exports = { run };
