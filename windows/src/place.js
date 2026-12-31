// Where should the cat go while a video plays under the mouse? Same rules as the Mac app.
const CAT_WIDTH = 84, CAT_FLOOR = 14, ROOM_BELOW = 45;       // in cat units, multiplied by the size
const FACE_RIGHT = 0.35, FACE_LEFT = Math.PI - 0.35;

/** frame = the window with the video, area = the part of the screen the cat may use. All { x, y, width, height }. */
function asidePlace({ point, frame, area, size, bed, fullScreen }) {
  const end = r => ({ right: r.x + r.width, bottom: r.y + r.height }), f = end(frame), a = end(area);
  const need = CAT_WIDTH * size, right = a.right - f.right, left = frame.x - area.x;
  const nearRight = point.x > frame.x + frame.width / 2, face = goRight => goRight ? FACE_LEFT : FACE_RIGHT;
  if (!fullScreen && Math.max(left, right) >= need) {         // free space next to the window
    const goRight = right >= need && (nearRight || left < need);
    return { kind: "aside", x: goRight ? f.right + need / 2 : frame.x - need / 2, y: Math.min(f.bottom, a.bottom) - CAT_FLOOR * size, angle: face(goRight), edge: false };
  }
  if (!fullScreen && bed !== "none") {
    if (a.bottom - f.bottom <= ROOM_BELOW * size) return { kind: "nap" };                 // no free space at all: straight to bed
    const bedLeft = bed === "left";                           // next to its bed, below the window
    return { kind: "aside", x: bedLeft ? area.x + 165 * size : a.right - 165 * size, y: a.bottom - 26 * size, angle: face(!bedLeft), edge: false };
  }
  return { kind: "aside", x: nearRight ? a.right + 6 * size : area.x - 6 * size, y: a.bottom - CAT_FLOOR * size, angle: face(nearRight), edge: true };       // only the head peeks in
}
module.exports = { asidePlace };
