# Control Center UI design

## Status and scope

The NOVYRA Server Control Center is a read-only interface with two explicit data modes. Demo mode is the default and uses fictional local sample data. Live mode calls the typed same-origin `/api/v1/inventory` client and displays only validated API data. The UI has no control that changes a real system.

## Information architecture

- **Overview:** CPU, memory, filesystem capacity, uptime, processor, OS, kernel, host, and interface summary. Demo mode values are samples; Live mode uses the backend snapshot.
- **System inventory:** OS/release/kernel/hostname/architecture/uptime, CPU details, memory, and physical storage devices. GPU inventory is explicitly unavailable because API v1 does not provide it.
- **Storage:** filesystem capacity, filesystem, mount point, used and available space. No format, mount, partition, or delete actions.
- **Network:** interface name, MAC, assigned IP addresses, type, state, link speed, and counters when available. No network configuration.
- **Services:** Demo mode shows illustrative service data. Live mode explains that service status is not part of API v1. No lifecycle controls.

Sidebar links use the URL hash (`#/overview`, `#/inventory`, `#/storage`, `#/network`, `#/services`) so page state is navigable and refreshable without a routing dependency. A mobile menu opens and closes the same navigation; choosing a page closes it.

## Visual system

The dark purple palette follows the project direction: background `#100D1D`, sidebar `#131020`, panel `#171426`, border `#2A2540`, violet `#A78BFA`, secondary violet `#8058E8`, green `#5BD6A0`, blue `#72A9FF`, and amber `#F2BD70`. CSS custom properties in `src/styles.css` define the shared tokens. System font fallbacks keep the UI usable offline and avoid fetching fonts from a third party.

Cards, tables, labels, status pills, progress meters, the utilization chart, and memory ring are reusable components or shared styles. Breakpoints adapt the sidebar to a drawer on tablet/mobile and stack content panels on narrow screens. Reduced-motion preferences are respected.

## Data and states

Domain types are in `src/types.ts`; fictional values are isolated in `src/data/demo.ts`. `src/api/client.ts` validates the aggregate v1 response at runtime, uses a six-second abort deadline, and distinguishes network, timeout, and malformed-response errors. `src/api/mapInventory.ts` adapts validated wire values to nullable presentation types. `DashboardController` owns mode changes, refresh, stale-live snapshot behavior, and request cancellation. Live failures never fall back to demo values. A failed refresh may retain the last real Live snapshot and marks it stale with a visible message.

Khmer is the default locale. Mode, connection, loading, timeout, unavailable, partial, stale, retry, and last-collection states are translated in the dictionaries in `src/i18n.ts`. Demo data is marked as sample data. Live fields that are null remain visibly unavailable; Live does not display the sample CPU history, demo services, or illustrative GPU entry.

## Localization

The full interface starts in Khmer, including page headings, navigation, metric labels, charts, table headers, sample descriptions, states, footer text, and accessibility labels. English strings remain available in the typed dictionary for a future locale selector. See [LOCALIZATION.md](LOCALIZATION.md) for editing and font guidance.

## Accessibility

Navigation is implemented with links, the mobile drawer uses labeled buttons, the active page exposes `aria-current`, status and progress visuals have text/ARIA labels, and keyboard focus is visible. Color is paired with labels for state. Further screen reader and keyboard review is still needed before production.

## Limitations

Live data requires the deployment's same-origin `/api/` proxy to the loopback backend. The Nginx proxy is not configured by this frontend task; until it exists, Live mode correctly reports a connection error. The UI refreshes on request and does not poll. No authentication, filtering, sorting, persistence, or service controls are implemented. Real frontend/backend integration and visual review on Debian remain deferred to the isolated Debian environment.
