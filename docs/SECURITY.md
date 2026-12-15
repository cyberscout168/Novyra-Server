# Security model

## Assets and trust boundaries

Assets include administrator sessions, host and network configuration, file data, application secrets, backup credentials, and audit history. Treat the browser, LAN, plugins/images, and network devices as untrusted inputs. The API, privileged agent, operating system, and secret store form separate trust boundaries.

This is the broad future product security policy. For the initial read-only inventory API, use [SECURITY_MODEL.md](SECURITY_MODEL.md): it is loopback-only and does not claim authentication. The requirements below for authenticated management operations apply before any such operation or access beyond the local/SSH-tunnel boundary is introduced.

## Requirements

- Bind management interfaces to loopback or explicitly selected trusted management networks by default; do not expose them publicly by default.
- Authenticate administrators and authorize each operation by role and risk. Require recent re-authentication or explicit confirmation for high-impact changes.
- Keep the privileged agent small and operation-based. Never accept arbitrary commands, scripts, or unrestricted paths from remote requests.
- Validate typed configuration on both API and privileged boundary. Use safe file replacement, ownership/mode checks, and upstream validation before activation.
- Record auditable actor, target, result, and correlation ID while redacting credentials and sensitive values.
- Store secrets outside ordinary configuration and logs; provide rotation and backup/restore handling before secret-bearing integrations ship.
- Protect API transport, session cookies/tokens, CSRF boundaries, and browser-origin policy according to the chosen local transport.
- Verify package and container provenance, pin or record versions/digests, and define security update behavior.
- Apply least privilege to service accounts, filesystem paths, containers, and IPC.
- Network changes need a timed rollback, reachability verification, and recovery status. Router changes need device-specific tests and operator confirmation.
- Provide a security update, vulnerability response, and supported-release policy before production.

## Initial threat scenarios

Compromised browser or LAN host, CSRF/session theft, authorization bypass, malicious image/package, path or command injection, secret leakage through diagnostics, unsafe network change causing lockout, and an exposed management listener. Each feature should document relevant mitigations and residual risks.

## Not yet defined

Identity provider/local account policy, MFA, certificate lifecycle, supported Debian releases, vulnerability disclosure contact, security update SLA, and formal threat model review.
