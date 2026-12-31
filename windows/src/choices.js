// Everything the user can choose. The same choices as in the Mac app (app/settings.swift).
const NEVER = 1_000_000;                                    // seconds; long enough to never happen
const FRIEND = "Friend";                                    // a secret friend, see the README
const FRIEND_NAME = Buffer.from("RHVvRHVv", "base64").toString();      // the code, not readable here on purpose

const REAL = ["MiMeow", "DaMewo", "MiMei"];                 // drawn from photos
const MORE = ["Black", "Tuxedo", "White", "Orange tabby", "Brown tabby", "Grey tabby", "Calico", "Siamese", "Blue-grey"];
const MOVES = ["Meow", "Purr", "Stretch", "Roll", "Wash", "Yarn ball", "Chase tail", "Play on back", "Both paws"];
const BEDS = ["left", "right", "none"];
const TIMES = {
  sitAfter: [2, 4, 8, 15, 30, NEVER], sleepAfter: [5, 9, 15, 30, 60, 300, NEVER],
  bedAfter: [10, 20, 30, 60, 120, 300, 600, 1800, NEVER], videoAfter: [1, 2, 3, 5, 10, NEVER],
};
const NORMAL_SIZE = 1.2, SIZE_RANGE = [0.5, 3];              // 1.2 is shown as 100%
const USUAL = { coat: REAL[0], bed: "right", size: NORMAL_SIZE, sitAfter: 4, sleepAfter: 9, bedAfter: 20, videoAfter: 2, friendIsHere: false, welcomed: false };

/** Keeps only what makes sense; everything else gets the usual value. */
function clean(raw) {
  const from = raw && typeof raw === "object" ? raw : {}, friendIsHere = from.friendIsHere === true;
  const coats = [...REAL, ...MORE, ...(friendIsHere ? [FRIEND] : [])];
  const oneOf = (list, key) => list.includes(from[key]) ? from[key] : USUAL[key];
  const size = Number.isFinite(from.size) ? Math.min(Math.max(from.size, SIZE_RANGE[0] * NORMAL_SIZE), SIZE_RANGE[1] * NORMAL_SIZE) : USUAL.size;
  const times = Object.fromEntries(Object.entries(TIMES).map(([key, list]) => [key, oneOf(list, key)]));
  return { coat: oneOf(coats, "coat"), bed: oneOf(BEDS, "bed"), size, ...times, friendIsHere, welcomed: from.welcomed === true };
}
const title = coat => coat === FRIEND ? FRIEND_NAME : coat;
const realAnimals = now => [...REAL, ...(now.friendIsHere ? [FRIEND] : [])];
const movesFor = coat => coat === FRIEND ? MOVES.filter(m => m !== "Wash") : MOVES;       // dogs do not wash themselves
const isCode = text => String(text).replace(/\s/g, "").toLowerCase() === FRIEND_NAME.toLowerCase();

module.exports = { NEVER, FRIEND, MORE, TIMES, NORMAL_SIZE, SIZE_RANGE, clean, title, realAnimals, movesFor, isCode };
