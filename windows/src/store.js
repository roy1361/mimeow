// Saves what the user chose in a small file
const fs = require("node:fs");
const { clean, isCode, FRIEND } = require("./choices");

class Store {
  constructor(file, changed) { this.file = file; this.changed = changed; this.now = clean(this.read()); }
  read() { try { return JSON.parse(fs.readFileSync(this.file, "utf8")); } catch { return {}; } }      // no file yet, or a broken one: start fresh
  change(part) {
    this.now = clean({ ...this.now, ...part });
    try { fs.writeFileSync(this.file + ".part", JSON.stringify(this.now, null, 2)); fs.renameSync(this.file + ".part", this.file); }
    catch (problem) { console.error("Could not save the settings:", problem.message); }
    this.changed(this.now); return this.now;
  }
  /** The right code calls the secret friend. Capitals and spaces do not matter. */
  use(code) { if (!isCode(code)) return false; this.change({ friendIsHere: true, coat: FRIEND }); return true; }
}
module.exports = { Store };
