import IOBluetooth
import Cocoa
import IOKit
import IOKit.hid
import CoreAudio

// Detection of devices from any brand (mouse, keyboard, camera, monitor, audio and others) and profiles you can edit in profiles.json.
// Detection only READS the system registry (IOKit and the display list): it never opens or writes to a device.

enum TipoDispositivo: String {
    case mouse = "Mouse", teclado = "Keyboard", headset = "Headset", caixa = "Speaker", audio = "Audio", camera = "Camera", monitor = "Monitor", outro = "Other"
    var nome: String { t(rawValue) } // display name in the current language
    var icone: String {
        switch self {
        case .mouse: return "computermouse"
        case .teclado: return "keyboard"
        case .headset: return "headphones"
        case .caixa: return "hifispeaker"
        case .audio: return "speaker.wave.2"
        case .camera: return "web.camera"
        case .monitor: return "display"
        case .outro: return "cable.connector"
        }
    }
    // What counts for the menu bar icon and for the "single device" rule; displays and cameras only show up in the lists.
    var periferico: Bool { [.mouse, .teclado, .headset, .caixa, .audio].contains(self) }
    static func doNome(_ nome: String) -> TipoDispositivo {
        let s = nome.lowercased()
        if s.contains("mouse") { return .mouse }
        if s.contains("keyboard") { return .teclado }
        if s.contains("webcam") || s.contains("camera") { return .camera }
        if ["speaker", "soundbar", "boombox", "loudspeaker"].contains(where: s.contains) { return .caixa }
        if ["headset", "headphone", "earbud", "earphone", "airpods", "buds"].contains(where: s.contains) { return .headset }
        if s.contains("audio") { return .audio }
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

enum OrigemDriver { case sistema, terceiros, nenhum }
struct InfoDriver: Equatable { var bundle: String; var classe: String; var origem: OrigemDriver }

// "com.apple.*" drivers ship with macOS; anything else was installed by someone.
func classificarDriver(bundle: String) -> OrigemDriver { bundle.isEmpty ? .nenhum : bundle.hasPrefix("com.apple.") ? .sistema : .terceiros }

// Any brand works through the standard interfaces; this small table only adds a display name per USB vendor id (Dell, Logitech, Razer and others). Add more as needed.
// Display vendor numbers are EDID ids, so only a few match (the ones that happen to equal the USB id).
let suporteFabricante: [Int: (nome: String, url: String)] = [
    0x046D: ("Logitech", "https://support.logi.com"), 0x1532: ("Razer", "https://support.razer.com"),
    0x413C: ("Dell", "https://www.dell.com/support"), 0x10AC: ("Dell", "https://www.dell.com/support"),
    0x03F0: ("HP", "https://support.hp.com"), 0x045E: ("Microsoft", "https://support.microsoft.com"),
    0x05AC: ("Apple", "https://support.apple.com"), 0x1B1C: ("Corsair", "https://help.corsair.com"),
    0x1038: ("SteelSeries", "https://support.steelseries.com"), 0x17EF: ("Lenovo", "https://support.lenovo.com"),
    0x0B05: ("ASUS", "https://www.asus.com/support"), 0x0951: ("HyperX", "https://www.hyperxgaming.com/support"),
    0x04E8: ("Samsung", "https://www.samsung.com/support"), 0x043E: ("LG", "https://www.lg.com/support"),
    0x0543: ("ViewSonic", "https://www.viewsonic.com/support"), 0x0502: ("Acer", "https://www.acer.com/support"),
    0x0B0E: ("Jabra", "https://www.jabra.com/support"), 0x054C: ("Sony", "https://www.sony.com/support"),
    0x0FD9: ("Elgato", "https://help.elgato.com"), 0x056A: ("Wacom", "https://www.wacom.com/support"),
]

// A function key the keyboard itself declares (control id). Only some can be reprogrammed.
struct Controle: Equatable { let cid: Int; let posicao: Int; let reprogramavel: Bool }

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
    var fabricante: String?  // maker name reported by the device, when it does
    var driver: InfoDriver?  // driver macOS bound to the device, when the registry says so
    var hidpp = false        // exposes a vendor control channel (page 0xFF43) for battery and key reading
    var recursos: [Int] = [] // feature ids the device declares on that channel
    var controles: [Controle] = [] // function keys declared by the device, when it says so
    var controlavel: Bool { perfil?.controlavel ?? false }  // has a profile with registers: battery and/or DPI
    var gerenciavel: Bool { controlavel || tipo == .mouse || tipo == .teclado } // mice get button remapping and keyboards get key remapping
    var codigo: String { vid == 0 && pid == 0 ? "" : String(format: "%04X:%04X", vid, pid) }
    var marca: (nome: String, url: String)? { suporteFabricante[vid] }
    var nomeFabricante: String? { let f = fabricante?.trimmingCharacters(in: .whitespaces); return (f?.isEmpty == false ? f : nil) ?? marca?.nome }
    // Web search for the driver or vendor software. Uses only maker and model, never a serial number.
    var urlBuscaDriver: URL? {
        let partes = [nomeFabricante, nome.lowercased().hasPrefix((nomeFabricante ?? "\u{0}").lowercased()) ? nil : nome, "macOS driver"].compactMap { $0 }
        var c = URLComponents(string: "https://duckduckgo.com/")
        c?.queryItems = [URLQueryItem(name: "q", value: partes.joined(separator: " "))]
        if let q = c?.percentEncodedQuery { c?.percentEncodedQuery = q.replacingOccurrences(of: "+", with: "%2B") } // "+" in a model name must not turn into a space
        return c?.url
    }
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

private func percorrer(_ classe: String, _ f: ([String: Any], io_registry_entry_t) -> Void) {
    var it: io_iterator_t = 0
    guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(classe), &it) == KERN_SUCCESS else { return }
    defer { IOObjectRelease(it) }
    var s = IOIteratorNext(it)
    while s != 0 {
        var p: Unmanaged<CFMutableDictionary>?
        if IORegistryEntryCreateCFProperties(s, &p, kCFAllocatorDefault, 0) == KERN_SUCCESS, let d = p?.takeRetainedValue() as? [String: Any] { f(d, s) }
        IOObjectRelease(s)
        s = IOIteratorNext(it)
    }
}

// Driver bound to a device: looks at the device and everything under it for "IOMatchedPersonality" (bundle and class of the matched driver).
// A third-party driver wins over a system one when both show up.
private func driverDoServico(_ entry: io_registry_entry_t) -> InfoDriver? {
    var achados: [InfoDriver] = []
    func ler(_ e: io_registry_entry_t) {
        guard let p = IORegistryEntryCreateCFProperty(e, "IOMatchedPersonality" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any],
              let bundle = p["CFBundleIdentifier"] as? String else { return }
        achados.append(InfoDriver(bundle: bundle, classe: p["IOUserClass"] as? String ?? p["IOClass"] as? String ?? "", origem: classificarDriver(bundle: bundle)))
    }
    ler(entry)
    var it: io_iterator_t = 0
    if IORegistryEntryCreateIterator(entry, kIOServicePlane, IOOptionBits(kIORegistryIterateRecursively), &it) == KERN_SUCCESS {
        var c = IOIteratorNext(it)
        while c != 0 { ler(c); IOObjectRelease(c); c = IOIteratorNext(it) }
        IOObjectRelease(it)
    }
    return achados.first { $0.origem == .terceiros } ?? achados.first
}

// Bluetooth audio devices (headsets, speakers). They are neither HID nor USB, so CoreAudio is the one place macOS lists them.
private func audioBluetooth() -> [String] {
    let sistema = AudioObjectID(kAudioObjectSystemObject)
    var a = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    var tam: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(sistema, &a, 0, nil, &tam) == noErr else { return [] }
    var ids = [AudioObjectID](repeating: 0, count: Int(tam) / MemoryLayout<AudioObjectID>.size)
    guard AudioObjectGetPropertyData(sistema, &a, 0, nil, &tam, &ids) == noErr else { return [] }
    var nomes: [String] = []
    for id in ids {
        var t = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyTransportType, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var tipo: UInt32 = 0, ts = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(id, &t, 0, nil, &ts, &tipo) == noErr,
              tipo == kAudioDeviceTransportTypeBluetooth || tipo == kAudioDeviceTransportTypeBluetoothLE else { continue }
        var n = AudioObjectPropertyAddress(mSelector: kAudioObjectPropertyName, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var nome: CFString?, ns = UInt32(MemoryLayout<CFString?>.size)
        guard AudioObjectGetPropertyData(id, &n, 0, nil, &ns, &nome) == noErr, let s = nome as String?, !nomes.contains(s) else { continue }
        nomes.append(s) // input and output of one headset share the name
    }
    return nomes
}

// One order for the lists and for the menu bar icon.
let ordemDeTipos: [TipoDispositivo] = [.mouse, .teclado, .headset, .caixa, .audio, .camera, .monitor, .outro]
// "Bluetooth" or "USB" only: the user does not care which radio flavor it is. Anything else (HID, I2C...) says nothing useful and is left out.
func conexaoSimples(_ c: String) -> String {
    let partes = c.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.map { $0.contains("Bluetooth") ? "Bluetooth" : $0 }
    var r: [String] = []
    for p in partes where (p == "Bluetooth" || p == "USB" || p == t("Video")) && !r.contains(p) { r.append(p) }
    return r.joined(separator: ", ")
}

// Scans HID, USB and displays, any brand. Safe: only reads the system registry.
func detectarDispositivos() -> [Dispositivo] {
    var achados: [String: Dispositivo] = [:]
    func juntar(_ d: Dispositivo) {
        guard var e = achados[d.id] else { achados[d.id] = d; return }
        if !d.conexao.isEmpty, !e.conexao.contains(d.conexao) { e.conexao += e.conexao.isEmpty ? d.conexao : ", " + d.conexao }
        if e.tipo == .outro { e.tipo = d.tipo }
        if e.bateriaSistema == nil { e.bateriaSistema = d.bateriaSistema }
        if e.fabricante == nil { e.fabricante = d.fabricante }
        if d.hidpp { e.hidpp = true }
        if e.driver == nil || (e.driver?.origem != .terceiros && d.driver?.origem == .terceiros) { e.driver = d.driver }
        achados[d.id] = e
    }
    func novo(_ nome: String, _ tipo: TipoDispositivo, _ vid: Int, _ pid: Int, _ conexao: String, _ detalhe: String, _ bateria: Int? = nil, _ fabricante: String? = nil, _ driver: InfoDriver? = nil) -> Dispositivo {
        let perfil = Perfis.perfil(vid: vid, pid: pid)
        return Dispositivo(id: "\(vid):\(pid)", nome: nome.isEmpty ? (perfil?.nome ?? t("Device")) : nome,
                           tipo: perfil?.tipo.flatMap { TipoDispositivo(rawValue: $0.capitalized) } ?? tipo,
                           vid: vid, pid: pid, conexao: conexaoSimples(conexao), detalhe: detalhe, perfil: perfil, bateriaSistema: bateria, fabricante: fabricante, driver: driver)
    }

    percorrer("IOHIDDevice") { d, entrada in
        let vid = d["VendorID"] as? Int ?? 0, pid = d["ProductID"] as? Int ?? 0
        let nome = d["Product"] as? String ?? ""
        if d["Built-In"] as? Bool == true { return } // the Mac's own keyboard and trackpad
        let pagina = d["PrimaryUsagePage"] as? Int ?? 0, uso = d["PrimaryUsage"] as? Int ?? 0
        let ehMouse = pagina == 1 && uso == 2, ehTeclado = pagina == 1 && uso == 6
        guard ehMouse || ehTeclado || Perfis.perfil(vid: vid, pid: pid) != nil || Perfis.ehFiltrado(vid: vid, nome: nome) else { return }
        let tipo: TipoDispositivo = ehMouse ? .mouse : ehTeclado ? .teclado : TipoDispositivo.doNome(nome)
        let transporte = d["Transport"] as? String ?? ""
        var achado = novo(nome, tipo, vid, pid, transporte.isEmpty ? "HID" : transporte, "HID", d["BatteryPercent"] as? Int, d["Manufacturer"] as? String, driverDoServico(entrada))
        achado.hidpp = (d["DeviceUsagePairs"] as? [[String: Int]])?.contains { $0["DeviceUsagePage"] == 0xFF43 } ?? false
        juntar(achado)
    }
    percorrer("IOUSBHostDevice") { d, entrada in
        let vid = d["idVendor"] as? Int ?? 0, pid = d["idProduct"] as? Int ?? 0
        let nome = d["USB Product Name"] as? String ?? d["kUSBProductString"] as? String ?? ""
        guard vid != 0x05AC else { return } // Apple: internal Mac parts
        let tipo = TipoDispositivo.doNome(nome)
        guard tipo != .outro || Perfis.ehFiltrado(vid: vid, nome: nome) else { return } // without a filter, only cameras, audio and displays
        juntar(novo(nome, tipo, vid, pid, "USB", "USB", nil, d["USB Vendor Name"] as? String ?? d["kUSBVendorString"] as? String, driverDoServico(entrada)))
    }
    for tela in NSScreen.screens {
        guard let n = tela.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID, CGDisplayIsBuiltin(n) == 0 else { continue }
        let vid = Int(CGDisplayVendorNumber(n)), modelo = Int(CGDisplayModelNumber(n))
        let largura = Int(CGDisplayPixelsWide(n)), altura = Int(CGDisplayPixelsHigh(n))
        achados["monitor:\(n)"] = Dispositivo(id: "monitor:\(n)", nome: tela.localizedName, tipo: .monitor, vid: vid, pid: modelo,
                                              conexao: t("Video"), detalhe: "\(largura) × \(altura)", perfil: Perfis.perfil(vid: vid, pid: modelo), bateriaSistema: nil)
    }
    for nome in audioBluetooth() {
        let i = infoBluetooth(nome), m = (i.tipo ?? "").lowercased()
        let tipoAudio: TipoDispositivo = m.contains("speaker") ? .caixa : m.contains("head") ? .headset : { let g = TipoDispositivo.doNome(nome); return g == .outro ? .audio : g }()
        achados["audio:\(nome)"] = Dispositivo(id: "audio:\(nome)", nome: nome, tipo: tipoAudio, vid: 0, pid: 0, conexao: "Bluetooth",
                                               detalhe: i.firmware.map { "\(t("Audio")) · \($0)" } ?? t("Audio"), perfil: nil, bateriaSistema: i.bateria)
    }
    return achados.values.sorted { a, b in
        (ordemDeTipos.firstIndex(of: a.tipo) ?? 9, a.nome, a.id) < (ordemDeTipos.firstIndex(of: b.tipo) ?? 9, b.nome, b.id)
    }
}

typealias Leitura = (bateria: Int?, nivel: Int?)
struct Snapshot { var dispositivos: [Dispositivo]; var leituras: [String: Leitura]; var midiaPrimeiro: [String: Bool] = [:] }

// Detects and reads battery and DPI. Profile first; with no profile, uses the battery macOS reports. Run off the main queue.
func lerTudo() -> Snapshot {
    var ds = detectarDispositivos()
    var l: [String: Leitura] = [:]
    var midia: [String: Bool] = [:]
    for i in ds.indices {
        let d = ds[i]
        var r: Leitura = (d.bateriaSistema, nil)
        if d.hidpp, let h = lerHIDPP(d.vid, d.pid) { r.bateria = h.bateria ?? r.bateria; ds[i].controles = h.controles; ds[i].recursos = h.recursos; if let m = h.midiaPrimeiro { midia[d.id] = m } }
        if d.controlavel, let p = d.perfil {
            if let reg = p.bateriaN { r.bateria = lerRegistro(p.vidN, p.pidN, reg).map { Int($0[2]) } ?? r.bateria }
            if let reg = p.dpiLeituraN { r.nivel = lerRegistro(p.vidN, p.pidN, reg).map { Int($0[2]) } }
        }
        if r.bateria != nil || r.nivel != nil { l[d.id] = r }
    }
    return Snapshot(dispositivos: ds, leituras: l, midiaPrimeiro: midia)
}

var dispositivosAchados: [Dispositivo] = []
var leituras: [String: Leitura] = [:]
var midiaPrimeiro: [String: Bool] = [:] // keyboards with the top-row switch: true = media keys first
// Menu bar device: the first with a profile; otherwise the first that reports a battery.
var dispositivoPrincipal: Dispositivo? {
    dispositivosAchados.first(where: { $0.controlavel }) ?? dispositivosAchados.first(where: { leituras[$0.id]?.bateria != nil })
}
// Reading of the main device (used by the menu bar and the battery alert).
var leitura: Leitura { dispositivoPrincipal.flatMap { leituras[$0.id] } ?? (nil, nil) }

// What macOS itself knows about a connected Bluetooth device (battery and firmware, when the device reports them). Slow (about 1 s): kept 60 s.
private var cacheBluetooth: (quando: Date, itens: [String: [String: Any]])?
func infoBluetooth(_ nome: String) -> (bateria: Int?, firmware: String?, tipo: String?) {
    if cacheBluetooth.map({ Date().timeIntervalSince($0.quando) > 60 }) ?? true {
        var itens: [String: [String: Any]] = [:]
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler"); p.arguments = ["-json", "SPBluetoothDataType"]
        let saida = Pipe(); p.standardOutput = saida; p.standardError = FileHandle.nullDevice
        if (try? p.run()) != nil {
            DispatchQueue.global().asyncAfter(deadline: .now() + 5) { if p.isRunning { p.terminate() } } // never hold the HID queue for long
            let dados = saida.fileHandleForReading.readDataToEndOfFile()
            if let j = (try? JSONSerialization.jsonObject(with: dados)) as? [String: Any], let raiz = (j["SPBluetoothDataType"] as? [[String: Any]])?.first,
               let ligados = raiz["device_connected"] as? [[String: [String: Any]]] { for e in ligados { for (n, v) in e { itens[n] = v } } }
        }
        cacheBluetooth = (Date(), itens)
    }
    let v = cacheBluetooth?.itens[nome]
    let niveis = ["device_batteryLevelMain", "device_batteryLevelLeft", "device_batteryLevelRight"].compactMap { (v?[$0] as? String).flatMap { Int($0.dropLast()) } }
    return (bateriaBluetooth(nome) ?? niveis.min(), v?["device_firmwareVersion"] as? String, v?["device_minorType"] as? String)
}
// The battery the Mac itself shows for a connected Bluetooth device (headsets, earbuds, ...). IOBluetooth keeps it in properties that are not in
// the public headers, so each one is checked first; 0 means "not reported". shortcut: relies on those names, check them after a macOS update.
func bateriaBluetooth(_ nome: String) -> Int? {
    guard let d = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice])?.first(where: { $0.isConnected() && $0.name == nome }) else { return nil }
    func nivel(_ k: String) -> Int? { d.responds(to: Selector(k)) ? (d.value(forKey: k) as? Int).flatMap { (1...100).contains($0) ? $0 : nil } : nil }
    let lados = ["batteryPercentLeft", "batteryPercentRight"].compactMap(nivel)
    return nivel("batteryPercentSingle") ?? nivel("batteryPercentCombined") ?? lados.min()
}
