"""Memory accounting from Linux /proc/meminfo."""

from __future__ import annotations

import re

from ..schemas import CollectionStatus, MemoryData
from .common import read_text

MEMINFO = "/proc/meminfo"
KIB = 1024


def _meminfo_values(text: str | None) -> dict[str, int]:
    values: dict[str, int] = {}
    if text is None:
        return values
    for line in text.splitlines()[:512]:
        match = re.fullmatch(r"([A-Za-z_()]+):\s+(\d+)\s+kB\s*", line)
        if match:
            try:
                values[match.group(1)] = int(match.group(2)) * KIB
            except ValueError:
                continue
    return values


def collect_memory() -> MemoryData:
    values = _meminfo_values(read_text(MEMINFO))
    total = values.get("MemTotal")
    available = values.get("MemAvailable")
    if total is not None and available is not None and available > total:
        available = None
    used = None
    utilization = None
    if total is not None and available is not None and total > 0 and available <= total:
        used = total - available
        utilization = round(100.0 * used / total, 2)

    if total is None:
        status, reason = "unavailable", "memory_accounting_unavailable"
    elif used is None:
        status, reason = "partial", "memory_fields_unavailable"
    else:
        status, reason = "complete", None
    return MemoryData(
        collection_status=CollectionStatus(status),
        unavailable_reason=reason,
        total_bytes=total,
        used_bytes=used,
        available_bytes=available,
        utilization_percent=utilization,
    )
