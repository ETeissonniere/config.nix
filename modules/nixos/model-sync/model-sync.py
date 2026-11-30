"""Make a model directory match its declared files.

Usage: model-sync MANIFEST [--dry-run]

Declared files with a sha256 are downloaded when missing. Files without one are
kept as they are. Deleting undeclared files and replacing files whose content
differs only happen when the manifest enables pruning, and only after every
declared file is in place. A dry run only reads the directory.
"""

import fcntl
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


def file_type(path):
    try:
        return stat.S_IFMT(path.lstat().st_mode)
    except FileNotFoundError:
        return None


def sha256_of(path):
    digest = hashlib.sha256()
    with open(path, "rb") as file:
        while chunk := file.read(1 << 24):
            digest.update(chunk)
    return digest.hexdigest()


def verified_stamp(path, sha256):
    info = path.lstat()
    return f"{sha256} {info.st_size} {info.st_mtime_ns}".encode()


def is_verified(path, sha256):
    try:
        return os.getxattr(path, VERIFIED_XATTR, follow_symlinks=False) == verified_stamp(path, sha256)
    except OSError:
        return False


def remember_verified(path, sha256):
    try:
        os.setxattr(path, VERIFIED_XATTR, verified_stamp(path, sha256), follow_symlinks=False)
    except OSError as error:
        log(f"cannot cache the hash of {path}: {error}")


def has_content(path, sha256, remember):
    if is_verified(path, sha256):
        return True
    log(f"hashing {path}")
    if sha256_of(path) != sha256:
        return False
    if remember:
        remember_verified(path, sha256)
    return True


def partial_path(path, sha256):
    # Same directory as the target, so the final rename is atomic.
    return path.with_name(f".{path.name}.{sha256[:16]}.part")


def unsafe_reason(root, relative, sha256):
    """Why writing a declared file could escape the root or clobber something else, if it could."""
    directory = root
    for name in Path(relative).parent.parts:
        directory = directory / name
        kind = file_type(directory)
        if kind is None:
            break
        if kind != stat.S_IFDIR:
            return f"{directory} is not a directory"
    path = root / relative
    for candidate in [path] + ([partial_path(path, sha256)] if sha256 else []):
        if file_type(candidate) not in (None, stat.S_IFREG):
            return f"{candidate} is not a regular file"
    return None


def undeclared_entries(root, declared):
    """Topmost files, symlinks and directories under root that hold nothing declared."""
    declared_directories = {parent for path in declared for parent in Path(path).parents}
    device = root.lstat().st_dev
    found = []
    for directory, subdirectories, files in os.walk(root):
        relative = Path(directory).relative_to(root)
        for name in sorted(subdirectories):
            if relative / name not in declared_directories:
                found.append(relative / name)
        # os.walk lists symlinks to directories as subdirectories without entering them. Other
        # file systems mounted on declared directories are left alone.
        subdirectories[:] = [
            name for name in subdirectories
            if relative / name in declared_directories and os.lstat(Path(directory, name)).st_dev == device
        ]
        found += [relative / name for name in sorted(files) if str(relative / name) not in declared]
    return found


def remove(path, device):
    """Delete path without following symlinks or deleting across mount points."""
    if path.is_symlink() or not path.is_dir():
        path.unlink()
        return
    for directory, _, _ in os.walk(path):
        if os.lstat(directory).st_dev != device:
            raise OSError(f"{directory} is a mount point")
    shutil.rmtree(path)


def fsync_directory(path):
    descriptor = os.open(path, os.O_RDONLY | os.O_DIRECTORY)
    try:
        os.fsync(descriptor)
    finally:
        os.close(descriptor)


def fetch(path, url, sha256):
    """Download to a verified partial file next to path, without publishing it."""
    partial = partial_path(path, sha256)
    # A previous incomplete run may have verified it already; resuming a complete file is not portable.
    if is_verified(partial, sha256):
        return True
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
    remember_verified(partial, sha256)
    return True


def sync(root, files, prune, dry_run):
    missing, differing, absent_kept, unsafe = [], [], [], []
    for relative, source in sorted(files.items()):
        path = root / relative
        if reason := unsafe_reason(root, relative, source["sha256"]):
            log(f"error: not touching {relative}: {reason}")
            unsafe.append(relative)
        elif source["sha256"] is None:
            if file_type(path) is None:
                absent_kept.append(relative)
        elif file_type(path) is None:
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
    if not (missing or differing or undeclared or absent_kept or unsafe):
        log("nothing to download, replace or delete")
    if dry_run:
        return 0

    to_fetch = missing + (differing if prune else [])
    fetched = [relative for relative in to_fetch if fetch(root / relative, files[relative]["url"], files[relative]["sha256"])]
    complete = len(fetched) == len(to_fetch) and not (absent_kept or unsafe)
    # An incomplete sync only adds files: replacing a served file waits until everything is in place.
    for relative in fetched if complete else [relative for relative in fetched if relative in missing]:
        path = root / relative
        partial_path(path, files[relative]["sha256"]).replace(path)
    # Persist the new files before pruning so a power loss cannot keep only the deletions.
    for directory in sorted({root / parent for relative in fetched for parent in Path(relative).parents}):
        fsync_directory(directory)
    if not complete:
        log("not replacing or pruning: some declared files are missing or unsafe")
        return INCOMPLETE
    if not prune:
        return INCOMPLETE if differing else 0
    if not files:
        log("not pruning: nothing is declared")
        return INCOMPLETE
    status = 0
    device = root.lstat().st_dev
    for relative in undeclared:
        log(f"deleting {relative}")
        try:
            remove(root / relative, device)
        except OSError as error:
            log(f"cannot delete {relative}: {error}")
            status = INCOMPLETE
    return status


def main():
    manifest = json.loads(Path(sys.argv[1]).read_text())
    dry_run = "--dry-run" in sys.argv[2:]
    root = Path(manifest["directory"])
    try:
        if not dry_run:
            # Held until exit so a manual run cannot share partial files with the unit or prune its work.
            lock = os.open(root, os.O_RDONLY | os.O_DIRECTORY)
            try:
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                log("another sync is running")
                return INCOMPLETE
        return sync(root, manifest["files"], manifest["prune"], dry_run)
    except OSError as error:
        # Ordinary filesystem errors must not fail the deploy that started the sync.
        log(f"sync stopped: {error}")
        return INCOMPLETE


if __name__ == "__main__":
    sys.exit(main())
