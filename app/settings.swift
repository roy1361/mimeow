// The settings window: a play area where the cat follows the mouse, and next to it everything you can change.
import SwiftUI
import WebKit
import ServiceManagement

/// Everything the user can choose. Saved at once; `changed` tells the big cat about it.
@MainActor @Observable
final class CatSettings {
    static let coats = ["MiMeow", "DaMewo", "MiMei", "Black", "Tuxedo", "White", "Orange tabby", "Brown tabby", "Grey tabby", "Calico", "Siamese", "Blue-grey"]
    static let realCats = 3                                   // the first ones are drawn from photos
    static let friend = "Friend"                              // a secret dog: barks, and does not wash itself
    static let friendName = Data(base64Encoded: "RHVvRHVv").flatMap { String(data: $0, encoding: .utf8) } ?? friend      // the code, not readable here on purpose
    static let moves = ["Meow", "Purr", "Stretch", "Roll", "Wash", "Yarn ball", "Chase tail", "Play on back", "Both paws"]
    static let beds = [("Left corner", "left"), ("Right corner", "right"), ("No bed", "none")]
    static let never = 1_000_000.0                            // seconds; long enough to never happen
    static let sitTimes = [2.0, 4, 8, 15, 30, never], sleepTimes = [5.0, 9, 15, 30, 60, 300, never]
    static let bedTimes = [10.0, 20, 30, 60, 120, 300, 600, 1800, never], videoTimes = [1.0, 2, 3, 5, 10, never]
    static let normalSize = 1.2                               // shown as 100%
    static let sizeRange = 0.5...3.0                          // 50% to 300%
    private static let snapDistance = 0.04                    // the slider catches at 100%

    @ObservationIgnored var changed: () -> Void = {}
    @ObservationIgnored private let store = UserDefaults.standard

    var coat: String { didSet { store.set(coat, forKey: "coat"); changed() } }
    private(set) var friendIsHere: Bool { didSet { store.set(friendIsHere, forKey: "friendIsHere") } }
    var bed: String { didSet { store.set(bed, forKey: "bed"); changed() } }
    private(set) var size: Double { didSet { store.set(size, forKey: "size"); changed() } }
    var percent: Double {
        get { size / Self.normalSize }
        set { size = (abs(newValue - 1) < Self.snapDistance ? 1 : newValue) * Self.normalSize }
    }
    // Seconds without moving the mouse
    var sitAfter: Double { didSet { store.set(sitAfter, forKey: "sitAfter"); changed() } }
    var sleepAfter: Double { didSet { store.set(sleepAfter, forKey: "sleepAfter"); changed() } }
    var bedAfter: Double { didSet { store.set(bedAfter, forKey: "bedAfter"); changed() } }
    var videoAfter: Double { didSet { store.set(videoAfter, forKey: "videoAfter"); changed() } }
    private(set) var opensAtLogin = SMAppService.mainApp.status == .enabled
    private(set) var loginProblem: String?

    init() {
        let saved = store.string(forKey: "coat") ?? "", savedBed = store.string(forKey: "bed") ?? ""
        let here = store.bool(forKey: "friendIsHere"); friendIsHere = here
        coat = Self.coats.contains(saved) || (here && saved == Self.friend) ? saved : Self.coats[0]
        bed = Self.beds.contains { $0.1 == savedBed } ? savedBed : "right"
        size = store.object(forKey: "size") as? Double ?? Self.normalSize
        let time = { [store] (key: String, choices: [Double], usual: Double) in (store.object(forKey: key) as? Double).flatMap { choices.contains($0) ? $0 : nil } ?? usual }
        sitAfter = time("sitAfter", Self.sitTimes, 4); sleepAfter = time("sleepAfter", Self.sleepTimes, 9)
        bedAfter = time("bedAfter", Self.bedTimes, 20); videoAfter = time("videoAfter", Self.videoTimes, 2)
    }

    var realAnimals: [String] { Self.coats.prefix(Self.realCats) + (friendIsHere ? [Self.friend] : []) }
    var allCoats: [String] { realAnimals + Self.coats.dropFirst(Self.realCats) }
    static func title(of coat: String) -> String { coat == friend ? friendName : coat }
    /// The right code calls the secret friend. Capitals and spaces do not matter
    func use(code: String) -> Bool {
        guard code.filter({ !$0.isWhitespace }).lowercased() == Self.friendName.lowercased() else { return false }
        friendIsHere = true; coat = Self.friend; return true
    }
    var isDog: Bool { coat == Self.friend }
    var movesForCoat: [String] { isDog ? Self.moves.filter { $0 != "Wash" } : Self.moves }
    var timesCode: String { "mimeow.times(\(sitAfter), \(sleepAfter), \(bedAfter))" }

