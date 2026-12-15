"""Interface addresses and counters from read-only Linux interfaces."""

from __future__ import annotations

import ipaddress
import errno
import re
import socket
import struct
from itertools import islice
from pathlib import Path

try:  # fcntl is Linux/Unix-only; unsupported platforms return unavailable data.
    import fcntl
except ImportError:  # pragma: no cover - exercised on non-Unix platforms
    fcntl = None

from ..core.config import SETTINGS
from ..schemas import (
    Address,
    AddressFamily,
    CollectionStatus,
    InterfaceKind,
    InterfaceState,
    NetworkData,
    NetworkInterface,
)
from .common import bounded_text, read_text

SYS_NET = "/sys/class/net"
IPV6_ADDRESSES = "/proc/net/if_inet6"
IF_NAME = re.compile(r"[A-Za-z0-9_.:-]{1,15}\Z")
SIOCGIFADDR = 0x8915
SIOCGIFNETMASK = 0x891B


def _read_uint(path: str) -> int | None:
    text = read_text(path)
    if text is None:
        return None
    try:
        value = int(text.strip())
    except ValueError:
        return None
    return value if value >= 0 else None


def _ipv4_addresses(name: str) -> tuple[list[Address], bool]:
    if fcntl is None:
        return [], False
    try:
        request = struct.pack("256s", name.encode("ascii")[:15])
        with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
            address_result = fcntl.ioctl(sock.fileno(), SIOCGIFADDR, request)
            mask_result = fcntl.ioctl(sock.fileno(), SIOCGIFNETMASK, request)
        address = socket.inet_ntoa(address_result[20:24])
        netmask = socket.inet_ntoa(mask_result[20:24])
        prefix = ipaddress.IPv4Network(f"0.0.0.0/{netmask}").prefixlen
        return [Address(family=AddressFamily.IPV4, address=address, prefix_length=prefix)], True
    except OSError as exc:
        if exc.errno in {errno.EADDRNOTAVAIL, errno.ENODEV, errno.ENXIO}:
            return [], True
        return [], False
    except (ValueError, UnicodeError, struct.error):
        return [], False


def _ipv6_addresses(name: str, text: str | None) -> tuple[list[Address], bool]:
    if text is None:
        return [], False
    addresses: list[Address] = []
    complete = True
    lines = text.splitlines()
    if len(lines) > 4096:
        complete = False
    for line in lines[:4096]:
        fields = line.split()
        if len(fields) != 6:
            complete = False
            continue
        if fields[5] != name:
            continue
        try:
            address = str(ipaddress.IPv6Address(bytes.fromhex(fields[0])))
            prefix = int(fields[2], 16)
        except (ValueError, OverflowError):
            complete = False
            continue
        if 0 <= prefix <= 128:
            addresses.append(
                Address(family=AddressFamily.IPV6, address=address, prefix_length=prefix)
            )
        else:
            complete = False
        if len(addresses) > 16:
            complete = False
            break
    return addresses[:16], complete


def _interface_kind(path: Path, name: str) -> InterfaceKind:
    if name == "lo":
        return InterfaceKind.LOOPBACK
    if (path / "bridge").is_dir():
        return InterfaceKind.BRIDGE
    interface_type = _read_uint(str(path / "type"))
    if interface_type == 1:
        return InterfaceKind.ETHERNET
    if interface_type is None:
        return InterfaceKind.UNKNOWN
    return InterfaceKind.OTHER


def _interface_state(path: Path) -> InterfaceState:
    state = read_text(str(path / "operstate"))
    if state is None:
        return InterfaceState.UNKNOWN
    state = state.strip().lower()
    if state == "up":
        return InterfaceState.UP
    if state in {"down", "lowerlayerdown", "notpresent"}:
        return InterfaceState.DOWN
    return InterfaceState.UNKNOWN


def _collect_one(
    path: Path, name: str, ipv6_text: str | None
) -> tuple[NetworkInterface, bool]:
    mac = bounded_text(read_text(str(path / "address")), limit=17)
    if mac and not re.fullmatch(r"[0-9A-Fa-f]{2}(?::[0-9A-Fa-f]{2}){5}", mac):
        mac = None
    ipv4_addresses, ipv4_complete = _ipv4_addresses(name)
    ipv6_addresses, ipv6_complete = _ipv6_addresses(name, ipv6_text)
    addresses = ipv4_addresses + ipv6_addresses
    if len(addresses) > 16:
        ipv6_complete = False
    speed = _read_uint(str(path / "speed"))
    rx = _read_uint(str(path / "statistics" / "rx_bytes"))
    tx = _read_uint(str(path / "statistics" / "tx_bytes"))
    return (
        NetworkInterface(
            name=name,
            kind=_interface_kind(path, name),
            state=_interface_state(path),
            mac_address=mac,
            addresses=addresses[:16],
            link_speed_mbps=speed,
            rx_bytes=rx,
            tx_bytes=tx,
        ),
        ipv4_complete and ipv6_complete,
    )


def collect_network() -> NetworkData:
    try:
        paths = list(islice(Path(SYS_NET).iterdir(), SETTINGS.max_interfaces + 1))
    except OSError:
        return NetworkData(
            collection_status=CollectionStatus.UNAVAILABLE,
            unavailable_reason="network_interfaces_unavailable",
            interfaces=[],
        )

    interfaces: list[NetworkInterface] = []
    truncated = len(paths) > SETTINGS.max_interfaces
    paths = paths[: SETTINGS.max_interfaces]
    ipv6_text = read_text(IPV6_ADDRESSES)
    incomplete = truncated or fcntl is None or ipv6_text is None
    for path in paths:
        name = path.name
        if not IF_NAME.fullmatch(name):
            incomplete = True
            continue
        try:
            interface, addresses_complete = _collect_one(path, name, ipv6_text)
        except (OSError, ValueError, UnicodeError):
            incomplete = True
            continue
        if not addresses_complete:
            incomplete = True
        if interface.state == InterfaceState.UNKNOWN or interface.mac_address is None:
            incomplete = True
        if interface.link_speed_mbps is None or interface.rx_bytes is None or interface.tx_bytes is None:
            incomplete = True
        interfaces.append(interface)

    if not paths:
        status, reason = CollectionStatus.UNAVAILABLE, "network_interfaces_unavailable"
    elif incomplete:
        status, reason = CollectionStatus.PARTIAL, "network_fields_unavailable"
    else:
        status, reason = CollectionStatus.COMPLETE, None
    return NetworkData(
        collection_status=status,
        unavailable_reason=reason,
        interfaces=interfaces,
    )
