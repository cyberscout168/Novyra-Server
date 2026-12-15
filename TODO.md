# TODO

## Foundation in progress

- [x] Audit the available workspace and remote repository baseline.
- [x] Recover the remote `main` checkout and verify the original commit and README.
- [x] Record historical requirements and proposed architecture boundaries.
- [x] Review the documents for consistency; implementation choices remain provisional.
- [ ] Review and approve architecture and technology decisions.
- [ ] Define an initial development environment and CI checks.
- [ ] Select a first narrow, testable vertical slice (recommendation: read-only system inventory API).

## Control Center prototype

- [x] Build responsive, hash-navigated UI for Overview, System inventory, Storage, Network, and Services.
- [x] Keep fictional sample data separate and typed; expose no server mutation controls.
- [x] Document UI design, frontend/API boundary, and prototype-only technology choice.
- [x] Run type checking and production build.
- [ ] Connect a future read-only API only after its contract and authentication design are approved.

## Later milestones

- [x] Add a frontend-only Debian deployment helper with retained releases and explicit rollback.
- [ ] Run the full mocked installer integration suite and ShellCheck on a Debian CI/VM host; this Windows workspace cannot create the required POSIX symlinks.

- [ ] Prototype read-only inventory with an explicit privilege boundary.
- [ ] Define configuration validation, audit events, and rollback contracts.
- [ ] Prototype standalone-server installation and management access hardening.
- [ ] Evaluate gateway setup in an isolated lab, including failure recovery.
- [ ] Evaluate all-in-one ISO and Khmer/English localization workflow.
