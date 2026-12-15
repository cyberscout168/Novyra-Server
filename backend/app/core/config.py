"""Fixed safe runtime settings for the read-only backend."""

from dataclasses import dataclass


@dataclass(frozen=True, slots=True)
class Settings:
    host: str = "127.0.0.1"
    port: int = 8765
    collector_timeout_seconds: float = 2.0
    request_timeout_seconds: float = 5.0
    max_concurrent_requests: int = 32
    keep_alive_timeout_seconds: int = 5
    max_incomplete_request_bytes: int = 16_384
    max_interfaces: int = 128
    max_devices: int = 128
    max_mounts: int = 128


SETTINGS = Settings()
