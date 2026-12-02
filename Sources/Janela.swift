import SwiftUI
import ServiceManagement

// App window (SwiftUI): a Home with the devices found, and one page per device.
// Own look: blue, neutral grays and the Roboto font (Apache 2.0). No third-party logos or icons.

extension Notification.Name {
    static let dmmMudou = Notification.Name("dmm.mudou")
    static let dmmBotao = Notification.Name("dmm.botao") // object = key of the pressed button
}
func mudou() { NotificationCenter.default.post(name: .dmmMudou, object: nil) }

enum Tema {
    static func cor(_ claro: UInt32, _ escuro: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { a in
            let c = a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? escuro : claro
            return NSColor(srgbRed: CGFloat((c >> 16) & 255) / 255, green: CGFloat((c >> 8) & 255) / 255, blue: CGFloat(c & 255) / 255, alpha: 1)
        })
    }
    static let fundo = cor(0xF5F6F7, 0x282D32)
    static let barra = cor(0xE1E1E1, 0x222629)
    static let azul = cor(0x0272CB, 0x0272CB)
    static let azulTexto = cor(0x0272CB, 0x6DB6F2)  // blue that reads well on dark backgrounds (derived)
    static let texto = cor(0x0E0E0E, 0xFFFFFF)
    static let textoFraco = cor(0x555B62, 0xB6BBC1) // derived, with reading contrast
    static let cartao = cor(0xFFFFFF, 0x32383E)     // derived
    static let linha = cor(0xD0D3D6, 0x454C53)      // derived
    static let alerta = cor(0xB45309, 0xF5A524)     // low charge (derived)
    static func roboto(_ t: CGFloat, _ peso: String = "Regular") -> Font { .custom("Roboto-\(peso)", size: t) }
}

func registrarFontes() {
    guard let pasta = Bundle.main.resourceURL?.appendingPathComponent("Fonts"),
          let itens = try? FileManager.default.contentsOfDirectory(at: pasta, includingPropertiesForKeys: nil) else { return }
    CTFontManagerRegisterFontsForURLs(itens as CFArray, .process, nil)
}

// Single UI state. It only copies the cache from main.swift; it never talks to a device (that runs in the background).
final class Estado: ObservableObject {
    static let compartilhado = Estado()
    @Published var ajustes: [String: String] = [:]
    @Published var dispositivos: [Dispositivo] = []
    @Published var lidos: [String: Leitura] = [:] // copy of the global `leituras` for the UI
    @Published var midia: [String: Bool] = [:]    // copy of `midiaPrimeiro`
    // The keyboard's size and standard come from the keyboard itself (Layout.swift); the user cannot change them.
    func layout(_ d: Dispositivo) -> (FormaTeclado, PadraoTeclado) { (formaDoTeclado(d), padraoDoTeclado(d)) }

    @Published var login = false
    @Published var permissao = true
    private var obs: NSObjectProtocol?

    private init() {
        recarregar()
        obs = NotificationCenter.default.addObserver(forName: .dmmMudou, object: nil, queue: .main) { [weak self] _ in self?.recarregar() }
    }

    var bateria: Int? { leitura.bateria }
    var nivel: Int? { leitura.nivel }
    var conectado: Bool { dispositivoPrincipal != nil && (bateria != nil || nivel != nil) }

    func recarregar() {
        ajustes = config; dispositivos = dispositivosAchados; lidos = leituras; midia = midiaPrimeiro
        login = SMAppService.mainApp.status == .enabled
        permissao = AXIsProcessTrusted()
    }
}

enum Pagina: Equatable { case home, dispositivo(String), geral }
enum Aba: String, CaseIterable { case botoes = "Buttons", teclas = "Keys", desempenho = "Performance", info = "Info" }

struct Ajustes: View {
    @ObservedObject private var e = Estado.compartilhado
    @State private var pagina: Pagina
    @State private var aba: Aba
    @State private var selecionado = "3"
    @State private var selTecla = ""
    @State private var pressionado: String?

    init(pagina: Pagina = .home, aba: Aba = .botoes) { _pagina = State(initialValue: pagina); _aba = State(initialValue: aba) }

    private var dispositivo: Dispositivo? {
        if case .dispositivo(let id) = pagina { return e.dispositivos.first { $0.id == id } }
        return nil
    }

