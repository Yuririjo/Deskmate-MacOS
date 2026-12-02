import Cocoa
import SwiftUI
import ApplicationServices
import IOKit.hid
import ServiceManagement
import UserNotifications

// Remaps mouse buttons on macOS: middle, side buttons 4 and 5, and wheel tilt (left/right).
// Detects devices (Dispositivos.swift) and controls what each profile in profiles.json allows.
// shortcut: the event tap sees every mouse, with no per-device split. If it gets in the way of one mouse, filter by IOHIDDevice.

struct Acao {
    let nome: String
    var tecla: CGKeyCode? = nil
    var flags: CGEventFlags = []
    var midia: Int32? = nil      // media key (NX_KEYTYPE_*)
    var especial: String? = nil  // "duplo" (double click), "meio" (middle click) or "janela:esq|dir|max" (window snap)
}
let acoes: [String: Acao] = [
    "padrao": Acao(nome: t("Default (original behavior)")),
    "nada": Acao(nome: t("Disabled")),
    "mission": Acao(nome: "Mission Control", tecla: 126, flags: .maskControl),
    "janelas": Acao(nome: t("App windows"), tecla: 125, flags: .maskControl),
    "espacoEsq": Acao(nome: t("Space to the left"), tecla: 123, flags: .maskControl),
    "espacoDir": Acao(nome: t("Space to the right"), tecla: 124, flags: .maskControl),
    "desktop": Acao(nome: t("Show Desktop"), tecla: 103, flags: .maskSecondaryFn),
    "telaCheia": Acao(nome: t("Full screen / maximize window"), tecla: 3, flags: [.maskControl, .maskCommand]),
    "bloquear": Acao(nome: t("Lock screen"), tecla: 12, flags: [.maskControl, .maskCommand]),
    "spotlight": Acao(nome: "Spotlight", tecla: 49, flags: .maskCommand),
    "captura": Acao(nome: t("Screenshot (selection)"), tecla: 21, flags: [.maskCommand, .maskShift]),
    "copiar": Acao(nome: t("Copy"), tecla: 8, flags: .maskCommand),
    "colar": Acao(nome: t("Paste"), tecla: 9, flags: .maskCommand),
    "desfazer": Acao(nome: t("Undo"), tecla: 6, flags: .maskCommand),
    "fechar": Acao(nome: t("Close window"), tecla: 13, flags: .maskCommand),
    "voltar": Acao(nome: t("Back (previous page)"), tecla: 33, flags: .maskCommand),
    "avancar": Acao(nome: t("Forward (next page)"), tecla: 30, flags: .maskCommand),
    "novaAba": Acao(nome: t("New tab"), tecla: 17, flags: .maskCommand),
    "zoomMais": Acao(nome: t("Zoom in"), tecla: 24, flags: .maskCommand),
    "zoomMenos": Acao(nome: t("Zoom out"), tecla: 27, flags: .maskCommand),
    "zoomZero": Acao(nome: t("Reset zoom"), tecla: 29, flags: .maskCommand),
    "janelaEsq": Acao(nome: t("Window to the left half"), especial: "janela:esq"),
    "janelaDir": Acao(nome: t("Window to the right half"), especial: "janela:dir"),
    "janelaMax": Acao(nome: t("Window fills the screen"), especial: "janela:max"),
    "playPause": Acao(nome: t("Play / pause"), midia: 16),
    "proxima": Acao(nome: t("Next track"), midia: 17),
    "anterior": Acao(nome: t("Previous track"), midia: 18),
    "volMais": Acao(nome: "Volume +", midia: 0),
    "volMenos": Acao(nome: "Volume −", midia: 1),
    "mudo": Acao(nome: t("Mute"), midia: 7),
    "duplo": Acao(nome: t("Double click"), especial: "duplo"),
    "meio": Acao(nome: t("Middle click"), especial: "meio"),
]
// Actions grouped for the menus. The first two (default, disabled) stay at the top, outside any category.
let acoesFixas = ["padrao", "nada"]
let categorias: [(nome: String, icone: String, ids: [String])] = [
    ("Navigation", "arrow.left.arrow.right", ["voltar", "avancar", "novaAba", "fechar"]),
    ("Productivity", "doc.on.clipboard", ["copiar", "colar", "desfazer"]),
    ("System", "gearshape", ["spotlight", "captura", "bloquear"]),
    ("Windows and spaces", "macwindow.on.rectangle", ["mission", "janelas", "espacoEsq", "espacoDir", "desktop", "telaCheia", "janelaEsq", "janelaDir", "janelaMax"]),
    ("Media", "play.circle", ["playPause", "proxima", "anterior", "volMais", "volMenos", "mudo"]),
    ("Zoom", "plus.magnifyingglass", ["zoomMais", "zoomMenos", "zoomZero"]),
    ("Mouse clicks", "computermouse", ["duplo", "meio"]),
]

// Keys: "2" = middle button, "3" = button 4, "4" = button 5, "L"/"R" = wheel tilt.
// Value: action id, "abrir:<path>" (file, folder or app) or "url:<address>".
let botoes = [("2", t("Middle button")), ("3", t("Button 4 (rear side button)")), ("4", t("Button 5 (front side button)")),
              ("L", t("Tilt wheel left")), ("R", t("Tilt wheel right"))]