    func setOpensAtLogin(_ on: Bool) {
        loginProblem = nil
        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
        catch { loginProblem = error.localizedDescription }
        refreshLogin()
    }
    func refreshLogin() { opensAtLogin = SMAppService.mainApp.status == .enabled }
}

/// The small cat in the play area. Same cat.html as the big one, but it gets the mouse from the page itself.
@MainActor @Observable
final class PreviewCat: NSObject, WKNavigationDelegate {
    private(set) var portraits: [String: NSImage] = [:]
    @ObservationIgnored let web: WKWebView
    @ObservationIgnored private let settings: CatSettings
    @ObservationIgnored private var ready = false

    init(settings: CatSettings) {
        self.settings = settings
        let options = WKWebViewConfiguration()
        options.userContentController.addUserScript(WKUserScript(source: "window.MIMEOW_APP = true;", injectionTime: .atDocumentStart, forMainFrameOnly: true))
        web = WKWebView(frame: .zero, configuration: options)
        super.init()
        web.setValue(false, forKey: "drawsBackground")
        web.underPageBackgroundColor = .clear
        web.navigationDelegate = self
        web.setAccessibilityLabel("Play area. The cat follows the mouse here.")
        load()
    }
    private func load() {
        guard let page = Bundle.main.url(forResource: "cat", withExtension: "html") else { return }
        web.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        ready = true
        run("""
        document.head.insertAdjacentHTML('beforeend', '<style>*{cursor:default!important;user-select:none;-webkit-user-select:none}</style>');
        const fit = () => mimeow.area(0, 0, innerWidth, innerHeight); fit(); addEventListener('resize', fit);
        mimeow.start(innerWidth * 0.55, innerHeight * 0.5)
        """)
        update()
        web.evaluateJavaScript("Object.fromEntries(Object.keys(COATS).map(n => [n, portrait(n).toDataURL()]))") { [weak self] result, _ in
            guard let pictures = result as? [String: String] else { return }
            self?.portraits = pictures.compactMapValues { text in text.split(separator: ",").last.flatMap { Data(base64Encoded: String($0)) }.flatMap(NSImage.init(data:)) }
        }
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { ready = false; load() }

    func update() { run("mimeow.coat('\(settings.coat)'); mimeow.size(\(settings.size)); mimeow.bed('\(settings.bed)', true); \(settings.timesCode)") }
    // Asleep in its bed it would only wake up, so bring it out first
    func play(_ move: String) { run("if (cat.home) { cat.home = null; canvas.classList.remove('inside'); mimeow.start(innerWidth * 0.55, innerHeight * 0.5) } mimeow.play('\(move)')") }
    private func run(_ code: String) { if ready { web.evaluateJavaScript("{ \(code) } 0", completionHandler: nil) } }
}

private struct PlayArea: NSViewRepresentable {
    let web: WKWebView
    func makeNSView(context: Context) -> WKWebView { web }
    func updateNSView(_ view: WKWebView, context: Context) {}
}

/// Frosted glass: the windows behind shine through
private struct Glass: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView(); view.material = .hudWindow; view.blendingMode = .behindWindow; view.state = .active; return view
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

struct SettingsView: View {
    @Bindable var settings: CatSettings
    let preview: PreviewCat
    @Environment(\.colorScheme) private var scheme
    @State private var code = ""
    @State private var codeAnswer: String?
    private static let columns = [GridItem(.adaptive(minimum: 84), spacing: 6)]

    var body: some View {
        HStack(spacing: 0) {
            playSide
            Divider().ignoresSafeArea()
            choices.frame(width: 340).background { Color(nsColor: .windowBackgroundColor).ignoresSafeArea() }
        }
        .frame(minWidth: 800, minHeight: 560)
        .background { Glass().ignoresSafeArea() }
    }

    private var ground: Color { scheme == .dark ? Color(red: 0.24, green: 0.29, blue: 0.33) : Color(red: 0.80, green: 0.84, blue: 0.86) }

