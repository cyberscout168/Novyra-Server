#!/usr/bin/env python3
from __future__ import annotations

import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import stat
import sys

MANIFEST_NAME = ".release-manifest.json"
MARKER_NAME = ".novyra-release"
CHUNK_SIZE = 1024 * 1024


class ReleaseValidationError(ValueError):
    pass


def _fail(message: str) -> None:
    raise ReleaseValidationError(message)


def _path_metadata(path: Path, expected_uid: int, root_device: int) -> os.stat_result:
    metadata = path.lstat()
    if metadata.st_dev != root_device:
        _fail(f"release content crosses a filesystem boundary: {path}")
    if metadata.st_uid != expected_uid:
        _fail(f"unexpected owner for release content: {path}")
    return metadata


def _validate_root(root: Path, expected_uid: int) -> tuple[Path, os.stat_result]:
    if not root.is_absolute():
        _fail("release directory must be an absolute path")
    try:
        metadata = root.lstat()
    except OSError as exc:
        _fail(f"cannot inspect release directory: {exc}")
    if not stat.S_ISDIR(metadata.st_mode):
        _fail("release path is not a real directory")
    canonical = root.resolve(strict=True)
    if canonical != root:
        _fail("release directory path is not canonical")
    if metadata.st_uid != expected_uid:
        _fail("release directory has unexpected ownership")
    if stat.S_IMODE(metadata.st_mode) & 0o022:
        _fail("release directory is group- or world-writable")
    if not stat.S_IMODE(metadata.st_mode) & 0o001:
        _fail("release directory is not world-traversable")
    return canonical, metadata


def _check_permissions(path: Path, metadata: os.stat_result) -> None:
    mode = stat.S_IMODE(metadata.st_mode)
    if mode & 0o022:
        _fail(f"release path is group- or world-writable: {path}")
    if stat.S_ISDIR(metadata.st_mode) and not mode & 0o001:
        _fail(f"release directory is not world-traversable: {path}")
    if stat.S_ISREG(metadata.st_mode) and not mode & 0o004:
        _fail(f"release file is not world-readable: {path}")


def _stat_signature(metadata: os.stat_result) -> tuple[int, ...]:
    return (
        metadata.st_dev,
        metadata.st_ino,
        metadata.st_size,
        metadata.st_mtime_ns,
        metadata.st_ctime_ns,
        metadata.st_mode,
        metadata.st_uid,
        metadata.st_gid,
        metadata.st_nlink,
    )


def _hash_regular_file(path: Path, metadata: os.stat_result) -> str:
    flags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0)
    try:
        descriptor = os.open(path, flags)
    except OSError as exc:
        _fail(f"cannot safely open release file {path}: {exc}")
    digest = hashlib.sha256()
    try:
        opened = os.fstat(descriptor)
        if not stat.S_ISREG(opened.st_mode) or (opened.st_dev, opened.st_ino) != (
            metadata.st_dev,
            metadata.st_ino,
        ):
            _fail(f"release file changed while being validated: {path}")
        if opened.st_nlink != 1:
            _fail(f"release file has unexpected hard links: {path}")
        while True:
            block = os.read(descriptor, CHUNK_SIZE)
            if not block:
                break
            digest.update(block)
        final = os.fstat(descriptor)
        if _stat_signature(opened) != _stat_signature(final):
            _fail(f"release file changed while being hashed: {path}")
    finally:
        os.close(descriptor)
    return digest.hexdigest()


