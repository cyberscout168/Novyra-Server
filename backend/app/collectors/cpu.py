"""CPU identity, load, and bounded utilization sample."""

from __future__ import annotations

import os
import platform
import time
import math

from ..schemas import CollectionStatus, CpuData
from .common import bounded_text, read_text, status_for

CPUINFO = "/proc/cpuinfo"
PROC_STAT = "/proc/stat"
SAMPLE_SECONDS = 0.1


def _cpu_identity(text: str | None) -> tuple[str | None, int | None]:
    if text is None:
        return None, None
    model = None
    processors: set[str] = set()
    for line in text.splitlines()[:20000]:
        key, separator, value = line.partition(":")
        if not separator:
            continue
        if key.strip().lower() in {"model name", "hardware"}:
            model = model or bounded_text(value)
        if key.strip().lower() == "processor" and not model and not value.strip().isdigit():
            model = bounded_text(value)
        if key.strip().lower() == "processor":
            processor_id = value.strip()[:32]
            if processor_id:
                processors.add(processor_id)
    count = len(processors) or None
    if count is None:
        try:
            count = os.cpu_count()
        except (OSError, NotImplementedError):
            count = None
    if count is not None and count < 1:
        count = None
    return model, count


def _cpu_totals() -> tuple[int, int] | None:
    text = read_text(PROC_STAT)
    if not text:
        return None
    lines = text.splitlines()
    if not lines:
        return None
    first = lines[0].split()
    if not first or first[0] != "cpu" or len(first) < 5:
        return None
    try:
        ticks = [int(value) for value in first[1:9]]
    except ValueError:
        return None
    if any(value < 0 for value in ticks):
        return None
    total = sum(ticks)
    idle = ticks[3] + (ticks[4] if len(ticks) > 4 else 0)
    return total, idle


def _utilization_percent() -> float | None:
    before = _cpu_totals()
    if before is None:
        return None
    time.sleep(SAMPLE_SECONDS)
    after = _cpu_totals()
    if after is None:
        return None
    total_delta = after[0] - before[0]
    idle_delta = after[1] - before[1]
    if total_delta <= 0 or idle_delta < 0 or idle_delta > total_delta:
        return None
    return round(100.0 * (total_delta - idle_delta) / total_delta, 2)


def collect_cpu() -> CpuData:
    model, logical_processors = _cpu_identity(read_text(CPUINFO))
    try:
        architecture = bounded_text(platform.machine())
    except (OSError, RuntimeError):
        architecture = None

    utilization = _utilization_percent()
    try:
        loads = os.getloadavg()
        load_values = tuple(
            float(value) if value >= 0 and math.isfinite(value) else None for value in loads
        )
    except (AttributeError, OSError, ValueError):
        load_values = (None, None, None)

    values = [model, logical_processors, architecture]
    status, reason = status_for(values, reason="cpu_identity_partial")
    if utilization is None or any(value is None for value in load_values):
        if status == "complete":
            status, reason = "partial", "cpu_metrics_unavailable"
    return CpuData(
        collection_status=CollectionStatus(status),
        unavailable_reason=reason,
        model=model,
        architecture=architecture,
        logical_processors=logical_processors,
        utilization_percent=utilization,
        load_average_1m=load_values[0],
        load_average_5m=load_values[1],
        load_average_15m=load_values[2],
    )
