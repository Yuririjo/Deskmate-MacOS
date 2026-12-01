import Carbon
import CoreGraphics
import Foundation
import IOKit.hid

// Keyboard drawings are built here, from the shape of the keyboard. No photo of any product is used.
// shortcut: legends are US QWERTY for every standard, and the tall ISO Enter and numpad Enter/+ are drawn as flat keys; draw the real shapes when someone needs them.
enum FormaTeclado: String, CaseIterable, Identifiable {
    case mini, tkl, completo
    var id: String { rawValue }
    var nome: String { self == .mini ? t("Compact (no numpad)") : self == .tkl ? t("Tenkeyless") : t("Full size (numpad)") }
}
enum PadraoTeclado: String, CaseIterable, Identifiable {
    case ansi, iso, abnt2
    var id: String { rawValue }
    var nome: String { self == .ansi ? t("ANSI (US)") : self == .iso ? t("ISO (Europe)") : t("ABNT2 (Brazil)") }
}

// What the keyboard says about itself, read once and kept: the HID country code and the key usages its report descriptor declares.
// Reading needs no open device, so it asks for no permission.
private var sinais: [String: (pais: Int, usos: Set<Int>)] = [:]
private func sinaisDoTeclado(_ d: Dispositivo) -> (pais: Int, usos: Set<Int>) {
    if let s = sinais[d.id] { return s }
    let m = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    IOHIDManagerSetDeviceMatching(m, [kIOHIDVendorIDKey: d.vid, kIOHIDProductIDKey: d.pid, kIOHIDPrimaryUsagePageKey: 1, kIOHIDPrimaryUsageKey: 6] as CFDictionary)
    var r: (pais: Int, usos: Set<Int>) = (0, [])
    for dev in (IOHIDManagerCopyDevices(m) as? Set<IOHIDDevice>) ?? [] { // a keyboard can expose several interfaces: merge them
        if r.pais == 0 { r.pais = (IOHIDDeviceGetProperty(dev, kIOHIDCountryCodeKey as CFString) as? Int) ?? 0 }
        let els = (IOHIDDeviceCopyMatchingElements(dev, [kIOHIDElementUsagePageKey: 7] as CFDictionary, IOOptionBits(kIOHIDOptionsTypeNone)) as? [IOHIDElement]) ?? []
        for e in els { let u = Int(IOHIDElementGetUsage(e)); if u < 0xE0 { r.usos.insert(u) } }
    }
    if !r.usos.isEmpty { sinais[d.id] = r } // an empty read is not kept: try again
    return r
}

// Size: from the descriptor when it lists only the keys the keyboard has (many list all 256 usages, and then it says nothing),
// else from the product name, else full size.
func formaDoTeclado(_ d: Dispositivo) -> FormaTeclado {
    if let c = cacheForma[d.id] { return c }
    let r = calcularForma(d)
    if sinais[d.id] != nil { cacheForma[d.id] = r } // the guess from the name alone is not kept: the descriptor may show up later
    return r
}
private var cacheForma: [String: FormaTeclado] = [:], cachePadrao: [String: PadraoTeclado] = [:]
private func calcularForma(_ d: Dispositivo) -> FormaTeclado {
    let u = sinaisDoTeclado(d).usos
    if !u.isEmpty, u.count < 200 {
        return u.contains { (0x53...0x63).contains($0) } ? .completo : u.contains { (0x49...0x4E).contains($0) } ? .tkl : .mini
    }
    let n = d.nome.lowercased()
    if ["mini", "k380", "k480", "k400", "pebble", "keys-to-go", "compact", "60%", "65%", "75%", "magic keyboard"].contains(where: n.contains), !n.contains("numeric") { return .mini }
    return n.contains("tkl") || n.contains("tenkeyless") ? .tkl : .completo
}

// Standard: the type macOS recorded for this exact keyboard (keyboardtype.plist, key "<pid>-<vid>-<country>"), else its HID country code,
// else the type of the keyboard macOS is using. ISO becomes ABNT2 when the active input source or region is Brazilian.
func padraoDoTeclado(_ d: Dispositivo) -> PadraoTeclado {
    if let c = cachePadrao[d.id] { return c }
    let r = calcularPadrao(d)
    if sinais[d.id] != nil { cachePadrao[d.id] = r }
    return r
}
private func calcularPadrao(_ d: Dispositivo) -> PadraoTeclado {
    let pais = sinaisDoTeclado(d).pais
    let gravado = ((NSDictionary(contentsOfFile: "/Library/Preferences/com.apple.keyboardtype.plist")?["keyboardtype"] as? [String: Int]) ?? [:])["\(d.pid)-\(d.vid)-\(pais)"]
    let tipo = gravado ?? (pais == 0 ? Int(CGEventSource(stateID: .hidSystemState)?.keyboardType ?? 0) : [33, 16, 30, 3, 4].contains(pais) ? 40 : pais == 15 ? 42 : 41)
    let layout = Int(KBGetLayoutType(Int16(truncatingIfNeeded: tipo)))
    guard layout == kKeyboardISO || layout == kKeyboardJIS else { return .ansi }
    let fonte = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue()
    let id = fonte.flatMap { TISGetInputSourceProperty($0, kTISPropertyInputSourceID) }.map { Unmanaged<CFString>.fromOpaque($0).takeUnretainedValue() as String } ?? ""
    return id.contains("ABNT2") || id.contains("Brazilian") || Locale.current.region?.identifier == "BR" ? .abnt2 : .iso
}