    var body: some View {
        VStack(spacing: 0) {
            cabecalho
            if case .dispositivo = pagina, let d = dispositivo, d.gerenciavel { abas(d) }
            if !e.permissao { avisoPermissao }
            Group {
                switch pagina {
                case .home: home
                case .geral: abaGeral
                case .dispositivo:
                    if let d = dispositivo { paginaDispositivo(d) } else { semDispositivo }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(width: 760, height: 520)
        .background(Tema.fundo)
        .foregroundStyle(Tema.texto)
        .onAppear { e.recarregar(); atualizarLeitura() }
        .onReceive(NotificationCenter.default.publisher(for: .dmmBotao)) { n in
            guard let c = n.object as? String else { return }
            if c.hasPrefix("k:") || c.hasPrefix("m:") || c.hasPrefix("c:") { selTecla = c } else { selecionado = c }
            withAnimation(.easeOut(duration: 0.12)) { pressionado = c }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { withAnimation(.easeIn(duration: 0.25)) { if pressionado == c { pressionado = nil } } }
        }
    }

    // MARK: header

    private var titulo: String {
        switch pagina {
        case .home: return t("My devices")
        case .geral: return t("General")
        case .dispositivo: return dispositivo?.nome ?? t("Device")
        }
    }

    private var cabecalho: some View {
        HStack(spacing: 14) {
            if pagina != .home {
                Button { withAnimation(.easeInOut(duration: 0.2)) { pagina = .home } } label: {
                    Image(systemName: "chevron.left").font(.system(size: 14, weight: .semibold)).foregroundStyle(Tema.azulTexto)
                        .frame(width: 32, height: 32).background(Circle().fill(Tema.cartao)).overlay(Circle().stroke(Tema.linha))
                }.buttonStyle(.plain).accessibilityLabel(t("Back to my devices"))
            } else {
                Image(systemName: "square.grid.2x2.fill").font(.system(size: 24)).foregroundStyle(Tema.azulTexto).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(titulo).font(Tema.roboto(16, "Medium")).lineLimit(1)
                if pagina == .home {
                    Text(e.dispositivos.isEmpty ? t("No devices found") : tf("%d devices found", e.dispositivos.count))
                        .font(Tema.roboto(12)).foregroundStyle(Tema.textoFraco)
                } else if let d = dispositivo {
                    Text(verbatim: [d.tipo.nome, d.conexao].filter { !$0.isEmpty }.joined(separator: " · ")).font(Tema.roboto(12)).foregroundStyle(Tema.textoFraco)
                }
            }
            Spacer()
            if let d = dispositivo, let b = e.lidos[d.id]?.bateria { seloBateria(b) }
            Button { abrirCafeDoApoio() } label: { Label(t("Buy me a coffee"), systemImage: "cup.and.saucer").labelStyle(.titleAndIcon) }
                .buttonStyle(.plain).font(Tema.roboto(12)).foregroundStyle(Tema.textoFraco).padding(.trailing, 6) // subtle, on every page
            if pagina == .home {
                Button { withAnimation(.easeInOut(duration: 0.2)) { pagina = .geral } } label: {
                    Image(systemName: "gearshape.fill").font(.system(size: 15)).foregroundStyle(Tema.textoFraco)
                        .frame(width: 32, height: 32).background(Circle().fill(Tema.cartao)).overlay(Circle().stroke(Tema.linha))
                }.buttonStyle(.plain).accessibilityLabel(t("General settings"))
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 14)
        .background(Tema.barra)
        .overlay(alignment: .bottom) { if !isAbas { Rectangle().fill(Tema.linha).frame(height: 1) } }
    }
    private var isAbas: Bool { if case .dispositivo = pagina, dispositivo?.gerenciavel == true { return true }; return false }

    private func seloBateria(_ b: Int) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "battery.\(b > 75 ? 100 : b > 50 ? 75 : b > 25 ? 50 : 25)").foregroundStyle(b <= 20 ? Tema.alerta : Tema.azulTexto)
            Text(verbatim: "\(b)%").font(Tema.roboto(13, "Medium")).foregroundStyle(b <= 20 ? Tema.alerta : Tema.texto)
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(Capsule().fill(Tema.cartao)).overlay(Capsule().stroke(Tema.linha))
        .accessibilityElement(children: .ignore).accessibilityLabel(tf("Battery %d percent", b))
    }

    private func abas(_ d: Dispositivo) -> some View {
        let lista = Aba.allCases.filter { a in
            switch a {
            case .botoes: return d.tipo == .mouse
            case .teclas: return d.tipo == .teclado
            case .info: return true
            case .desempenho: return !(d.perfil?.niveis.isEmpty ?? true) || e.lidos[d.id]?.bateria != nil || e.midia[d.id] != nil
            }
        }
        return HStack(spacing: 28) {
            ForEach(lista, id: \.self) { a in
                Button { withAnimation(.easeInOut(duration: 0.15)) { aba = a } } label: {
                    VStack(spacing: 6) {
                        Text(t(a.rawValue)).font(Tema.roboto(14, aba == a ? "Medium" : "Regular"))
                            .foregroundStyle(aba == a ? Tema.azulTexto : Tema.textoFraco)
                        Rectangle().fill(aba == a ? Tema.azul : Color.clear).frame(height: 3)
                    }.fixedSize(horizontal: true, vertical: false).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(aba == a ? .isSelected : [])
            }
            Spacer()
        }
        .padding(.horizontal, 24).padding(.top, 2)
        .background(Tema.barra)
        .overlay(alignment: .bottom) { Rectangle().fill(Tema.linha).frame(height: 1) }
        .onAppear { if !lista.contains(aba), let p = lista.first { aba = p } }
    }

    private var avisoPermissao: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Tema.alerta)
            Text(t("Accessibility permission is missing. Without it, buttons cannot change.")).font(Tema.roboto(13))
            Spacer()
            botaoAzul(t("Open macOS settings")) {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 10)
        .background(Tema.alerta.opacity(0.14))
    }

    // MARK: Home

    private var home: some View {
        VStack(alignment: .leading, spacing: 14) {
            if e.dispositivos.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "cable.connector.slash").font(.system(size: 40)).foregroundStyle(Tema.textoFraco)
                    Text(t("No devices found")).font(Tema.roboto(16, "Medium"))
                    Text(t("Turn the device on or plug it in and wait a few seconds. If it still does not show up, teach the app in profiles.json."))
                        .font(Tema.roboto(13)).foregroundStyle(Tema.textoFraco).multilineTextAlignment(.center)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                let baixas = e.dispositivos.filter { (e.lidos[$0.id]?.bateria ?? 100) <= 20 }
                if !baixas.isEmpty {
                    HStack(spacing: 8) { ForEach(baixas, id: \.id) { d in chip("\(d.nome) \(e.lidos[d.id]?.bateria ?? 0)%", Tema.alerta, "battery.25") }; Spacer() }
                }
                if e.dispositivos.count > 6 { ScrollView(showsIndicators: false) { grade } } else { grade }
            }
            Spacer(minLength: 0)
            HStack(spacing: 14) {
                Spacer()
                Button(t("Reload profiles")) { recarregarPerfis() }.buttonStyle(.plain).font(Tema.roboto(11)).foregroundStyle(Tema.textoFraco.opacity(0.8))
                Button(t("Open profiles.json")) { abrirPastaDePerfis() }.buttonStyle(.plain).font(Tema.roboto(11)).foregroundStyle(Tema.textoFraco.opacity(0.8))
            }
            if let erro = Perfis.erro { Text(erro).font(Tema.roboto(12)).foregroundStyle(Tema.alerta) }
        }.padding(.horizontal, 24).padding(.vertical, 14)
    }

    // Cards in rows of three, sorted by kind (the list is already in that order).
    private var grade: some View {
        Grid(horizontalSpacing: 14, verticalSpacing: 12) {
            ForEach(Array(stride(from: 0, to: e.dispositivos.count, by: 3)), id: \.self) { i in
                GridRow {
                    ForEach(0..<3, id: \.self) { j in
                        if i + j < e.dispositivos.count { cartaoDispositivo(e.dispositivos[i + j]) } else { Color.clear.frame(height: 1) }
                    }
                }
            }
        }.padding(2)
    }

    private func cartaoDispositivo(_ d: Dispositivo) -> some View {
        let bat = e.lidos[d.id]?.bateria
        return Button { withAnimation(.easeInOut(duration: 0.2)) { pagina = .dispositivo(d.id) } } label: {
            VStack(spacing: 8) {
                ZStack {
                    Circle().fill(d.gerenciavel ? Tema.azul.opacity(0.14) : Tema.linha.opacity(0.5)).frame(width: 56, height: 56)
                    Image(systemName: d.tipo.icone).font(.system(size: 24)).foregroundStyle(d.gerenciavel ? Tema.azulTexto : Tema.textoFraco)
                }
                Text(d.nome).font(Tema.roboto(14, "Medium")).multilineTextAlignment(.center).lineLimit(2, reservesSpace: true)
                Text(verbatim: [d.tipo.nome, d.conexao].filter { !$0.isEmpty }.joined(separator: " · ")).font(Tema.roboto(12)).foregroundStyle(Tema.textoFraco).lineLimit(1)
                HStack(spacing: 6) {
                    if bat == nil { Color.clear.frame(width: 1, height: 22) } // keeps cards the same height
                    if let b = bat { chip("\(b)%", b <= 20 ? Tema.alerta : Tema.textoFraco, "battery.\(b > 75 ? 100 : b > 50 ? 75 : b > 25 ? 50 : 25)") }
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 10).frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 14).fill(Tema.cartao))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(d.gerenciavel ? Tema.azul.opacity(0.55) : Tema.linha, lineWidth: d.gerenciavel ? 1.5 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .accessibilityLabel([d.nome, d.tipo.nome, d.conexao, bat.map { tf("Battery %d percent", $0) } ?? ""].filter { !$0.isEmpty }.joined(separator: ", "))
    }

    private func chip(_ texto: String, _ cor: Color, _ icone: String? = nil) -> some View {
        HStack(spacing: 4) {
            if let icone { Image(systemName: icone).font(.system(size: 11)) }
            Text(verbatim: texto).font(Tema.roboto(11, "Medium"))
        }
        .foregroundStyle(cor).padding(.horizontal, 8).padding(.vertical, 3)
        .background(Capsule().stroke(cor.opacity(0.6)))
    }

    // MARK: one device's page

    private var semDispositivo: some View {
        VStack(spacing: 8) {
            Image(systemName: "questionmark.circle").font(.system(size: 36)).foregroundStyle(Tema.textoFraco)
            Text(t("This device is no longer connected")).font(Tema.roboto(14, "Medium"))
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private func paginaDispositivo(_ d: Dispositivo) -> some View {
        if !d.gerenciavel { paginaDetectado(d) }
        else if aba == .info { ScrollView { blocoInfo(d).padding(24) } }
        else if aba == .teclas && d.tipo == .teclado { abaTeclas(d) }
        else if aba == .botoes && d.tipo == .mouse { abaBotoes }
        else { abaDesempenho(d) }
    }

    // Device recognized but with no control profile: shows what is known and how to teach the app.
    private func paginaDetectado(_ d: Dispositivo) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            blocoInfo(d)
            VStack(alignment: .leading, spacing: 6) {
                Label(t("Customization is not available for this device"), systemImage: "slider.horizontal.3").font(Tema.roboto(14, "Medium")).foregroundStyle(Tema.textoFraco)
                Text(t("Its buttons, keys and settings cannot be changed here. Type, connection and battery are shown when the device reports them."))
                    .font(Tema.roboto(13)).foregroundStyle(Tema.textoFraco)
            }
            Spacer(minLength: 0)
        }.padding(24)
    }

    // Facts about any device, plus its driver and the way to look for one. Nothing is downloaded and nothing is searched.
    private func blocoInfo(_ d: Dispositivo) -> some View {
        let origem = d.driver?.origem ?? .nenhum
        // Displays and cameras with no listed driver are handled by macOS itself.
        let tratadoPeloSistema = origem == .nenhum && (d.tipo == .monitor || d.tipo == .camera || [.audio, .headset, .caixa].contains(d.tipo))
        let selo = origem == .sistema || tratadoPeloSistema ? t("Built into macOS") : origem == .terceiros ? t("Third-party") : t("None found")
        let explicacao = origem == .terceiros ? t("A driver that is not from Apple is handling this device.")
            : origem == .sistema || tratadoPeloSistema ? t("macOS already has a driver for this device. Nothing to install.")
            : t("No driver is bound to this device.")
        return VStack(alignment: .leading, spacing: 16) {
            VStack(spacing: 0) {
                infoLinha(t("Type"), d.tipo.nome)
                if let f = d.nomeFabricante { Divider().overlay(Tema.linha); infoLinha(t("Maker"), f) }
                if !d.codigo.isEmpty { Divider().overlay(Tema.linha); infoLinha(t("Code (vendor:product)"), d.codigo) }
                Divider().overlay(Tema.linha)
                if !d.conexao.isEmpty { infoLinha(t("Connection"), d.conexao) }
                if !d.detalhe.isEmpty && d.detalhe != d.conexao { Divider().overlay(Tema.linha); infoLinha(t("Detail"), d.detalhe) }
                Divider().overlay(Tema.linha)
                infoLinha(t("Driver"), selo)
                if let dr = d.driver { Divider().overlay(Tema.linha); infoLinha(t("Driver name"), dr.classe.isEmpty ? dr.bundle : dr.classe) }
            }
            .background(RoundedRectangle(cornerRadius: 12).fill(Tema.cartao))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Tema.linha))
            Text(explicacao).font(Tema.roboto(13)).foregroundStyle(Tema.textoFraco)
        }
    }

    private func infoLinha(_ rotulo: String, _ valor: String) -> some View {
        HStack {
            Text(rotulo).font(Tema.roboto(13)).foregroundStyle(Tema.textoFraco)
            Spacer()
            Text(verbatim: valor).font(Tema.roboto(13, "Medium"))
        }.padding(.horizontal, 16).padding(.vertical, 11)
    }

    // MARK: Buttons tab

    private var abaBotoes: some View {
        HStack(alignment: .top, spacing: 20) {
            DesenhoDoMouse(selecionado: $selecionado, pressionado: pressionado)
                .frame(width: 240, height: 320)
                .background(RoundedRectangle(cornerRadius: 12).fill(Tema.cartao))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Tema.linha))
            VStack(alignment: .leading, spacing: 8) {
                Text(t("What each button does")).font(Tema.roboto(14, "Medium")).foregroundStyle(Tema.textoFraco)
                VStack(spacing: 0) {
                    ForEach(Array(botoes.enumerated()), id: \.element.0) { i, b in
                        if i > 0 { Divider().overlay(Tema.linha) }
                        linha(b.0, b.1)
                    }
                }
                .background(RoundedRectangle(cornerRadius: 12).fill(Tema.cartao))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Tema.linha))
                Text(t("Press a mouse button and its row lights up. Changes apply to every mouse connected to the Mac. Left and right buttons are not listed here, so you can never lose the ability to click."))
                    .font(Tema.roboto(12)).foregroundStyle(Tema.textoFraco)
            }.frame(maxWidth: .infinity)
        }.padding(24)
    }

    // MARK: Keys tab

    private func abaTeclas(_ d: Dispositivo) -> some View {
        let (forma, padrao) = e.layout(d), linhas = linhasDeTeclas(d, forma, padrao), todas = Array(linhas.joined())
        let atual = todas.contains { $0.id == selTecla && !$0.fixa } ? selTecla : (todas.first { !$0.fixa }?.id ?? "")
        let mapeadas = Set(e.ajustes.filter { ($0.key.hasPrefix("k:") || $0.key.hasPrefix("m:") || $0.key.hasPrefix("c:")) && $0.value != "padrao" }.keys)
        return VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: "\(forma.nome) · \(padrao.nome)").font(Tema.roboto(12)).foregroundStyle(Tema.textoFraco).frame(maxWidth: .infinity, alignment: .trailing)
            DesenhoDoTeclado(linhas: linhas, selecionada: Binding(get: { atual }, set: { selTecla = $0 }), pressionada: pressionado, mapeadas: mapeadas)
                .padding(.vertical, 10).frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 12).fill(Tema.cartao))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Tema.linha))
            if !atual.isEmpty {
                linha(atual, tituloDaTecla(atual, linhas), funcoes: atual.hasPrefix("c:") ? funcoesPara(d, atual) : nil, soMidia: !atual.hasPrefix("c:"))
                    .background(RoundedRectangle(cornerRadius: 12).fill(Tema.cartao))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Tema.linha))
            }
            Text(d.controles.isEmpty ? t("Only function keys can change, and only to media functions the keyboard already has. Changes apply to every keyboard connected to the Mac. Press a key and it lights up.")
                 : t("Each key can only become another function this keyboard already has. Grayed keys are fixed by the keyboard."))
                .font(Tema.roboto(12)).foregroundStyle(Tema.textoFraco).fixedSize(horizontal: false, vertical: true)
        }.padding(.horizontal, 24).padding(.vertical, 16)
    }

    private func botaoAcao(_ chave: String, _ id: String, _ atual: String) -> some View {
        Button { definirAcao(chave, id) } label: {
            if atual == id { Label(acoes[id]!.nome, systemImage: "checkmark") } else { Text(acoes[id]!.nome) }
        }
    }

    // Functions this keyboard itself offers for a key: its other controls, never itself nor Easy-Switch.
    private func funcoesPara(_ d: Dispositivo, _ chave: String) -> [(id: String, nome: String)] {
        var vistos = Set<String>() // two ids with the same name would show as two equal rows
        return d.controles.filter { "c:\($0.cid)" != chave && !trocaDeHost.contains($0.cid) }.map { (id: "fn:\($0.cid)", nome: nomeDaFuncao($0.cid)) }.filter { vistos.insert($0.nome).inserted }
    }

    // `funcoes` (keyboard that declares its keys): the menu lists only those. `soMidia` (other keyboards): the menu lists only the media actions.
    private func linha(_ chave: String, _ titulo: String, funcoes: [(id: String, nome: String)]? = nil, soMidia: Bool = false) -> some View {
        let atual = e.ajustes[chave] ?? "padrao"
        let aceso = pressionado == chave
        let caixaDaAcao = HStack {
                Text(nomeDaAcao(atual)).font(Tema.roboto(13)).lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .semibold)).foregroundStyle(Tema.textoFraco)
            }
            .padding(.horizontal, 10).frame(width: 200, height: 30)
            .background(RoundedRectangle(cornerRadius: 6).fill(Tema.fundo))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Tema.linha))
        return HStack(spacing: 12) {
            Image(systemName: iconesDosBotoes[chave] ?? "circle").foregroundStyle(Tema.azulTexto).frame(width: 20).accessibilityHidden(true)
            Text(titulo).font(Tema.roboto(14, "Medium")).frame(maxWidth: .infinity, alignment: .leading)
            if emRender { caixaDaAcao } else { Menu {
                ForEach(acoesFixas, id: \.self) { id in botaoAcao(chave, id, atual) }
                Divider()
                if let funcoes {
                    ForEach(funcoes, id: \.id) { f in
                        Button { definirAcao(chave, f.id) } label: { if atual == f.id { Label(f.nome, systemImage: "checkmark") } else { Text(f.nome) } }
                    }
                } else if soMidia {
                    ForEach(categorias.filter { $0.nome == "Media" }.flatMap { $0.ids }, id: \.self) { id in botaoAcao(chave, id, atual) }
                } else {
                    ForEach(categorias, id: \.nome) { c in
                        Menu {
                            ForEach(c.ids, id: \.self) { id in botaoAcao(chave, id, atual) }
                        } label: { Label(t(c.nome), systemImage: c.icone) }
                    }
                    Divider()
                    Button(t("Open file, folder or app…")) { escolherArquivoPara(chave) }
                    Button(t("Open web page…")) { escolherPaginaPara(chave) }
                }
            } label: { caixaDaAcao }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel(tf("Action for %@", titulo)) }
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .background(aceso ? Tema.azul.opacity(0.32) : selecionado == chave ? Tema.azul.opacity(0.14) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture { selecionado = chave }
    }

    // MARK: Performance tab

    private func abaDesempenho(_ d: Dispositivo) -> some View {
        let niveis = d.perfil?.niveis ?? []
        let r = e.lidos[d.id]
        return VStack(alignment: .leading, spacing: 24) {
            if !niveis.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text(t("Sensitivity (DPI)")).font(Tema.roboto(14, "Medium")).foregroundStyle(Tema.textoFraco)
                    HStack(spacing: 14) {
                        ForEach(niveis, id: \.0) { n, dpi in cartaoDPI(n, dpi, ativo: r?.nivel == n, d) }
                    }
                    Text(t("The higher the DPI, the farther the cursor moves for the same hand movement."))
                        .font(Tema.roboto(12)).foregroundStyle(Tema.textoFraco)
                }
            }
            if d.perfil?.bateriaN != nil || r?.bateria != nil {
                VStack(alignment: .leading, spacing: 10) {
                    Text(t("Battery")).font(Tema.roboto(14, "Medium")).foregroundStyle(Tema.textoFraco)
                    cartaoBateria(r?.bateria)
                }
            }
            if let midia = e.midia[d.id] {
                VStack(alignment: .leading, spacing: 10) {
                    Text(t("Top row keys")).font(Tema.roboto(14, "Medium")).foregroundStyle(Tema.textoFraco)
                    Toggle(isOn: Binding(get: { midia }, set: { definirTeclasDoTopo(d, midiaPrimeiro: $0) })) {
                        Text(t("Media keys first (F1 to F12 need Fn)")).font(Tema.roboto(14, "Medium"))
                    }
                    .toggleStyle(.switch).padding(.horizontal, 16).padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Tema.cartao))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Tema.linha))
                    Text(t("Saved inside the keyboard. It works on any Mac the keyboard connects to."))
                        .font(Tema.roboto(12)).foregroundStyle(Tema.textoFraco)
                }
            }
        }.padding(24)
    }

    private func cartaoDPI(_ n: Int, _ dpi: Int, ativo: Bool, _ d: Dispositivo) -> some View {
        let pode = d.perfil?.dpiEscritaN != nil && e.lidos[d.id] != nil
        return Button { definirNivelDPI(n, d) } label: {
            VStack(spacing: 4) {
                Text(verbatim: "\(dpi)").font(Tema.roboto(30, "Bold"))
                Text("DPI").font(Tema.roboto(13, "Medium"))
                Text(tf("Level %d", n)).font(Tema.roboto(12)).opacity(0.85)
            }
            .foregroundStyle(ativo ? Color.white : Tema.texto)
            .frame(maxWidth: .infinity, minHeight: 112)
            .background(RoundedRectangle(cornerRadius: 12).fill(ativo ? Tema.azul : Tema.cartao))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(ativo ? Tema.azul : Tema.linha, lineWidth: ativo ? 2 : 1))
            .scaleEffect(ativo ? 1.02 : 1).animation(.spring(response: 0.3, dampingFraction: 0.7), value: ativo)
        }
        .buttonStyle(.plain).disabled(!pode).opacity(pode ? 1 : 0.5)
        .accessibilityLabel(tf("%d DPI, level %d", dpi, n)).accessibilityAddTraits(ativo ? .isSelected : [])
    }

    private func cartaoBateria(_ b: Int?) -> some View {
        let baixa = (b ?? 100) <= 20
        return HStack(spacing: 20) {
            Text(b.map { "\($0)%" } ?? "—").font(Tema.roboto(34, "Bold")).frame(width: 110, alignment: .leading)
            VStack(alignment: .leading, spacing: 8) {
                ZStack(alignment: .leading) {
                    Capsule().fill(Tema.linha)
                    GeometryReader { g in Capsule().fill(baixa ? Tema.alerta : Tema.azul).frame(width: g.size.width * CGFloat(b ?? 0) / 100) }
                }.frame(height: 12)
                Text(b == nil ? t("Device not found") : baixa ? t("Low charge. Charge the device soon.") : t("Charge is fine"))
                    .font(Tema.roboto(13)).foregroundStyle(baixa ? Tema.alerta : Tema.textoFraco)
            }
        }
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 12).fill(Tema.cartao))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Tema.linha))
        .accessibilityElement(children: .combine)
    }

    // MARK: Geral

    private var abaGeral: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(spacing: 0) {
                interruptor(t("Open at login"), t("The app sits in the menu bar as soon as you sign in."),
                            Binding(get: { e.login }, set: { _ in alternarAberturaNoLogin() }))
                Divider().overlay(Tema.linha)
                interruptor(t("Show battery in the menu bar"), t("The number appears beside the app icon."),
                            Binding(get: { e.ajustes["mostrarBateria"] != "0" }, set: { definirMostrarBateria($0) }))
                Divider().overlay(Tema.linha)
                interruptor(t("Alert when the battery is low"), t("A notification appears at 20% or less."),
                            Binding(get: { e.ajustes["avisoBateria"] == "1" }, set: { definirAvisoBateria($0) }))
            }
            .background(RoundedRectangle(cornerRadius: 12).fill(Tema.cartao))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Tema.linha))

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(t("Restore defaults")).font(Tema.roboto(14, "Medium"))
                    Text(t("Every button goes back to its original behavior.")).font(Tema.roboto(12)).foregroundStyle(Tema.textoFraco)
                }
                Spacer()
                botaoAzul(t("Restore")) { restaurarTudo() }
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 12).fill(Tema.cartao))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Tema.linha))

            Spacer(minLength: 0)
            Text(t("Deskmate is an independent, unofficial app. It is not affiliated with or endorsed by any hardware maker. Brands and product names belong to their owners and appear only to identify devices."))
                .font(Tema.roboto(11)).foregroundStyle(Tema.textoFraco)
        }.padding(24)
    }

    private func interruptor(_ titulo: String, _ detalhe: String, _ valor: Binding<Bool>) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(titulo).font(Tema.roboto(14, "Medium"))
                Text(detalhe).font(Tema.roboto(12)).foregroundStyle(Tema.textoFraco)
            }
            Spacer()
            Toggle(titulo, isOn: valor).labelsHidden().toggleStyle(.switch).tint(Tema.azul)
        }.padding(16)
    }

    private func botaoAzul(_ titulo: String, _ acao: @escaping () -> Void) -> some View {
        Button(action: acao) {
            Text(titulo).font(Tema.roboto(13, "Medium")).foregroundStyle(.white)
                .padding(.horizontal, 16).frame(height: 32)
                .background(RoundedRectangle(cornerRadius: 6).fill(Tema.azul))
        }.buttonStyle(.plain)
    }

    private func botaoContorno(_ titulo: String, _ icone: String, _ acao: @escaping () -> Void) -> some View {
        Button(action: acao) {
            Label(titulo, systemImage: icone).font(Tema.roboto(13, "Medium")).foregroundStyle(Tema.azulTexto)
                .padding(.horizontal, 12).frame(height: 32)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Tema.azul))
        }.buttonStyle(.plain)
    }
}

