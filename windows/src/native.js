// What only Windows can tell us: mouse buttons and wheel, windows, and whether a video keeps the screen on.
// Only the mouse is registered. The keyboard is never watched.
const WM_INPUT = 0x00ff, RID_INPUT = 0x10000003, INPUT_SINK = 0x100, HEADER = 24;
const BUTTONS = [[0x1, "left", true], [0x2, "left", false], [0x4, "right", true], [0x8, "right", false]];
const WHEEL = 0x400 | 0x800, WHEEL_NOTCH = 120;
const ROOT = 2, FRAME_BOUNDS = 9, SWAPPED = 23, LEFT_KEY = 1, RIGHT_KEY = 2, EXECUTION_STATE = 16, DISPLAY_REQUIRED = 2;
const THREAD_INFO_SIZE = 72, IS_MOVING = 0x2;
const DESKTOP = new Set(["Progman", "WorkerW", "Shell_TrayWnd", "Shell_SecondaryTrayWnd"]);
const nothing = { listen() {}, leftIsDown: () => null, windowAt: () => null, windowRect: () => null, isMoving: () => false, front: () => null, fileIsDragged: () => false, videoPlays: () => false };

function windows() {
  const koffi = require("koffi"), user = koffi.load("user32.dll"), power = koffi.load("powrprof.dll"), dwm = koffi.load("dwmapi.dll");
  koffi.struct("POINT", { x: "long", y: "long" });
  koffi.struct("RECT", { left: "long", top: "long", right: "long", bottom: "long" });
  const register = user.func("bool __stdcall RegisterRawInputDevices(void *devices, uint count, uint size)");
  const rawInput = user.func("uint __stdcall GetRawInputData(intptr_t input, uint command, _Out_ void *data, _Inout_ uint *size, uint header)");
  const keyState = user.func("short __stdcall GetAsyncKeyState(int key)"), metric = user.func("int __stdcall GetSystemMetrics(int index)");
  const fromPoint = user.func("intptr_t __stdcall WindowFromPoint(POINT point)"), ancestor = user.func("intptr_t __stdcall GetAncestor(intptr_t window, uint kind)");
  const rectOf = user.func("bool __stdcall GetWindowRect(intptr_t window, _Out_ RECT *rect)"), foreground = user.func("intptr_t __stdcall GetForegroundWindow()");
  const className = user.func("int __stdcall GetClassNameW(intptr_t window, _Out_ uint16_t *name, int length)");
  const find = user.func("intptr_t __stdcall FindWindowW(str16 name, str16 title)"), visible = user.func("bool __stdcall IsWindowVisible(intptr_t window)");
  const threadOf = user.func("uint __stdcall GetWindowThreadProcessId(intptr_t window, void *process)"), threadInfo = user.func("bool __stdcall GetGUIThreadInfo(uint thread, _Inout_ void *info)");
  const frameOf = dwm.func("int __stdcall DwmGetWindowAttribute(intptr_t window, uint kind, _Out_ RECT *rect, uint size)");
  const powerInfo = power.func("int __stdcall CallNtPowerInformation(int level, void *in, uint inSize, _Out_ uint *out, uint outSize)");

  const box = r => ({ x: r.left, y: r.top, width: r.right - r.left, height: r.bottom - r.top });
  const windowRect = id => { const r = {}; return rectOf(id, r) ? box(r) : null; };
  const nameOf = id => { const text = Buffer.alloc(128), n = className(id, new Uint16Array(text.buffer, text.byteOffset, 64), 64); return text.toString("utf16le", 0, n * 2); };
  function describe(id) {                                     // without the invisible border Windows adds for resizing
    if (!id || DESKTOP.has(nameOf(id))) return null;
    const r = {}, frame = frameOf(id, FRAME_BOUNDS, r, 16) === 0 ? box(r) : windowRect(id);
    return frame && { id, frame };
  }
  return {
    /** window = an Electron window that receives the messages */
    listen(window, onButton, onWheel) {
      const device = Buffer.alloc(16); device.writeUInt16LE(1, 0); device.writeUInt16LE(2, 2); device.writeUInt32LE(INPUT_SINK, 4); window.getNativeWindowHandle().copy(device, 8);
      if (!register(device, 1, device.length)) throw new Error("Windows did not let MiMeow listen to the mouse buttons");
      const data = Buffer.alloc(64);
      window.hookWindowMessage(WM_INPUT, (_, handle) => {
        const size = [data.length], got = rawInput(handle.readBigInt64LE(0), RID_INPUT, data, size, HEADER);
        if (got === 0xffffffff || got < HEADER + 8 || data.readUInt32LE(0) !== 0) return;       // 0 = a mouse
        const flags = data.readUInt16LE(HEADER + 4); if (!flags) return;
        const swapped = metric(SWAPPED) !== 0;                // left-handed people swap the buttons
        for (const [bit, side, down] of BUTTONS) if (flags & bit) onButton((side === "left") !== swapped ? "left" : "right", down);
        if (flags & WHEEL) onWheel(Math.abs(data.readInt16LE(HEADER + 6)) / WHEEL_NOTCH);
      });
    },
    leftIsDown: () => (keyState(metric(SWAPPED) ? RIGHT_KEY : LEFT_KEY) & 0x8000) !== 0,
    windowAt: p => describe(ancestor(fromPoint({ x: Math.round(p.x), y: Math.round(p.y) }), ROOT)),
    front: () => describe(foreground()),
    windowRect,
    /** True while the user moves or resizes this window, also when Windows only shows an outline. */
    isMoving(id) { const info = Buffer.alloc(THREAD_INFO_SIZE); info.writeUInt32LE(THREAD_INFO_SIZE, 0); return threadInfo(threadOf(id, null), info) && (info.readUInt32LE(4) & IS_MOVING) !== 0; },
    fileIsDragged() { const picture = find("SysDragImage", null); return !!picture && visible(picture); },       // the small picture Windows shows under the mouse
    videoPlays() { const state = [0]; return powerInfo(EXECUTION_STATE, null, 0, state, 4) === 0 && (state[0] & DISPLAY_REQUIRED) !== 0; },      // players keep the screen on
  };
}
module.exports = process.platform === "win32" ? windows() : nothing;
