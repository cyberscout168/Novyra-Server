from __future__ import annotations

import asyncio
import time
from pathlib import Path

from backend.app.collectors import cpu, memory, network, storage, system
from backend.app.core.config import Settings
from backend.app.schemas import CollectionStatus, CpuData, DeviceKind, InterfaceState
from backend.app.services import inventory as inventory_service


def test_system_collector_returns_complete_values(monkeypatch):
    files = {
        system.OS_RELEASE: 'PRETTY_NAME="Debian GNU/Linux 13"\nVERSION_ID="13"\n',
        system.KERNEL_RELEASE: "6.12.0-amd64\n",
        system.UPTIME: "120.50 80.00\n",
    }
    monkeypatch.setattr(system, "read_text", lambda path: files.get(path))
    monkeypatch.setattr(system.socket, "gethostname", lambda: "node-test")
    monkeypatch.setattr(system.platform, "machine", lambda: "x86_64")

    result = system.collect_system()

    assert result.collection_status == CollectionStatus.COMPLETE
    assert result.hostname == "node-test"
    assert result.uptime_seconds == 120.5
    assert result.distribution == "Debian GNU/Linux 13"


def test_system_collector_handles_missing_permission_and_malformed_uptime(monkeypatch):
    def read(path):
        if path == system.UPTIME:
            return "not-a-number"
        return None

    monkeypatch.setattr(system, "read_text", read)
    monkeypatch.setattr(system.socket, "gethostname", lambda: (_ for _ in ()).throw(OSError()))
    monkeypatch.setattr(system.platform, "machine", lambda: "")

    result = system.collect_system()

    assert result.collection_status == CollectionStatus.UNAVAILABLE
    assert result.unavailable_reason == "system_fields_unavailable"
    assert result.uptime_seconds is None


def test_cpu_calculates_utilization_from_two_proc_samples(monkeypatch):
    samples = iter([
        "cpu  100 0 50 800 50 0 0 0 0 0\n",
        "cpu  120 0 60 810 60 0 0 0 0 0\n",
    ])
    monkeypatch.setattr(cpu, "read_text", lambda path: next(samples) if path == cpu.PROC_STAT else "processor: 0\nmodel name: Example CPU\nprocessor: 1\n")
    monkeypatch.setattr(cpu.time, "sleep", lambda _: None)
    monkeypatch.setattr(cpu.platform, "machine", lambda: "x86_64")
    monkeypatch.setattr(cpu.os, "getloadavg", lambda: (1.0, 0.5, 0.25), raising=False)

    result = cpu.collect_cpu()

    assert result.logical_processors == 2
    assert result.model == "Example CPU"
    assert result.utilization_percent == 60.0
    assert result.load_average_1m == 1.0


def test_cpu_malformed_proc_data_is_unavailable_without_raising(monkeypatch):
    monkeypatch.setattr(cpu, "read_text", lambda _: "cpu broken\n")
    monkeypatch.setattr(cpu.time, "sleep", lambda _: None)
    monkeypatch.setattr(cpu.platform, "machine", lambda: "")
    monkeypatch.setattr(cpu.os, "cpu_count", lambda: None)
    monkeypatch.setattr(cpu.os, "getloadavg", lambda: (_ for _ in ()).throw(OSError()), raising=False)

    result = cpu.collect_cpu()

    assert result.collection_status == CollectionStatus.UNAVAILABLE
    assert result.utilization_percent is None
    assert result.load_average_1m is None


def test_memory_converts_kib_and_calculates_usage(monkeypatch):
    monkeypatch.setattr(
        memory,
        "read_text",
        lambda _: "MemTotal: 1000 kB\nMemAvailable: 250 kB\nMemFree: 100 kB\n",
    )

    result = memory.collect_memory()

    assert result.collection_status == CollectionStatus.COMPLETE
    assert result.total_bytes == 1_024_000
    assert result.available_bytes == 256_000
    assert result.used_bytes == 768_000
    assert result.utilization_percent == 75.0


def test_memory_handles_permission_and_malformed_files(monkeypatch):
    monkeypatch.setattr(memory, "read_text", lambda _: None)
    assert memory.collect_memory().collection_status == CollectionStatus.UNAVAILABLE
    monkeypatch.setattr(memory, "read_text", lambda _: "MemTotal: invalid kB\nMemAvailable: 1 kB\n")
    result = memory.collect_memory()
    assert result.collection_status == CollectionStatus.UNAVAILABLE
    assert result.total_bytes is None