def _read_regular_file(
    path: Path, metadata: os.stat_result, max_size: int
) -> bytes:
    flags = os.O_RDONLY | getattr(os, "O_NOFOLLOW", 0)
    try:
        descriptor = os.open(path, flags)
    except OSError as exc:
        _fail(f"cannot safely open release metadata {path}: {exc}")
    try:
        opened = os.fstat(descriptor)
        if not stat.S_ISREG(opened.st_mode) or (opened.st_dev, opened.st_ino) != (
            metadata.st_dev,
            metadata.st_ino,
        ):
            _fail(f"release metadata changed while being validated: {path}")
        if opened.st_nlink != 1 or opened.st_size > max_size:
            _fail(f"release metadata has an invalid size or link count: {path}")
        chunks = bytearray()
        while True:
            block = os.read(descriptor, min(CHUNK_SIZE, max_size + 1 - len(chunks)))
            if not block:
                break
            chunks.extend(block)
            if len(chunks) > max_size:
                _fail(f"release metadata exceeds the supported size limit: {path}")
        final = os.fstat(descriptor)
        if _stat_signature(opened) != _stat_signature(final):
            _fail(f"release metadata changed while being read: {path}")
        return bytes(chunks)
    finally:
        os.close(descriptor)


def _safe_symlink_target(root: Path, path: Path, relative: str) -> str:
    parts = PurePosixPath(relative).parts
    if len(parts) < 2 or parts[0] != ".venv":
        _fail(f"symlink is only permitted inside the release virtual environment: {path}")
    try:
        target = os.readlink(path)
    except OSError as exc:
        _fail(f"cannot read release symlink {path}: {exc}")
    target_path = PurePosixPath(target)
    if target_path.is_absolute():
        _fail(f"release symlink target must be contained and relative: {path}")
    lexical_target = Path(os.path.normpath(path.parent / target))
    if lexical_target == root or not lexical_target.is_relative_to(root):
        _fail(f"release symlink target escapes the release: {path}")
    try:
        resolved = path.resolve(strict=True)
    except (OSError, RuntimeError) as exc:
        _fail(f"release symlink is broken or cyclic: {path}: {exc}")
    if resolved == root or not resolved.is_relative_to(root):
        _fail(f"release symlink target escapes the release: {path}")
    try:
        target_metadata = resolved.lstat()
    except OSError as exc:
        _fail(f"cannot inspect release symlink target {path}: {exc}")
    if not (stat.S_ISREG(target_metadata.st_mode) or stat.S_ISDIR(target_metadata.st_mode)):
        _fail(f"release symlink target is not a regular file or directory: {path}")
    return target


def _collect_entries(root: Path, expected_uid: int) -> list[dict[str, object]]:
    root_metadata = root.lstat()
    entries: list[dict[str, object]] = []
    root_device = root_metadata.st_dev

    def visit(directory: Path) -> None:
        try:
            children = sorted(os.scandir(directory), key=lambda item: item.name)
        except OSError as exc:
            _fail(f"cannot read release directory {directory}: {exc}")
        for child in children:
            path = Path(child.path)
            relative = path.relative_to(root).as_posix()
            if relative == MANIFEST_NAME:
                continue
            metadata = _path_metadata(path, expected_uid, root_device)
            mode = stat.S_IMODE(metadata.st_mode)
            entry: dict[str, object] = {
                "path": relative,
                "uid": metadata.st_uid,
                "gid": metadata.st_gid,
                "mode": mode,
            }
            if stat.S_ISDIR(metadata.st_mode):
                _check_permissions(path, metadata)
                entry["type"] = "directory"
                entries.append(entry)
                visit(path)
            elif stat.S_ISREG(metadata.st_mode):
                _check_permissions(path, metadata)
                if metadata.st_nlink != 1:
                    _fail(f"release file has unexpected hard links: {path}")
                entry["type"] = "file"
                entry["size"] = metadata.st_size
                entry["sha256"] = _hash_regular_file(path, metadata)
                entries.append(entry)
            elif stat.S_ISLNK(metadata.st_mode):
                entry["type"] = "symlink"
                entry["target"] = _safe_symlink_target(root, path, relative)
                entries.append(entry)
            else:
                _fail(f"unsupported special file in release: {path}")

    visit(root)
    return entries


