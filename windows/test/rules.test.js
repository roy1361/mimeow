const test = require("node:test"), assert = require("node:assert/strict");
const fs = require("node:fs"), os = require("node:os"), path = require("node:path");
const { clean, movesFor, title, FRIEND } = require("../src/choices"), { asidePlace } = require("../src/place"), { Store } = require("../src/store");
const area = { x: 0, y: 0, width: 1920, height: 1040 }, base = { point: { x: 900, y: 400 }, area, size: 1, bed: "right", fullScreen: false };

test("broken settings become usual ones", () => {
  for (const bad of [null, 5, "x", [], { coat: "Tiger", bed: 7, size: "big", sitAfter: -1 }]) assert.equal(clean(bad).coat, "MiMeow");
  assert.equal(clean({ size: 99 }).size, 3.5999999999999996); assert.equal(clean({ size: NaN }).size, 1.2); assert.equal(clean({ coat: "Calico" }).coat, "Calico");
});
test("the friend stays secret until the name is typed", () => {
  const file = path.join(fs.mkdtempSync(path.join(os.tmpdir(), "mimeow-")), "settings.json"), store = new Store(file, () => {});
  assert.equal(clean({ coat: FRIEND }).coat, "MiMeow"); assert.equal(store.use("dog"), false); assert.equal(store.use(""), false);
  assert.equal(store.use(` ${title(FRIEND).toUpperCase()} `), true); assert.equal(new Store(file, () => {}).now.coat, FRIEND);
  assert.ok(!movesFor(FRIEND).includes("Wash")); assert.ok(movesFor("Black").includes("Wash"));
  fs.writeFileSync(file, "{broken"); assert.equal(new Store(file, () => {}).now.coat, "MiMeow");
});
test("beside a window that leaves space", () => {
  const p = asidePlace({ ...base, frame: { x: 100, y: 100, width: 1400, height: 800 } }); assert.deepEqual([p.kind, p.x, p.y, p.edge], ["aside", 1542, 886, false]);
});
test("a full window: to bed; a film: only the head peeks in", () => {
  assert.equal(asidePlace({ ...base, frame: area }).kind, "nap");
  assert.equal(asidePlace({ ...base, frame: area, bed: "none" }).edge, true);
  assert.deepEqual(asidePlace({ ...base, frame: area, fullScreen: true }).x, -6);
});
test("a second screen on the left keeps its own numbers", () => {
  const p = asidePlace({ ...base, point: { x: -900, y: 400 }, area: { ...area, x: -1920 }, frame: { x: -1500, y: 0, width: 1500, height: 900 } }); assert.equal(p.x, -1542);
});
