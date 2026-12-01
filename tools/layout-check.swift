// Self-check for Sources/Layout.swift: every size and standard has 6 rows of equal width and unique key ids.
// Run: mkdir -p /tmp/lc && cp tools/layout-check.swift /tmp/lc/main.swift && swiftc -o /tmp/lc/t /tmp/lc/main.swift Sources/Layout.swift && /tmp/lc/t
struct Tecla { let id: String; let rotulo: String; var largura = 1.25; var icone: String? = nil; var fixa = false; var vazio = false }
func t(_ s: String) -> String { s }
struct Dispositivo { var nome = ""; var id = "x"; var vid = 0; var pid = 0 }
var bad = 0
for f in FormaTeclado.allCases { for p in PadraoTeclado.allCases {
    let l = linhasDoLayout(f, p) { _ in nil }
    let w = l.map { $0.reduce(0) { $0 + $1.largura } }
    let ids = Set(l.joined().map { $0.id })
    if Set(w).count != 1 || ids.count != l.joined().count || l.count != 6 { bad += 1; print("FAIL", f, p, w) }
}}
for (n, esperado) in [("Pebble Keys 2 K380s", FormaTeclado.mini), ("MX Keys", .completo), ("G413 TKL", .tkl)] where formaDoTeclado(Dispositivo(nome: n)) != esperado { bad += 1; print("FAIL nome", n) }
print(bad == 0 ? "OK" : "BAD")
