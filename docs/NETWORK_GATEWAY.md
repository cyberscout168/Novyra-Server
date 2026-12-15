# Network gateway strategy

## Profiles

### Standalone Server

An existing router remains the Internet gateway. NOVYRA supplies LAN services such as SMB/SFTP, applications, monitoring, and backups. Do not enable DHCP, NAT, or gateway firewall policy by default.

### Network Gateway

NOVYRA may manage WAN/LAN roles, DHCP or PPPoE WAN configuration, LAN addressing, DHCP/DNS services, routing, NAT, firewall policy, and network monitoring. The exact supported protocols and upstream services require a compatibility decision and lab validation.

## Safe change transaction

1. Discover interfaces and current routes; show the operator which management path may be affected.
2. Build a proposed configuration and validate syntax, addressing, collisions, and service dependencies without applying it.
3. Record a protected snapshot and schedule a timed rollback before applying a disruptive change.
4. Apply through the selected upstream network manager.
5. Verify link, address, route, DNS as applicable, and management reachability.
6. Commit the new desired state only after explicit confirmation or a defined successful verification window; otherwise restore the snapshot and report recovery status.

The management API must expose transaction state and recovery instructions. Out-of-band console access should be recommended before changing the active management interface.

## ISP router/ONT assistant

- Detect and explain the observed topology; distinguish router mode, bridge mode, transparent bridging, NAT routing, and port forwarding.
- Explain that bridge mode may disable ISP router services and can interrupt connectivity.
- Support only device-specific integrations with documented, tested behavior and recovery steps.
- Never guess PPPoE credentials, VLAN IDs, or provider-specific parameters. Obtain values from the authorized operator/provider.
- Preview every requested router change and require explicit confirmation immediately before applying it.
- Save or explain a recovery path, including local reset/manual restoration where relevant.
- If the device is unsupported or its state is uncertain, provide guidance only and make no change.

## Threat and failure cases to test

Wrong interface selected, duplicate LAN subnet, missing PPPoE/VLAN data, DHCP conflict, loss of management route, process crash mid-apply, failed rollback, power loss, and router UI/API behavior change. No gateway implementation should be enabled by default until these cases have lab coverage.
