import Foundation

// UI language: follows the Mac's language list (Portuguese or Spanish), English otherwise.
// Code and keys stay in English. To test another language: DESKMATE_LANG=pt (or es, en) Deskmate
let idioma: String = {
    let l = ProcessInfo.processInfo.environment["DESKMATE_LANG"] ?? Locale.preferredLanguages.first ?? "en"
    return l.hasPrefix("pt") ? "pt" : l.hasPrefix("es") ? "es" : "en"
}()

// t("English text") returns the text in the current language. Missing keys fall back to English.
func t(_ en: String) -> String { idioma == "en" ? en : (traducoes[en]?[idioma == "pt" ? 0 : 1] ?? en) }
func tf(_ en: String, _ args: CVarArg...) -> String { String(format: t(en), arguments: args) }

// key (English): [Portuguese (Brazil), Spanish]
private let traducoes: [String: [String]] = [
    // actions
    "Default (original behavior)": ["Padrão (comportamento original)", "Predeterminado (comportamiento original)"],
    "Disabled": ["Desativado", "Desactivado"],
    "App windows": ["Janelas do app", "Ventanas de la app"],
    "Space to the left": ["Espaço à esquerda", "Escritorio a la izquierda"],
    "Space to the right": ["Espaço à direita", "Escritorio a la derecha"],
    "Show Desktop": ["Mostrar Mesa", "Mostrar escritorio"],
    "Full screen / maximize window": ["Tela cheia / maximizar janela", "Pantalla completa / maximizar ventana"],
    "Lock screen": ["Bloquear tela", "Bloquear pantalla"],
    "Screenshot (selection)": ["Captura de tela (área)", "Captura de pantalla (selección)"],
    "Copy": ["Copiar", "Copiar"], "Paste": ["Colar", "Pegar"], "Undo": ["Desfazer", "Deshacer"],
    "Close window": ["Fechar janela", "Cerrar ventana"], "New tab": ["Nova aba", "Nueva pestaña"],
    "Zoom in": ["Aumentar o zoom", "Acercar"], "Zoom out": ["Diminuir o zoom", "Alejar"], "Reset zoom": ["Redefinir zoom", "Restablecer zoom"],
    "Window to the left half": ["Janela na metade esquerda", "Ventana en la mitad izquierda"],
    "Window to the right half": ["Janela na metade direita", "Ventana en la mitad derecha"],
    "Window fills the screen": ["Janela ocupa a tela toda", "La ventana ocupa toda la pantalla"],
    "Play / pause": ["Tocar / pausar", "Reproducir / pausar"], "Next track": ["Próxima faixa", "Pista siguiente"],
    "Previous track": ["Faixa anterior", "Pista anterior"], "Mute": ["Mudo", "Silenciar"],
    "Double click": ["Clique duplo", "Doble clic"], "Middle click": ["Clique do meio", "Clic central"],
    "Back (previous page)": ["Voltar (página anterior)", "Atrás (página anterior)"],
    "Forward (next page)": ["Avançar (próxima página)", "Adelante (página siguiente)"],
    "Navigation": ["Navegação", "Navegación"], "Productivity": ["Produtividade", "Productividad"], "System": ["Sistema", "Sistema"],
    "Windows and spaces": ["Janelas e espaços", "Ventanas y escritorios"], "Media": ["Multimídia", "Multimedia"],
    "Zoom": ["Zoom", "Zoom"], "Mouse clicks": ["Cliques do mouse", "Clics del ratón"],
    // buttons
    "Middle button": ["Botão do meio", "Botón central"],
    "Button 4 (rear side button)": ["Botão 4 (lateral de trás)", "Botón 4 (lateral trasero)"],
    "Button 5 (front side button)": ["Botão 5 (lateral da frente)", "Botón 5 (lateral delantero)"],
    "Tilt wheel left": ["Inclinar a roda para a esquerda", "Inclinar la rueda a la izquierda"],
    "Tilt wheel right": ["Inclinar a roda para a direita", "Inclinar la rueda a la derecha"],
    "Button 5, front side": ["Botão 5, lateral da frente", "Botón 5, lateral delantero"],
    "Button 4, rear side": ["Botão 4, lateral de trás", "Botón 4, lateral trasero"],
    "Open: ": ["Abrir: ", "Abrir: "], "Page: ": ["Página: ", "Página: "],
    // alerts and dialogs
    "Device battery at %d%%": ["Bateria do dispositivo em %d%%", "Batería del dispositivo al %d%%"],
    "Charge it soon.": ["Carregue em breve.", "Cárgalo pronto."],
    "Choose the file, folder or app this button will open": ["Escolha o arquivo, a pasta ou o app que o botão vai abrir", "Elige el archivo, la carpeta o la app que abrirá este botón"],
    "Web page address": ["Endereço da página web", "Dirección de la página web"],
    "Example: https://www.apple.com": ["Exemplo: https://www.apple.com", "Ejemplo: https://www.apple.com"],
    "Save": ["Salvar", "Guardar"], "Cancel": ["Cancelar", "Cancelar"],
    // menus
    "Open Deskmate…": ["Abrir o Deskmate…", "Abrir Deskmate…"], "Quit Deskmate": ["Sair do Deskmate", "Salir de Deskmate"],
    "Buy me a coffee": ["Me pague um café", "Invítame a un café"],
    "Open file, folder or app…": ["Abrir arquivo, pasta ou app…", "Abrir archivo, carpeta o app…"],
    "Open web page…": ["Abrir página web…", "Abrir página web…"],
    "No devices found": ["Nenhum dispositivo encontrado", "No se encontró ningún dispositivo"],
    "Devices (%d)": ["Dispositivos (%d)", "Dispositivos (%d)"],
    "Show battery in menu bar": ["Mostrar bateria na barra", "Mostrar batería en la barra"], "Quit": ["Sair", "Salir"],
    "Deskmate: Accessibility permission missing": ["Deskmate: falta a permissão de Acessibilidade", "Deskmate: falta el permiso de Accesibilidad"],
    ", battery %d percent": [", bateria %d por cento", ", batería %d por ciento"],
    // device types
    "Mouse": ["Mouse", "Ratón"], "Keyboard": ["Teclado", "Teclado"], "Camera": ["Câmera", "Cámara"], "Monitor": ["Monitor", "Monitor"],
    "Audio": ["Áudio", "Audio"], "Other": ["Outro", "Otro"], "Video": ["Vídeo", "Vídeo"],
    "Device": ["Dispositivo", "Dispositivo"], "HID device": ["Dispositivo HID", "Dispositivo HID"], "USB device": ["Dispositivo USB", "Dispositivo USB"],
    "profiles.json has an error: %@": ["profiles.json com erro: %@", "profiles.json tiene un error: %@"],
    // window
    "Buttons": ["Botões", "Botones"], "Performance": ["Desempenho", "Rendimiento"],
    "My devices": ["Meus dispositivos", "Mis dispositivos"], "General": ["Geral", "General"],
    "Back to my devices": ["Voltar para meus dispositivos", "Volver a mis dispositivos"],
    "%d devices found": ["%d dispositivos encontrados", "%d dispositivos encontrados"],
    "General settings": ["Ajustes gerais", "Ajustes generales"],
    "Battery %d percent": ["Bateria %d por cento", "Batería %d por ciento"],
    "Accessibility permission is missing. Without it, buttons cannot change.": ["Falta a permissão de Acessibilidade. Sem ela, os botões não mudam.", "Falta el permiso de Accesibilidad. Sin él, los botones no cambian."],
    "Open macOS settings": ["Abrir ajustes do macOS", "Abrir ajustes de macOS"],
    "Turn the device on or plug it in and wait a few seconds. If it still does not show up, teach the app in profiles.json.": ["Ligue o aparelho ou conecte-o e espere alguns segundos. Se ele não aparecer, ensine o app em profiles.json.", "Enciende o conecta el dispositivo y espera unos segundos. Si no aparece, enséñale a la app en profiles.json."],
    "Mice, keyboards, displays and other devices macOS can see show up here. Mice get button remapping. Battery and DPI need a profile.": ["Mouses, teclados, telas e outros aparelhos que o macOS enxerga aparecem aqui. Mouses têm remapeamento de botões. Bateria e DPI dependem de perfil.", "Aquí aparecen ratones, teclados, pantallas y otros dispositivos que macOS detecta. Los ratones tienen reasignación de botones. La batería y el DPI necesitan un perfil."],
    "Reload profiles": ["Recarregar perfis", "Recargar perfiles"], "Open profiles.json": ["Abrir profiles.json", "Abrir profiles.json"],
    "Full control": ["Controle total", "Control total"], "Detected": ["Detectado", "Detectado"],
    "full control": ["controle total", "control total"], "buttons": ["botões", "botones"], "detected": ["detectado", "detectado"],
    "This device is no longer connected": ["Este dispositivo não está mais conectado", "Este dispositivo ya no está conectado"],
    "Type": ["Tipo", "Tipo"], "Code (vendor:product)": ["Código (fabricante:produto)", "Código (fabricante:producto)"],
    "Connection": ["Conexão", "Conexión"], "Detail": ["Detalhe", "Detalle"],
    "Recognized, but not controlled yet": ["Reconhecido, mas ainda sem controle", "Reconocido, pero aún sin control"],
    "The app knows this device exists, but it does not know its protocol yet. Displays and cameras usually use their own protocols, which need separate study. To teach a device whose registers you already know, add a profile to profiles.json (no rebuild needed).": ["O app sabe que este aparelho existe, mas ainda não conhece o protocolo dele. Telas e câmeras costumam usar protocolos próprios, que exigem estudo à parte. Para ensinar um aparelho cujos registros você já conhece, adicione um perfil em profiles.json (sem recompilar).", "La app sabe que este dispositivo existe, pero aún no conoce su protocolo. Las pantallas y cámaras suelen usar protocolos propios, que requieren un estudio aparte. Para enseñar un dispositivo cuyos registros ya conoces, agrega un perfil en profiles.json (sin recompilar)."],
    "Copy profile snippet": ["Copiar trecho do perfil", "Copiar fragmento del perfil"],
    "What each button does": ["Ação de cada botão", "Qué hace cada botón"],
    "Press a mouse button and its row lights up. Changes apply to every mouse connected to the Mac. Left and right buttons are not listed here, so you can never lose the ability to click.": ["Aperte um botão do mouse e a linha dele acende. As mudanças valem para todos os mouses ligados ao Mac. Os botões esquerdo e direito não aparecem aqui para você nunca ficar sem clicar.", "Pulsa un botón del ratón y su fila se ilumina. Los cambios valen para todos los ratones conectados al Mac. Los botones izquierdo y derecho no aparecen aquí para que nunca te quedes sin poder hacer clic."],
    "Action for %@": ["Ação do %@", "Acción de %@"],
    "Sensitivity (DPI)": ["Sensibilidade (DPI)", "Sensibilidad (DPI)"],
    "The higher the DPI, the farther the cursor moves for the same hand movement.": ["Quanto maior o DPI, mais longe o cursor vai com o mesmo movimento da mão.", "Cuanto mayor el DPI, más lejos llega el cursor con el mismo movimiento de la mano."],
    "Level %d": ["Nível %d", "Nivel %d"], "%d DPI, level %d": ["%d DPI, nível %d", "%d DPI, nivel %d"],
    "Battery": ["Bateria", "Batería"], "Device not found": ["Aparelho não encontrado", "Dispositivo no encontrado"],
    "Low charge. Charge the device soon.": ["Carga baixa. Carregue o aparelho em breve.", "Carga baja. Carga el dispositivo pronto."],
    "Charge is fine": ["Carga em dia", "Carga correcta"],
    "Open at login": ["Abrir ao ligar o Mac", "Abrir al iniciar sesión"],
    "The app sits in the menu bar as soon as you sign in.": ["O app fica na barra de menu assim que você entra.", "La app queda en la barra de menús en cuanto inicias sesión."],
    "Show battery in the menu bar": ["Mostrar a bateria na barra de menu", "Mostrar la batería en la barra de menús"],
    "The number appears beside the app icon.": ["O número aparece ao lado do ícone do app.", "El número aparece junto al icono de la app."],
    "Alert when the battery is low": ["Avisar quando a bateria estiver baixa", "Avisar cuando la batería esté baja"],
    "A notification appears at 20% or less.": ["Uma notificação aparece com 20% ou menos.", "Aparece una notificación con 20% o menos."],
    "Restore defaults": ["Restaurar padrões", "Restaurar valores"], "Restore": ["Restaurar", "Restaurar"],
    "Every button goes back to its original behavior.": ["Todos os botões voltam ao comportamento original.", "Todos los botones vuelven a su comportamiento original."],
    "Deskmate is an independent, unofficial app. It is not affiliated with or endorsed by any hardware maker. Brands and product names belong to their owners and appear only to identify devices.": ["Deskmate é um app independente e não oficial. Não tem ligação com nenhum fabricante de hardware nem é apoiado por algum. Marcas e nomes de produtos são dos seus donos e aparecem só para identificar os aparelhos.", "Deskmate es una app independiente y no oficial. No está afiliada ni respaldada por ningún fabricante de hardware. Las marcas y nombres de productos pertenecen a sus dueños y aparecen solo para identificar dispositivos."],
    "No device with battery or DPI": ["Nenhum dispositivo com bateria ou DPI", "Ningún dispositivo con batería o DPI"],
    "Accessibility permission missing": ["Falta permissão de Acessibilidade", "Falta el permiso de Accesibilidad"],
    "Connected": ["Conectado", "Conectado"], "Not found": ["Não encontrado", "No encontrado"],
]