// MARK: Function-key drawing

struct Tecla: Identifiable {
    let id: String          // "c:<control id>" (declared key), "k:<keycode>" or "m:<media type>"
    let rotulo: String
    var largura = 1.25      // in key units
    var icone: String? = nil
    var fixa = false        // the keyboard does not let this key change
    var vazio = false       // empty space between key groups
}
// Top-row media keys. Many keyboards send these as system events instead of F1 to F12, so they get their own strip.
let teclasDeMidia: [Tecla] = [
    Tecla(id: "m:3", rotulo: t("Brightness down"), largura: 1.875, icone: "sun.min"), Tecla(id: "m:2", rotulo: t("Brightness up"), largura: 1.875, icone: "sun.max"),
    Tecla(id: "m:18", rotulo: acoes["anterior"]!.nome, largura: 1.875, icone: "backward.fill"), Tecla(id: "m:16", rotulo: acoes["playPause"]!.nome, largura: 1.875, icone: "playpause.fill"),
    Tecla(id: "m:17", rotulo: acoes["proxima"]!.nome, largura: 1.875, icone: "forward.fill"), Tecla(id: "m:7", rotulo: acoes["mudo"]!.nome, largura: 1.875, icone: "speaker.slash.fill"),
    Tecla(id: "m:1", rotulo: acoes["volMenos"]!.nome, largura: 1.875, icone: "speaker.wave.1.fill"), Tecla(id: "m:0", rotulo: acoes["volMais"]!.nome, largura: 1.875, icone: "speaker.wave.3.fill"),
]
// What the device lets you change. A keyboard that declares its function keys decides which ones are editable;
// any other keyboard gets F1 to F12 plus the media keys.
func linhasDeTeclas(_ d: Dispositivo, _ forma: FormaTeclado, _ padrao: PadraoTeclado) -> [[Tecla]] {
    let editaveis: [Int: Tecla] = d.controles.isEmpty
        ? Dictionary(uniqueKeysWithValues: codigosDeFuncao.enumerated().map { ($0 + 1, Tecla(id: "k:\($1)", rotulo: "F\($0 + 1)")) })
        : Dictionary(d.controles.map { ($0.posicao, Tecla(id: "c:\($0.cid)", rotulo: "F\($0.posicao)", fixa: !$0.reprogramavel)) }, uniquingKeysWith: { a, _ in a })
    let desenho = linhasDoLayout(forma, padrao) { editaveis[$0] }
    return d.controles.isEmpty ? [teclasDeMidia] + desenho : desenho
}
func tituloDaTecla(_ chave: String, _ linhas: [[Tecla]]) -> String {
    guard let k = linhas.joined().first(where: { $0.id == chave }) else { return chave }
    return k.icone != nil ? k.rotulo : tf("Key: %@", k.rotulo)
}