// Rows of keys for a size and a standard. `fn(n)` gives the editable key that stands for F<n>, or nil for a plain fixed one.
func linhasDoLayout(_ f: FormaTeclado, _ p: PadraoTeclado, fn: (Int) -> Tecla?) -> [[Tecla]] {
    func cs(_ s: String) -> [(String, Double)] { s.map { (String($0), 1.0) } }
    func gap(_ w: Double) -> (String, Double) { ("_", w) }
    let mini = f == .mini
    let fs: [(String, Double)] = (1...12).map { ("F\($0)", 1.0) }
    // main block, 15 units wide
    typealias Linha = [(String, Double)]
    func juntar(_ partes: Linha...) -> Linha { partes.flatMap { $0 } }
    let esc: Linha = [("esc", 1)], del2: Linha = [("⌦", 2)], bs: Linha = [("⌫", 2)], tab: Linha = [("⇥", 1.5)], caps: Linha = [("⇪", 1.75)]
    let r0: Linha = mini ? juntar(esc, fs, del2) : juntar(esc, [gap(1)], Array(fs[0..<4]), [gap(0.5)], Array(fs[4..<8]), [gap(0.5)], Array(fs[8..<12]))
    let r1: Linha = juntar([(p == .ansi ? "`" : "§", 1)], cs("1234567890-="), bs)
    let r2: Linha = juntar(tab, cs("QWERTYUIOP[]"), [(p == .ansi ? "\\" : "⏎", 1.5)])
    let fimR3: Linha = p == .ansi ? [("⏎", 2.25)] : [("#", 1), ("⏎", 1.25)]
    let r3: Linha = juntar(caps, cs("ASDFGHJKL;'"), fimR3)
    let miniBase: Linha = [("fn", 1), ("⌃", 1), ("⌥", 1), ("⌘", 1.25), ("", 5.5), ("⌘", 1.25), ("⌥", 1)]
    let setas: Linha = [("←", 1), ("↓", 1), ("→", 1)]
    let baixoCheio: Linha = [("⌃", 1.25), ("⌥", 1.25), ("⌘", 1.25), ("", 6.25), ("⌘", 1.25), ("⌥", 1.25), ("▤", 1.25), ("⌃", 1.25)]
    let r5: Linha = mini ? juntar(miniBase, setas) : baixoCheio
    var r: [Linha] = [r0, r1, r2, r3, [], r5]
    let ultimoShift = mini ? (p == .abnt2 ? 0.75 : 1.75) : (p == .abnt2 ? 1.75 : 2.75)
    let teclasZ: Linha = p == .abnt2 ? juntar(cs("ZXCVBNM,.;"), [("/", 1)]) : cs("ZXCVBNM,./")
    let shiftEsq: Linha = p == .ansi ? [("⇧", 2.25)] : [("⇧", 1.25), ("\\", 1)]
    r[4] = juntar(shiftEsq, teclasZ, [("⇧", ultimoShift)], mini ? [("↑", 1)] : [])
    if !mini { // navigation block (and numpad) beside the main block
        let nav: [Linha] = [[("prt", 1), ("scr", 1), ("pse", 1)], [("ins", 1), ("home", 1), ("pg↑", 1)], [("del", 1), ("end", 1), ("pg↓", 1)],
                            [gap(3)], [gap(1), ("↑", 1), gap(1)], [("←", 1), ("↓", 1), ("→", 1)]]
        let fnPad: Linha = (13...16).map { ("F\($0)", 1.0) }
        let pad: [Linha] = [fnPad, [("⌧", 1), ("=", 1), ("/", 1), ("*", 1)], [("7", 1), ("8", 1), ("9", 1), ("−", 1)],
                            [("4", 1), ("5", 1), ("6", 1), ("+", 1)], [("1", 1), ("2", 1), ("3", 1), ("⏎", 1)], [("0", 2), (".", 1), gap(1)]]
        for i in r.indices {
            r[i] += [gap(0.5)]; r[i] += nav[i]
            if f == .completo { r[i] += [gap(0.5)]; r[i] += pad[i] }
        }
    }
    return r.enumerated().map { n, linha in
        linha.enumerated().map { i, k in
            if k.0 == "_" { return Tecla(id: "_\(n).\(i)", rotulo: "", largura: k.1, vazio: true) }
            if n == 0, k.0.hasPrefix("F"), let num = Int(k.0.dropFirst()), var real = fn(num) { real.largura = k.1; return real }
            return Tecla(id: "x:\(n).\(i)", rotulo: k.0, largura: k.1, fixa: true)
        }
    }
}
