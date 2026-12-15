# Data model

## Status

Conceptual model only. No database or wire schema is implemented or approved.

## Core records

- **System:** stable installation identifier, OS release, hardware inventory summary, locale, and profile (`standalone` or `gateway`). Avoid storing secrets in this general record.
- **Interface:** stable interface identifier, observed hardware attributes, assigned role (`wan`, `lan`, `management`, or `unassigned`), and current link/configuration state. Secrets such as wireless keys are references to a secret store, not inline values.
- **Service:** service identity, desired state, observed state, health, package/version source, and dependencies.
- **Operation:** opaque ID, actor, operation type, validated input summary, precondition snapshot, status, timestamps, result, and rollback status.
- **Audit event:** timestamp, actor, action, target, outcome, correlation ID, and redacted details. Append oriented and access controlled.
- **Backup job:** policy, target reference, schedule, last result, retention, and restore verification state.
- **Application:** declared source/image digest, configuration reference, resource limits, desired state, health, and update policy.

## Relationships and constraints

- A system owns interfaces, services, operations, backup jobs, and applications.
- Every mutation produces an operation and an audit event, including failed validation attempts where appropriate.
- Secrets are stored separately, encrypted at rest where supported, and referenced by opaque IDs. They must not appear in API logs, audit details, error messages, or backups without explicit protected handling.
- Desired state and observed state are separate. Drift is reported rather than silently rewritten.
- Persisted records and APIs require explicit schema versions and forward migration policy.

## Questions before implementation

Select a transactional persistence model, retention rules for audit/operation history, data export format, and secret management design. Determine which facts can be reconstructed from Debian/upstream services rather than duplicated.
