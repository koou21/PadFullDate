# PadFullDate

[![Build PadFullDate (.deb)](https://github.com/koou21/PadFullDate/actions/workflows/build.yml/badge.svg)](https://github.com/koou21/PadFullDate/actions/workflows/build.yml)

A lightweight, universal iOS jailbreak tweak (for **iOS 7 through iOS 12**, both **32-bit `armv7`** and **64-bit `arm64`**) that gives older iPads a modern status bar displaying the **full localized date** (full weekday name + day + full month name) in every language.

For example, in Portuguese:

- **Before:** `Sex 18 de dez` *(or time-only centered clock on iOS 7–11)*
- **After:** `00:33  Sexta-feira 18 de dezembro` *(or `Sexta-Feira 18 de dezembro`)*

---

## Features

- **Full Localized Date Engine (All Languages)**
  Uses iOS ICU/CLDR locale templates (`NSDateFormatter dateFormatFromTemplate:`) combined with script-aware punctuation and capitalization cleanup so every language follows its own natural grammar, word order, prepositions, declensions, CJK spacing, and RTL direction:

  | Language / Locale | Old (Abbreviated) | PadFullDate (Clean Sentence Case) |
  | --- | --- | --- |
  | Português (Brasil / PT) | `Sex 18 de dez` | `Sexta-feira 18 de dezembro` |
  | English (US) | `Fri Dec 18` | `Friday December 18` |
  | English (UK) | `Fri 18 Dec` | `Friday 18 December` |
  | Español | `vie 18 dic` | `Viernes 18 de diciembre` |
  | Français | `ven. 18 déc.` | `Vendredi 18 décembre` |
  | Deutsch | `Fr., 18. Dez.` | `Freitag 18. Dezember` |
  | Italiano | `ven 18 dic` | `Venerdì 18 dicembre` |
  | Русский | `пт, 18 дек.` | `Пятница 18 декабря` |
  | Polski | `pt., 18 gru` | `Piątek 18 grudnia` |
  | 日本語 | `12月18日(金)` | `12月18日 金曜日` |
  | 中文 (简体) | `12月18日 周五` | `12月18日 星期五` |
  | 한국어 | `12월 18일 (금)` | `12월 18일 금요일` |
  | العربية (RTL) | `الجمعة، ١٨ ديسمبر` | `الجمعة ١٨ ديسمبر` |

- **Universal iOS 7–12 Architecture**
  - **iOS 12 (`_UIStatusBar` / `UIStatusBar_Modern`):** Hooks `_UIStatusBarDataConverter` and `_UIStatusBarTimeItem` to seamlessly replace the abbreviated date entry with the full localized date across SpringBoard and all apps, while respecting Lock Screen and Apple's native *Show Date* toggle.
  - **iOS 7–11 (Legacy `UIStatusBar`):** Brings the modern iPad status bar layout to older iPads—moving Time + Full Date to the top-left, relocating Wi-Fi, Cellular Signal, and Airplane icons to the top-right next to Battery, and hiding the `"iPad"` / carrier text—or lets you keep the classic centered layout with the full date appended.
- **Full Settings Panel with Live Preview**
  Configure everything from **Settings → PadFullDate** with an instant live preview banner (no respring required for most changes):
  - Enable / disable tweak
  - Show full weekday / include year
  - Clean punctuation (strip commas across ASCII, Arabic, and CJK scripts while keeping German ordinal dots and hyphens) or keep native punctuation
  - 4 capitalization styles: *Sentence Case* (`Sexta-feira 18 de dezembro`), *Weekday Title Case* (`Sexta-Feira 18 de dezembro`), *Title Case* (`Sexta-Feira 18 de Dezembro`), or *System Native*
  - Optional language override to preview or force another locale
  - iOS 7–11 layout toggles (Modern iPad Layout, Hide `"iPad"` / Carrier Text, Time & Date separator)
  - Optional non-iPad override (iPad-only by default to protect smaller iPhone status bars)
  - Localized Settings UI in English, Portuguese, Spanish, French, German, and Japanese

---

## Compatibility

| Requirement | Supported |
| --- | --- |
| **iOS Versions** | iOS 7.0 – iOS 12.5.7 |
| **Architectures** | `armv7` (32-bit) + `arm64` (64-bit) universal binary |
| **Devices** | All jailbroken iPads (iPad 2, 3, 4, Mini 1–4, Air 1–2, iPad 5–6, iPad Pro on iOS ≤ 12) |
| **Package Format** | `gzip`-compressed `iphoneos-arm` `.deb` (compatible with Cydia, Zebra, Sileo, Filza, and legacy `dpkg`) |
| **Dependencies** | `mobilesubstrate` (or Substitute), `preferenceloader` |

---

## Installation

### Option 1 — APT Repository (Sileo / Zebra / Cydia) *(Recommended)*

Add the official repository to **Sileo**, **Zebra**, or **Cydia**:

```text
https://koou21.github.io/PadFullDate/
```

Or open the repository page on your iPad for one-tap add links: [**koou21.github.io/PadFullDate**](https://koou21.github.io/PadFullDate/)

Then search for **PadFullDate**, install, respring, and configure in **Settings → PadFullDate**.

### Option 2 — Manual `.deb` Install

1. Download the latest `.deb` from the [**Releases**](https://github.com/koou21/PadFullDate/releases) page.
2. Transfer it to your iPad and install via **Filza**, **Zebra**, **Sileo**, or SSH:
   ```sh
   dpkg -i com.koou21.padfulldate_1.0.1_iphoneos-arm.deb
   killall -9 SpringBoard
   ```
3. Open **Settings → PadFullDate** to customize formatting and layout.

---

## Building from Source

### Automated Build (GitHub Actions)

Every push and version tag (`v*`) automatically builds a universal `armv7` + `arm64` `.deb` using Theos on Ubuntu (`ubuntu-24.04`) with `iPhoneOS12.4.sdk`, verifies the Mach-O architecture slices with `lipo`, and uploads the `.deb` artifact (and attaches it to GitHub Releases on `v*` tags).

### Local Build with Theos

Requires [Theos](https://theos.dev) with `iPhoneOS12.4.sdk` (from [`theos/sdks`](https://github.com/theos/sdks)) installed in `$THEOS/sdks`:

```sh
git clone https://github.com/koou21/PadFullDate.git
cd PadFullDate
make package FINALPACKAGE=1
```

The resulting `.deb` will be placed in `packages/`.

---

## Project Layout

```text
PadFullDate/
├── Makefile                    # Universal Theos build (armv7 + arm64, iOS 7.0–12.x)
├── control                     # Debian package metadata
├── PadFullDate.plist           # Substrate filter (com.apple.UIKit)
├── headers/
│   └── StatusBarHeaders.h      # Private UIKit/SpringBoard declarations (iOS 7–12)
├── src/
│   ├── PFDPreferences.{h,m}    # Sandbox-safe CFPreferences + Darwin notifications
│   ├── PFDDateFormatter.{h,m}  # Multi-language ICU/CLDR full-date formatter
│   └── Tweak.xm                # Modern (iOS 12) & Legacy (iOS 7–11) Logos hooks
├── prefs/
│   ├── Makefile                # PreferenceBundle subproject
│   ├── entry.plist             # PreferenceLoader entry
│   ├── PFDPrefsRootListController.{h,m}
│   └── Resources/              # Root.plist + en/pt/es/fr/de/ja localizations
└── .github/workflows/build.yml # CI/CD pipeline for universal .deb releases
```

---

## License

Released under the [MIT License](LICENSE).