    private var playSide: some View {
        ZStack(alignment: .top) {
            PlayArea(web: preview.web)
            Text("Move your mouse in here to try the cat").font(.callout).foregroundStyle(.secondary).padding(.top, 16).allowsHitTesting(false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }

    private var choices: some View {
        Form {
            Section("Drawn from real photos") { grid(settings.realAnimals[...]) }
            Section("More coats") { grid(CatSettings.coats.dropFirst(CatSettings.realCats)) }
            Section {
                LabeledContent("Size") {
                    HStack {
                        Slider(value: $settings.percent, in: CatSettings.sizeRange).labelsHidden().accessibilityLabel("Cat size")
                        Text(settings.percent, format: .percent.precision(.fractionLength(0))).monospacedDigit().foregroundStyle(.secondary).frame(width: 44, alignment: .trailing)
                    }
                }
                Picker("Bed", selection: $settings.bed) { ForEach(CatSettings.beds, id: \.1) { Text($0.0).tag($0.1) } }
                LabeledContent("Try a move") { Menu("Choose") { ForEach(settings.movesForCoat, id: \.self) { move in Button(settings.isDog && move == "Meow" ? "Woof" : move) { preview.play(move) } } }.fixedSize() }
            }
            Section {
                time("Sit down after", $settings.sitAfter, CatSettings.sitTimes)
                time("Fall asleep after", $settings.sleepAfter, CatSettings.sleepTimes)
                time("Walk to bed after", $settings.bedAfter, CatSettings.bedTimes).disabled(settings.bed == "none")
                time("Move off a video after", $settings.videoAfter, CatSettings.videoTimes)
            } header: { Text("When the mouse rests") }
            Section {
                Toggle("Open at login", isOn: Binding(get: { settings.opensAtLogin }, set: { settings.setOpensAtLogin($0) }))
                if let problem = settings.loginProblem { Text(problem).font(.callout).foregroundStyle(.red) }
            }
            Section {
                HStack {
                    TextField("Secret code", text: $code, prompt: Text("Type a name")).onSubmit(tryCode)
                    Button("Enter", action: tryCode).disabled(code.isEmpty)
                }
                if let codeAnswer { Text(codeAnswer).font(.callout).foregroundStyle(.secondary) }
            } footer: {
                Text("The cat on your screen waits until you close this window.").font(.callout).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func tryCode() {
        codeAnswer = settings.use(code: code) ? "\(CatSettings.friendName) is here!" : "Nobody came. Try another name."
        code = ""
    }
    private func time(_ title: String, _ value: Binding<Double>, _ choices: [Double]) -> some View {
        Picker(title, selection: value) { ForEach(choices, id: \.self) { Text(Self.name(of: $0)).tag($0) } }
    }
    private static func name(of seconds: Double) -> String {
        if seconds >= CatSettings.never { return "Never" }
        if seconds < 60 { return seconds == 1 ? "1 second" : "\(Int(seconds)) seconds" }
        return seconds == 60 ? "1 minute" : "\(Int(seconds / 60)) minutes"
    }

    private func grid(_ names: ArraySlice<String>) -> some View {
        LazyVGrid(columns: Self.columns, spacing: 6) { ForEach(names, id: \.self, content: tile) }
    }
    private func tile(_ name: String) -> some View {
        let chosen = name == settings.coat
        return Button { settings.coat = name } label: {
            VStack(spacing: 2) {
                Group { if let picture = preview.portraits[name] { Image(nsImage: picture).resizable().scaledToFit() } else { Color.clear } }.frame(width: 54, height: 58)
                Text(CatSettings.title(of: name)).font(.callout).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 6)
            .background(ground.opacity(chosen ? 0.9 : 0.35), in: .rect(cornerRadius: 9))
            .overlay { if chosen { RoundedRectangle(cornerRadius: 9).strokeBorder(Color.accentColor, lineWidth: 2) } }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// Owns the window. `opened` and `closed` let the app hide the big cat meanwhile.
@MainActor
final class SettingsWindow: NSObject, NSWindowDelegate {
    private let settings: CatSettings
    private var window: NSWindow?, preview: PreviewCat?
    var opened: () -> Void = {}, closed: () -> Void = {}
    var isOpen: Bool { window != nil }
    var number: Int? { window?.windowNumber }

    init(settings: CatSettings) { self.settings = settings }

    func show() {
        if window == nil { make(); opened() }
        settings.refreshLogin()
        NSApp.activate(); window?.makeKeyAndOrderFront(nil)
    }
    func update() { preview?.update() }
    // For --test-settings: a pretend mouse inside the play area, then the cat's place is printed
    func test(done: @escaping () -> Void) {
        guard let window, let web = preview?.web else { return }
        for i in 0...60 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) / 60) {
                let p = web.convert(NSPoint(x: 100 + 4 * i, y: 200), to: nil)
                if let e = NSEvent.mouseEvent(with: .mouseMoved, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 0, pressure: 0) { web.mouseMoved(with: e) }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { web.evaluateJavaScript("mimeow.state() + ' mouse ' + pointer.x + ',' + pointer.y") { r, e in print(r ?? "", e ?? ""); fflush(stdout); done() } }
    }
    func close() { window?.close() }

    private func make() {
        let cat = PreviewCat(settings: settings), w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 940, height: 800), styleMask: [.titled, .closable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        w.title = "MiMeow Settings"; w.isReleasedWhenClosed = false; w.delegate = self
        w.titlebarAppearsTransparent = true; w.isOpaque = false; w.backgroundColor = .clear
        w.contentView = NSHostingView(rootView: SettingsView(settings: settings, preview: cat))
        w.center(); w.setFrameAutosaveName("Settings")
        window = w; preview = cat
    }
    func windowWillClose(_ note: Notification) { window?.contentView = nil; window = nil; preview = nil; closed() }
}
