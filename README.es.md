# Deskmate

[English](README.md) · [Português](README.pt-BR.md) · **Español**

App gratuita y de código abierto para la barra de menús de macOS que da ajustes reales a tu ratón:

- **Reasigna botones** de cualquier ratón: botón central, laterales 4 y 5 e inclinación de la rueda a izquierda/derecha. Son 32 acciones en categorías (navegación, productividad, sistema, ventanas, multimedia, zoom, clics), entre ellas atrás/adelante, organizar ventanas, teclas multimedia, atajos y abrir apps, archivos o páginas web.
- **Personaliza solo las teclas de función**, y solo las que el dispositivo permite. Un teclado Logitech que declara sus teclas reprogramables (HID++) muestra exactamente esas; cualquier otro teclado muestra F1 a F12 y las teclas multimedia. En un teclado Logitech, cada tecla solo se convierte en otra función que el propio teclado tiene (búsqueda, emoji, silencio…); en otros teclados, una función multimedia.
- **Teclados Logitech por Bluetooth (HID++ 2.0):** nivel de batería y el interruptor de la fila superior (multimedia primero o F1 a F12 primero). Probado en un modelo de teclado; otros dispositivos Logitech con HID++ pueden funcionar.
- **Batería** en la barra de menús, con aviso de carga baja. Usa el nivel que informa macOS, o un perfil para dispositivos que lo necesitan.
- **Niveles de DPI** para dispositivos que tienen perfil.
- Detecta **cualquier accesorio de cualquier marca**: ratones, teclados, monitores (incluidos los monitores Dell), cámaras y dispositivos de audio. Cada accesorio aparece en la pantalla de inicio. Hoy los ratones tienen reasignación completa de botones; los monitores, cámaras y teclados aparecen como detectados, y cualquier dispositivo puede recibir batería y DPI mediante un perfil.
- Muestra el **controlador** de cada dispositivo: fabricante, si macOS ya tiene uno o es de terceros. Un botón abre una búsqueda web (y la página de soporte del fabricante, en marcas conocidas). Deskmate nunca descarga ni instala controladores.
- Se abre al iniciar sesión. Sin icono en el Dock.
- Habla **inglés, portugués (Brasil) y español**, según el idioma de tu Mac.

<img alt="Pantalla de inicio de Deskmate con un ratón, un teclado y un monitor" src="docs/images/home.png">

<img alt="Pestaña Botones de Deskmate: una acción para cada botón del ratón" src="docs/images/buttons.png">

<img alt="Pestaña Rendimiento de Deskmate con niveles de DPI y batería" src="docs/images/performance.png">

## Instalación
1. Descarga `Deskmate.dmg` desde la página de Releases, ábrelo y arrastra Deskmate a **Applications**.
2. La app no está notarizada por Apple (eso requiere una cuenta de desarrollador de pago). La primera vez, **haz clic derecho en la app > Abrir > Abrir**.
   Si macOS aún la bloquea: Ajustes del Sistema > Privacidad y seguridad > "Abrir de todos modos".
   Alternativa en Terminal: `xattr -dr com.apple.quarantine /Applications/Deskmate.app`.
3. Concede **Accesibilidad** cuando la ventana lo pida (Ajustes del Sistema > Privacidad y seguridad > Accesibilidad). Sin ella, los botones no cambian. Los botones empiezan a funcionar en cuanto activas el interruptor, sin reiniciar.
4. Opcional: en el engranaje, activa "Abrir al iniciar sesión".

Requiere macOS 13 o posterior. Versión universal (Intel y Apple Silicon).

**Desinstalar:** cierra la app (menú > Salir), borra `Deskmate.app` de Applications y la carpeta `~/Library/Application Support/Deskmate`.

## Cómo usarla
- **Icono en la barra de menús:** batería junto al icono, un encabezado con el estado del dispositivo, selector de DPI (cuando el perfil tiene niveles) y un submenú por botón.
- **Ventana "Abrir Deskmate…":**
  - **Mis dispositivos** muestra una tarjeta por dispositivo. "Control total" significa que existe un perfil con registros. "Botones" es un ratón con reasignación. "Detectado" es un dispositivo que la app ve pero aún no controla.
  - **Pestaña Botones:** un dibujo del ratón y una acción por botón. Pulsa un botón real y su fila se ilumina.
  - **Pestaña Rendimiento:** niveles de DPI y batería, cuando existan.
  - **Engranaje:** abrir al iniciar sesión, mostrar batería en la barra, aviso de batería baja, restaurar valores.
- Los cambios de botones valen para **todos los ratones** conectados al Mac. Los botones izquierdo y derecho nunca aparecen en la lista, así que siempre puedes hacer clic.

## Perfiles (sin recompilar)
La batería y el DPI no son estándar entre dispositivos. Enséñale un dispositivo a la app con un perfil en `~/Library/Application Support/Deskmate/profiles.json`:

1. En la pantalla de inicio, pulsa **Abrir profiles.json**.
2. Abre un dispositivo "Detectado" y pulsa **Copiar fragmento del perfil** para obtener un esqueleto con los ids de fabricante y producto.
3. Pégalo en `profiles`, completa los campos, guarda y pulsa **Recargar perfiles**.

```json
{
  "name": "Mi ratón",
  "type": "mouse",
  "vid": "0x1234",
  "pid": "0x0001",
  "battery": "0x01",
  "dpiRead": "0x02",
  "dpiWrite": "0x03",
  "dpi": { "1": 800, "2": 1600, "3": 2400 }
}
```

Completa los registros solo si sabes lo que hacen: escribir en el registro equivocado cambia la configuración del dispositivo.
La detección solo lee el registro del sistema (HID, USB y pantallas). `Deskmate --list` muestra lo detectado.

## Límites
- En teclados sin HID++, el cambio de teclas de función vale para todos los teclados conectados al Mac, porque macOS no dice qué teclado envió la tecla. Las teclas que el propio teclado fija (como Easy-Switch) quedan en gris.
- Los auriculares y otros dispositivos de audio Bluetooth aparecen solo como detectados: sin batería ni controles.
- Los controladores solo se informan, no se instalan: macOS no tiene forma pública de hallar el correcto, así que Deskmate muestra lo que está ligado y lleva a una búsqueda web, que solo se abre al hacer clic.
- Pantallas, cámaras y teclados se reconocen pero no se controlan: sus protocolos (DDC/CI, UVC y otros) no están implementados.
- La reasignación es global, no por dispositivo.
- Con varios dispositivos con perfil, la barra de menús muestra el primero.

## Compilar desde el código
`./build.sh` necesita un certificado de firma en tu llavero (usa `ID="Nombre del certificado"`), o `ID=-` para una firma ad hoc. Con `ID=-`, el permiso de Accesibilidad se pierde en cada compilación.
`./release.sh` genera el `dist/Deskmate.dmg` universal.

## Apoya el proyecto
Si Deskmate te ayudó, un café ayuda a pagar mi tiempo y las próximas herramientas. Es opcional, y todo sigue siendo gratis.

[☕ Buy me a coffee](https://buymeacoffee.com/yuririjo)

## Aviso legal
Deskmate es una app independiente y no oficial. No está afiliada ni respaldada por ningún fabricante de hardware. Las marcas y nombres de productos (como Dell) pertenecen a sus dueños y aparecen solo para identificar dispositivos compatibles. La fuente Roboto (Apache License 2.0) está en `Resources/Fonts/`.

## Licencia
MIT (ver `LICENSE`).