struct DesenhoDoTeclado: View {
    var linhas: [[Tecla]]
    @Binding var selecionada: String
    var pressionada: String?
    var mapeadas: Set<String>
    private let vao: CGFloat = 3
    private var unidade: CGFloat { min(36, 680 / CGFloat(linhas.map { $0.reduce(0) { $0 + $1.largura } }.max() ?? 15)) }

    var body: some View {
        VStack(alignment: .leading, spacing: vao + 1) {
            ForEach(Array(linhas.enumerated()), id: \.offset) { _, linha in
                HStack(spacing: 0) { ForEach(linha) { tecla($0) } }
            }
        }
        .fixedSize().frame(maxWidth: .infinity)
    }

    @ViewBuilder private func tecla(_ k: Tecla) -> some View {
        let ativa = selecionada == k.id, acesa = pressionada == k.id
        if k.vazio { Color.clear.frame(width: CGFloat(k.largura) * unidade, height: 1) } else { Button { selecionada = k.id } label: {
            Group { if let i = k.icone { Image(systemName: i) } else { Text(verbatim: k.rotulo) } }
                .font(Tema.roboto(max(8, unidade * 0.27), "Medium")).lineLimit(1).minimumScaleFactor(0.6)
                .frame(width: CGFloat(k.largura) * unidade - vao, height: unidade * 0.8)
                .foregroundStyle(k.fixa ? Tema.textoFraco.opacity(0.55) : ativa ? Color.white : Tema.texto)
                .background(RoundedRectangle(cornerRadius: 6).fill(acesa ? Tema.azul.opacity(0.55) : ativa ? Tema.azul : Tema.fundo))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Tema.linha))
                .overlay(alignment: .topTrailing) { if mapeadas.contains(k.id) { Circle().fill(ativa ? Color.white : Tema.azul).frame(width: 6, height: 6).padding(3) } }
        }
        .buttonStyle(.plain).disabled(k.fixa).padding(.trailing, vao)
        .accessibilityLabel(k.icone == nil ? tf("Key: %@", k.rotulo) : k.rotulo).accessibilityHidden(k.id.hasPrefix("x:")) // drawn-only keys add noise for VoiceOver
        .accessibilityAddTraits(ativa ? .isSelected : []) }
    }
}

