// MiMeow: a small cat that follows the mouse over the whole screen.
// The cat itself lives in cat.html. This app shows it in a see-through window and tells it where the mouse is.
import AppKit
import WebKit
import ServiceManagement
import IOKit.pwr_mgt

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, WKNavigationDelegate, NSMenuDelegate, WKScriptMessageHandler {
    private var panel: NSPanel!
    private var web: WKWebView!
    private var statusItem: NSStatusItem!
    private var timer: Timer?
    private var monitors: [Any] = []
    private var ready = false, paused = false, buttonDown = false
    private var lastMouse = NSPoint(x: -1, y: -1), lastScroll = Date.distantPast, lastRoll = Date.distantPast, scrollSum = 0.0
    private var currentScreen: NSRect = .zero
    private let store = UserDefaults.standard

    private let settings = CatSettings()
    private lazy var settingsWindow = SettingsWindow(settings: settings)
    private var coat: String { settings.coat }
    private var size: Double { settings.size }

    func applicationDidFinishLaunching(_ note: Notification) {
        let settings = WKWebViewConfiguration()
        settings.userContentController.addUserScript(WKUserScript(source: "window.MIMEOW_APP = true;", injectionTime: .atDocumentStart, forMainFrameOnly: true))
        settings.userContentController.add(self, name: "home")
        web = WKWebView(frame: .zero, configuration: settings)
        web.setValue(false, forKey: "drawsBackground")
        web.underPageBackgroundColor = .clear
        web.navigationDelegate = self
        web.autoresizingMask = [.width, .height]

        panel = NSPanel(contentRect: NSScreen.main?.frame ?? .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true               // every click goes to the window below
        panel.level = .screenSaver
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = web

        makeMenu()
        connectSettings()
        listenToBrowser()
        let page = Bundle.main.url(forResource: "cat", withExtension: "html")!
        web.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if let i = CommandLine.arguments.firstIndex(of: "--icon"), CommandLine.arguments.count > i + 1 { return saveIcon(to: CommandLine.arguments[i + 1]) }
        ready = true
        let p = flipped(NSEvent.mouseLocation)
        js("mimeow.coat('\(coat)'); mimeow.size(\(size)); \(settings.timesCode); mimeow.start(\(p.x), \(p.y));")
        sendBed()
        resume()
        if CommandLine.arguments.contains("--test-settings") { settingsWindow.show(); print("window \(settingsWindow.number ?? 0)"); fflush(stdout); testSettings() }
        else if CommandLine.arguments.count == 1 { welcome() }
        if CommandLine.arguments.contains("--test") { runTest() }
        if CommandLine.arguments.contains("--test-home") { testHome() }
        if CommandLine.arguments.contains("--test-video") { testVideo() }
        if CommandLine.arguments.contains("--test-film") { testFilm() }
    }
    // If macOS ever ends the web process, simply load the cat again
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { ready = false; webView.reload() }

    // MARK: Home

    private static let fullScreenCheck = 1.0
    private var atHome = false, fullScreen = false, lastFullScreenCheck = Date.distantPast
    private var bedChoice: String { settings.bed }

    // The cat tells us when it goes to bed and when it is back at the mouse
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        atHome = message.body as? Bool ?? false
        lastMouse = NSPoint(x: -1, y: -1)
    }

    private func sendBed() { js("mimeow.bed('\(bedChoice)', \(!fullScreen))") }

    // The bed would be in the way of a full-screen film, so it hides there
    private func checkFullScreen() {
        guard Date().timeIntervalSince(lastFullScreenCheck) > Self.fullScreenCheck else { return }
        lastFullScreenCheck = Date()
        guard let screen = NSScreen.screens.first(where: { $0.frame == currentScreen }) else { return }
        let corner = flipped(NSPoint(x: screen.frame.minX, y: screen.frame.maxY)), notch = screen.safeAreaInsets.top
        let whole = CGRect(origin: corner, size: screen.frame.size), belowNotch = CGRect(x: corner.x, y: corner.y + notch, width: whole.width, height: whole.height - notch)
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let now = windows.contains { info in info[kCGWindowLayer as String] as? Int == 0 && Self.idAndFrame(info).map { $0.frame == whole || $0.frame == belowNotch } == true }
        if now != fullScreen { fullScreen = now; sendBed() }
    }

    @objc private func toggleHome() { js(atHome ? "mimeow.wake()" : "mimeow.goHome()") }

    // MARK: Video under the mouse

    private static let videoCheck = 0.7
    private static let catWidth = 84.0, catFloor = 14.0       // in cat units, multiplied by the size
    private var lastMoved = Date(), lastVideoCheck = Date.distantPast

    private enum Aside { case beside(CGPoint, faceRight: Bool), edge(CGPoint, faceRight: Bool), bed }

    // Video players keep the screen awake. macOS lists which apps do that, no permission needed
    private func appsPlayingVideo() -> (pids: Set<pid_t>, helper: Bool) {
        var raw: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&raw) == kIOReturnSuccess, let all = raw?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else { return ([], false) }
        let types = ["PreventUserIdleDisplaySleep", "NoDisplaySleepAssertion"]
        var pids = Set<pid_t>(), helper = false
        for (pid, list) in all {
            for one in list where types.contains(one["AssertType"] as? String ?? "") && one["Process Name"] as? String != "caffeinate" {
                pids.insert(pid.int32Value)
                if let owner = one["AssertionOnBehalfOfPID"] as? NSNumber { pids.insert(owner.int32Value) }
                if NSRunningApplication(processIdentifier: pid.int32Value)?.activationPolicy != .regular { helper = true }      // Safari plays through a helper
            }
        }
        return (pids, helper)
    }

    // The Brave extension reports where videos play. Old reports are ignored
    private static let reportLife = 3.0, videoGap = 10.0
    private var reports: [Int: (videos: [CGRect], fromMouse: Bool, time: Date)] = [:]

    private func listenToBrowser() {
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(browserReport), name: BrowserLink.notification, object: nil, suspensionBehavior: .deliverImmediately)
    }
    @objc private func browserReport(_ note: Notification) {
        guard let text = note.object as? String, let report = try? JSONDecoder().decode(BrowserLink.Report.self, from: Data(text.utf8)) else { return }
        reports[report.tab] = report.videos.isEmpty ? nil : (report.videos.map(\.rect), report.fromMouse, Date())
    }
    private func reportedVideo(at point: CGPoint) -> CGRect? {
        reports = reports.filter { Date().timeIntervalSince($0.value.time) < Self.reportLife }
        return reports.values.lazy.flatMap { r in r.videos.map { r.fromMouse ? $0.offsetBy(dx: point.x, dy: point.y) : $0 } }.first { $0.contains(point) }
    }
    // Right next to the video, at its lower corner
    private func placeBeside(_ video: CGRect, mouse: CGPoint, in area: CGRect) -> Aside? {
        let need = Self.catWidth * size + Self.videoGap, right = area.maxX - video.maxX, left = video.minX - area.minX
        guard max(left, right) >= need else { return nil }
        let goRight = right >= need && (mouse.x > video.midX || left < need), y = min(video.maxY, area.maxY) - Self.catFloor * size
        return .beside(CGPoint(x: goRight ? video.maxX + need / 2 : video.minX - need / 2, y: y), faceRight: !goRight)
    }

    // Where should the cat go when a video plays under this point? nil = no video there
    private func asidePlace(for point: CGPoint) -> Aside? {
        let playing = appsPlayingVideo(), video = reportedVideo(at: point)
        guard video != nil || !playing.pids.isEmpty, let screen = NSScreen.screens.first(where: { $0.frame == currentScreen }) else { return nil }
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        guard let window = windows.first(where: { $0[kCGWindowLayer as String] as? Int == 0 && Self.idAndFrame($0)?.frame.contains(point) == true }),
              let frame = Self.idAndFrame(window)?.frame, let owner = (window[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
              video != nil || playing.pids.contains(owner) || (playing.helper && NSWorkspace.shared.frontmostApplication?.processIdentifier == owner) else { return nil }
        let area = CGRect(origin: flipped(NSPoint(x: screen.frame.minX, y: screen.frame.maxY)), size: screen.frame.size)
        let need = Self.catWidth * size, right = area.maxX - frame.maxX, left = frame.minX - area.minX, floor = min(frame.maxY, area.maxY) - Self.catFloor * size
        let nearRight = point.x > frame.midX
        if !fullScreen, let video, let place = placeBeside(video, mouse: point, in: area) { return place }
        if !fullScreen, max(left, right) >= need {                                  // free space next to the window
            let goRight = right >= need && (nearRight || left < need)
            return .beside(CGPoint(x: goRight ? frame.maxX + need / 2 : frame.minX - need / 2, y: floor), faceRight: !goRight)
        }
        if !fullScreen, bedChoice != "none" {
            guard area.maxY - frame.maxY > 45 * size else { return .bed }           // no free space at all: straight to bed
            let bedLeft = bedChoice == "left", x = bedLeft ? area.minX + 165 * size : area.maxX - 165 * size                    // next to its bed, below the window
            return .beside(CGPoint(x: x, y: area.maxY - 26 * size), faceRight: bedLeft)
        }
        return .edge(CGPoint(x: nearRight ? area.maxX + 6 * size : area.minX - 6 * size, y: area.maxY - Self.catFloor * size), faceRight: !nearRight)       // only the head peeks in
    }

    private func checkVideo(_ mouse: NSPoint) {
        guard !atHome, !buttonDown, Date().timeIntervalSince(lastMoved) > settings.videoAfter, Date().timeIntervalSince(lastVideoCheck) > Self.videoCheck else { return }
        lastVideoCheck = Date()
        switch asidePlace(for: flipped(mouse)) {
        case .beside(let p, let faceRight)?: js("mimeow.aside(\(p.x), \(p.y), \(faceRight ? 0.35 : Double.pi - 0.35), false)")
        case .edge(let p, let faceRight)?: js("mimeow.aside(\(p.x), \(p.y), \(faceRight ? 0.35 : Double.pi - 0.35), true)")
        case .bed?: js("mimeow.nap()")
        case nil: break
        }
    }

    // MARK: Mouse

    private func resume() {
        guard ready, !paused, !settingsWindow.isOpen, timer == nil else { return }
        currentScreen = .zero
        lastMouse = NSPoint(x: -1, y: -1)
        tick()
        panel.orderFrontRegardless()
        let t = Timer(timeInterval: 1.0 / 90, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        t.tolerance = 0.002
        RunLoop.main.add(t, forMode: .common)
        timer = t
        // Mouse buttons and scrolling only. Typing is never watched, so no special permission is needed.
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp, .scrollWheel]
        if let m = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] event in MainActor.assumeIsolated { self?.handle(event) } }) { monitors.append(m) }
    }

    private func pause() {
        timer?.invalidate(); timer = nil
        monitors.forEach(NSEvent.removeMonitor); monitors = []
        buttonDown = false; js("mimeow.release()")
        panel.orderOut(nil)
    }

    private func handle(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown: buttonWentDown(at: NSEvent.mouseLocation); js("mimeow.press(0)")
        case .rightMouseDown: js("mimeow.press(2)")
        case .leftMouseUp, .rightMouseUp: buttonDown = false; js("mimeow.release()")
        case .scrollWheel: scrolled(event)
        default: break
        }
    }

    // MARK: Scrolling = roll

    private static let rollAfter = 14.0                       // how much scrolling starts a roll (lower = more sensitive)
    private static let wheelNotch = 10.0                      // one click of a normal mouse wheel counts as this much
    private static let scrollPause = 0.35                     // after this pause a new scroll begins
    private static let tellEvery = 0.05                       // tell the cat "still scrolling" at most this often

    private func scrolled(_ event: NSEvent) {
        let now = Date(), amount = max(abs(event.scrollingDeltaY), abs(event.scrollingDeltaX))
        guard amount > 0 else { return }
        lastMoved = now                                       // scrolling counts as "not resting"
        if now.timeIntervalSince(lastScroll) > Self.scrollPause { scrollSum = 0 }
        lastScroll = now
        scrollSum += event.hasPreciseScrollingDeltas ? amount : max(1, amount) * Self.wheelNotch
        // Once it rolls, every bit of scrolling keeps it going, also while the page glides on
        guard scrollSum >= Self.rollAfter, now.timeIntervalSince(lastRoll) > Self.tellEvery else { return }
        lastRoll = now; js("mimeow.scroll()")
    }

    // MARK: Drawing, or moving a file or window?

    private static let checkEvery = 0.04
    private let dragBoard = NSPasteboard(name: .drag)
    private var dragCount = 0, carrying = false, lastCheck = Date.distantPast
    private var grabbed: (id: CGWindowID, frame: CGRect)?

    private func buttonWentDown(at point: NSPoint) {
        buttonDown = true; carrying = false
        dragCount = dragBoard.changeCount
        let p = flipped(point)
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        grabbed = windows.lazy.filter { $0[kCGWindowLayer as String] as? Int == 0 }.compactMap(Self.idAndFrame).first { $0.frame.contains(p) }
    }

    private static func idAndFrame(_ info: [String: Any]) -> (id: CGWindowID, frame: CGRect)? {
        guard let id = info[kCGWindowNumber as String] as? CGWindowID, let bounds = info[kCGWindowBounds as String] as? NSDictionary, let frame = CGRect(dictionaryRepresentation: bounds) else { return nil }
        return (id, frame)
    }

    // A dragged file changes the drag pasteboard (we only look at its counter, never at the content). A dragged window changes its frame
    private func isCarrying() -> Bool {
        if dragBoard.changeCount != dragCount { return true }
        guard let grabbed, let list = CGWindowListCopyWindowInfo(.optionIncludingWindow, grabbed.id) as? [[String: Any]], let now = list.first.flatMap(Self.idAndFrame) else { return false }
        return now.frame != grabbed.frame
    }

    private func checkCarrying() {
        guard buttonDown, !carrying, Date().timeIntervalSince(lastCheck) > Self.checkEvery else { return }
        lastCheck = Date()
        if isCarrying() { carrying = true; js("mimeow.carry()") }
    }

    private func tick() {
        // Some drags hide the "button up" message from us, so look at the button itself too
        if buttonDown, NSEvent.pressedMouseButtons & 1 == 0 { buttonDown = false; js("mimeow.release()") }
        checkCarrying(); checkFullScreen()
        let mouse = NSEvent.mouseLocation
        guard mouse != lastMouse else { return checkVideo(mouse) }
        if hypot(mouse.x - lastMouse.x, mouse.y - lastMouse.y) > 0, lastMouse.x >= 0 || currentScreen != .zero { lastMoved = Date() }
        lastMouse = mouse
        // While it sleeps, the cat stays on its own screen
        if !atHome || currentScreen == .zero, let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }), screen.frame != currentScreen {
            currentScreen = screen.frame
            panel.setFrame(screen.frame, display: true)
            let corner = flipped(NSPoint(x: screen.frame.minX, y: screen.frame.maxY))
            js("mimeow.area(\(corner.x), \(corner.y), \(screen.frame.width), \(screen.frame.height))")
        }
        let p = flipped(mouse)
        js("mimeow.move(\(p.x), \(p.y))")
    }

    // macOS counts from the bottom, web pages count from the top
    private func flipped(_ p: NSPoint) -> NSPoint { NSPoint(x: p.x, y: (NSScreen.screens.first?.frame.maxY ?? 0) - p.y) }
    private func js(_ code: String) { if ready { web.evaluateJavaScript(code + ";0", completionHandler: nil) } }

    // MARK: Menu

    private func makeMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "cat.fill", accessibilityDescription: "MiMeow") ?? NSImage(systemSymbolName: "pawprint.fill", accessibilityDescription: "MiMeow")
        let menu = NSMenu(); menu.delegate = self; statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === statusItem.menu else { return }
        menu.removeAllItems()
        menu.addItem(item("Settings…", #selector(openSettings)))
        menu.addItem(.separator())
        menu.addItem(submenu("Coat", settings.allCoats.map { name in let i = item(CatSettings.title(of: name), #selector(pickCoat)); i.representedObject = name; i.state = name == coat ? .on : .off; return i }))
        if !settingsWindow.isOpen, !paused, atHome || (bedChoice != "none" && !fullScreen) { menu.addItem(item(atHome ? "Wake Up" : "Go to Bed", #selector(toggleHome))) }
        menu.addItem(item(paused ? "Show MiMeow" : "Hide MiMeow", #selector(togglePause)))
        menu.addItem(.separator())
        menu.addItem(item("Quit MiMeow", #selector(quit)))
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem { let i = NSMenuItem(title: title, action: action, keyEquivalent: ""); i.target = self; return i }
    private func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem { let i = NSMenuItem(title: title, action: nil, keyEquivalent: ""), m = NSMenu(); items.forEach(m.addItem); i.submenu = m; return i }

    @objc private func togglePause() { paused.toggle(); paused ? pause() : resume() }
    @objc private func pickCoat(_ sender: NSMenuItem) { if let name = sender.representedObject as? String { settings.coat = name } }
    @objc private func openSettings() { settingsWindow.show() }

    // The big cat stays away while the settings are open, so it is never in front of them
    private func connectSettings() {
        settings.changed = { [weak self] in self?.applySettings() }
        settingsWindow.opened = { [weak self] in self?.pause() }
        settingsWindow.closed = { [weak self] in self?.resume() }
        // Without this menu, Cmd-W and Cmd-Q would do nothing
        let bar = NSMenu(), holder = NSMenuItem(), menu = NSMenu()
        menu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w")
        menu.addItem(withTitle: "Quit MiMeow", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        holder.submenu = menu; bar.addItem(holder); NSApp.mainMenu = bar
    }
    private func applySettings() { js("mimeow.coat('\(coat)'); mimeow.size(\(size)); \(settings.timesCode)"); sendBed(); settingsWindow.update() }

    // Opening the app a second time shows the settings
    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool { settingsWindow.show(); return false }
    // New users would not know where to look, so the settings open by themselves once
    private func welcome() {
        guard !store.bool(forKey: "welcomed") else { return }
        store.set(true, forKey: "welcomed"); settingsWindow.show()
    }
    @objc private func quit() { NSApp.terminate(nil) }

    // MARK: Tools for building and testing

    private func saveIcon(to path: String) {
        web.evaluateJavaScript("mimeow.icon()") { result, _ in
            if let text = result as? String, let data = Data(base64Encoded: String(text.dropFirst("data:image/png;base64,".count))) { try? data.write(to: URL(fileURLWithPath: path)) }
            NSApp.terminate(nil)
        }
    }

    // Pretends to move the mouse into the right corner, away again, and back
    private func testHome() {
        timer?.invalidate(); timer = nil
        let out = CommandLine.arguments.last!, w = Double(currentScreen.width), h = Double(currentScreen.height), start = Date(); var shots = 0, last = "", moved = false, changed = false
        js("mimeow.bed('right', true); mimeow.move(\(w - 500), \(h - 200))")
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated {
            guard let self else { return }
            let t = Date().timeIntervalSince(start), away = t < 1 || (t > 7 && t < 9) || t > 11
            self.js("mimeow.move(\(away ? w - 500 : w - 60), \(away ? h - 200 : h - 40))")
            self.web.evaluateJavaScript("mimeow.state()") { r, _ in let now = "\(r ?? "") home: \(self.atHome)"; if let s = now.split(separator: ",").first.map(String.init), s != last { last = s; print(String(format: "%.1fs", t), now); fflush(stdout) } }
            for (n, at) in [0.8, 1.75, 6.5, 20].enumerated() where t > at && shots == n {
                shots += 1
                self.web.takeSnapshot(with: nil) { image, _ in if let tiff = image?.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) { try? png.write(to: URL(fileURLWithPath: "\(out)/home\(n).png")) } }
            }
            if t > 11.5, !moved { moved = true; self.js("mimeow.goHome()") }
            if t > 15.5, !changed { changed = true; self.js("mimeow.bed('left', true)") }
            if t > 20.5 { print("fullscreen now:", self.fullScreen); NSApp.terminate(nil) }
        } }
    }

    // A window of our own pretends to be a full-screen film for a few seconds
    private func testFilm() {
        let film = NSWindow(contentRect: currentScreen, styleMask: [.borderless], backing: .buffered, defer: false)
        film.isReleasedWhenClosed = false; film.backgroundColor = .darkGray; film.setFrame(currentScreen, display: true); film.orderFrontRegardless()
        var id: IOPMAssertionID = 0
        IOPMAssertionCreateWithName("NoDisplaySleepAssertion" as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), "MiMeow test film" as CFString, &id)
        let middle = CGPoint(x: currentScreen.midX, y: currentScreen.midY), out = CommandLine.arguments.last!
        func report(_ note: String) {
            print(note, "| fullscreen", fullScreen, "| cat goes:", asidePlace(for: middle).map { "\($0)" } ?? "stays")
            web.evaluateJavaScript("mimeow.state()+' bed hidden '+bed.back.hidden+' aside '+(cat.aside?cat.aside.phase:'-')+' screen '+innerWidth") { r, _ in print("   ", r ?? ""); fflush(stdout) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [self] in
            report("film on"); if case .edge(let p, let right)? = asidePlace(for: middle) { js("mimeow.aside(\(p.x), \(p.y), \(right ? 0.35 : Double.pi - 0.35), true)") }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [self] in
            report("later"); web.takeSnapshot(with: nil) { image, _ in if let tiff = image?.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) { try? png.write(to: URL(fileURLWithPath: "\(out)/film.png")) } }
            film.orderOut(nil); IOPMAssertionRelease(id)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { report("film off"); DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { NSApp.terminate(nil) } }
    }

    // Prints what the app sees for the middle of every big window
    private func testVideo() {
        for step in 0..<6 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(step) * 1.0 + 0.5) { [self] in
                let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
                let big = windows.filter { $0[kCGWindowLayer as String] as? Int == 0 }.compactMap { w in Self.idAndFrame(w).map { ($0.frame, w[kCGWindowOwnerName as String] as? String ?? "") } }.first { $0.0.width > 400 && ($0.1.contains("Chrome") || $0.1.contains("Brave")) }
                let start = Date(), place = big.flatMap { asidePlace(for: CGPoint(x: $0.0.midX, y: $0.0.midY)) }
                print("reported videos:", reports.values.flatMap(\.videos), "->", reports.values.first?.videos.first.flatMap { asidePlace(for: CGPoint(x: $0.midX, y: $0.midY)) }.map { "\($0)" } ?? "-")
                print("browser window:", big?.1 ?? "-", big?.0 ?? .zero, "| video apps:", appsPlayingVideo(), "| cat goes:", place.map { "\($0)" } ?? "stays", "| ms", Int(Date().timeIntervalSince(start) * 1000), "| fullscreen", fullScreen); fflush(stdout)
                if step == 5 { NSApp.terminate(nil) }
            }
        }
    }

    private func testScrolling() {
        func scroll(_ unit: CGScrollEventUnit, _ amount: Int32, times: Int) -> Bool {
            lastRoll = .distantPast; scrollSum = 0; lastScroll = .distantPast
            for _ in 0..<times { if let e = CGEvent(scrollWheelEvent2Source: nil, units: unit, wheelCount: 1, wheel1: amount, wheel2: 0, wheel3: 0), let event = NSEvent(cgEvent: e) { handle(event) } }
            return lastRoll != .distantPast
        }
        print("roll: trackpad small", scroll(.pixel, 3, times: 6), "| tiny touch", scroll(.pixel, 1, times: 3), "| wheel 2 clicks", scroll(.line, 1, times: 2), "| up", scroll(.pixel, -5, times: 4))
    }

    private func testCarrying() {
        testScrolling()
        let w = NSWindow(contentRect: NSRect(x: 300, y: 300, width: 160, height: 90), styleMask: [.titled], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false; w.orderFrontRegardless()
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        let p = NSPoint(x: 380, y: 340)
        buttonWentDown(at: p); print("found my window:", grabbed?.id == CGWindowID(w.windowNumber), "| only drawing:", isCarrying())
        w.setFrameOrigin(NSPoint(x: 340, y: 320)); RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        print("window moved:", isCarrying()); w.close()
        buttonWentDown(at: p); let start = Date(); _ = isCarrying(); print("check takes ms:", Date().timeIntervalSince(start) * 1000)
        dragBoard.clearContents(); print("file drag:", isCarrying()); buttonDown = false; fflush(stdout)
    }

    private func testSettings() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [self] in
            print("big cat while open:", panel.isVisible)
            settingsWindow.test { [self] in
                settingsWindow.close(); print("big cat after closing:", panel.isVisible, "timer:", timer != nil)
                settingsWindow.show(); print("opened again:", settingsWindow.isOpen, "big cat:", panel.isVisible); fflush(stdout); NSApp.terminate(nil)
            }
        }
    }

    private func testSizes(_ out: String) {
        testCarrying()
        let saved = store.object(forKey: "size")
        for value in [0.5, 1.02, 3.0] {
            settings.percent = value
            web.evaluateJavaScript("draw(); size + ' canvas ' + canvas.style.width") { [settings] r, e in print("size", value, r ?? "", e ?? "", settings.percent); fflush(stdout) }
        }
        store.set(saved, forKey: "size")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { print("saved size after test:", self.size); fflush(stdout); NSApp.terminate(nil) }
    }

    // Moves a pretend mouse, prints what the cat does and saves pictures of the window
    private func runTest() {
        timer?.invalidate(); timer = nil
        let out = CommandLine.arguments.last!, start = Date(); var shots = 0, drew = false
        js("window.fps=0;(function f(){fps++;requestAnimationFrame(f)})()")
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 90, repeats: true) { [weak self] _ in MainActor.assumeIsolated {
            guard let self else { return }
            let t = Date().timeIntervalSince(start)
            if t < 2 { self.js("mimeow.move(\(area(200 + t * 450)), 400)") }
            if t > 4.2, t < 5 {                                       // pretend to drag
                if !drew { drew = true; self.js("mimeow.press(0)") }
                self.js("mimeow.move(\(area(1100 + sin(t * 9) * 60)), \(400 + cos(t * 9) * 40))")
            }
            for (n, at) in [1.5, 2.3, 3.6, 4.5].enumerated() where t > at && shots == n {
                shots += 1
                if n == 2 { self.js("mimeow.play('Meow')") }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    self.web.takeSnapshot(with: nil) { image, _ in
                        if let tiff = image?.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) { try? png.write(to: URL(fileURLWithPath: "\(out)/shot\(n).png")) }
                    }
                    self.web.evaluateJavaScript("mimeow.state()+' pictures '+fps") { r, e in print(String(format: "%.1fs", t), r ?? "", e ?? "", "visible:", self.panel.isVisible, "clickthrough:", self.panel.ignoresMouseEvents, self.panel.frame); fflush(stdout) }
                }
            }
            if t > 5 { self.timer?.invalidate(); self.testSizes(out) }
        } }
        // (helper for the pretend mouse)
        func area(_ x: Double) -> Double { Double(currentScreen.minX) + x }
    }
}

// Brave starts this program a second time as a messenger: it reads from the extension and passes the message on to the running cat
enum BrowserLink {
    static let notification = Notification.Name("com.roylim.mimeow.videos")
    private static let largestMessage = 64 * 1024

    struct Report: Codable { let tab: Int; let fromMouse: Bool; let videos: [Box] }        // fromMouse: measured from the mouse pointer
    struct Box: Codable { let x, y, w, h: Double; var rect: CGRect { CGRect(x: x, y: y, width: w, height: h) } }

    private static func readExactly(_ count: Int) -> Data? {
        var data = Data(capacity: count), buffer = [UInt8](repeating: 0, count: count)
        while data.count < count {
            let got = read(STDIN_FILENO, &buffer, count - data.count)
            if got > 0 { data.append(contentsOf: buffer[0..<got]) } else if got < 0, errno == EINTR || errno == EAGAIN { usleep(20_000) } else { return nil }
        }
        return data
    }

    // Each message: 4 bytes length, then JSON
    static func run() -> Never {
        while let head = readExactly(4) {
            let length = Int(head.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) })
            guard length > 0, length <= largestMessage, let body = readExactly(length) else { break }
            guard let report = try? JSONDecoder().decode(Report.self, from: body), let clean = try? JSONEncoder().encode(report) else { continue }
            DistributedNotificationCenter.default().postNotificationName(notification, object: String(decoding: clean, as: UTF8.self), userInfo: nil, deliverImmediately: true)
        }
        exit(0)
    }
}
if CommandLine.arguments.contains(where: { $0.hasPrefix("chrome-extension://") }) { BrowserLink.run() }

let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { AppDelegate() }
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
