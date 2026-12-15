"""Block device and selected filesystem capacity from read-only OS data."""

from __future__ import annotations

import os
import re
from pathlib import Path
from itertools import islice

from ..core.config import SETTINGS
from ..schemas import CollectionStatus, DeviceKind, Filesystem, StorageData, StorageDevice
from .common import bounded_text, read_text

SYS_BLOCK = "/sys/block"
MOUNT_INFO = "/proc/self/mountinfo"
PSEUDO_FILESYSTEMS = {
    "autofs", "bpf", "cgroup", "cgroup2", "configfs", "debugfs", "devpts", "devtmpfs",
    "efivarfs", "fusectl", "mqueue", "nsfs", "proc", "pstore", "securityfs", "sysfs",
    "tracefs", "tmpfs",
}
ALLOWED_MOUNTS = {"/", "/boot", "/boot/efi"}
DEVICE_NAME = re.compile(r"[A-Za-z0-9_.+-]{1,128}\Z")


def _read_nonnegative_int(path: str) -> int | None:
    text = read_text(path)
    if text is None:
        return None
    try:
        result = int(text.strip())
    except ValueError:
        return None
    return result if result >= 0 else None


def _unescape_mount(value: str) -> str:
    return re.sub(r"\\([0-7]{3})", lambda match: chr(int(match.group(1), 8)), value)


def _device_kind(name: str, rotational: int | None) -> DeviceKind:
    if name.startswith("nvme"):
        return DeviceKind.NVME
    if rotational == 0:
        return DeviceKind.SSD
    if rotational == 1:
        return DeviceKind.HDD
    return DeviceKind.UNKNOWN


def _collect_devices() -> tuple[list[StorageDevice], bool, bool]:
    devices: list[StorageDevice] = []
    try:
        entries = list(islice(Path(SYS_BLOCK).iterdir(), SETTINGS.max_devices + 1))
    except OSError:
        return devices, False, False

    truncated = len(entries) > SETTINGS.max_devices
    for entry in entries[: SETTINGS.max_devices]:
        name = entry.name
        if not DEVICE_NAME.fullmatch(name) or name.startswith(("loop", "ram", "zram")):
            continue
        sectors = _read_nonnegative_int(str(entry / "size"))
        rotational = _read_nonnegative_int(str(entry / "queue" / "rotational"))
        removable_value = _read_nonnegative_int(str(entry / "removable"))
        model = bounded_text(read_text(str(entry / "device" / "model")), limit=120)
        capacity = sectors * 512 if sectors is not None else None
        devices.append(
            StorageDevice(
                name=name,
                model=model,
                kind=_device_kind(name, rotational),
                capacity_bytes=capacity,
                removable=bool(removable_value) if removable_value in (0, 1) else None,
            )
        )
    return devices, True, truncated


def _mount_is_allowed(mount_point: str, root: str) -> bool:
    if root != "/":
        return False  # excludes private bind mounts/subdirectory exports
    if mount_point in ALLOWED_MOUNTS:
        return True
    if not mount_point.startswith("/srv/"):
        return False
    relative = mount_point.removeprefix("/srv/")
    return bool(relative) and "/" not in relative and relative not in {".", ".."}


def _collect_filesystems() -> tuple[list[Filesystem], bool, bool]:
    text = read_text(MOUNT_INFO)
    if text is None:
        return [], False, False
    filesystems: list[Filesystem] = []
    lines = text.splitlines()
    truncated = len(lines) > SETTINGS.max_mounts * 4
    for line in lines[: SETTINGS.max_mounts * 4]:
        fields = line.split()
        try:
            separator = fields.index("-")
            root = _unescape_mount(fields[3])
            mount_point = _unescape_mount(fields[4])
            filesystem_type = fields[separator + 1]
            source = fields[separator + 2]
        except (ValueError, IndexError):
            continue
        if filesystem_type in PSEUDO_FILESYSTEMS or not _mount_is_allowed(mount_point, root):
            continue
        if len(filesystems) >= SETTINGS.max_mounts:
            truncated = True
            break
        try:
            stats = os.statvfs(mount_point)
            block_size = stats.f_frsize or stats.f_bsize
            if (
                block_size <= 0
                or stats.f_blocks < 0
                or stats.f_bfree < 0
                or stats.f_bavail < 0
                or stats.f_bfree > stats.f_blocks
                or stats.f_bavail > stats.f_blocks
            ):
                total = used = available = None
            else:
                total = stats.f_blocks * block_size
                used = max(0, (stats.f_blocks - stats.f_bfree) * block_size)
                available = max(0, stats.f_bavail * block_size)
        except (OSError, OverflowError, ValueError):
            total = used = available = None
        display_device = None
        if source.startswith("/dev/"):
            source_name = source.removeprefix("/dev/")
            if DEVICE_NAME.fullmatch(source_name):
                display_device = source_name
        filesystems.append(
            Filesystem(
                device=display_device,
                filesystem=bounded_text(filesystem_type, limit=32),
                mount_point=mount_point,
                total_bytes=total,
                used_bytes=used,
                available_bytes=available,
            )
        )
    return filesystems, True, truncated


def collect_storage() -> StorageData:
    devices, devices_read, devices_truncated = _collect_devices()
    filesystems, filesystems_read, filesystems_truncated = _collect_filesystems()
    if not devices_read and not filesystems_read:
        status, reason = "unavailable", "storage_sources_unavailable"
    elif not devices_read or not filesystems_read:
        status, reason = "partial", "storage_source_unavailable"
    elif devices_truncated or filesystems_truncated:
        status, reason = "partial", "collection_limit_reached"
    elif any(
        device.capacity_bytes is None
        or device.removable is None
        or device.kind == DeviceKind.UNKNOWN
        for device in devices
    ) or any(
        filesystem.total_bytes is None
        or filesystem.used_bytes is None
        or filesystem.available_bytes is None
        for filesystem in filesystems
    ):
        status, reason = "partial", "storage_fields_unavailable"
    else:
        status, reason = "complete", None
    return StorageData(
        collection_status=CollectionStatus(status),
        unavailable_reason=reason,
        devices=devices,
        filesystems=filesystems,
    )
