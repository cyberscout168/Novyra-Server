import hashlib
import importlib.util
import os
from pathlib import Path

import pytest


MODULE_PATH = Path(__file__).parents[2] / "deploy" / "release-manifest.py"
SPEC = importlib.util.spec_from_file_location("release_manifest", MODULE_PATH)
assert SPEC is not None and SPEC.loader is not None
release_manifest = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(release_manifest)

RELEASE_SHA = "a" * 40


def _release_tree(root: Path, *, venv_symlink: bool = True) -> None:
    (root / "backend" / "app").mkdir(parents=True)
    (root / ".venv" / "bin").mkdir(parents=True)
    (root / ".venv" / "lib").mkdir()
    (root / "index.html").write_text("<html>control center</html>\n")
    (root / "backend" / "app" / "main.py").write_text("app = object()\n")
    interpreter = root / ".venv" / "bin" / "python"
    interpreter.write_text("#!/bin/sh\nexit 0\n")
    interpreter.chmod(0o755)
    (root / ".novyra-release").write_text(f"{RELEASE_SHA}\n")
    if venv_symlink:
        (root / ".venv" / "lib64").symlink_to("lib", target_is_directory=True)


def _prepare(root: Path) -> None:
    root.chmod(0o755)
    for path in sorted(root.rglob("*"), reverse=True):
        if path.is_symlink():
            continue
        if path.is_dir():
            path.chmod(0o755)
        else:
            path.chmod(0o644 if path.name != "python" else 0o755)
    release_manifest.create(str(root), RELEASE_SHA, os.getuid())
    root.chmod(0o555)


def _verify(root: Path) -> None:
    release_manifest.verify(str(root), RELEASE_SHA, os.getuid())


def test_accepts_contained_relative_venv_alias_and_verifies_manifest(tmp_path):
    root = tmp_path / "release"
    root.mkdir()
    _release_tree(root)
    _prepare(root)

    _verify(root)


def test_accepts_venv_lib64_as_a_real_directory(tmp_path):
    root = tmp_path / "release"
    root.mkdir()
    _release_tree(root, venv_symlink=False)
    (root / ".venv" / "lib64").mkdir()
    _prepare(root)

    _verify(root)


def test_rejects_symlink_outside_virtual_environment(tmp_path):
    root = tmp_path / "release"
    root.mkdir()
    _release_tree(root, venv_symlink=False)
    (root / "outside-link").symlink_to("index.html")
    _prepare_permissions(root)

    with pytest.raises(release_manifest.ReleaseValidationError, match="only permitted"):
        release_manifest.create(str(root), RELEASE_SHA, os.getuid())


@pytest.mark.parametrize("target", ["../../../etc/passwd", "/etc/passwd", "missing"])
def test_rejects_escaping_absolute_and_broken_symlink_targets(tmp_path, target):
    root = tmp_path / "release"
    root.mkdir()
    _release_tree(root, venv_symlink=False)
    (root / ".venv" / "lib64").symlink_to(target)
    _prepare_permissions(root)

    with pytest.raises(release_manifest.ReleaseValidationError):
        release_manifest.create(str(root), RELEASE_SHA, os.getuid())


def test_accepts_relative_parent_target_that_resolves_inside_release(tmp_path):
    root = tmp_path / "release"
    root.mkdir()
    _release_tree(root, venv_symlink=False)
    (root / ".venv" / "bin" / "lib-alias").symlink_to("../lib", target_is_directory=True)
    _prepare_permissions(root)

    release_manifest.create(str(root), RELEASE_SHA, os.getuid())
    root.chmod(0o555)
    _verify(root)


def test_rejects_cyclic_symlink(tmp_path):
    root = tmp_path / "release"
    root.mkdir()
    _release_tree(root, venv_symlink=False)
    (root / ".venv" / "lib64").symlink_to("lib64")
    _prepare_permissions(root)

    with pytest.raises(release_manifest.ReleaseValidationError, match="broken or cyclic"):
        release_manifest.create(str(root), RELEASE_SHA, os.getuid())


def test_verification_rejects_unexpected_files_and_content_changes(tmp_path):
    root = tmp_path / "release"
    root.mkdir()
    _release_tree(root)
    _prepare(root)
    root.chmod(0o755)

    (root / "unexpected.txt").write_text("not in manifest\n")
    with pytest.raises(release_manifest.ReleaseValidationError, match="manifest"):
        _verify(root)

    (root / "unexpected.txt").unlink()
    (root / "index.html").write_text("<html>modified</html>\n")
    with pytest.raises(release_manifest.ReleaseValidationError, match="manifest"):
        _verify(root)


def test_rejects_group_or_world_writable_release_content(tmp_path):
    root = tmp_path / "release"
    root.mkdir()
    _release_tree(root, venv_symlink=False)
    _prepare_permissions(root)
    (root / "backend" / "app" / "main.py").chmod(0o666)

    with pytest.raises(release_manifest.ReleaseValidationError, match="writable"):
        release_manifest.create(str(root), RELEASE_SHA, os.getuid())


def test_accepts_previous_sha256_manifest_without_symlinks(tmp_path):
    root = tmp_path / "release"
    root.mkdir()
    _release_tree(root, venv_symlink=False)
    _prepare_permissions(root)
    manifest_lines = []
    for path in sorted(root.rglob("*")):
        if path.is_file() and path.name != ".novyra-release":
            digest = hashlib.sha256(path.read_bytes()).hexdigest()
            manifest_lines.append(f"{digest}  ./{path.relative_to(root).as_posix()}")
    (root / ".release-manifest.sha256").write_text("\n".join(manifest_lines) + "\n")
    (root / ".release-manifest.sha256").chmod(0o644)
    root.chmod(0o555)

    release_manifest.verify(
        str(root), RELEASE_SHA, os.getuid()
    )


def _prepare_permissions(root: Path) -> None:
    root.chmod(0o755)
    for path in sorted(root.rglob("*"), reverse=True):
        if path.is_symlink():
            continue
        if path.is_dir():
            path.chmod(0o755)
        else:
            path.chmod(0o644 if path.name != "python" else 0o755)
