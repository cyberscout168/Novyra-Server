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

## Debian installer baseline readiness checklist

Run this checklist only in a separate disposable Debian VM or test machine. Do not substitute the developer workstation or WSL. Before the VM exists, these items are preparation only; unchecked cases are not test results.

### Environment gate

- [ ] Separate Debian guest OS and filesystem; no host system directories are mounted or shared.
- [ ] VM network is isolated from production and the public Internet; repository access is explicitly arranged through a controlled test path.
- [ ] Take a clean VM snapshot and record its identifier before testing.
- [ ] Use disposable test data and a non-root operator account; retain console access for recovery.
- [ ] Confirm no unrelated Nginx sites or services will be changed. The installer must use only its dedicated NOVYRA site.
- [ ] Record Debian release, architecture, Node/npm versions, Nginx/systemd versions, and the starting repository commit.

### Baseline test matrix

For each case, record the command/setup, observed output, exit status, active release SHA before/after, and whether the VM was restored from snapshot.

| Done | Scenario | Expected result |
| --- | --- | --- |
| [ ] | Initial frontend installation | Build succeeds; dedicated Nginx config passes `nginx -t`; site listens on loopback only. |
| [ ] | Missing required dependency | Installer reports the missing tool and exits without package installation or deployment changes. |
| [ ] | Unsupported Node version | Version check rejects it before build; active release remains unchanged. |
| [ ] | Invalid repository remote or branch | Installer refuses to fetch/build/deploy. |
| [ ] | Dirty checkout | Modified, staged, or untracked file is preserved and update is rejected. |
| [ ] | Fast-forward update | New commit is built and activated; old release is retained. |
| [ ] | Diverged or ahead local history | Update is rejected without reset, merge, or active release change. |
| [ ] | npm/build failure | Candidate release is not activated; current release remains usable. |
| [ ] | Invalid Nginx candidate config | `nginx -t` rejects it before switching the active pointer. |
| [ ] | Release link activation | `current` points to the commit-marked release; `previous` records the prior release. |
| [ ] | Manual rollback | `current` and `previous` swap to the prior valid release. |
| [ ] | Nginx reload/start failure | Both release pointers return to their pre-operation targets. |
| [ ] | Existing conflicting NOVYRA config | Installer refuses to overwrite it; unrelated site files remain byte-for-byte unchanged. |
| [ ] | Status/help/invalid command | Output and exit codes match documented behavior and do not expose credentials. |
| [ ] | POSIX symlink behavior | Create, read, atomically replace, and rollback links successfully on the guest filesystem. |

### Completion gate

- [ ] Capture and review actual output for every case; mark failures and skipped cases separately.
- [ ] Restore the snapshot and confirm disposable test data is removed before repeating a destructive case.
- [ ] Run ShellCheck in the Debian validation environment if available and resolve or record findings.
- [ ] Do not expand installer deployment or claim Debian readiness until the baseline failure/recovery cases pass and the report records the evidence.