let iconesDosBotoes = ["2": "circle.circle", "3": "arrow.left.square", "4": "arrow.right.square", "L": "arrow.left", "R": "arrow.right"]
let arquivo = Perfis.pasta.appendingPathComponent("config.json")
var config: [String: String] = Dictionary(uniqueKeysWithValues: botoes.map { ($0.0, "padrao") })
if let d = try? Data(contentsOf: arquivo), let c = try? JSONDecoder().decode([String: String].self, from: d) { config.merge(c) { $1 } }
func salvar() {
    try? FileManager.default.createDirectory(at: arquivo.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? JSONEncoder().encode(config).write(to: arquivo)
}

// Events the app posts carry this mark so the key tap never remaps them (no loops).
let marcaPropria: Int64 = 0x444D
var engolidas = Set<Int64>() // key codes whose keyDown we swallowed
var tapAtivo: CFMachPort?
// Action for a key ("k:<keycode>" or "m:<media type>"), or nil when it keeps its default behavior.
// Only function keys (and media keys) can be remapped, never letters or numbers: a stale entry for another key is ignored.
let codigosDeFuncao = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111] // F1 to F12
func acaoMapeada(_ chave: String) -> String? {
    if chave.hasPrefix("k:"), !codigosDeFuncao.contains(Int(chave.dropFirst(2)) ?? -1) { return nil }
    if chave.hasPrefix("c:"), let v = config[chave], v != "nada", !v.hasPrefix("fn:") { return nil } // a device control only takes device functions
    return config[chave].flatMap { $0 == "padrao" ? nil : $0 }
}
// Functions a keyboard can give to a key (control ids), named by what they do. Easy-Switch keys are left out on purpose:
// they would move the keyboard away from this Mac. A control not listed here shows as "Function 0x....".
let funcoesDoAparelho: [Int: String] = [
    0x0A: "Calculator", 0x0E: "Mail", 0x3E: "Search", 0x53: "Back button", 0x56: "Forward button", 0x6E: "Show desktop", 0xAE: "Show desktop",
    0xBF: "Screen capture", 0xC7: "Brightness down", 0xC8: "Brightness up", 0xCE: "Back", 0xD4: "Search", 0xE0: "Mission Control",
    0xE2: "Keyboard backlight down", 0xE3: "Keyboard backlight up", 0xE4: "Previous track", 0xE5: "Play / pause", 0xE6: "Next track",
    0xE7: "Mute", 0xE8: "Volume down", 0xE9: "Volume up", 0xED: "DPI change", 0xFD: "DPI change", 0x103: "Dictation", 0x108: "Emoji",
    0x10A: "Screen capture", 0x117: "Delete", 0x118: "Home", 0x11C: "Mute microphone", 0x141: "Play / pause", 0x1A9: "Cut", 0x1AA: "Copy", 0x1AB: "Paste"]
let trocaDeHost: Set<Int> = [0xD1, 0xD2, 0xD3]
func nomeDaFuncao(_ cid: Int) -> String { funcoesDoAparelho[cid].map { t($0) } ?? tf("Function %@", String(format: "0x%04X", cid)) }
// Pressed control ids of a "diverted buttons" notification (feature index `idx`, event 0), or nil for any other report.
func cidsPressionados(_ r: [UInt8], idx: UInt8) -> Set<Int>? {
    guard r.count >= 12, r[2] == idx, r[3] == 0x00 else { return nil }
    return Set(stride(from: 4, to: 12, by: 2).map { Int(r[$0]) << 8 | Int(r[$0 + 1]) }.filter { $0 != 0 })
}

func teclaMidia(_ k: Int32) {
    for down in [true, false] {
        let flags = NSEvent.ModifierFlags(rawValue: down ? 0xa00 : 0xb00)
        let dados = Int((k << 16) | ((down ? 0xa : 0xb) << 8))
        let e = NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
                                   context: nil, subtype: 8, data1: dados, data2: -1)?.cgEvent
        e?.setIntegerValueField(.eventSourceUserData, value: marcaPropria)
        e?.post(tap: .cghidEventTap)
    }
}

func cliqueSintetico(_ tipo: String) {
    let pos = CGEvent(source: nil)?.location ?? .zero
    let (botao, down, up): (CGMouseButton, CGEventType, CGEventType) = tipo == "meio"
        ? (.center, .otherMouseDown, .otherMouseUp) : (.left, .leftMouseDown, .leftMouseUp)
    for estado in 1...(tipo == "duplo" ? 2 : 1) {
        for t in [down, up] {
            let e = CGEvent(mouseEventSource: nil, mouseType: t, mouseCursorPosition: pos, mouseButton: botao)
            e?.setIntegerValueField(.mouseEventClickState, value: Int64(estado))
            e?.setIntegerValueField(.eventSourceUserData, value: marcaPropria)
            e?.post(tap: .cghidEventTap)
        }
    }
}

// Snaps the front window (mode "esq" left, "dir" right or "max" full) with the Accessibility API. Coordinates: origin at the top-left corner.
func ajustarJanela(_ modo: String) {
    guard let app = NSWorkspace.shared.frontmostApplication else { return }
    let ax = AXUIElementCreateApplication(app.processIdentifier)
    var ref: CFTypeRef?
    guard AXUIElementCopyAttributeValue(ax, kAXFocusedWindowAttribute as CFString, &ref) == .success, let janela = ref else { return }
    let w = janela as! AXUIElement
    var pRef: CFTypeRef?
    var pos = CGPoint.zero
    if AXUIElementCopyAttributeValue(w, kAXPositionAttribute as CFString, &pRef) == .success, let v = pRef { AXValueGetValue(v as! AXValue, .cgPoint, &pos) }
    let alturaTotal = NSScreen.screens[0].frame.height
    let tela = NSScreen.screens.first { t in
        CGRect(x: t.frame.minX, y: alturaTotal - t.frame.maxY, width: t.frame.width, height: t.frame.height).contains(CGPoint(x: pos.x + 10, y: pos.y + 10))
    } ?? NSScreen.main ?? NSScreen.screens[0]
    let v = tela.visibleFrame
    var alvo = CGRect(x: v.minX, y: alturaTotal - v.maxY, width: v.width, height: v.height)
    if modo == "esq" { alvo.size.width /= 2 } else if modo == "dir" { alvo.origin.x += v.width / 2; alvo.size.width /= 2 }
    var p = alvo.origin, t = alvo.size
    // position, size, then position again: some apps move the window when it is resized
    if let a = AXValueCreate(.cgPoint, &p) { AXUIElementSetAttributeValue(w, kAXPositionAttribute as CFString, a) }
    if let b = AXValueCreate(.cgSize, &t) { AXUIElementSetAttributeValue(w, kAXSizeAttribute as CFString, b) }
    if let a = AXValueCreate(.cgPoint, &p) { AXUIElementSetAttributeValue(w, kAXPositionAttribute as CFString, a) }
}

func disparar(_ id: String) {
    if id.hasPrefix("abrir:") { NSWorkspace.shared.open(URL(fileURLWithPath: String(id.dropFirst(6)))); return }
    if id.hasPrefix("url:") { if let u = URL(string: String(id.dropFirst(4))) { NSWorkspace.shared.open(u) }; return }
    guard let a = acoes[id] else { return }
    if let m = a.midia { teclaMidia(m); return }
    if let e = a.especial { e.hasPrefix("janela:") ? ajustarJanela(String(e.dropFirst(7))) : cliqueSintetico(e); return }
    guard let k = a.tecla else { return }
    // arrow keys (123 to 126) only trigger system shortcuts if the event also carries Fn and "numeric pad"
    let seta = (123...126).contains(Int(k))
    let fonte = CGEventSource(stateID: .hidSystemState)
    for down in [true, false] {
        let e = CGEvent(keyboardEventSource: fonte, virtualKey: k, keyDown: down)
        e?.flags = seta ? a.flags.union([.maskSecondaryFn, .maskNumericPad]) : a.flags
        e?.setIntegerValueField(.eventSourceUserData, value: marcaPropria)
        e?.post(tap: .cghidEventTap)
    }
}

