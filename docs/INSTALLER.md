# Installation strategy

## Direction

The historical requirement is an eventual all-in-one Debian-based ISO with Khmer and English support. The installer, image composition, package set, and update mechanism are not yet selected.

The current `install.sh` is an application deployment helper, not an OS installer. It stages the React frontend and Python API together under one commit-addressed release. Its paths and operator commands are documented in [installation](INSTALLATION.md), [service management](SERVICE_MANAGEMENT.md), [updating](UPDATING.md), [rollback](ROLLBACK.md), and [troubleshooting](TROUBLESHOOTING.md). The helper and real service/recovery behavior have not yet passed isolated Debian validation.

## Foundation approach

- Begin with documented installation on a supported Debian base and a reproducible development/lab environment.
- Preserve Debian conventions and make component installation/removal explicit.
- Separate the standalone-server and gateway choices during setup; standalone is the conservative initial profile.
- Ask for only necessary configuration, validate it before application, and explain network impact.
- Keep management access local/trusted until an administrator explicitly configures access.
- Provide a recovery path for failed installation and network setup. Do not claim atomic rollback for steps that cannot be reversed.
- Support Khmer and English through externalized UI and installer strings; test both language paths and fonts before ISO milestone.
- Plan signed artifacts, checksums, update provenance, supported hardware/release matrix, and upgrade migration before distribution.

## Decisions needed

Debian release target, installer framework, image build toolchain, firmware/non-free driver policy, disk encryption options, offline installation behavior, update channels, and supported upgrade path.
