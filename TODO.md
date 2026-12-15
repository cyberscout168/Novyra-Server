# TODO

## Foundation in progress

- [x] Audit the available workspace and remote repository baseline.
- [x] Recover the remote `main` checkout and verify the original commit and README.
- [x] Record historical requirements and proposed architecture boundaries.
- [x] Review the documents for consistency; implementation choices remain provisional.
- [x] Approve the read-only backend technology direction and versioned API contract (Task 03.6); exact runtime packages/deployment remain gated by Debian validation.
- [ ] Define an initial development environment and CI checks.
- [x] Select and implement the first narrow vertical slice: read-only system inventory API (Task 03.7).

## Control Center prototype

- [x] Build responsive, hash-navigated UI for Overview, System inventory, Storage, Network, and Services.
- [x] Keep fictional sample data separate and typed; expose no server mutation controls.
- [x] Document UI design, frontend/API boundary, and prototype-only technology choice.
- [x] Localize the full Control Center UI with Khmer as the default language and a typed English locale dictionary for future use.
- [x] Run type checking and production build.
- [x] Implement a typed read-only backend API using the approved contract; Demo/Live frontend integration remains separate.
- [x] Integrate the Khmer-first Control Center with explicit Demo and Live modes and validated API v1 inventory responses.
- [ ] Validate real frontend/backend communication through a same-origin loopback proxy in the isolated Debian environment; proxy configuration is not yet available.
- [ ] Run backend mocked unit tests and static Python checks when a Python 3.11+ development interpreter is available; the Python launch aliases here cannot start and pytest is absent.

## Later milestones

- [x] Add a frontend-only Debian deployment helper with retained releases and explicit rollback.
- [ ] Run the full mocked installer integration suite and ShellCheck on a Debian CI/VM host; this Windows workspace cannot create the required POSIX symlinks.
- [ ] Run the Task 03.2 installer baseline matrix in an isolated Debian VM with a snapshot and isolated network; Task 03.5 was blocked because no compliant Debian VM/disposable machine, usable engine, or recoverable snapshot was available.
- [ ] Verify the selected Python/FastAPI/Pydantic versions, unprivileged collector access, Nginx proxy, systemd hardening, and rollback on the validated Debian target before backend deployment.

- [x] Implement read-only inventory collectors with an explicit unprivileged boundary; Debian runtime validation remains blocked.
- [ ] Define configuration validation, audit events, and rollback contracts.
- [ ] Prototype standalone-server installation and management access hardening.
- [ ] Evaluate gateway setup in an isolated lab, including failure recovery.
- [ ] Evaluate all-in-one ISO and Khmer/English localization workflow, including browser review on desktop and mobile.