// Tells the window which button was pressed (to highlight it in the drawing). Kept off the tap path so the click is not delayed.
func destacar(_ chave: String) { DispatchQueue.main.async { NotificationCenter.default.post(name: .dmmBotao, object: chave) } }

var ultimaInclinacao = Date.distantPast
let callback: CGEventTapCallBack = { _, tipo, evento, _ in
    if tipo == .tapDisabledByTimeout || tipo == .tapDisabledByUserInput {
        if let t = tapAtivo { CGEvent.tapEnable(tap: t, enable: true) } // macOS turns a slow tap off; turn it back on
        return Unmanaged.passUnretained(evento)
    }
    if evento.getIntegerValueField(.eventSourceUserData) == marcaPropria { return Unmanaged.passUnretained(evento) }
    if tipo == .keyDown || tipo == .keyUp {
        let codigo = evento.getIntegerValueField(.keyboardEventKeycode), chave = "k:\(codigo)"
        if tipo == .keyUp { return engolidas.remove(codigo) != nil ? nil : Unmanaged.passUnretained(evento) } // only end what we started
        if codigosDeFuncao.contains(Int(codigo)), evento.getIntegerValueField(.keyboardEventAutorepeat) == 0 { destacar(chave) } // lights the key in the window, mapped or not
        // Never take a key held with Command, Control or Option: it would break shortcuts such as Cmd+Q.
        guard let id = acaoMapeada(chave), evento.flags.intersection([.maskCommand, .maskControl, .maskAlternate]).isEmpty else {
            return Unmanaged.passUnretained(evento)
        }
        if engolidas.insert(codigo).inserted, id != "nada" { disparar(id) } // a repeat finds it already in the set: no second action
        return nil
    }
    if tipo.rawValue == 14 { // system-defined: brightness, volume and play keys
        guard let ns = NSEvent(cgEvent: evento), ns.subtype.rawValue == 8 else { return Unmanaged.passUnretained(evento) }
        let chave = "m:\((ns.data1 & 0xFFFF0000) >> 16)", estado = ns.data1 & 0xFFFF
        guard let id = acaoMapeada(chave) else { return Unmanaged.passUnretained(evento) }
        if (estado & 0xFF00) >> 8 == 0xA, estado & 1 == 0 { destacar(chave); if id != "nada" { disparar(id) } } // key down, not auto-repeat
        return nil
    }
    if tipo == .scrollWheel {
        // wheel tilt = stepped horizontal scroll (not continuous, so trackpads are ignored)
        let h = evento.getIntegerValueField(.scrollWheelEventDeltaAxis2)
        guard evento.getIntegerValueField(.scrollWheelEventIsContinuous) == 0, h != 0 else { return Unmanaged.passUnretained(evento) }
        let chave = h > 0 ? "R" : "L" // confirmed by testing: positive delta = right
        destacar(chave)
        guard let id = config[chave], id != "padrao" else { return Unmanaged.passUnretained(evento) }
        if id != "nada", Date().timeIntervalSince(ultimaInclinacao) > 0.3 { ultimaInclinacao = Date(); disparar(id) }
        return nil
    }
    let n = String(evento.getIntegerValueField(.mouseEventButtonNumber))
    guard ["2", "3", "4"].contains(n) else { return Unmanaged.passUnretained(evento) }
    if tipo == .otherMouseDown { destacar(n) }
    guard let id = config[n], id != "padrao" else { return Unmanaged.passUnretained(evento) }
    if tipo == .otherMouseDown, id != "nada" { disparar(id) }
    return nil // swallow the original click (down and up)
}

