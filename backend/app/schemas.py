"""Typed public API response schemas for /api/v1."""

from __future__ import annotations

import ipaddress
from enum import StrEnum
from typing import Generic, Literal, TypeVar

from pydantic import BaseModel, ConfigDict, Field, model_validator


class ApiModel(BaseModel):
    model_config = ConfigDict(extra="forbid")


class CollectionStatus(StrEnum):
    COMPLETE = "complete"
    PARTIAL = "partial"
    UNAVAILABLE = "unavailable"


class ApiMeta(ApiModel):
    api_version: Literal["v1"] = "v1"
    collected_at: str = Field(pattern=r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,6})?Z$", max_length=27)


class ErrorMeta(ApiModel):
    api_version: Literal["v1"] = "v1"
    request_id: str = Field(min_length=1, max_length=32)


class ApiErrorDetail(ApiModel):
    field: str = Field(max_length=80)
    reason: str = Field(max_length=64)


class ApiError(ApiModel):
    code: str = Field(max_length=64)
    message: str = Field(max_length=160)
    details: list[ApiErrorDetail] = Field(default_factory=list)


class ApiErrorResponse(ApiModel):
    error: ApiError
    meta: ErrorMeta


T = TypeVar("T")


class ApiResponse(ApiModel, Generic[T]):
    data: T
    meta: ApiMeta


class ResourceData(ApiModel):
    collection_status: CollectionStatus
    unavailable_reason: str | None = Field(default=None, max_length=64)


class HealthData(ApiModel):
    status: str = Field(pattern=r"^(ok|degraded)$")


class SystemData(ResourceData):
    hostname: str | None = Field(default=None, max_length=253)
    distribution: str | None = Field(default=None, max_length=160)
    release: str | None = Field(default=None, max_length=160)
    kernel: str | None = Field(default=None, max_length=160)
    architecture: str | None = Field(default=None, max_length=64)
    uptime_seconds: float | None = Field(default=None, ge=0, allow_inf_nan=False)


class CpuData(ResourceData):
    model: str | None = Field(default=None, max_length=160)
    architecture: str | None = Field(default=None, max_length=64)
    logical_processors: int | None = Field(default=None, ge=1)
    utilization_percent: float | None = Field(default=None, ge=0, le=100, allow_inf_nan=False)
    load_average_1m: float | None = Field(default=None, ge=0, allow_inf_nan=False)
    load_average_5m: float | None = Field(default=None, ge=0, allow_inf_nan=False)
    load_average_15m: float | None = Field(default=None, ge=0, allow_inf_nan=False)


class MemoryData(ResourceData):
    total_bytes: int | None = Field(default=None, ge=0)
    used_bytes: int | None = Field(default=None, ge=0)
    available_bytes: int | None = Field(default=None, ge=0)
    utilization_percent: float | None = Field(default=None, ge=0, le=100, allow_inf_nan=False)

    @model_validator(mode="after")
    def validate_memory_relationships(self) -> "MemoryData":
        if self.total_bytes is not None and self.available_bytes is not None:
            if self.available_bytes > self.total_bytes:
                raise ValueError("available memory cannot exceed total memory")
            if self.used_bytes is not None and self.used_bytes != self.total_bytes - self.available_bytes:
                raise ValueError("used memory must equal total minus available")
        return self


class DeviceKind(StrEnum):
    NVME = "nvme"
    SSD = "ssd"
    HDD = "hdd"
    OTHER = "other"
    UNKNOWN = "unknown"


class StorageDevice(ApiModel):
    name: str | None = Field(default=None, max_length=128)
    model: str | None = Field(default=None, max_length=120)
    kind: DeviceKind
    capacity_bytes: int | None = Field(default=None, ge=0)
    removable: bool | None = None


class Filesystem(ApiModel):
    device: str | None = Field(default=None, max_length=128)
    filesystem: str | None = Field(default=None, max_length=32)
    mount_point: str | None = Field(default=None, max_length=255)
    total_bytes: int | None = Field(default=None, ge=0)
    used_bytes: int | None = Field(default=None, ge=0)
    available_bytes: int | None = Field(default=None, ge=0)

    @model_validator(mode="after")
    def validate_capacity_relationships(self) -> "Filesystem":
        if self.total_bytes is not None:
            if self.used_bytes is not None and self.used_bytes > self.total_bytes:
                raise ValueError("used bytes cannot exceed total bytes")
            if self.available_bytes is not None and self.available_bytes > self.total_bytes:
                raise ValueError("available bytes cannot exceed total bytes")
        return self


class StorageData(ResourceData):
    devices: list[StorageDevice] = Field(default_factory=list, max_length=128)
    filesystems: list[Filesystem] = Field(default_factory=list, max_length=128)


class InterfaceKind(StrEnum):
    ETHERNET = "ethernet"
    BRIDGE = "bridge"
    LOOPBACK = "loopback"
    OTHER = "other"
    UNKNOWN = "unknown"


class InterfaceState(StrEnum):
    UP = "up"
    DOWN = "down"
    UNKNOWN = "unknown"


class AddressFamily(StrEnum):
    IPV4 = "ipv4"
    IPV6 = "ipv6"


class Address(ApiModel):
    family: AddressFamily
    address: str = Field(max_length=45)
    prefix_length: int = Field(ge=0, le=128)

    @model_validator(mode="after")
    def validate_address_family(self) -> "Address":
        try:
            parsed = ipaddress.ip_address(self.address)
        except ValueError as exc:
            raise ValueError("address must be a valid IP address") from exc
        if self.family == AddressFamily.IPV4 and (parsed.version != 4 or self.prefix_length > 32):
            raise ValueError("IPv4 address and prefix must be valid")
        if self.family == AddressFamily.IPV6 and parsed.version != 6:
            raise ValueError("IPv6 address must be valid")
        return self


class NetworkInterface(ApiModel):
    name: str = Field(min_length=1, max_length=15)
    kind: InterfaceKind
    state: InterfaceState
    mac_address: str | None = Field(default=None, max_length=17)
    addresses: list[Address] = Field(default_factory=list, max_length=16)
    link_speed_mbps: float | None = Field(default=None, ge=0, allow_inf_nan=False)
    rx_bytes: int | None = Field(default=None, ge=0)
    tx_bytes: int | None = Field(default=None, ge=0)


class NetworkData(ResourceData):
    interfaces: list[NetworkInterface] = Field(default_factory=list, max_length=128)


class InventoryData(ApiModel):
    collection_status: CollectionStatus
    collection_started_at: str = Field(pattern=r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,6})?Z$", max_length=27)
    collection_finished_at: str = Field(pattern=r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,6})?Z$", max_length=27)
    system: SystemData
    cpu: CpuData
    memory: MemoryData
    storage: StorageData
    network: NetworkData
