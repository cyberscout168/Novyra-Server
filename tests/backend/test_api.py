from __future__ import annotations

from datetime import UTC, datetime
import sys
from types import SimpleNamespace

import pytest
from fastapi.testclient import TestClient
from pydantic import ValidationError

from backend.app import main
from backend.app.schemas import (
    CollectionStatus,
    CpuData,
    InventoryData,
    MemoryData,
    NetworkData,
    StorageData,
    SystemData,
)


def _resource_models():
    system = SystemData(
        collection_status=CollectionStatus.COMPLETE,
        hostname="test-node",
        distribution="Debian",
        release="13",
        kernel="6.12",
        architecture="x86_64",
        uptime_seconds=10,
    )
    cpu = CpuData(
        collection_status=CollectionStatus.COMPLETE,
        model="Mock CPU",
        architecture="x86_64",
        logical_processors=4,
        utilization_percent=12.5,
        load_average_1m=0.5,
        load_average_5m=0.4,
        load_average_15m=0.3,
    )
    memory = MemoryData(
        collection_status=CollectionStatus.COMPLETE,
        total_bytes=1024,
        used_bytes=512,
        available_bytes=512,
        utilization_percent=50,
    )
    storage = StorageData(collection_status=CollectionStatus.COMPLETE)
    network = NetworkData(collection_status=CollectionStatus.COMPLETE)
    return system, cpu, memory, storage, network


@pytest.fixture
def client(monkeypatch):
    system, cpu, memory, storage, network = _resource_models()
    resources = {
        "system": system,
        "cpu": cpu,
        "memory": memory,
        "storage": storage,
        "network": network,
    }

    async def collect_resource(name, request_id=None):
        return resources[name]

    async def collect_inventory(request_id=None):
        timestamp = datetime.now(UTC).isoformat().replace("+00:00", "Z")
        return InventoryData(
            collection_status=CollectionStatus.COMPLETE,
            collection_started_at=timestamp,
            collection_finished_at=timestamp,
            system=system,
            cpu=cpu,
            memory=memory,
            storage=storage,
            network=network,
        )

    monkeypatch.setattr(main, "collect_resource", collect_resource)
    monkeypatch.setattr(main, "collect_inventory", collect_inventory)
    return TestClient(main.app, raise_server_exceptions=False)


@pytest.mark.parametrize(
    "path",
    [
        "/api/v1/health",
        "/api/v1/system",
        "/api/v1/inventory",
        "/api/v1/inventory/cpu",
        "/api/v1/inventory/memory",
        "/api/v1/inventory/storage",
        "/api/v1/inventory/network",
    ],
)
def test_all_approved_get_routes_return_versioned_envelopes(client, path):
    response = client.get(path)

    assert response.status_code == 200
    payload = response.json()
    assert set(payload) == {"data", "meta"}
    assert payload["meta"]["api_version"] == "v1"
    assert payload["meta"]["collected_at"].endswith("Z")


def test_health_discloses_no_inventory(client):
    response = client.get("/api/v1/health")
    assert response.json()["data"] == {"status": "ok"}


def test_query_parameters_and_bodies_are_rejected(client):
    query_response = client.get("/api/v1/health?debug=true")
    body_response = client.request("GET", "/api/v1/health", content=b"{}")
    assert query_response.status_code == 400
    assert query_response.json()["error"]["code"] == "validation_error"
    assert body_response.status_code == 400
    assert body_response.json()["error"]["code"] == "validation_error"


def test_unknown_path_and_method_use_structured_errors(client):
    missing = client.get("/api/v1/private?debug=true")
    wrong_method = client.post("/api/v1/health", json={"unexpected": "data"})
    assert missing.status_code == 404
    assert missing.json()["error"]["code"] == "not_found"
    assert wrong_method.status_code == 405
    assert wrong_method.json()["error"]["code"] == "method_not_allowed"


def test_unexpected_exception_is_sanitized(monkeypatch):
    async def fail(*args, **kwargs):
        raise RuntimeError("/private/path contains no public detail")

    monkeypatch.setattr(main, "collect_resource", fail)
    client = TestClient(main.app, raise_server_exceptions=False)
    response = client.get("/api/v1/system")
    assert response.status_code == 500
    assert response.json()["error"]["code"] == "internal_error"
    assert "/private/path" not in response.text
    assert response.json()["meta"]["request_id"]


def test_aggregate_timeout_maps_to_504(monkeypatch):
    async def timeout(*args, **kwargs):
        raise TimeoutError

    monkeypatch.setattr(main, "collect_inventory", timeout)
    client = TestClient(main.app, raise_server_exceptions=False)
    response = client.get("/api/v1/inventory")
    assert response.status_code == 504
    assert response.json()["error"]["code"] == "request_timeout"


def test_invalid_collector_data_cannot_become_a_response():
    with pytest.raises(ValidationError):
        CpuData(
            collection_status=CollectionStatus.COMPLETE,
            logical_processors=0,
            utilization_percent=120,
        )


def test_invalid_collector_payload_gets_a_sanitized_error(monkeypatch):
    async def invalid(*args, **kwargs):
        return {
            "collection_status": "complete",
            "logical_processors": 0,
            "utilization_percent": 120,
        }

    monkeypatch.setattr(main, "collect_resource", invalid)
    client = TestClient(main.app, raise_server_exceptions=False)
    response = client.get("/api/v1/inventory/cpu")
    assert response.status_code == 500
    assert response.json()["error"]["code"] == "internal_error"
    assert "120" not in response.text


def test_error_handler_does_not_echo_invalid_values(client):
    response = client.get("/api/v1/health?token=private-value")
    assert "private-value" not in response.text


def test_server_entry_point_binds_only_to_loopback(monkeypatch):
    calls = {}
    monkeypatch.setitem(
        sys.modules,
        "uvicorn",
        SimpleNamespace(run=lambda app, **kwargs: calls.update(kwargs)),
    )
    main.run()
    assert calls["host"] == "127.0.0.1"
    assert calls["port"] == 8765
    assert calls["limit_concurrency"] == 32
    assert calls["timeout_keep_alive"] == 5
    assert calls["h11_max_incomplete_event_size"] == 16_384
