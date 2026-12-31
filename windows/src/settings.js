"use strict";
const $ = id => document.getElementById(id), frame = $("preview");
const SNAP = 0.04;                                            // the slider catches at 100%
const pictures = {};
let data = null;

const cat = () => frame.contentWindow.mimeow;
const name = seconds => seconds >= data.never ? "Never" : seconds < 60 ? `${seconds} second${seconds === 1 ? "" : "s"}` : `${seconds / 60} minute${seconds === 60 ? "" : "s"}`;
const option = (value, text) => Object.assign(document.createElement("option"), { value, textContent: text });

function tile(coat) {
  const button = document.createElement("button"), text = data.titles[coat] ?? coat;
  button.append(Object.assign(new Image(), { src: pictures[coat], alt: "" }), text);
  button.setAttribute("aria-pressed", coat === data.now.coat); button.onclick = () => app.set("coat", coat);
  return button;
}
function show(next) {
  const coatsChanged = !data || data.now.coat !== next.now.coat || data.real.length !== next.real.length;
  data = next; const { now } = data, percent = now.size / data.normalSize;
  if (coatsChanged) {
    const focused = document.activeElement?.closest(".coats");
    $("real").replaceChildren(...data.real.map(tile)); $("more").replaceChildren(...data.more.map(tile));
    if (focused) document.querySelector(".coats [aria-pressed=true]")?.focus();
    $("moves").replaceChildren(option("", "Choose"), ...data.moves.map(m => option(m, now.coat === data.friend && m === "Meow" ? "Woof" : m)));
  }
  $("size").value = percent; $("percent").value = Math.round(percent * 100) + "%"; $("bed").value = now.bed;
  for (const key in data.times) $(key).value = now[key];
  $("bedAfter").disabled = now.bed === "none"; $("login").checked = data.opensAtLogin;
  const c = cat(); c.coat(now.coat); c.size(now.size); c.bed(now.bed, true); c.times(now.sitAfter, now.sleepAfter, now.bedAfter);
}
// Asleep in its bed it would only wake up, so bring it out first
function play(move) { frame.contentWindow.eval("if (cat.home) { cat.home = null; canvas.classList.remove('inside'); mimeow.start(innerWidth * 0.55, innerHeight * 0.5) }"); cat().play(move); }

async function begin() {
  const first = await app.load();
  Object.assign(pictures, frame.contentWindow.eval("Object.fromEntries(Object.keys(COATS).map(n => [n, portrait(n).toDataURL()]))"));
  const page = frame.contentWindow, place = () => page.mimeow.area(0, 0, page.innerWidth, page.innerHeight);
  place(); page.addEventListener("resize", place); page.mimeow.start(page.innerWidth / 2, page.innerHeight / 2);
  [$("size").min, $("size").max] = first.sizeRange;
  for (const key in first.times) { data = first; $(key).replaceChildren(...first.times[key].map(s => option(s, name(s)))); $(key).onchange = () => app.set(key, Number($(key).value)); }
  data = null; show(first); app.onChange(show);
  $("size").oninput = () => { const v = Number($("size").value); app.set("size", (Math.abs(v - 1) < SNAP ? 1 : v) * data.normalSize); };
  $("bed").onchange = () => app.set("bed", $("bed").value);
  $("moves").onchange = () => { play($("moves").value); $("moves").value = ""; };
  $("login").onchange = async () => { $("login").checked = await app.openAtLogin($("login").checked); };
  $("secret").onsubmit = async event => {
    event.preventDefault(); const friend = await app.code($("code").value);
    $("answer").textContent = friend ? `${friend} is here!` : "Nobody came. Try another name."; $("code").value = "";
  };
  document.body.dataset.ready = "yes";
}
if (frame.contentDocument?.readyState === "complete" && frame.contentWindow.mimeow) begin(); else frame.addEventListener("load", begin, { once: true });
