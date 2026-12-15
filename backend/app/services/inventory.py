"""Run fixed collectors concurrently with bounded per-collector/request budgets."""

from __future__ import annotations

import asyncio
from functools import partial
from collections.abc import Callable
from typing import TypeVar

from ..collectors.cpu import collect_cpu
from ..collectors.memory import collect_memory
from ..collectors.network import collect_network
from ..collectors.storage import collect_storage
from ..collectors.system import collect_system
from ..core.config import SETTINGS
from ..core.logging import logger
from ..core.time import utc_now
from ..schemas import (
    CollectionStatus,
    CpuData,
    InventoryData,
    MemoryData,
    NetworkData,
    StorageData,
    SystemData,
)

T = TypeVar("T")
_COLLECTOR_SLOTS = asyncio.Semaphore(5)


def _unavailable(model: type[T], reason: str) -> T:
    return model(collection_status="unavailable", unavailable_reason=reason)  # type: ignore[call-arg,return-value]


async def _bounded_collect(
    name: str,
    collector: Callable[[], T],
    model: type[T],
    request_id: str | None,
) -> T:
    acquired = False
    future = None
    loop = asyncio.get_running_loop()
    deadline = loop.time() + SETTINGS.collector_timeout_seconds
    try:
        await asyncio.wait_for(
            _COLLECTOR_SLOTS.acquire(), timeout=max(0, deadline - loop.time())
        )
        acquired = True
        remaining = deadline - loop.time()
        if remaining <= 0:
            raise TimeoutError
        future = loop.run_in_executor(None, collector)
        try:
            return await asyncio.wait_for(
                asyncio.shield(future), timeout=remaining
            )
        except TimeoutError:
            # Keep the concurrency slot until the fixed-path worker actually exits.
            future.add_done_callback(partial(_release_slot, loop))
            acquired = False
            raise
        except asyncio.CancelledError:
            future.add_done_callback(partial(_release_slot, loop))
            acquired = False
            raise
    except TimeoutError:
        logger.warning(f"collector_timeout:{name}", extra={"request_id": request_id})
        return _unavailable(model, "collector_timeout")
    except Exception:
        # Do not log exception text: it can contain paths or host data.
        logger.error(f"collector_error:{name}", extra={"request_id": request_id})
        return _unavailable(model, "collector_error")
    finally:
        if acquired:
            _COLLECTOR_SLOTS.release()


def _release_slot(loop: asyncio.AbstractEventLoop, completed: asyncio.Future) -> None:
    try:
        completed.exception()
    except (asyncio.CancelledError, Exception):
        pass
    try:
        loop.call_soon_threadsafe(_COLLECTOR_SLOTS.release)
    except RuntimeError:
        # The application loop may already be closing after a timed-out read.
        pass


async def collect_resource(name: str, request_id: str | None = None):
    specs = {
        "system": (collect_system, SystemData),
        "cpu": (collect_cpu, CpuData),
        "memory": (collect_memory, MemoryData),
        "storage": (collect_storage, StorageData),
        "network": (collect_network, NetworkData),
    }
    collector, model = specs[name]
    return await _bounded_collect(name, collector, model, request_id)


async def collect_inventory(request_id: str | None = None) -> InventoryData:
    started = utc_now()
    tasks = [
        collect_resource("system", request_id),
        collect_resource("cpu", request_id),
        collect_resource("memory", request_id),
        collect_resource("storage", request_id),
        collect_resource("network", request_id),
    ]
    async with asyncio.timeout(SETTINGS.request_timeout_seconds):
        system, cpu, memory, storage, network = await asyncio.gather(*tasks)
    finished = utc_now()
    results = [system, cpu, memory, storage, network]
    statuses = {item.collection_status for item in results}
    if statuses == {CollectionStatus.COMPLETE}:
        status = CollectionStatus.COMPLETE
    elif statuses == {CollectionStatus.UNAVAILABLE}:
        status = CollectionStatus.UNAVAILABLE
    else:
        status = CollectionStatus.PARTIAL
    return InventoryData(
        collection_status=status,
        collection_started_at=started,
        collection_finished_at=finished,
        system=system,
        cpu=cpu,
        memory=memory,
        storage=storage,
        network=network,
    )