// Vendor control channel over Bluetooth, for devices that speak it (Logitech and compatible keyboards; other brands, such as Dell, are read through the standard interfaces): long report 0x11, device index 0xFF. Each request gets a reply with the same feature index.
// Replies arrive on the main run loop. Off the main thread, `pedir` waits on a semaphore (up to 1.5 s); on the main thread it spins the run loop.
final class HIDPP {
    // The IOKit callback gets this box, not the object, so a callback in flight after `deinit` finds nothing instead of freed memory.
    private final class Caixa { weak var h: HIDPP? }
    private let gerente = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    private let d: IOHIDDevice
    private let buf = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
    private let caixa = Unmanaged.passRetained(Caixa())
    private let trava = NSLock()
    private let sinal = DispatchSemaphore(value: 0)
    private var respostas: [[UInt8]] = []
    var aoReceber: (([UInt8]) -> Void)? // every report, including notifications (runs on the main thread); set before the first report
    init?(_ vid: Int, _ pid: Int, aoReceber: (([UInt8]) -> Void)? = nil) {
        IOHIDManagerSetDeviceMatching(gerente, [kIOHIDVendorIDKey: vid, kIOHIDProductIDKey: pid] as CFDictionary)
        guard let dev = (IOHIDManagerCopyDevices(gerente) as? Set<IOHIDDevice>)?.first else { caixa.release(); buf.deallocate(); return nil }
        let r = IOHIDDeviceOpen(dev, IOOptionBits(kIOHIDOptionsTypeNone))
        if r != kIOReturnSuccess {
            // keyboards need the Input Monitoring permission: ask once
            if r == kIOReturnNotPermitted, IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeUnknown { IOHIDRequestAccess(kIOHIDRequestTypeListenEvent) }
            caixa.release(); buf.deallocate()
            return nil
        }
        d = dev
        self.aoReceber = aoReceber
        caixa.takeUnretainedValue().h = self
        IOHIDDeviceRegisterInputReportCallback(d, buf, 64, { ctx, _, _, _, id, rep, len in
            guard let ctx, id == 0x11, let h = Unmanaged<Caixa>.fromOpaque(ctx).takeUnretainedValue().h else { return }
            let quadro = Array(UnsafeBufferPointer(start: rep, count: len))
            h.trava.lock(); h.respostas.append(quadro); if h.respostas.count > 32 { h.respostas.removeFirst() }; h.trava.unlock()
            h.sinal.signal()
            h.aoReceber?(quadro)
        }, caixa.toOpaque())
        IOHIDDeviceScheduleWithRunLoop(d, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
    }
    deinit {
        IOHIDDeviceRegisterInputReportCallback(d, buf, 64, nil, nil)
        IOHIDDeviceUnscheduleFromRunLoop(d, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        IOHIDDeviceClose(d, IOOptionBits(kIOHIDOptionsTypeNone))
        let (c, b) = (caixa, buf)
        DispatchQueue.main.async { c.release(); b.deallocate() } // callbacks already queued run on the main thread: free after them
    }
    // A reply to this request: same feature index and our software id, or an error frame [.., 0xFF, feature index, ..] for it.
    private func achar(_ idx: UInt8) -> [UInt8]? {
        trava.lock(); defer { trava.unlock() }
        return respostas.first { $0.count >= 7 && (($0[2] == idx && ($0[3] & 0x0F) == 0x07) || ($0[2] == 0xFF && $0[3] == idx)) }
    }
    // Request on a feature index and function. Returns the reply report, or nil on error or silence. esperar: false sends and returns nil.
    @discardableResult
    func pedir(_ idx: UInt8, _ fn: UInt8, _ p: [UInt8] = [], esperar: Bool = true) -> [UInt8]? {
        trava.lock(); respostas = []; trava.unlock()
        var req = [UInt8](repeating: 0, count: 20); req[0] = 0x11; req[1] = 0xFF; req[2] = idx; req[3] = (fn << 4) | 0x07
        for (i, b) in p.prefix(16).enumerated() { req[4 + i] = b }
        guard IOHIDDeviceSetReport(d, kIOHIDReportTypeOutput, 0x11, req, 20) == kIOReturnSuccess, esperar else { return nil }
        let fim = Date().addingTimeInterval(1.5)
        while Date() < fim {
            if Thread.isMainThread { CFRunLoopRunInMode(.defaultMode, 0.05, false) } else { _ = sinal.wait(timeout: .now() + 0.05) }
            if let r = achar(idx) { return r[2] == 0xFF ? nil : r }
        }
        return nil
    }
    // Index of a feature in this device (IRoot.GetFeature), or nil when the device does not have it.
    func indice(_ feature: Int) -> UInt8? { pedir(0, 0, [UInt8(feature >> 8), UInt8(feature & 0xFF)]).flatMap { $0[4] == 0 ? nil : $0[4] } }
    // Every feature id the device declares (IFeatureSet 0x0001: fn0 = count, fn1 = id at an index). nil when it cannot be read.
    func recursos() -> [Int]? {
        guard let i = indice(0x0001), let n = pedir(i, 0).map({ Int($0[4]) }), n <= 64 else { return nil } // more than 64: not cached as complete
        var ids: [Int] = []
        for k in 1...max(1, n) where n > 0 {
            guard let v = pedir(i, 1, [UInt8(k)]) else { return nil }
            ids.append(Int(v[4]) << 8 | Int(v[5]))
        }
        return ids
    }
}

// Controls rarely change, so they are read once per device and kept (only touched from `filaHID` or `--list`).
var controlesLidos: [String: [Controle]] = [:]
var recursosLidos: [String: [Int]] = [:]
// What the device says it has (feature list), then only what it has: battery (0x1004 or 0x1000), top-row switch (0x40A3: the value is the
// second byte of the reply, 1 = media keys first) and the keys it declares (0x1B04, flags1: bit1 function key, bit4 reprogrammable,
// bit5 divertable). Reads only.
func lerHIDPP(_ vid: Int, _ pid: Int) -> (bateria: Int?, midiaPrimeiro: Bool?, controles: [Controle], recursos: [Int])? {
    guard let c = HIDPP(vid, pid) else { return nil }
    let chave = "\(vid):\(pid)"
    var rec = recursosLidos[chave] ?? []
    if rec.isEmpty, let r = c.recursos() { rec = r; recursosLidos[chave] = r }
    let tem = { (f: Int) in rec.isEmpty || rec.contains(f) } // feature list unreadable: try anyway
    var bat: Int? = nil
    if tem(0x1004), let r = c.indice(0x1004).flatMap({ c.pedir($0, 1) }) { bat = Int(r[4]) }
    else if tem(0x1000), let r = c.indice(0x1000).flatMap({ c.pedir($0, 0) }) { bat = Int(r[4]) }
    bat = bat.flatMap { (0...100).contains($0) ? $0 : nil }
    let fn = tem(0x40A3) ? c.indice(0x40A3).flatMap { c.pedir($0, 0) }.map { $0[5] == 1 } : nil
    var ctrls = controlesLidos[chave] ?? []
    if ctrls.isEmpty, tem(0x1B04), let r = c.indice(0x1B04), let n = c.pedir(r, 0).map({ Int($0[4]) }) {
        var completo = true
        for i in 0..<min(n, 32) {
            guard let v = c.pedir(r, 1, [UInt8(i)]), v.count >= 13 else { completo = false; continue }
            if v[8] & 0x02 != 0 { ctrls.append(Controle(cid: Int(v[4]) << 8 | Int(v[5]), posicao: Int(v[9]), reprogramavel: v[8] & 0x30 == 0x30)) }
        }
        if completo { controlesLidos[chave] = ctrls } // a read with a failed step is not kept: the next refresh tries again
    }
    return (bat, fn, ctrls.sorted { $0.posicao < $1.posicao }, rec)
}
// Writes the top-row switch. The keyboard keeps it, so it works on any Mac the keyboard connects to.
func definirTeclasDoTopo(_ d: Dispositivo, midiaPrimeiro valor: Bool) {
    filaHID.async {
        if let c = HIDPP(d.vid, d.pid), let i = c.indice(0x40A3) { c.pedir(i, 1, [0x00, valor ? 1 : 0]) }
        let s = lerTudo()
        DispatchQueue.main.async { aplicar(s) }
    }
}

// Function-key remapping with the "set reporting" request (feature 0x1B04):
// - a key set to a device function (`fn:<cid>`) gets that function as its target: the keyboard itself does the work, we are not in the loop;
// - a key set to "nada" is diverted to us and we ignore its presses.
// Both are temporary (a reconnect drops them), so every refresh sends them again. The first time a keyboard is seen, anything left by an
// earlier run (crash, kill) is cleared. A key's default target is the key itself; target 0 means "no change", so it never undoes anything.
// `desviados` lists keys that MAY be changed (a request without a reply counts), so a later "off" is always tried.
final class Desvio {
    static let unico = Desvio()
    private let trava = NSLock()
    private var con: [String: (HIDPP, UInt8)] = [:]    // under `trava`
    private var desviados: [String: Set<Int>] = [:]    // under `trava`
    private var indices: [String: UInt8] = [:]         // under `trava`: feature index of 0x1B04 per device
    private var limpos: Set<String> = []               // `filaHID` only
    private var pressionados: [String: Set<Int>] = [:] // main only

    // [control, flags, target]. Flags: bit0 divert, bit1 "apply the divert bit". Target = the key itself restores it.
    private func pacote(_ cid: Int, desvio: Bool = false, alvo: Int? = nil) -> [UInt8] {
        let a = alvo ?? cid
        return [UInt8(cid >> 8), UInt8(cid & 0xFF), desvio ? 0x03 : 0x02, UInt8(a >> 8), UInt8(a & 0xFF)]
    }

    func sincronizar() { // main thread: reads the settings, then does the slow device work off the main thread
        let alvos = dispositivosAchados.filter { !$0.controles.isEmpty }.map { d -> (Dispositivo, [Int: [UInt8]], Set<Int>) in
            let reprog = Set(d.controles.filter { $0.reprogramavel }.map { $0.cid })
            let validos = Set(d.controles.map { $0.cid }).subtracting(trocaDeHost)
            var queridos: [Int: [UInt8]] = [:]
            for cid in reprog {
                guard let v = acaoMapeada("c:\(cid)") else { continue }
                if v == "nada" { queridos[cid] = pacote(cid, desvio: true) }
                else if let alvo = Int(v.dropFirst(3)), validos.contains(alvo) { queridos[cid] = pacote(cid, alvo: alvo) } // validated: a stale value is ignored
            }
            return (d, queridos, reprog)
        }
        filaHID.async { self.aplicar(alvos) }
    }
    private func aplicar(_ alvos: [(Dispositivo, [Int: [UInt8]], Set<Int>)]) {
        for (d, queridos, reprog) in alvos {
            trava.lock(); let atuais = desviados[d.id] ?? []; var par = con[d.id]; trava.unlock()
            let primeira = !limpos.contains(d.id)
            let ids = Set(queridos.keys)
            if ids.isEmpty && atuais.isEmpty && !primeira { continue } // nothing mapped, nothing to undo
            if par == nil {
                let id = d.id
                guard let c = HIDPP(d.vid, d.pid, aoReceber: { [weak self] r in self?.receber(id, r) }), let i = c.indice(0x1B04) else { continue } // retry next refresh
                par = (c, i)
                trava.lock(); con[d.id] = par; indices[d.id] = i; trava.unlock()
            }
            guard let (c, i) = par else { continue }
            var falhou = false
            if primeira { // clear what an earlier run may have left
                for cid in reprog.subtracting(ids) { if c.pedir(i, 3, pacote(cid)) == nil { falhou = true; break } }
                if !falhou { limpos.insert(d.id) }
            }
            var depois = atuais.union(ids) // marked before sending: a late reply must not hide a divert
            trava.lock(); desviados[d.id] = depois; trava.unlock()
            if !falhou { for (_, p) in queridos { if c.pedir(i, 3, p) == nil { falhou = true; break } } }
            if !falhou { for cid in atuais.subtracting(ids) { if c.pedir(i, 3, pacote(cid)) != nil { depois.remove(cid) } else { falhou = true; break } } }
            trava.lock()
            desviados[d.id] = depois.isEmpty ? nil : depois
            if falhou || depois.isEmpty { con[d.id] = nil; indices[d.id] = nil } // stale or idle: close it, reopen on the next refresh
            trava.unlock()
            if falhou || depois.isEmpty { let id = d.id; DispatchQueue.main.async { self.pressionados[id] = nil } }
        }
    }
    private func receber(_ id: String, _ r: [UInt8]) { // main thread
        trava.lock(); let idx = indices[id]; trava.unlock()
        guard let idx, let agora = cidsPressionados(r, idx: idx) else { return }
        let novos = agora.subtracting(pressionados[id] ?? [])
        pressionados[id] = agora
        for cid in novos {
            let chave = "c:\(cid)"
            destacar(chave)
            if let a = acaoMapeada(chave), a != "nada" { disparar(a) }
        }
    }
    // Quit: ends every divert it may have started. Only sends, and never waits on the device queue: replies need the main run loop.
    func desligarTudo() {
        trava.lock(); let c = con, d = desviados; trava.unlock()
        for (id, (h, i)) in c { for cid in d[id] ?? [] { h.pedir(i, 3, pacote(cid), esperar: false) } }
    }
}

// Register read/write: request [0x12, ID, data, 0...] and the reply comes in the same report (byte 2 = value).
// shortcut: opens the device on every call. Always call off the main queue (the device may be slow to wake).
// Warning: a profile's write register changes the device configuration. Only call it with valid data.
func lerRegistro(_ vid: Int, _ pid: Int, _ id: UInt8, dado: UInt8 = 0) -> [UInt8]? {
    let m = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    IOHIDManagerSetDeviceMatching(m, [kIOHIDVendorIDKey: vid, kIOHIDProductIDKey: pid] as CFDictionary)
    IOHIDManagerOpen(m, IOOptionBits(kIOHIDOptionsTypeNone))
    defer { IOHIDManagerClose(m, IOOptionBits(kIOHIDOptionsTypeNone)) }
    guard let d = (IOHIDManagerCopyDevices(m) as? Set<IOHIDDevice>)?.first,
          IOHIDDeviceOpen(d, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess else { return nil }
    defer { IOHIDDeviceClose(d, IOOptionBits(kIOHIDOptionsTypeNone)) }
    var req = [UInt8](repeating: 0, count: 16); req[0] = 0x12; req[1] = id; req[2] = dado
    guard IOHIDDeviceSetReport(d, kIOHIDReportTypeFeature, 0x12, req, 16) == kIOReturnSuccess else { return nil }
    var buf = [UInt8](repeating: 0, count: 16); var len = 16
    guard IOHIDDeviceGetReport(d, kIOHIDReportTypeFeature, 0x12, &buf, &len) == kIOReturnSuccess,
          len >= 3, buf[0] == 0x12, buf[1] == id else { return nil }
    return buf
}

// The UI only reads the cache (dispositivosAchados and leituras); the real read runs on its own queue.
let filaHID = DispatchQueue(label: "deskmate.hid")
func aplicar(_ s: Snapshot) { dispositivosAchados = s.dispositivos; leituras = s.leituras; midiaPrimeiro = s.midiaPrimeiro; verificarBateria(); mudou(); Desvio.unico.sincronizar() }
func atualizarLeitura() { filaHID.async { let s = lerTudo(); DispatchQueue.main.async { aplicar(s) } } }

func nomeDaAcao(_ id: String) -> String {
    if id.hasPrefix("abrir:") { return t("Open: ") + ((id.dropFirst(6) as Substring).split(separator: "/").last.map(String.init) ?? "/") }
    if id.hasPrefix("url:") { return t("Page: ") + id.dropFirst(4) }
    if id.hasPrefix("fn:"), let cid = Int(id.dropFirst(3)) { return nomeDaFuncao(cid) }
    return acoes[id]?.nome ?? id
}

// Low battery alert (20% or less). It fires again only after the charge goes above 25%.
var avisouBateria = false
func verificarBateria() {
    guard config["avisoBateria"] == "1", let b = leitura.bateria else { return }
    if b > 25 { avisouBateria = false }
    guard b <= 20, !avisouBateria else { return }
    avisouBateria = true
    let c = UNMutableNotificationContent()
    c.title = tf("Device battery at %d%%", b); c.body = t("Charge it soon.")
    UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "bateria", content: c, trigger: nil))
}
func definirAvisoBateria(_ ligado: Bool) {
    if ligado { UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in } }
    config["avisoBateria"] = ligado ? "1" : "0"; salvar(); avisouBateria = false; mudou(); verificarBateria()
}
func definirMostrarBateria(_ ligado: Bool) { config["mostrarBateria"] = ligado ? "1" : "0"; salvar(); mudou() }

