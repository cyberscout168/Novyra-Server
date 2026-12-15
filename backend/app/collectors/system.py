"""System identity and uptime from fixed OS interfaces."""

from __future__ import annotations

import platform
import re
import socket
import math

from ..schemas import CollectionStatus, SystemData
from .common import bounded_text, read_text, status_for

OS_RELEASE = "/etc/os-release"
UPTIME = "/proc/uptime"
KERNEL_RELEASE = "/proc/sys/kernel/osrelease"


def _os_release_values(text: str | None) -> dict[str, str]:
    values: dict[str, str] = {}
    if text is None:
        return values
    for line in text.splitlines()[:256]:
        match = re.fullmatch(r"([A-Z][A-Z0-9_]*)=(.*)", line)
        if not match:
            continue
        key, value = match.groups()
        value = value.strip()
        if len(value) >= 2 and value[0] == value[-1] and value[0] in "\"'":
            value = value[1:-1]
        values[key] = value[:160]
    return values


def collect_system() -> SystemData:
    try:
        hostname = bounded_text(socket.gethostname(), limit=253)
    except OSError:
        hostname = None

    release_info = _os_release_values(read_text(OS_RELEASE))
    distribution = bounded_text(release_info.get("PRETTY_NAME") or release_info.get("NAME"))
    release = bounded_text(release_info.get("VERSION_ID"))

    kernel = bounded_text(read_text(KERNEL_RELEASE))
    architecture = bounded_text(platform.machine())

    uptime_seconds: float | None = None
    uptime_text = read_text(UPTIME)
    if uptime_text:
        try:
            candidate = float(uptime_text.split()[0])
            if candidate >= 0 and math.isfinite(candidate):
                uptime_seconds = candidate
        except (IndexError, ValueError, OverflowError):
            pass

    values = [hostname, distribution, release, kernel, architecture, uptime_seconds]
    status, reason = status_for(values, reason="system_fields_unavailable")
    return SystemData(
        collection_status=CollectionStatus(status),
        unavailable_reason=reason,
        hostname=hostname,
        distribution=distribution,
        release=release,
        kernel=kernel,
        architecture=architecture,
        uptime_seconds=uptime_seconds,
    )