// Top view of a mouse; each part is clickable and lights up when the real button is pressed.
struct DesenhoDoMouse: View {
    @Binding var selecionado: String
    var pressionado: String?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 80)
                .fill(LinearGradient(colors: [Tema.cartao, Tema.fundo], startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 80).stroke(Tema.textoFraco.opacity(0.7), lineWidth: 1.5))
                .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
                .frame(width: 140, height: 250).position(x: 120, y: 160)
            Path { p in p.move(to: CGPoint(x: 120, y: 40)); p.addLine(to: CGPoint(x: 120, y: 120)) }
                .stroke(Tema.linha, lineWidth: 1.5)
            Path { p in p.move(to: CGPoint(x: 50, y: 120)); p.addLine(to: CGPoint(x: 190, y: 120)) }
                .stroke(Tema.linha, lineWidth: 1.5)
            parte("2", t("Middle button"), 14, 38, 120, 78)
            parte("L", t("Tilt wheel left"), 24, 24, 94, 78, simbolo: "chevron.left")
            parte("R", t("Tilt wheel right"), 24, 24, 146, 78, simbolo: "chevron.right")
            parte("4", t("Button 5, front side"), 12, 40, 44, 158, numero: "5")
            parte("3", t("Button 4, rear side"), 12, 40, 44, 208, numero: "4")
        }
        .frame(width: 240, height: 320)
    }

    private func parte(_ chave: String, _ nome: String, _ w: CGFloat, _ h: CGFloat, _ x: CGFloat, _ y: CGFloat,
                       simbolo: String? = nil, numero: String? = nil) -> some View {
        let ativo = selecionado == chave
        let aceso = pressionado == chave
        return Button { selecionado = chave } label: {
            ZStack {
                if aceso { Circle().fill(Tema.azul.opacity(0.35)).frame(width: 40, height: 40) }
                if let simbolo { Image(systemName: simbolo).font(.system(size: 14, weight: .bold)).foregroundStyle(ativo || aceso ? Tema.azulTexto : Tema.textoFraco) }
                else { Capsule().fill(ativo || aceso ? Tema.azul : Tema.textoFraco.opacity(0.55)).frame(width: w, height: h) }
                if let numero { Text(numero).font(Tema.roboto(10, "Bold")).foregroundStyle(.white) }
            }
            .frame(width: max(w, 40), height: max(h, 40))
            .scaleEffect(aceso ? 1.25 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(nome)
        .accessibilityAddTraits(ativo ? .isSelected : [])
        .position(x: x, y: y)
    }
}

// MARK: menu bar items (hosted in NSMenuItem.view)

struct SeletorDPIMenu: View {
    @ObservedObject private var e = Estado.compartilhado

    var body: some View {
        let niveis = dispositivoPrincipal?.perfil?.niveis ?? []
        VStack(alignment: .leading, spacing: 6) {
            Text(t("Sensitivity (DPI)")).font(Tema.roboto(11, "Medium")).foregroundStyle(Tema.textoFraco)
            HStack(spacing: 6) {
                ForEach(niveis, id: \.0) { n, dpi in
                    let ativo = e.nivel == n
                    Button { definirNivelDPI(n); fecharMenuDaBarra() } label: {
                        Text(verbatim: "\(dpi)").font(Tema.roboto(12, "Medium"))
                            .foregroundStyle(ativo ? Color.white : Tema.texto)
                            .frame(maxWidth: .infinity, minHeight: 28)
                            .background(RoundedRectangle(cornerRadius: 6).fill(ativo ? Tema.azul : Tema.linha.opacity(0.5)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tf("%d DPI, level %d", dpi, n)).accessibilityAddTraits(ativo ? .isSelected : [])
                }
            }
        }
        .padding(.horizontal, 14).frame(minWidth: 290, maxWidth: .infinity, minHeight: 62, maxHeight: 62)
    }
}

enum Janela {
    static var janela: NSWindow?
    static func mostrar(_ pagina: Pagina = .home, aba: Aba = .botoes) {
        let nova = janela == nil
        if nova {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 520), styleMask: [.titled, .closable, .miniaturizable],
                             backing: .buffered, defer: false)
            w.title = "Deskmate"; w.isReleasedWhenClosed = false
            w.center(); janela = w
        }
        if nova || pagina != .home { janela?.contentView = NSHostingView(rootView: Ajustes(pagina: pagina, aba: aba)) } // a page was asked for: open on it
        NSApp.activate(ignoringOtherApps: true)
        janela?.makeKeyAndOrderFront(nil)
    }
}

// Writes PNGs of the pages (light and dark) so you can check the look without opening a window: `Deskmate --render <pasta> [--demo]`.
// With --demo, uses example devices (keyboard, display) just to see the Home layout.
var emRender = false // the preview renderer cannot draw native pop-up menus, so it draws the closed menu box instead
@MainActor func renderizar(_ pasta: String, demo: Bool) {
    emRender = true
    registrarFontes()
    // example devices (made-up ids) to see the layout; the example profile only exists during this run
    func ex(_ nome: String, _ t: TipoDispositivo, _ v: Int, _ p: Int, _ c: String) -> Dispositivo {
        Dispositivo(id: "\(v):\(p)", nome: nome, tipo: t, vid: v, pid: p, conexao: c, detalhe: c, perfil: Perfis.perfil(vid: v, pid: p), bateriaSistema: nil)
    }
    Perfis.atual.perfis = [Perfil(nome: "Example", tipo: "mouse", vid: "0x1234", pid: "0x0001", bateria: "0x01", dpiLeitura: "0x02", dpiEscrita: "0x03",
                                  dpi: ["1": 1000, "2": 1600, "3": 2400, "4": 4000])]
    dispositivosAchados = [ex("Wireless Mouse", .mouse, 0x1234, 0x0001, "Bluetooth")]
    if demo {
        dispositivosAchados += [ex("Wireless Keyboard", .teclado, 0x1234, 0x0002, "USB"), ex("External Display", .monitor, 0x1234, 0x0003, t("Video")),
                                 ex("Wireless Headset", .headset, 0x1234, 0x0004, "Bluetooth"), ex("Desk Speaker", .caixa, 0x1234, 0x0005, "Bluetooth")]
    }
    leituras = ["\(0x1234):\(0x0001)": (bateria: 82, nivel: 2), "\(0x1234):\(0x0004)": (bateria: 15, nivel: nil)]
    Estado.compartilhado.recarregar()
    let mouse = "\(0x1234):\(0x0001)", teclado = "\(0x1234):\(0x0002)", monitor = "\(0x1234):\(0x0003)"
    let paginas: [(String, Pagina, Aba)] = [("home", .home, .botoes), ("botoes", .dispositivo(mouse), .botoes),
                                            ("desempenho", .dispositivo(mouse), .desempenho), ("teclas", .dispositivo(teclado), .teclas), ("detectado", .dispositivo(monitor), .botoes),
                                            ("geral", .geral, .botoes)]
    // menu bar icons: one kind, several kinds (drawn black on white here; the menu bar tints it)
    for (nome, tipos) in [("um", [TipoDispositivo.mouse]), ("varios", [.mouse, .teclado, .headset])] {
        guard let img = iconeDaBarra(tipos) else { continue }
        let v = Image(nsImage: img).renderingMode(.template).foregroundStyle(Color.black).padding(6).background(Color.white)
        let r = ImageRenderer(content: v); r.scale = 4
        if let tiff = r.nsImage?.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: "\(pasta)/barra-\(nome).png"))
        }
    }
    for (nomePag, pag, aba) in paginas {
        for (nome, esquema) in [("claro", ColorScheme.light), ("escuro", ColorScheme.dark)] {
            let r = ImageRenderer(content: Ajustes(pagina: pag, aba: aba).environment(\.colorScheme, esquema))
            r.scale = 2
            if let tiff = r.nsImage?.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                try? png.write(to: URL(fileURLWithPath: "\(pasta)/\(nomePag)-\(nome).png"))
            }
        }
    }
}
