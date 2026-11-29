import Cocoa
import IOKit
import IOKit.hid

// Detection of devices from any brand (mouse, keyboard, camera, monitor, audio and others) and profiles you can edit in profiles.json.
// Detection only READS the system registry (IOKit and the display list): it never opens or writes to a device.

enum TipoDispositivo: String {
    case mouse = "Mouse", teclado = "Keyboard", camera = "Camera", monitor = "Monitor", audio = "Audio", outro = "Other"
    var nome: String { t(rawValue) } // display name in the current language
    var icone: String {
        switch self {
        case .mouse: return "computermouse"
        case .teclado: return "keyboard"
        case .camera: return "web.camera"
        case .monitor: return "display"
        case .audio: return "headphones"
        case .outro: return "cable.connector"
        }
    }
    static func doNome(_ nome: String) -> TipoDispositivo {
        let s = nome.lowercased()
        if s.contains("mouse") { return .mouse }
        if s.contains("keyboard") { return .teclado }
        if s.contains("webcam") || s.contains("camera") { return .camera }
        if s.contains("audio") || s.contains("headset") || s.contains("speaker") || s.contains("soundbar") { return .audio }
        if s.contains("monitor") || s.contains("display") { return .monitor }
        return .outro
    }
}

func hex(_ s: String) -> Int? {
    let t = s.trimmingCharacters(in: .whitespaces).lowercased()
    return Int(t.hasPrefix("0x") ? String(t.dropFirst(2)) : t, radix: 16)
}

struct Perfil: Codable, Equatable {
    enum CodingKeys: String, CodingKey {
        case nome = "name", tipo = "type", vid, pid, bateria = "battery", dpiLeitura = "dpiRead", dpiEscrita = "dpiWrite", dpi
    }
    var nome: String
    var tipo: String?
    var vid: String
    var pid: String
    var bateria: String?     // register that reads the battery
    var dpiLeitura: String?  // register that reads the DPI level
    var dpiEscrita: String?  // register that writes the DPI level
    var dpi: [String: Int]?  // level -> DPI value

    var vidN: Int { hex(vid) ?? -1 }
    var pidN: Int { hex(pid) ?? -1 }
    var bateriaN: UInt8? { bateria.flatMap(hex).map { UInt8($0 & 0xFF) } }
    var dpiLeituraN: UInt8? { dpiLeitura.flatMap(hex).map { UInt8($0 & 0xFF) } }
    var dpiEscritaN: UInt8? { dpiEscrita.flatMap(hex).map { UInt8($0 & 0xFF) } }
    var niveis: [(Int, Int)] { (dpi ?? [:]).compactMap { k, v in Int(k).map { ($0, v) } }.sorted { $0.0 < $1.0 } }
    var controlavel: Bool { bateriaN != nil || dpiLeituraN != nil }
}

struct ArquivoPerfis: Codable {
    enum CodingKeys: String, CodingKey {
        case versao = "version", ajuda = "help", fabricantes = "vendors", palavras = "keywords", perfis = "profiles"
    }
    var versao: Int?
    var ajuda: String?
    var fabricantes: [String]?
    var palavras: [String]?
    var perfis: [Perfil]
}

struct Dispositivo: Identifiable, Equatable {
    let id: String
    var nome: String
    var tipo: TipoDispositivo
    let vid: Int
    let pid: Int
    var conexao: String
    var detalhe: String
    var perfil: Perfil?
    var bateriaSistema: Int? // battery reported by macOS itself, when the device exposes it
    var controlavel: Bool { perfil?.controlavel ?? false }  // has a profile with registers: battery and/or DPI
    var gerenciavel: Bool { controlavel || tipo == .mouse } // mice always get button remapping
    var codigo: String { String(format: "%04X:%04X", vid, pid) }
}