def test_storage_filters_mounts_and_reads_device_metadata(monkeypatch, tmp_path):
    root = tmp_path / "sys" / "block"
    device = root / "nvme0n1"
    for relative, content in {
        "size": "200\n",
        "queue/rotational": "0\n",
        "removable": "0\n",
        "device/model": "Example NVMe\n",
    }.items():
        path = device / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content, encoding="utf-8")
    mount_info = (
        "1 0 8:1 / / rw - ext4 /dev/sda1 rw\n"
        "2 0 8:2 / /srv/data rw - xfs /dev/sdb1 rw\n"
        "3 0 8:3 /private /srv/private rw - ext4 /dev/sdc1 rw\n"
        "4 0 0:4 / /home/user rw - ext4 /dev/sdd1 rw\n"
    )
    monkeypatch.setattr(storage, "SYS_BLOCK", str(root))
    monkeypatch.setattr(storage, "MOUNT_INFO", "/mock/mountinfo")
    monkeypatch.setattr(storage, "read_text", lambda path: mount_info if path == storage.MOUNT_INFO else Path(path).read_text(encoding="utf-8"))
    monkeypatch.setattr(storage.os, "statvfs", lambda _: type("Stats", (), {"f_frsize": 4096, "f_bsize": 4096, "f_blocks": 100, "f_bfree": 25, "f_bavail": 20})(), raising=False)

    result = storage.collect_storage()

    assert result.collection_status == CollectionStatus.COMPLETE
    assert result.devices[0].kind == DeviceKind.NVME
    assert result.devices[0].capacity_bytes == 102_400
    assert [filesystem.mount_point for filesystem in result.filesystems] == ["/", "/srv/data"]
    assert result.filesystems[1].device == "sdb1"


def test_storage_permission_errors_return_unavailable(monkeypatch):
    monkeypatch.setattr(storage, "SYS_BLOCK", "Z:/missing/sys/block")
    monkeypatch.setattr(storage, "MOUNT_INFO", "Z:/missing/mountinfo")
    monkeypatch.setattr(storage, "read_text", lambda _: None)
    result = storage.collect_storage()
    assert result.collection_status == CollectionStatus.UNAVAILABLE
    assert result.filesystems == []


def test_network_collects_mocked_interface_without_host_access(monkeypatch, tmp_path):
    sys_net = tmp_path / "sys" / "class" / "net"
    interface = sys_net / "eth0"
    for relative, content in {
        "address": "02:00:00:00:00:01\n",
        "operstate": "up\n",
        "type": "1\n",
        "speed": "1000\n",
        "statistics/rx_bytes": "1234\n",
        "statistics/tx_bytes": "5678\n",
    }.items():
        path = interface / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content, encoding="utf-8")
    ipv6_file = tmp_path / "if_inet6"
    ipv6_file.write_text("", encoding="utf-8")
    monkeypatch.setattr(network, "SYS_NET", str(sys_net))
    monkeypatch.setattr(network, "IPV6_ADDRESSES", str(ipv6_file))
    monkeypatch.setattr(network, "_ipv4_addresses", lambda _: ([], True))

    result = network.collect_network()

    assert len(result.interfaces) == 1
    assert result.interfaces[0].name == "eth0"
    assert result.interfaces[0].state == InterfaceState.UP
    assert result.interfaces[0].rx_bytes == 1234
    assert result.interfaces[0].mac_address == "02:00:00:00:00:01"


def test_network_handles_missing_and_malformed_sources(monkeypatch, tmp_path):
    monkeypatch.setattr(network, "SYS_NET", "Z:/missing/net")
    result = network.collect_network()
    assert result.collection_status == CollectionStatus.UNAVAILABLE
    assert result.interfaces == []

    sys_net = tmp_path / "bad-net"
    interface = sys_net / "bad0"
    for relative, content in {
        "address": "not-a-mac\n",
        "operstate": "unexpected\n",
        "type": "not-a-number\n",
        "speed": "-1\n",
        "statistics/rx_bytes": "invalid\n",
        "statistics/tx_bytes": "invalid\n",
    }.items():
        path = interface / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content, encoding="utf-8")
    ipv6_file = tmp_path / "bad-if-inet6"
    ipv6_file.write_text("malformed line\n", encoding="utf-8")
    monkeypatch.setattr(network, "SYS_NET", str(sys_net))
    monkeypatch.setattr(network, "IPV6_ADDRESSES", str(ipv6_file))
    monkeypatch.setattr(network, "_ipv4_addresses", lambda _: ([], True))

    malformed = network.collect_network()
    assert malformed.collection_status == CollectionStatus.PARTIAL
    assert malformed.interfaces[0].mac_address is None
    assert malformed.interfaces[0].link_speed_mbps is None


def test_collector_timeout_returns_unavailable_and_is_bounded(monkeypatch):
    monkeypatch.setattr(
        inventory_service,
        "SETTINGS",
        Settings(collector_timeout_seconds=0.01, request_timeout_seconds=0.05),
    )

    async def collect():
        return await inventory_service._bounded_collect(
            "cpu", lambda: (time.sleep(0.05), CpuData(collection_status="complete"))[1], CpuData, "test"
        )

    result = asyncio.run(collect())
    assert result.collection_status == CollectionStatus.UNAVAILABLE
    assert result.unavailable_reason == "collector_timeout"
