"""Safe error envelope construction."""

from uuid import uuid4

from fastapi import Request
from fastapi.responses import JSONResponse

from ..schemas import ApiError, ApiErrorDetail, ApiErrorResponse, ErrorMeta
from .logging import logger


MESSAGES = {
    "validation_error": "The request is invalid.",
    "not_found": "The requested resource was not found.",
    "method_not_allowed": "The requested method is not allowed.",
    "request_timeout": "The inventory request timed out.",
    "collector_unavailable": "The requested inventory is unavailable.",
    "internal_error": "The request could not be completed.",
}


def request_id_for(request: Request) -> str:
    existing = getattr(request.state, "request_id", None)
    if existing:
        return existing
    request_id = uuid4().hex
    request.state.request_id = request_id
    return request_id


def error_response(
    request: Request,
    *,
    code: str,
    status_code: int,
    details: list[dict[str, str]] | None = None,
) -> JSONResponse:
    request_id = request_id_for(request)
    logger.warning(code, extra={"request_id": request_id})
    payload = ApiErrorResponse(
        error=ApiError(
            code=code,
            message=MESSAGES.get(code, MESSAGES["internal_error"]),
            details=[ApiErrorDetail(**detail) for detail in (details or [])],
        ),
        meta=ErrorMeta(request_id=request_id),
    )
    return JSONResponse(
        status_code=status_code,
        content=payload.model_dump(mode="json"),
    )