enum Perfis {
    static let pasta = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Deskmate")
    static let arquivo = pasta.appendingPathComponent("profiles.json")
    static let padraoTexto = """
    {
      "version": 1,
      "help": "Edit this file to teach the app to control another device (battery and DPI). Mice from any brand already get button remapping with no profile. 'vendors' and 'keywords' are optional: they only add USB devices the app would not list on its own. Save, then tap 'Reload profiles' on the app's Home screen. No rebuild needed. Each profile has: name, type (mouse, keyboard, camera, monitor, audio, other), vid and pid (hexadecimal, like '0x1234'), and optionally battery, dpiRead and dpiWrite (registers) and dpi (level: value, like {'1': 800}). Only fill in registers if you know what they do: writing to the wrong register changes the device configuration.",
      "vendors": [],
      "keywords": [],
      "profiles": []
    }
    """
    static var atual: ArquivoPerfis = try! JSONDecoder().decode(ArquivoPerfis.self, from: Data(padraoTexto.utf8))
    static var erro: String?

    // Reads the user's profiles.json (creates the default if missing). If the file has an error, keeps the last valid one and stores the message.
    static func carregar() {
        try? FileManager.default.createDirectory(at: pasta, withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: arquivo.path) { try? padraoTexto.write(to: arquivo, atomically: true, encoding: .utf8) }
        do {
            atual = try JSONDecoder().decode(ArquivoPerfis.self, from: Data(contentsOf: arquivo))
            erro = nil
        } catch {
            erro = tf("profiles.json has an error: %@", error.localizedDescription)
        }
    }

    static func ehFiltrado(vid: Int, nome: String) -> Bool {
        let vids = (atual.fabricantes ?? []).compactMap(hex)
        return vids.contains(vid) || (atual.palavras ?? []).contains { !$0.isEmpty && nome.localizedCaseInsensitiveContains($0) }
    }
    static func perfil(vid: Int, pid: Int) -> Perfil? { atual.perfis.first { $0.vidN == vid && $0.pidN == pid } }
}

private func percorrer(_ classe: String, _ f: ([String: Any]) -> Void) {
    var it: io_iterator_t = 0
    guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(classe), &it) == KERN_SUCCESS else { return }
    defer { IOObjectRelease(it) }
    var s = IOIteratorNext(it)
    while s != 0 {
        var p: Unmanaged<CFMutableDictionary>?
        if IORegistryEntryCreateCFProperties(s, &p, kCFAllocatorDefault, 0) == KERN_SUCCESS, let d = p?.takeRetainedValue() as? [String: Any] { f(d) }
        IOObjectRelease(s)
        s = IOIteratorNext(it)
    }
}