// Actions shared by the menu and the settings window.
func definirAcao(_ chave: String, _ id: String) { config[chave] = id; salvar(); mudou(); Desvio.unico.sincronizar() }
func restaurarTudo() { for chave in Array(config.keys) where chave.hasPrefix("k:") || chave.hasPrefix("m:") || chave.hasPrefix("c:") { config[chave] = "padrao" }; for (chave, _) in botoes { config[chave] = "padrao" }; salvar(); mudou(); Desvio.unico.sincronizar() }
// Writes the DPI level to the register defined by the device profile. Only accepts levels listed in the profile.
func definirNivelDPI(_ n: Int, _ d: Dispositivo? = nil) {
    guard let p = (d ?? dispositivoPrincipal)?.perfil, let escrita = p.dpiEscritaN, p.niveis.contains(where: { $0.0 == n }) else { return }
    filaHID.async {
        if lerRegistro(p.vidN, p.pidN, escrita, dado: UInt8(n)) == nil { print("Failed to set DPI") }
        atualizarLeitura()
    }
}
func alternarAberturaNoLogin() {
    do {
        if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() } else { try SMAppService.mainApp.register() }
    } catch { print("Failed to change launch at login: \(error)") }
    mudou()
}
func escolherArquivoPara(_ chave: String) {
    NSApp.activate(ignoringOtherApps: true)
    let p = NSOpenPanel()
    p.canChooseFiles = true; p.canChooseDirectories = true; p.allowsMultipleSelection = false
    p.message = t("Choose the file, folder or app this button will open")
    if p.runModal() == .OK, let u = p.url { definirAcao(chave, "abrir:" + u.path) }
}
func escolherPaginaPara(_ chave: String) {
    NSApp.activate(ignoringOtherApps: true)
    let a = NSAlert()
    a.messageText = t("Web page address")
    a.informativeText = t("Example: https://www.apple.com")
    let campo = NSTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 24)); a.accessoryView = campo
    a.addButton(withTitle: t("Save")); a.addButton(withTitle: t("Cancel"))
    guard a.runModal() == .alertFirstButtonReturn else { return }
    var t = campo.stringValue.trimmingCharacters(in: .whitespaces)
    if !t.contains("://") { t = "https://" + t }
    guard URL(string: t)?.host != nil else { return } // invalid address: do not save
    definirAcao(chave, "url:" + t)
}
func recarregarPerfis() { Perfis.carregar(); atualizarLeitura() }
func abrirPastaDePerfis() { Perfis.carregar(); NSWorkspace.shared.activateFileViewerSelecting([Perfis.arquivo]) }
// Copies a snippet ready to paste into profiles.json. It leaves registers empty: filling them requires knowing what each one does.
func copiarTrechoDePerfil(_ d: Dispositivo) {
    let trecho = """
    {
      "name": "\(d.nome)",
      "type": "\(d.tipo.rawValue.lowercased())",
      "vid": "0x\(String(format: "%04X", d.vid))",
      "pid": "0x\(String(format: "%04X", d.pid))"
    }
    """
    NSPasteboard.general.clearContents(); NSPasteboard.general.setString(trecho, forType: .string)
}

