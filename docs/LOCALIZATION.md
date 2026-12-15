# Control Center localization

## Current language behavior

The Control Center starts in Khmer (`km`). The document language is set in `index.html`, and the application root also carries `lang="km"` for assistive technology and CSS language selectors. There is no language switcher yet. The English (`en`) dictionary remains available as the reference locale for a future selector.

All interface labels are centralized in the typed dictionaries in `src/i18n.ts`. Components call `t(key)` instead of embedding translated labels. `TranslationKey` is derived from the English dictionary and the Khmer dictionary must provide every key, so TypeScript reports missing translations. Parameterized messages use named placeholders such as `{count}` and `{resource}`.

Sample values that contain prose are created through `createDemoSnapshot(locale)` in `src/data/demo.ts`, with their descriptions and time labels resolved through the same dictionaries. Hardware models, host names, interface names, file systems, IP/MAC addresses, service identifiers, units, and standard technical terms remain unchanged where translating them would reduce clarity.

## Editing translations

1. Add or update a key in the English dictionary in `src/i18n.ts`.
2. Add the matching key to the Khmer dictionary in the same file. The type check enforces key parity.
3. Use the key from the component with `t('key.name')`; use named values for counts and other changing text.
4. Keep repeated terms consistent. Current choices include `ទិដ្ឋភាពទូទៅ` for Overview, `ទំហំផ្ទុក` for Storage, `បណ្តាញ` for Network, `សេវាកម្ម` for Services, `ទិន្នន័យគំរូ` for Sample data, and `មើលបានតែប៉ុណ្ណោះ` for Read only.
5. Preserve identifiers and common technical vocabulary such as CPU, RAM, SSD, IP, MAC, Debian, Linux, NAT, DHCP, Nginx, and systemd.

Avoid putting interface prose in demo records or component markup. Keep sample descriptions in the dictionary so they can follow the active locale when English selection is added.

## Fonts and layout

The UI uses local system-font fallbacks in this order: Noto Sans Khmer, Khmer UI, Khmer OS System, then the existing system sans-serif stack. No external font is downloaded. If none of the Khmer fonts are installed, glyph selection falls back to the operating system's available Khmer font.

Khmer-specific CSS increases line height and some small labels, removes Latin letter spacing from Khmer headings, allows navigation and badges to wrap, and keeps the existing horizontally scrollable service table. Existing mobile breakpoints and the dark/violet design are retained. A local Chrome preview was inspected at 390×844 and 1440×1000; browser screenshots confirmed Khmer glyphs and all five routes without page-level horizontal overflow. Review on other operating systems/fonts and a full keyboard/screen-reader pass remain future work.

## Validation status

- TypeScript check and Vite production build are run for the localization change and recorded in `report.md`.
- Source searches check for remaining English prose in rendered components. Technical identifiers and sample hardware/service identifiers are expected to remain in English.
- Browser screenshots, visual glyph rendering, route widths, and mobile drawer opening were checked locally; keyboard/screen-reader and other-OS font checks remain outstanding.
- Debian installation, Nginx/systemd, installer, and integration testing remain deferred to the isolated Debian validation milestone. The VM gate and baseline matrix are in [TESTING_STRATEGY.md](TESTING_STRATEGY.md). This localization task does not run the installer or change host configuration.
