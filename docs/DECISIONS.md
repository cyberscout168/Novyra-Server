# Architecture decisions

This index distinguishes proposals from approved choices. See the status on each decision; the API technology selection below is approved for the read-only backend slice, while exact dependency versions and Debian packaging remain unverified.

## ADR-0001: Keep the first milestone documentation and boundaries focused

- **Status:** Proposed
- **Context:** Project direction spans an OS, services, web control plane, and network gateway; immediate broad implementation would create unreviewed privilege and recovery risks.
- **Decision:** Establish component boundaries, API/data direction, security posture, install/network strategies, and milestones before implementation. Select one narrow testable vertical slice next.
- **Consequences:** No product modules are created as placeholders. Technical choices remain open until evaluated against requirements and operational costs.

## ADR-0002: Treat standalone and gateway as explicit deployment profiles

- **Status:** Proposed
- **Context:** Gateway services can conflict with an existing router and cause connectivity loss.
- **Decision:** Model the profiles explicitly; standalone does not enable DHCP/NAT/gateway behavior by default. Gateway changes require validation, timed rollback, reachability checks, and operator confirmation.
- **Consequences:** Installer, API, data model, and tests must represent profile-specific service ownership and failure behavior.

## ADR-0003: Use a narrow privileged operation boundary

- **Status:** Proposed
- **Context:** A web control plane needs host administration, but generic command execution would create a broad remote privilege interface.
- **Decision:** Route typed, allowlisted operations through a small privileged component; reject arbitrary commands and paths; revalidate preconditions at the privileged boundary.
- **Consequences:** Each new operation has explicit authorization, validation, audit, and failure semantics.

## ADR-0004: Use React, TypeScript, and Vite for the Control Center prototype

- **Status:** Accepted for the frontend prototype only
- **Context:** The repository had no existing frontend, package manifest, or UI framework. Task 03.1 requires multiple responsive, navigable screens and typed sample models.
- **Decision:** Implement this isolated UI prototype with React, TypeScript, and Vite. Use native hash navigation and CSS/SVG for the small set of interactions and visualizations; avoid a routing or chart dependency.
- **Consequences:** This adds a Node-based development/build toolchain for the UI. It does not finalize the backend language, API, privileged agent, packaging, or platform-wide stack. Demo data remains in a separate typed module and is not fetched from a host.

## ADR-0005: Deploy the frontend as retained static releases behind loopback Nginx

- **Status:** Accepted for the frontend prototype deployment
- **Context:** The repository contains only a static Vite frontend. It has no production backend or authenticated management API. Replacing a live release during an update would risk serving a broken build.
- **Decision:** Build with the existing npm scripts as an unprivileged user, retain output in commit-named release directories, serve only the active release through a dedicated Nginx site bound to `127.0.0.1:8088`, and switch a `current` symlink only after build and Nginx validation pass. Keep a `previous` release pointer and never prune releases automatically.
- **Consequences:** Local access or an administrator-created SSH tunnel is needed by default. Nginx domain exposure, HTTPS, package installation, and release cleanup remain explicit operator decisions. This does not establish a backend or a general-purpose system installer.

## ADR-0006: Use Python 3, FastAPI, and Pydantic for the read-only API

- **Status:** Accepted for the initial read-only API architecture; exact versions and deployment support pending Debian validation.
- **Context:** Task 03.6 requires a typed, versioned API for a small set of Linux inventory reads, without implementing it or adding dependencies. The UI is React/TypeScript and currently consumes only fictional demo view models.
- **Decision:** Use Python 3.11 or newer with FastAPI and Pydantic v2. Keep routing, response schemas, aggregation, fixed read-only collectors, configuration, errors, and redacted logging in separate modules. Run unprivileged and bind only to `127.0.0.1`; expose through same-origin Nginx only after deployment review. The v1 contract is read-only and does not include a privileged agent or mutation route.
- **Consequences:** FastAPI/Pydantic provide typed request/response boundaries and schema validation; Python fits the narrow Linux inventory use case. The exact supported Debian release, Python/package versions, ASGI server, packaging and service hardening are not yet verified because Task 03.5 has no compliant Debian test environment. No dependency is added by this decision. Authentication remains required before access beyond the local/SSH-tunnel boundary.

## Decisions awaiting evidence

- Exact API package versions, supported Debian release and deployment method; privileged agent language and IPC if a later requirement justifies one.
- State database and secret store.
- Debian release and installer/image toolchain.
- Network manager, DHCP/DNS services, firewall integration, and device-specific router scope.
- Container runtime and supported application model.
