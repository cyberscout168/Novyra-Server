# Control Center UI design

## Status and scope

This describes the frontend-only NOVYRA Server Control Center prototype. It is not a production interface and has no server connection. Every displayed host, device, network, uptime, utilization, and service value is fictional sample data. The UI has no control that changes a real system.

## Information architecture

- **Overview:** sample CPU, memory, aggregate storage, uptime, processor, OS, kernel, host, and interface summary.
- **System inventory:** OS/release/kernel/hostname/architecture/uptime, CPU details, memory, storage devices, and a clearly illustrative graphics entry.
- **Storage:** volume capacity, filesystem, mount point, used and available space. No format, mount, partition, or delete actions.
- **Network:** interface name, MAC, sample IP, type, state, speed, and illustrative traffic counters. No network configuration.
- **Services:** sample service name, description, category, state, and uptime. No lifecycle controls.

Sidebar links use the URL hash (`#/overview`, `#/inventory`, `#/storage`, `#/network`, `#/services`) so page state is navigable and refreshable without a routing dependency. A mobile menu opens and closes the same navigation; choosing a page closes it.

## Visual system

The dark purple palette follows the project direction: background `#100D1D`, sidebar `#131020`, panel `#171426`, border `#2A2540`, violet `#A78BFA`, secondary violet `#8058E8`, green `#5BD6A0`, blue `#72A9FF`, and amber `#F2BD70`. CSS custom properties in `src/styles.css` define the shared tokens. System font fallbacks keep the UI usable offline and avoid fetching fonts from a third party.

Cards, tables, labels, status pills, progress meters, the utilization chart, and memory ring are reusable components or shared styles. Breakpoints adapt the sidebar to a drawer on tablet/mobile and stack content panels on narrow screens. Reduced-motion preferences are respected.

## Data and states

Domain types are in `src/types.ts`; all fictional values are in `src/data/demo.ts`. Presentation components receive typed values rather than embedding host details. The app shows a loading state before rendering the sample snapshot. Empty and error state components are available for a future data adapter; no real request or failure is simulated today.

The persistent Khmer equivalents of “Sample data”, “Read only”, and “No live host connection” clarify that this is a demo. Service statuses and the overview “running” indicator are explicitly marked sample values. Khmer is the default locale; visible labels are resolved from the typed dictionaries in `src/i18n.ts`.

## Localization

The full interface starts in Khmer, including page headings, navigation, metric labels, charts, table headers, sample descriptions, states, footer text, and accessibility labels. English strings remain available in the typed dictionary for a future locale selector. See [LOCALIZATION.md](LOCALIZATION.md) for editing and font guidance.

## Accessibility

Navigation is implemented with links, the mobile drawer uses labeled buttons, the active page exposes `aria-current`, status and progress visuals have text/ARIA labels, and keyboard focus is visible. Color is paired with labels for state. Further screen reader and keyboard review is still needed before production.

## Limitations

No live metrics, polling, filtering, sorting, authentication, API calls, persistence, graph library, or service controls are implemented. Khmer rendering and responsive page widths were checked in Chrome at desktop and mobile sizes for this localization task; keyboard, screen-reader, and other operating-system/font review remain necessary before product use.
