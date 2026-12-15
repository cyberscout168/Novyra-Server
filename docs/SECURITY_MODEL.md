# Read-only backend security model

## Scope and trust boundary

The backend exposes only read-only OS inventory over `GET /api/v1/...`. It is designed for a local Control Center, not a public management plane. Nginx serves the UI on `127.0.0.1:8088` and proxies `/api/` to the backend listener at `127.0.0.1:8765`; the installer configures a systemd unit using `DynamicUser=yes`. Real Nginx/systemd integration remains unverified until the isolated Debian gate passes. Remote viewing remains an operator-managed SSH tunnel. No public listener is permitted.

Loopback binding is exposure reduction, not authentication. Other local users and a compromised browser are not prevented by this boundary. Before remote/network access is supported, separately define identity, authentication, authorization, CSRF/origin policy, transport, and session lifetime.

## Allowed data and collection

- Read only fixed, reviewed OS inventory sources needed for CPU, memory, storage, network, and basic system display.
- Expose only the v1 fields in [API design](API_DESIGN.md). MAC/IP/interface/hostname data is private host information and is returned only to the loopback UI.
- Do not collect passwords, tokens, keys, environment variables, user-home contents, `/etc/shadow`, arbitrary file contents, disk serials, UUIDs, routes, gateways, neighbors, DNS settings, wireless credentials, or unrelated process command lines.
- Avoid per-user paths and pseudo-filesystems in storage output. Sanitize display values and cap strings/collections before serialization.
- An unreadable/unsupported field is null or unavailable, never a fabricated value.

## Explicit prohibitions

- No arbitrary command execution, command endpoint, shell, `shell=True`, or raw command output.
- No API-controlled filesystem paths, device selectors, shell fragments, or collector parameters.
- No write, install, update, service-control, network, NAT, firewall, router, or port-forwarding operation in v1.
- No root requirement or privileged agent. The process runs as a dedicated unprivileged account without Linux capabilities. If a read is denied, report unavailable instead of raising privilege.
- No public/LAN bind address and no permissive CORS.

## Validation, timeouts, and errors

Use typed Pydantic response models; validate bounded values and collections before serialization. Keep request surface limited to GET endpoints with no body/query input. Nginx caps proxied API bodies at 1 KiB and applies bounded header/body/proxy timeouts. Uvicorn rejects excess concurrent requests above 32, limits incomplete HTTP request data to 16 KiB, and uses a 5-second keep-alive timeout. Apply a 2-second per-collector deadline and 5-second aggregate deadline. Return partial data with explicit status where possible; otherwise use the stable sanitized error envelope. Never return tracebacks, raw paths, or internal exception messages. Error text is not an authorization mechanism; clients branch on stable error codes.

## Process and operations

Run with a transient unprivileged `DynamicUser`, no ambient or bounding capabilities, `NoNewPrivileges`, a strict read-only system view, private temporary/devices, syscall/address-family restrictions, and explicit CPU, memory, task, and restart limits. Persistent service state/configuration directories are outside release content; no inventory database or secret store is used. Bind configuration is fixed to loopback and cannot be overridden to expose a listener publicly. Logs go to stdout/stderr for journald and contain stable event codes/request IDs only; host values, addresses, MACs, paths, headers, and raw collector output are not logged. Rotation/retention relies on the host's journald policy; no project-specific journal policy is installed.

Installer updates accept only the official HTTPS repository URL and fast-forward `main`, record the full commit SHA in each release, and verify a deterministic manifest of release file hashes and object metadata before activation. Only contained relative symlinks under `.venv` are allowed; symlink targets are resolved and included in the manifest, while absolute, escaping, broken, cyclic, or unexpected links are rejected. APT bootstrap operations use configured Debian sources, run only for missing packages, and refuse removals; existing incompatible runtimes are not replaced. Pip configuration is isolated from caller environment and uses the canonical HTTPS PyPI index. These checks do **not** authenticate signed source provenance or pin/hash-lock Python distributions. A compromise of the authorized repository/account or package index remains a supply-chain risk; resolve this before production by approving a trusted signing/attestation key and a reproducible, hash-locked dependency artifact set.

The systemd sandbox and exact `/proc`/`/sys` read behavior must be verified on the target Debian VM. No firewall or router configuration is performed. Python dependency ranges in `pyproject.toml` are not locked; no Python packages were installed in this workspace.

## Frontend mode separation

Demo data is fictional. Live mode must be explicit and may display only validated API results. On timeout, unavailable data, schema mismatch, or API error, show localized loading/error/unavailable states with a retry. Never silently fall back to demo data, retain demo data under a Live label, or render missing readings as zero. The current app is Demo-only; this policy describes future integration.

## Residual risks and gates

The API exposes selected private host metadata and has no authentication. Same-origin plus loopback does not isolate malicious local processes or fully address browser-origin attacks. Do not expose it beyond loopback/managed SSH tunneling; before any network-facing access, complete a threat review and approve authentication, authorization, CSRF/origin, and transport controls. Debian install, systemd, proxy, and recovery behavior remain unvalidated because no compliant isolated Debian environment is available.