func abrirCafeDoApoio() { config["apoiou"] = "1"; salvar(); mudou(); NSWorkspace.shared.open(URL(string: "https://buymeacoffee.com/yuririjo")!) }

// Menu bar icon: the icon of the kind of device when every device is of one kind. With different kinds there is ONE drawn icon for "a whole
// setup" (monitor, keyboard and mouse), never a row of icons.
func iconeDaBarra(_ tipos: [TipoDispositivo]) -> NSImage? {
    let distintos = ordemDeTipos.filter { tipos.contains($0) }
    func simbolo(_ nome: String) -> NSImage? {
        NSImage(systemSymbolName: nome, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 15, weight: .regular))
    }
    if distintos.isEmpty { return simbolo("cable.connector") }
    if distintos.count == 1 { return simbolo(distintos[0].icone) }
    let img = NSImage(size: NSSize(width: 22, height: 18), flipped: false) { _ in
        NSColor.black.setStroke(); NSColor.black.setFill()
        let tela = NSBezierPath(roundedRect: NSRect(x: 3, y: 8, width: 16, height: 9), xRadius: 1.5, yRadius: 1.5); tela.lineWidth = 1.4; tela.stroke()
        let teclado = NSBezierPath(roundedRect: NSRect(x: 1, y: 1.5, width: 13, height: 4.5), xRadius: 1, yRadius: 1); teclado.lineWidth = 1.3; teclado.stroke()
        NSBezierPath(roundedRect: NSRect(x: 16, y: 1.5, width: 5, height: 4.5), xRadius: 2.2, yRadius: 2.2).fill()
        return true
    }
    img.isTemplate = true
    return img
}

var menuDaBarra: NSMenu?
func fecharMenuDaBarra() { menuDaBarra?.cancelTracking() }

