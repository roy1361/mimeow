const { contextBridge, ipcRenderer } = require("electron");
contextBridge.exposeInMainWorld("app", {
  load: () => ipcRenderer.invoke("settings"),
  set: (key, value) => ipcRenderer.invoke("set", key, value),
  code: text => ipcRenderer.invoke("code", text),
  openAtLogin: on => ipcRenderer.invoke("login", on),
  onChange: tell => ipcRenderer.on("changed", (_, now) => tell(now)),
});
