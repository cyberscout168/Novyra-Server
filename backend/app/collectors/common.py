"""Small helpers shared by fixed-path Linux collectors."""

from pathlib import Path

MAX_INPUT_BYTES = 4 * 1024 * 1024


def read_text(path: str) -> str | None:
    try:
        with Path(path).open("rb") as source:
            payload = source.read(MAX_INPUT_BYTES + 1)
        if len(payload) > MAX_INPUT_BYTES:
            return None
        return payload.decode("utf-8", errors="strict")
    except (OSError, UnicodeError, ValueError):
        return None


def bounded_text(value: str | None, *, limit: int = 160) -> str | None:
    if value is None:
        return None
    value = " ".join(value.split())
    if not value:
        return None
    return value[:limit]


def status_for(values: list[object | None], *, reason: str) -> tuple[str, str | None]:
    present = sum(value is not None for value in values)
    if present == len(values):
        return "complete", None
    if present:
        return "partial", reason
    return "unavailable", reason
