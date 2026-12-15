"""FastAPI application for the read-only NOVYRA system inventory API."""

from __future__ import annotations

from contextlib import asynccontextmanager
from uuid import uuid4

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from starlette.exceptions import HTTPException as StarletteHTTPException

from .core.config import SETTINGS
from .core.errors import error_response
from .core.logging import logger
from .core.time import utc_now
from .schemas import (
    ApiResponse,
    CpuData,
    HealthData,
    InventoryData,
    MemoryData,
    NetworkData,
    StorageData,
    SystemData,
)
from .services.inventory import collect_inventory, collect_resource


@asynccontextmanager
async def lifespan(_: FastAPI):
    logger.info("backend_started")
    yield
    logger.info("backend_stopped")


app = FastAPI(
    title="NOVYRA Server Inventory API",
    version="1.0.0",
    docs_url=None,
    redoc_url=None,
    openapi_url=None,
    lifespan=lifespan,
)
READ_ONLY_PATHS = {
    "/api/v1/health",
    "/api/v1/system",
    "/api/v1/inventory",
    "/api/v1/inventory/cpu",
    "/api/v1/inventory/memory",
    "/api/v1/inventory/storage",
    "/api/v1/inventory/network",
}


@app.middleware("http")
async def safe_request_boundary(request: Request, call_next):
    request.state.request_id = uuid4().hex
    if request.method == "GET" and request.url.path in READ_ONLY_PATHS:
        if request.url.query:
            return error_response(request, code="validation_error", status_code=400)
        content_length = request.headers.get("content-length", "0")
        transfer_encoding = request.headers.get("transfer-encoding")
        try:
            body_length = int(content_length)
            has_body = body_length != 0
        except ValueError:
            has_body = True
        if has_body or transfer_encoding:
            return error_response(request, code="validation_error", status_code=400)
    try:
        response = await call_next(request)
    except Exception:
        logger.error("unhandled_request_error", extra={"request_id": request.state.request_id})
        return error_response(request, code="internal_error", status_code=500)
    response.headers["X-Request-ID"] = request.state.request_id
    response.headers["Cache-Control"] = "no-store"
    response.headers["X-Content-Type-Options"] = "nosniff"
    return response


@app.exception_handler(RequestValidationError)
async def validation_error_handler(request: Request, exc: RequestValidationError) -> JSONResponse:
    details = []
    for error in exc.errors()[:16]:
        location = ".".join(str(part) for part in error.get("loc", ()))[:80]
        details.append({"field": location or "request", "reason": "invalid_value"})
    return error_response(
        request, code="validation_error", status_code=400, details=details
    )


@app.exception_handler(StarletteHTTPException)
async def http_error_handler(request: Request, exc: StarletteHTTPException) -> JSONResponse:
    mapping = {
        404: ("not_found", 404),
        405: ("method_not_allowed", 405),
    }
    code, status = mapping.get(exc.status_code, ("internal_error", 500))
    return error_response(request, code=code, status_code=status)


@app.exception_handler(Exception)
async def unexpected_error_handler(request: Request, _: Exception) -> JSONResponse:
    return error_response(request, code="internal_error", status_code=500)


def _success(data) -> dict:
    return {
        "data": data.model_dump(mode="json"),
        "meta": {"api_version": "v1", "collected_at": utc_now()},
    }


@app.get("/api/v1/health", response_model=ApiResponse[HealthData])
async def health() -> dict:
    return _success(HealthData(status="ok"))


@app.get("/api/v1/system", response_model=ApiResponse[SystemData])
async def system(request: Request) -> dict:
    data = await collect_resource("system", request.state.request_id)
    return _success(data)


@app.get("/api/v1/inventory/cpu", response_model=ApiResponse[CpuData])
async def cpu(request: Request) -> dict:
    data = await collect_resource("cpu", request.state.request_id)
    return _success(data)


@app.get("/api/v1/inventory/memory", response_model=ApiResponse[MemoryData])
async def memory(request: Request) -> dict:
    data = await collect_resource("memory", request.state.request_id)
    return _success(data)


@app.get("/api/v1/inventory/storage", response_model=ApiResponse[StorageData])
async def storage(request: Request) -> dict:
    data = await collect_resource("storage", request.state.request_id)
    return _success(data)


@app.get("/api/v1/inventory/network", response_model=ApiResponse[NetworkData])
async def network(request: Request) -> dict:
    data = await collect_resource("network", request.state.request_id)
    return _success(data)


@app.get("/api/v1/inventory", response_model=ApiResponse[InventoryData])
async def inventory(request: Request) -> dict:
    try:
        data = await collect_inventory(request.state.request_id)
    except TimeoutError:
        return error_response(request, code="request_timeout", status_code=504)
    return {
        "data": data.model_dump(mode="json"),
        "meta": {
            "api_version": "v1",
            "collected_at": data.collection_finished_at,
        },
    }


def run() -> None:
    import uvicorn

    uvicorn.run(
        app,
        host=SETTINGS.host,
        port=SETTINGS.port,
        access_log=False,
        limit_concurrency=SETTINGS.max_concurrent_requests,
        timeout_keep_alive=SETTINGS.keep_alive_timeout_seconds,
        h11_max_incomplete_event_size=SETTINGS.max_incomplete_request_bytes,
    )
