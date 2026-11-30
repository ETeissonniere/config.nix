"""Make a model directory match its declared files.

Usage: model-sync MANIFEST [--dry-run]

Declared files with a sha256 are downloaded when missing. Files without one are
kept as they are. Deleting undeclared files and replacing files whose content
differs only happen when the manifest enables pruning, and only after every
declared file is in place. A dry run only reads the directory.
"""

import hashlib
import json
import os
import shutil
import stat
import subprocess
import sys
from pathlib import Path

CURL = "@curl@"
# Caches "<sha256> <size> <mtime_ns>" so unchanged files are hashed only once.
VERIFIED_XATTR = "user.model-sync.verified"
# curl exit codes after which a partial download cannot be resumed.
UNRESUMABLE = {22, 33}
# Exit status for a sync that could not finish; the unit treats it as success so deploys go on.
INCOMPLETE = 75


def log(message):
    print(message, flush=True)


def is_regular_file(path):
    try:
        return stat.S_ISREG(path.lstat().st_mode)
    except FileNotFoundError:
        return False


def sha256_of(path):
    digest = hashlib.sha256()
    with open(path, "rb") as file:
        while chunk := file.read(1 << 24):
            digest.update(chunk)
    return digest.hexdigest()


def verified_stamp(path, sha256):
    info = path.lstat()
    return f"{sha256} {info.st_size} {info.st_mtime_ns}".encode()


def remember_verified(path, sha256):
    try:
        os.setxattr(path, VERIFIED_XATTR, verified_stamp(path, sha256), follow_symlinks=False)
    except OSError as error:
        log(f"cannot cache the hash of {path}: {error}")


def has_content(path, sha256, remember):
    try:
        if os.getxattr(path, VERIFIED_XATTR, follow_symlinks=False) == verified_stamp(path, sha256):
            return True
    except OSError:
        pass
    log(f"hashing {path}")
    if sha256_of(path) != sha256:
        return False
    if remember:
        remember_verified(path, sha256)
    return True


def partial_path(path, sha256):
    # Same directory as the target, so the final rename is atomic.
    return path.with_name(f".{path.name}.{sha256[:16]}.part")


def undeclared_entries(root, declared):
    """Topmost files, symlinks and directories under root that hold nothing declared."""
    declared_directories = {parent for path in declared for parent in Path(path).parents}
    found = []
    for directory, subdirectories, files in os.walk(root):
        relative = Path(directory).relative_to(root)
        for name in sorted(subdirectories):
            if relative / name not in declared_directories:
                found.append(relative / name)
        # os.walk lists symlinks to directories as subdirectories without entering them.
        subdirectories[:] = [name for name in subdirectories if relative / name in declared_directories]
        found += [relative / name for name in sorted(files) if str(relative / name) not in declared]
    return found


def remove(path):
    if path.is_dir() and not path.is_symlink():
        shutil.rmtree(path)
    else:
        path.unlink()


def fetch(path, url, sha256):
    partial = partial_path(path, sha256)
    path.parent.mkdir(parents=True, exist_ok=True)
    log(f"downloading {path} from {url}")
    result = subprocess.run([
        CURL, "--fail", "--location", "--silent", "--show-error",
        "--retry", "5", "--speed-limit", "1024", "--speed-time", "300",
        "--continue-at", "-", "--output", str(partial), url,
    ])
    if result.returncode != 0:
        log(f"download of {path} failed with curl exit code {result.returncode}")
        if result.returncode in UNRESUMABLE:
            partial.unlink(missing_ok=True)
        return False
    if sha256_of(partial) != sha256:
        log(f"download of {path} does not match sha256 {sha256}")
        partial.unlink()
        return False
    partial.chmod(0o644)
    with open(partial, "rb") as file:
        os.fsync(file.fileno())
    partial.replace(path)
    remember_verified(path, sha256)
    return True


def main():
    manifest = json.loads(Path(sys.argv[1]).read_text())
    dry_run = "--dry-run" in sys.argv[2:]
    root = Path(manifest["directory"])
    files = manifest["files"]
    prune = manifest["prune"]

    missing, differing, absent_kept = [], [], []
    for relative, source in sorted(files.items()):
        path = root / relative
        if source["sha256"] is None:
            if not is_regular_file(path):
                absent_kept.append(relative)
        elif not is_regular_file(path):
            missing.append(relative)
        elif not has_content(path, source["sha256"], remember=not dry_run):
            differing.append(relative)
    # Partial downloads of declared files are resumed, not pruned.
    partials = [partial_path(Path(relative), source["sha256"]) for relative, source in files.items() if source["sha256"]]
    undeclared = undeclared_entries(root, set(files) | {str(path) for path in partials})

    destructive = "" if prune else " once pruning is enabled"
    for relative in missing:
        log(f"download: {relative}")
    for relative in differing:
        log(f"replace{destructive} (content differs from the declared sha256): {relative}")
    for relative in undeclared:
        log(f"delete{destructive} (not declared): {relative}")
    for relative in absent_kept:
        log(f"error: {relative} has no declared source and is missing")
    if not (missing or differing or undeclared or absent_kept):
        log("nothing to download, replace or delete")
    if dry_run:
        return 0

    to_fetch = missing + (differing if prune else [])
    failed = [relative for relative in to_fetch if not fetch(root / relative, files[relative]["url"], files[relative]["sha256"])]
    if failed or absent_kept:
        log("not pruning: some declared files are missing")
        return INCOMPLETE
    if not prune:
        return INCOMPLETE if differing else 0
    status = 0
    for relative in undeclared:
        log(f"deleting {relative}")
        try:
            remove(root / relative)
        except OSError as error:
            log(f"cannot delete {relative}: {error}")
            status = INCOMPLETE
    return status


if __name__ == "__main__":
    sys.exit(main())