final class Delegado: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    var tap: CFMachPort?
    var menuAberto = false
    var reconstruirDepois = false

    func applicationWillTerminate(_ n: Notification) { Desvio.unico.desligarTudo() }
    func applicationDidFinishLaunching(_ n: Notification) {
        Perfis.carregar()
        montarMenuPrincipal()
        montarMenu(); atualizarBarra()
        NotificationCenter.default.addObserver(forName: .dmmMudou, object: nil, queue: .main) { [weak self] _ in self?.aoMudar() }
        atualizarLeitura()
        Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { _ in atualizarLeitura() }
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary
        if !AXIsProcessTrustedWithOptions(opts) { // first run: the macOS dialog appears and the window guides the rest
            print("Waiting for Accessibility permission…"); Janela.mostrar()
        }
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] t in
            guard let self, AXIsProcessTrusted() else { return }
            if self.tap == nil { self.ligarTap() }
            if self.tap != nil { t.invalidate(); mudou() }
        }
    }

    func ligarTap() {
        let tipos: [CGEventType] = [.otherMouseDown, .otherMouseUp, .scrollWheel, .keyDown, .keyUp, CGEventType(rawValue: 14)!]
        let mask = tipos.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask, callback: callback, userInfo: nil)
        guard let tap else { print("Failed to create the event tap"); return }
        tapAtivo = tap
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        print("Event tap on")
    }

    // App main menu (invisible to menu bar users, but enables ⌘W, ⌘Q and ⌘, when the window is in front).
    func montarMenuPrincipal() {
        let raiz = NSMenu(), appItem = NSMenuItem(), am = NSMenu()
        am.addItem(withTitle: t("Open Deskmate…"), action: #selector(abrirAjustes), keyEquivalent: ",").target = self
        am.addItem(.separator())
        am.addItem(withTitle: t("Close window"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        am.addItem(withTitle: t("Quit Deskmate"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = am; raiz.addItem(appItem)
        NSApp.mainMenu = raiz
    }

    func aoMudar() {
        atualizarBarra()
        if menuAberto { reconstruirDepois = true } else { montarMenu() } // do not swap the menu while it is open
    }

    // Menu bar icon: the kind of device (or a pair when the kinds differ). The battery number shows only when there is a single device;
    // with several, each battery is in the menu and on the Home.
    func atualizarBarra() {
        guard let b = item.button else { return }
        let e = Estado.compartilhado
        let perifericos = e.dispositivos.filter { $0.tipo.periferico }
        b.image = e.permissao ? iconeDaBarra(perifericos.map { $0.tipo }) : NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: nil)
        b.appearsDisabled = e.permissao && perifericos.isEmpty
        var rotulo = e.permissao ? "Deskmate" : t("Deskmate: Accessibility permission missing")
        if e.permissao, !perifericos.isEmpty { rotulo += ": " + perifericos.map { $0.tipo.nome }.joined(separator: ", ") }
        if config["mostrarBateria"] != "0", perifericos.count == 1, let bat = e.lidos[perifericos[0].id]?.bateria {
            b.attributedTitle = NSAttributedString(string: " \(bat)%", attributes: [
                .foregroundColor: bat <= 20 ? NSColor.systemOrange : NSColor.labelColor, .font: NSFont.menuBarFont(ofSize: 0)])
            b.imagePosition = .imageLeading
            rotulo += tf(", battery %d percent", bat)
        } else {
            b.attributedTitle = NSAttributedString(string: ""); b.imagePosition = .imageOnly
        }
        b.setAccessibilityLabel(rotulo)
    }

    func itemComView<V: View>(_ v: V, _ largura: CGFloat, _ altura: CGFloat) -> NSMenuItem {
        let h = NSHostingView(rootView: v)
        h.frame = NSRect(x: 0, y: 0, width: largura, height: altura)
        h.autoresizingMask = [.width] // follows the menu width
        let i = NSMenuItem(); i.view = h
        return i
    }

    // One entry per detected device, each with a submenu of what that device can do. Mouse options only exist when a mouse is there.
    func montarMenu() {
        let menu = NSMenu()
        let ds = dispositivosAchados, e = Estado.compartilhado
        if ds.isEmpty { let m = NSMenuItem(title: t("No devices found"), action: nil, keyEquivalent: ""); m.isEnabled = false; menu.addItem(m) }
        var mouseJaTratado = false
        for d in ds {
            menu.addItem(itemDoAparelho(d, bat: e.lidos[d.id]?.bateria, comBotoes: d.tipo == .mouse && !mouseJaTratado))
            if d.tipo == .mouse { mouseJaTratado = true }
        }
        menu.addItem(.separator())
        let ajustes = NSMenuItem(title: t("Open Deskmate…"), action: #selector(abrirAjustes), keyEquivalent: ",")
        ajustes.target = self; ajustes.image = NSImage(systemSymbolName: "macwindow", accessibilityDescription: nil)
        menu.addItem(ajustes)
        let barra = NSMenuItem(title: t("Show battery in menu bar"), action: #selector(alternarBateriaNaBarra), keyEquivalent: "")
        barra.image = NSImage(systemSymbolName: "battery.100", accessibilityDescription: nil)
        barra.target = self; barra.state = config["mostrarBateria"] != "0" ? .on : .off
        menu.addItem(barra)
        // Always there, never loud: small and gray.
        let cafe = NSMenuItem(title: t("Buy me a coffee"), action: #selector(abrirCafe(_:)), keyEquivalent: "")
        cafe.attributedTitle = NSAttributedString(string: t("Buy me a coffee"), attributes: [.font: NSFont.menuFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor])
        cafe.target = self
        menu.addItem(cafe)
        menu.addItem(withTitle: t("Quit Deskmate"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.delegate = self
        item.menu = menu; menuDaBarra = menu
    }

    func itemDoAparelho(_ d: Dispositivo, bat: Int?, comBotoes: Bool) -> NSMenuItem {
        let sub = [d.tipo.nome, d.conexao].filter { !$0.isEmpty }.joined(separator: " · ") + (bat.map { " · \($0)%" } ?? "")
        let titulo = NSMutableAttributedString(string: d.nome, attributes: [.font: NSFont.menuFont(ofSize: 0)])
        titulo.append(NSAttributedString(string: "\n" + sub, attributes: [.font: NSFont.menuFont(ofSize: 11), .foregroundColor: (bat ?? 100) <= 20 ? NSColor.systemOrange : NSColor.secondaryLabelColor]))
        let pai = NSMenuItem(title: d.nome, action: nil, keyEquivalent: ""); pai.attributedTitle = titulo
        pai.image = NSImage(systemSymbolName: d.tipo.icone, accessibilityDescription: d.tipo.nome)
        guard d.gerenciavel, d.tipo != .teclado else { // nothing to customize: a plain item, no tree; it opens the device page
            pai.action = #selector(abrirAparelho(_:)); pai.target = self; pai.representedObject = d.id
            return pai
        }
        let m = NSMenu()
        if comBotoes {
            if !(dispositivoPrincipal?.perfil?.niveis.isEmpty ?? true) { m.addItem(itemComView(SeletorDPIMenu(), 290, 62)); m.addItem(.separator()) }
            for i in itensDeBotoes() { m.addItem(i) }
            m.addItem(.separator())
        }
        if d.tipo == .teclado, Estado.compartilhado.midia[d.id] != nil {
            let t1 = NSMenuItem(title: t("Media keys first (F1 to F12 need Fn)"), action: #selector(alternarTeclasDoTopo(_:)), keyEquivalent: "")
            t1.target = self; t1.representedObject = d.id; t1.state = Estado.compartilhado.midia[d.id] == true ? .on : .off
            m.addItem(t1)
        }
        let abrir = NSMenuItem(title: d.tipo == .teclado ? t("Keys") + "…" : t("Info") + "…", action: #selector(abrirAparelho(_:)), keyEquivalent: "")
        abrir.target = self; abrir.representedObject = d.id
        m.addItem(abrir)
        pai.submenu = m
        return pai
    }

    // The mouse button list (what each extra button does), as submenus.
    func itensDeBotoes() -> [NSMenuItem] {
        var lista: [NSMenuItem] = []
        for (chave, titulo) in botoes {
            let sub = NSMenu()
            func item(_ id: String) -> NSMenuItem {
                let m = NSMenuItem(title: acoes[id]!.nome, action: #selector(escolher(_:)), keyEquivalent: "")
                m.target = self; m.representedObject = [chave, id]
                m.state = config[chave] == id ? .on : .off
                return m
            }
            for id in acoesFixas { sub.addItem(item(id)) }
            sub.addItem(.separator())
            for c in categorias {
                let grupo = NSMenu()
                for id in c.ids { grupo.addItem(item(id)) }
                let g = NSMenuItem(title: t(c.nome), action: nil, keyEquivalent: "")
                g.image = NSImage(systemSymbolName: c.icone, accessibilityDescription: nil)
                g.state = c.ids.contains(config[chave] ?? "") ? .mixed : .off // marks the group that holds the current action
                g.submenu = grupo
                sub.addItem(g)
            }
            sub.addItem(.separator())
            for (rotulo, sel) in [(t("Open file, folder or app…"), #selector(escolherArquivo(_:))), (t("Open web page…"), #selector(escolherPagina(_:)))] {
                let m = NSMenuItem(title: rotulo, action: sel, keyEquivalent: ""); m.target = self; m.representedObject = chave
                sub.addItem(m)
            }
            let personalizada = config[chave]!.hasPrefix("abrir:") || config[chave]!.hasPrefix("url:")
            if personalizada { let m = NSMenuItem(title: "✓ " + nomeDaAcao(config[chave]!), action: nil, keyEquivalent: ""); m.isEnabled = false; sub.addItem(m) }
            let pai = NSMenuItem(title: "\(titulo): \(nomeDaAcao(config[chave]!))", action: nil, keyEquivalent: "")
            pai.image = NSImage(systemSymbolName: iconesDosBotoes[chave] ?? "computermouse", accessibilityDescription: nil)
            pai.submenu = sub
            lista.append(pai)
        }
        return lista
    }

    func menuWillOpen(_ menu: NSMenu) { menuAberto = true; atualizarLeitura() }
    func menuDidClose(_ menu: NSMenu) {
        menuAberto = false
        if reconstruirDepois { reconstruirDepois = false; montarMenu() }
    }

    @objc func escolher(_ s: NSMenuItem) { if let p = s.representedObject as? [String] { definirAcao(p[0], p[1]) } }
    @objc func escolherArquivo(_ s: NSMenuItem) { if let c = s.representedObject as? String { escolherArquivoPara(c) } }
    @objc func escolherPagina(_ s: NSMenuItem) { if let c = s.representedObject as? String { escolherPaginaPara(c) } }
    @objc func alternarBateriaNaBarra() { definirMostrarBateria(config["mostrarBateria"] == "0") }
    @objc func abrirCafe(_ s: NSMenuItem) { abrirCafeDoApoio() }
    @objc func abrirAparelho(_ s: NSMenuItem) {
        guard let id = s.representedObject as? String, let d = dispositivosAchados.first(where: { $0.id == id }) else { return }
        Janela.mostrar(.dispositivo(id), aba: d.tipo == .teclado ? .teclas : .info)
    }
    @objc func alternarTeclasDoTopo(_ s: NSMenuItem) {
        guard let id = s.representedObject as? String, let d = dispositivosAchados.first(where: { $0.id == id }) else { return }
        definirTeclasDoTopo(d, midiaPrimeiro: Estado.compartilhado.midia[id] != true)
    }
    @objc func abrirAjustes() { Janela.mostrar() }
}

setvbuf(stdout, nil, _IOLBF, 0) // real-time log
if let i = CommandLine.arguments.firstIndex(of: "--render"), i + 1 < CommandLine.arguments.count {
    _ = NSApplication.shared
    MainActor.assumeIsolated { renderizar(CommandLine.arguments[i + 1], demo: CommandLine.arguments.contains("--demo")) }
    exit(0)
}
if CommandLine.arguments.contains("--list") { // read-only: only reads the system registry
    Perfis.carregar()
    for d in detectarDispositivos() { print((d.tipo == .teclado ? "layout=\(formaDoTeclado(d).rawValue)/\(padraoDoTeclado(d).rawValue)  " : "") + "\(d.codigo)  \(d.tipo.rawValue)  \(d.nome)  [\(d.conexao)]  buttons=\(d.gerenciavel) profile=\(d.controlavel) battery=\(d.bateriaSistema.map(String.init) ?? "-") maker=\(d.nomeFabricante ?? "-") driver=\(d.driver.map { "\($0.bundle) (\($0.origem))" } ?? "-")" + (d.hidpp ? " hidpp=\(lerHIDPP(d.vid, d.pid).map { "features=[\($0.recursos.map { String(format: "%04X", $0) }.joined(separator: " "))] battery=\($0.bateria.map(String.init) ?? "-") mediaFirst=\($0.midiaPrimeiro.map { String($0) } ?? "-") keys=[\($0.controles.map { "F\($0.posicao)\($0.reprogramavel ? "" : "(fixed)")" }.joined(separator: " "))]" } ?? "no access")" : "")) }
    exit(0)
}
registrarFontes()
signal(SIGTERM, SIG_IGN) // quit through the normal path so every divert is undone
let fonteTerm = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
fonteTerm.setEventHandler { NSApp.terminate(nil) }
fonteTerm.resume()
print("started; Accessibility granted: \(AXIsProcessTrusted())")
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let del = Delegado(); app.delegate = del
app.run()