def _validate_release_shape(
    root: Path, expected_sha: str, expected_uid: int, legacy: bool
) -> None:
    marker = root / MARKER_NAME
    try:
        marker_metadata = marker.lstat()
    except OSError as exc:
        _fail(f"cannot inspect release marker: {exc}")
    if (
        not stat.S_ISREG(marker_metadata.st_mode)
        or marker_metadata.st_uid != expected_uid
        or marker_metadata.st_dev != root.lstat().st_dev
    ):
        _fail("release marker has unexpected type, filesystem, or ownership")
    _check_permissions(marker, marker_metadata)
    marker_bytes = _read_regular_file(marker, marker_metadata, 256)
    if marker_bytes != f"{expected_sha}\n".encode():
        _fail("release marker does not match the expected release identifier")
    if legacy:
        if (root / "backend").exists() or (root / ".venv").exists():
            _fail("legacy frontend-only release contains backend content")
        if any(
            (root / name).exists() or (root / name).is_symlink()
            for name in (MANIFEST_NAME, ".release-manifest.sha256")
        ):
            _fail("legacy release contains an unexpected manifest")
        for required in ("index.html",):
            if not (root / required).is_file() or (root / required).is_symlink():
                _fail(f"legacy release is missing a regular {required}")
    else:
        required_files = (
            "index.html",
            "backend/app/main.py",
            ".venv/bin/python",
        )
        for relative in required_files:
            required = root / relative
            try:
                metadata = required.lstat()
            except OSError:
                _fail(f"unified release is missing {relative}")
            if not stat.S_ISREG(metadata.st_mode):
                _fail(f"unified release path is not a regular file: {relative}")
        if not os.access(root / ".venv/bin/python", os.X_OK):
            _fail("release virtual-environment interpreter is not executable")


def create(root_arg: str, expected_sha: str, expected_uid: int) -> None:
    root, _ = _validate_root(Path(root_arg), expected_uid)
    _validate_release_shape(root, expected_sha, expected_uid, legacy=False)
    entries = _collect_entries(root, expected_uid)
    manifest_path = root / MANIFEST_NAME
    try:
        descriptor = os.open(
            manifest_path,
            os.O_WRONLY | os.O_CREAT | os.O_EXCL | getattr(os, "O_NOFOLLOW", 0),
            0o644,
        )
    except OSError as exc:
        _fail(f"cannot create release manifest safely: {exc}")
    try:
        os.fchmod(descriptor, 0o644)
        payload = json.dumps(
            {"version": 1, "entries": entries},
            ensure_ascii=True,
            separators=(",", ":"),
            sort_keys=True,
        ).encode("utf-8") + b"\n"
        with os.fdopen(descriptor, "wb", closefd=False) as manifest_file:
            manifest_file.write(payload)
            manifest_file.flush()
            os.fsync(descriptor)
    finally:
        os.close(descriptor)


def _read_manifest(path: Path, expected_uid: int, root_device: int) -> dict[str, object]:
    try:
        metadata = path.lstat()
    except OSError as exc:
        _fail(f"release manifest is missing: {exc}")
    if not stat.S_ISREG(metadata.st_mode):
        _fail("release manifest is not a regular file")
    if metadata.st_dev != root_device or metadata.st_uid != expected_uid:
        _fail("release manifest has unexpected filesystem or ownership")
    _check_permissions(path, metadata)
    if metadata.st_size > 64 * 1024 * 1024:
        _fail("release manifest exceeds the supported size limit")
    try:
        manifest_bytes = _read_regular_file(path, metadata, 64 * 1024 * 1024)
        value = json.loads(manifest_bytes.decode("utf-8"))
    except (UnicodeError, json.JSONDecodeError) as exc:
        _fail(f"cannot read release manifest: {exc}")
    if not isinstance(value, dict) or set(value) != {"version", "entries"}:
        _fail("release manifest has an invalid structure")
    if value["version"] != 1 or not isinstance(value["entries"], list):
        _fail("release manifest uses an unsupported format")
    return value


