# Testing strategy

No test suite or product code exists yet. Define checks with each implementation slice; do not treat this strategy as evidence that tests have run.

## Layers

- **Static checks:** formatting, linting, type checks, dependency/license inventory, secret scanning, and reproducible build checks selected for the adopted stack.
- **Unit tests:** request validation, authorization policy, state transitions, redaction, and rollback timer/state logic.
- **Integration tests:** API to agent boundary, service adapters, package/config validation, persistence migrations, and audit output.
- **System tests:** package install/upgrade/uninstall, service lifecycle, backup/restore, and behavior on each supported Debian release.
- **Network lab tests:** virtual interfaces and isolated WAN/LAN; routing/DHCP/DNS/firewall behavior; management reachability; rollback under disconnect, crash, and power-loss simulation.
- **Security tests:** authorization failures, injection/path traversal, CSRF/session boundaries, secret/log leakage, exposed listener checks, and dependency provenance.
- **Localization/accessibility checks:** Khmer and English installer/UI strings, font rendering, keyboard navigation, and error readability.

## Safety constraints

Gateway and router integration tests must use an isolated lab or simulators, never an unintended production network. Tests must use synthetic credentials and network identifiers. Destructive tests require disposable systems and documented reset steps.

## Release gates to define

Set supported environment matrix, required test coverage for critical operations, security review gates, package/image signing, upgrade/rollback acceptance, and documentation checks before selecting CI tooling.