// Scans HID, USB and displays, any brand. Safe: only reads the system registry.
func detectarDispositivos() -> [Dispositivo] {
    var achados: [String: Dispositivo] = [:]
    func juntar(_ d: Dispositivo) {
        guard var e = achados[d.id] else { achados[d.id] = d; return }
        if !e.conexao.contains(d.conexao) { e.conexao += ", " + d.conexao }
        if e.tipo == .outro { e.tipo = d.tipo }
        if e.bateriaSistema == nil { e.bateriaSistema = d.bateriaSistema }
        achados[d.id] = e
    }
    func novo(_ nome: String, _ tipo: TipoDispositivo, _ vid: Int, _ pid: Int, _ conexao: String, _ detalhe: String, _ bateria: Int? = nil) -> Dispositivo {
        let perfil = Perfis.perfil(vid: vid, pid: pid)
        return Dispositivo(id: "\(vid):\(pid)", nome: nome.isEmpty ? (perfil?.nome ?? t("Device")) : nome,
                           tipo: perfil?.tipo.flatMap { TipoDispositivo(rawValue: $0.capitalized) } ?? tipo,
                           vid: vid, pid: pid, conexao: conexao, detalhe: detalhe, perfil: perfil, bateriaSistema: bateria)
    }

    percorrer("IOHIDDevice") { d in
        let vid = d["VendorID"] as? Int ?? 0, pid = d["ProductID"] as? Int ?? 0
        let nome = d["Product"] as? String ?? ""
        if d["Built-In"] as? Bool == true { return } // the Mac's own keyboard and trackpad
        let pagina = d["PrimaryUsagePage"] as? Int ?? 0, uso = d["PrimaryUsage"] as? Int ?? 0
        let ehMouse = pagina == 1 && uso == 2, ehTeclado = pagina == 1 && uso == 6
        guard ehMouse || ehTeclado || Perfis.perfil(vid: vid, pid: pid) != nil || Perfis.ehFiltrado(vid: vid, nome: nome) else { return }
        let tipo: TipoDispositivo = ehMouse ? .mouse : ehTeclado ? .teclado : TipoDispositivo.doNome(nome)
        let transporte = d["Transport"] as? String ?? ""
        juntar(novo(nome, tipo, vid, pid, transporte.isEmpty ? "HID" : transporte, "HID", d["BatteryPercent"] as? Int))
    }
    percorrer("IOUSBHostDevice") { d in
        let vid = d["idVendor"] as? Int ?? 0, pid = d["idProduct"] as? Int ?? 0
        let nome = d["USB Product Name"] as? String ?? d["kUSBProductString"] as? String ?? ""
        guard vid != 0x05AC else { return } // Apple: internal Mac parts
        let tipo = TipoDispositivo.doNome(nome)
        guard tipo != .outro || Perfis.ehFiltrado(vid: vid, nome: nome) else { return } // without a filter, only cameras, audio and displays
        juntar(novo(nome, tipo, vid, pid, "USB", "USB"))
    }
    for tela in NSScreen.screens {
        guard let n = tela.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID, CGDisplayIsBuiltin(n) == 0 else { continue }
        let vid = Int(CGDisplayVendorNumber(n)), modelo = Int(CGDisplayModelNumber(n))
        let largura = Int(CGDisplayPixelsWide(n)), altura = Int(CGDisplayPixelsHigh(n))
        achados["monitor:\(n)"] = Dispositivo(id: "monitor:\(n)", nome: tela.localizedName, tipo: .monitor, vid: vid, pid: modelo,
                                              conexao: t("Video"), detalhe: "\(largura) × \(altura)", perfil: Perfis.perfil(vid: vid, pid: modelo), bateriaSistema: nil)
    }
    let ordemTipo: [TipoDispositivo] = [.mouse, .teclado, .monitor, .camera, .audio, .outro]
    return achados.values.sorted { a, b in
        (ordemTipo.firstIndex(of: a.tipo) ?? 9, a.nome) < (ordemTipo.firstIndex(of: b.tipo) ?? 9, b.nome)
    }
}

typealias Leitura = (bateria: Int?, nivel: Int?)
struct Snapshot { var dispositivos: [Dispositivo]; var leituras: [String: Leitura] }

// Detects and reads battery and DPI. Profile first; with no profile, uses the battery macOS reports. Run off the main queue.
func lerTudo() -> Snapshot {
    let ds = detectarDispositivos()
    var l: [String: Leitura] = [:]
    for d in ds {
        var r: Leitura = (d.bateriaSistema, nil)
        if d.controlavel, let p = d.perfil {
            if let reg = p.bateriaN { r.bateria = lerRegistro(p.vidN, p.pidN, reg).map { Int($0[2]) } ?? r.bateria }
            if let reg = p.dpiLeituraN { r.nivel = lerRegistro(p.vidN, p.pidN, reg).map { Int($0[2]) } }
        }
        if r.bateria != nil || r.nivel != nil { l[d.id] = r }
    }
    return Snapshot(dispositivos: ds, leituras: l)
}

var dispositivosAchados: [Dispositivo] = []
var leituras: [String: Leitura] = [:]
// Menu bar device: the first with a profile; otherwise the first that reports a battery.
var dispositivoPrincipal: Dispositivo? {
    dispositivosAchados.first(where: { $0.controlavel }) ?? dispositivosAchados.first(where: { leituras[$0.id]?.bateria != nil })
}
// Reading of the main device (used by the menu bar and the battery alert).
var leitura: Leitura { dispositivoPrincipal.flatMap { leituras[$0.id] } ?? (nil, nil) }