def _verify_previous_manifest(
    root: Path, expected_uid: int, root_device: int
) -> None:
    manifest_path = root / ".release-manifest.sha256"
    try:
        metadata = manifest_path.lstat()
    except OSError as exc:
        _fail(f"release manifest is missing: {exc}")
    if not stat.S_ISREG(metadata.st_mode):
        _fail("previous release manifest is not a regular file")
    if metadata.st_dev != root_device or metadata.st_uid != expected_uid:
        _fail("previous release manifest has unexpected filesystem or ownership")
    _check_permissions(manifest_path, metadata)
    if metadata.st_size > 64 * 1024 * 1024:
        _fail("previous release manifest exceeds the supported size limit")
    lines = _read_regular_file(manifest_path, metadata, 64 * 1024 * 1024).splitlines()
    expected: dict[str, str] = {}
    for line in lines:
        match = re.fullmatch(rb"([0-9a-fA-F]{64})  (.+)", line)
        if match is None or match.group(2).startswith(b"\\"):
            _fail("previous release manifest contains an unsupported entry")
        try:
            relative = match.group(2).decode("utf-8")
        except UnicodeDecodeError:
            _fail("previous release manifest contains a non-UTF-8 path")
        if relative.startswith("./"):
            relative = relative[2:]
        parts = PurePosixPath(relative).parts
        if not relative or relative.startswith("/") or ".." in parts:
            _fail("previous release manifest contains an unsafe path")
        if relative in expected or relative in (MARKER_NAME, ".release-manifest.sha256"):
            _fail("previous release manifest contains a duplicate or reserved path")
        expected[relative] = match.group(1).decode("ascii").lower()

    entries = _collect_entries(root, expected_uid)
    if any(entry["type"] == "symlink" for entry in entries):
        _fail("previous release contains an unexpected symlink")
    actual_files = {
        str(entry["path"]): str(entry["sha256"])
        for entry in entries
        if entry["type"] == "file"
        and entry["path"] not in (MARKER_NAME, ".release-manifest.sha256")
    }
    if actual_files != expected:
        _fail("previous release contents do not match its manifest")


def verify(root_arg: str, expected_sha: str, expected_uid: int, legacy: bool = False) -> None:
    root, root_metadata = _validate_root(Path(root_arg), expected_uid)
    _validate_release_shape(root, expected_sha, expected_uid, legacy=legacy)
    if legacy:
        entries = _collect_entries(root, expected_uid)
        if any(entry["type"] == "symlink" for entry in entries):
            _fail("legacy release contains an unexpected symlink")
        return
    if (root / MANIFEST_NAME).exists() or (root / MANIFEST_NAME).is_symlink():
        manifest = _read_manifest(
            root / MANIFEST_NAME, expected_uid, root_metadata.st_dev
        )
        entries = _collect_entries(root, expected_uid)
        if manifest["entries"] != entries:
            _fail("release contents or metadata do not match the manifest")
    elif (root / ".release-manifest.sha256").exists() or (
        root / ".release-manifest.sha256"
    ).is_symlink():
        _verify_previous_manifest(root, expected_uid, root_metadata.st_dev)
    else:
        _fail("release manifest is missing")


def main(argv: list[str]) -> int:
    try:
        if len(argv) == 5 and argv[1] == "create":
            create(argv[2], argv[3], int(argv[4]))
        elif len(argv) == 5 and argv[1] == "verify":
            verify(argv[2], argv[3], int(argv[4]))
        elif len(argv) == 5 and argv[1] == "verify-legacy":
            verify(argv[2], argv[3], int(argv[4]), legacy=True)
        else:
            _fail(
                "usage: release-manifest.py "
                "{create|verify|verify-legacy} ABSOLUTE_RELEASE_DIR RELEASE_SHA EXPECTED_UID"
            )
    except (OSError, ReleaseValidationError, ValueError) as exc:
        print(f"[NOVYRA release] ERROR: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
