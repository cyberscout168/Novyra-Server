# Read-only backend security model

## Scope and trust boundary

The backend source exposes only read-only OS inventory over `GET /api/v1/...`. It is designed for a local Control Center, not a public management plane. The future browser integration will use a same-origin Nginx proxy; the backend entry point fixes its listener to `127.0.0.1:8765`. Nginx currently serves only the static UI, with no API proxy. No backend service is installed or running as part of this task. Remote viewing remains an operator-managed SSH tunnel. No public listener is permitted.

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

Use typed Pydantic response models; validate bounded values and collections before serialization. Keep request surface limited to GET endpoints with no body/query input. Apply a 2-second per-collector deadline and 5-second aggregate deadline. Return partial data with explicit status where possible; otherwise use the stable sanitized error envelope. Never return tracebacks, raw paths, or internal exception messages. Error text is not an authorization mechanism; clients branch on stable error codes.

## Process and operations

Run unprivileged, with read access limited to required system inventory interfaces. Bind configuration is constrained to loopback and cannot be overridden to expose a listener publicly. No secrets are required by this service. Logs go to standard output/error for future service-manager collection and include stable event code/request ID only; redact host values, addresses, MACs, paths, headers, and raw collector output. Apply request and collection limits to prevent resource exhaustion.

Future systemd sandboxing and exact `/proc`/`/sys` read allowances must be verified on the target Debian VM. No backend service, firewall, Nginx proxy, or host configuration is created by this task. Dependency ranges are declared in `pyproject.toml`; no packages were installed in this workspace.

## Frontend mode separation

Demo data is fictional. Live mode must be explicit and may display only validated API results. On timeout, unavailable data, schema mismatch, or API error, show localized loading/error/unavailable states with a retry. Never silently fall back to demo data, retain demo data under a Live label, or render missing readings as zero. The current app is Demo-only; this policy describes future integration.

## Residual risks and gates

This API exposes selected private host metadata and has no authentication. Same-origin plus loopback does not isolate malicious local processes or fully address browser-origin attacks. Before any network-facing access, complete a threat review and approve authentication, authorization, CSRF/origin, and transport controls. Debian install, systemd, proxy, and recovery behavior remain unvalidated because Task 03.5 had no compliant isolated Debian environment.
