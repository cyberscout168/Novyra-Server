# Installation strategy

## Direction

The historical requirement is an eventual all-in-one Debian-based ISO with Khmer and English support. The installer, image composition, package set, and update mechanism are not yet selected.

The current `install.sh` is a separate application deployment helper for the frontend prototype, not an OS installer. Its production behavior and paths are documented in [installation](INSTALLATION.md), [updating](UPDATING.md), and [rollback](ROLLBACK.md).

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
