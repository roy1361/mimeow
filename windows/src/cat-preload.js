// Connects cat.html to the app. cat.html talks to "webkit" because the Mac app came first.
const { ipcRenderer } = require("electron");
window.MIMEOW_APP = true;
window.webkit = { messageHandlers: { home: { postMessage: home => ipcRenderer.send("home", home === true) } } };
ipcRenderer.on("cat", (_, name, ...values) => window.mimeow[name](...values));
