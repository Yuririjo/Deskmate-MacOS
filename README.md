# Deskmate

**English** · [Português](README.pt-BR.md) · [Español](README.es.md)

A free, open-source menu bar app for macOS that gives your mouse real settings:

- **Remap buttons** on any mouse: middle button, side buttons 4 and 5, and wheel tilt left/right. 32 actions in categories (navigation, productivity, system, windows, media, zoom, clicks), including back/forward, window snapping, media keys, shortcuts, opening apps, files or web pages.
- **Remap function keys** only, and only the ones the device allows. A Logitech keyboard that declares its reprogrammable keys (HID++) gets exactly those; any other keyboard gets F1 to F12 and the media keys. On a Logitech keyboard each key can only become another function the keyboard itself has (search, emoji, mute…); on other keyboards, a media function.
- **Logitech keyboards over Bluetooth (HID++ 2.0):** battery level and the top-row switch (media keys first, or F1 to F12 first). Tested on one keyboard model; other Logitech devices that speak HID++ may work.
- **Battery** in the menu bar, with a low-battery alert. It uses the level macOS reports, or a profile for devices that need one.
- **DPI levels** for devices that have a profile.
- Detects **any accessory from any brand**: mice, keyboards, monitors (Dell monitors included), cameras and audio devices. Every accessory shows up on the Home screen. Today mice get full button remapping; monitors, cameras and keyboards are listed as detected, and any device can be taught battery and DPI through a profile.
- Shows each device's **driver**: maker, whether macOS already has one, or a third-party driver. A button opens a web search (and the maker's support page, for known brands). Deskmate never downloads or installs drivers.
- Opens at login. No Dock icon.
- Speaks **English, Portuguese (Brazil) and Spanish**. It follows your Mac's language. To force one while testing: `DESKMATE_LANG=pt` (or `es`, `en`).

<img alt="Deskmate Home screen listing a mouse, a keyboard and a display" src="docs/images/home.png">

<img alt="Deskmate Buttons tab: one action per mouse button" src="docs/images/buttons.png">

<img alt="Deskmate Performance tab with DPI levels and battery" src="docs/images/performance.png">

## Install
1. Download `Deskmate.dmg` from the Releases page, open it and drag Deskmate to **Applications**.
2. The app is not notarized by Apple (that needs a paid developer account). The first time, **right-click the app > Open > Open**.
   If macOS still blocks it: System Settings > Privacy & Security > "Open Anyway".
   Terminal alternative: `xattr -dr com.apple.quarantine /Applications/Deskmate.app`.
3. Grant **Accessibility** when the window asks (System Settings > Privacy & Security > Accessibility). Without it, buttons cannot change. Buttons start working as soon as you turn the switch on, with no restart.
4. Optional: open the gear screen and turn on "Open at login".

Requires macOS 13 or newer. Universal build (Intel and Apple Silicon).

**Uninstall:** quit the app (menu > Quit), delete `Deskmate.app` from Applications and the folder `~/Library/Application Support/Deskmate`.

## Using it
- **Menu bar icon:** battery next to the icon, a header with the device status, a DPI selector (when a profile has levels) and one submenu per button.
- **Open Deskmate… window:**
  - **My devices** shows one card per device. "Full control" means a profile with registers exists. "Buttons" means a mouse with remapping. "Detected" means the app sees it but cannot control it yet.
  - **Buttons tab:** a drawing of the mouse and one action per button. Press a real button and its row lights up.
  - **Performance tab:** DPI levels and battery, when available.
  - **Gear:** open at login, show battery in the menu bar, low-battery alert, restore defaults.
- Button changes apply to **every mouse** connected to the Mac. The left and right buttons are never listed, so you can always click.

## Profiles (no rebuild needed)
Battery and DPI are not standard across devices. Teach the app a device with a profile in `~/Library/Application Support/Deskmate/profiles.json`:

1. On the Home screen, tap **Open profiles.json**.
2. Open a "Detected" device and tap **Copy profile snippet** for a skeleton with the vendor and product ids.
3. Paste it into `profiles`, fill in the fields, save, then tap **Reload profiles**.

```json
{
  "name": "My mouse",
  "type": "mouse",
  "vid": "0x1234",
  "pid": "0x0001",
  "battery": "0x01",
  "dpiRead": "0x02",
  "dpiWrite": "0x03",
  "dpi": { "1": 800, "2": 1600, "3": 2400 }
}
```

Only fill in registers if you know what they do: writing to the wrong register changes the device configuration.
Detection only reads the system registry (HID, USB and displays). `Deskmate --list` prints what was detected.

## Limits
- On keyboards without HID++, function-key remapping applies to every keyboard connected to the Mac, because macOS does not say which keyboard sent a key. Keys the keyboard fixes itself (such as Easy-Switch) stay grayed out.
- Headsets and other Bluetooth audio devices are listed as detected only: no battery or controls.
- Drivers are only reported, not installed: macOS has no public way to find the right driver for a device, so Deskmate shows what is bound and links to a web search, which opens only when you click.
- Displays, cameras and keyboards are recognized but not controlled: their protocols (DDC/CI, UVC and others) are not implemented.
- Remapping is global, not per device.
- With several devices that have profiles, the menu bar shows the first one.

## Translating
All texts live in `Sources/Localization.swift`, keyed by the English text, with Portuguese and Spanish next to each key. To add a language, add a column and extend the `idioma` check at the top of the file. Code and comments stay in English.

## Build from source
`./build.sh` needs a code-signing certificate in your keychain (set `ID="Your Cert Name"`), or use `ID=-` for an ad-hoc signature. With `ID=-`, the Accessibility permission is lost on every build.
`./release.sh` builds the universal `dist/Deskmate.dmg`.
`swift`-based icon generator: compile `Resources/gerar-icone.swift` and run it from the `Resources` folder to regenerate `AppIcon.icns`.

To check the look without opening a window: `build/Deskmate.app/Contents/MacOS/Deskmate --render <folder> [--demo]` writes PNGs (light and dark). With `--demo`, the Home shows example devices. System menus and switches show as yellow squares in those images; in the real window they are normal.

## Support
If Deskmate helped you, a coffee supports my time and the next tools. It is optional, and everything stays free.

[☕ Buy me a coffee](https://buymeacoffee.com/yuririjo)

## Legal
Deskmate is an independent, unofficial app. It is not affiliated with or endorsed by any hardware maker. Brands and product names (such as Dell) belong to their owners and appear only to identify compatible devices. The Roboto font (Apache License 2.0) is in `Resources/Fonts/`.

## License
MIT (see `LICENSE`).
