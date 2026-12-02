#!/usr/bin/env python3
"""
One command for the everyday loop: rebuild the item database, check it isn't broken, run the test
suites, and copy the addon into the game.

    python GearGuideTools/dev.py                    # sync the addon to the game folder (verified)
    python GearGuideTools/dev.py --rebuild          # rebuild Data.lua (version unchanged), check, sync
    python GearGuideTools/dev.py --tests DIR        # also run every test_*.py / integration.py in DIR, in parallel
    python GearGuideTools/dev.py --check            # only compare Data.lua with the last commit

Rebuild guard: before rebuilding, Data.lua and WorldDrops.lua are backed up; after it, the new
database is compared with the old one. If items disappear (more than GUARD_ITEMS), a kind of
additional drop (mounts, toys, recipes) or the creature name list vanishes, or the file shrinks a
lot, the old files are put back and nothing is synced. (A rebuild once used 190 in-game records as
the whole database and dropped 4,500 items; this stops that from reaching the game or a release.)

Sync: mirrors GearGuide/ into <wow>/Interface/AddOns/GearGuide (copies changed files, removes
files that aren't in the project any more) and checks every file by hash. The game copy also gets
the dev-only files from GearGuideTools/dev_addon/ (e.g. Dev.lua: prints shared data as it arrives),
added to the end of its TOC; releases are built from GearGuide/ alone and never contain them.
"""
from __future__ import annotations

import argparse
import concurrent.futures
import hashlib
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
ADDON = ROOT / "GearGuide"
DATA, WORLD = ADDON / "Data.lua", ADDON / "WorldDrops.lua"
BACKUP = HERE / ".cache" / "backup"
DEV_ADDON = HERE / "dev_addon"   # dev-only Lua files: synced to the game, never packaged
DEFAULT_WOW = Path(r"E:\World of Warcraft\_forever_")

GUARD_ITEMS = 0.01      # at most 1% of the items may disappear in a rebuild
GUARD_SIZE = 0.10       # Data.lua may shrink by at most 10%


def summary(text: str) -> dict:
    """Counts that tell a sound Data.lua from a broken one."""
    recs = re.findall(r"^I\[(\d+)\]=(\{.*\})$", text, re.M)
    return {
        "items": len(recs),
        "provisional": sum("pv=1" in r for _, r in recs),
        "mounts": sum('x="m"' in r for _, r in recs),
        "toys": sum('x="t"' in r for _, r in recs),
        "recipes": sum('x="r"' in r for _, r in recs),
        "creature names": len(re.findall(r"^N\[", text, re.M)),
        "set items": sum(bool(re.search(r"[{,]set=", r)) for _, r in recs),
        "set bonuses": len(re.findall(r"^T\[", text, re.M)),
        "size": len(text.encode("utf-8")),
    }


def problems(old: dict, new: dict) -> list[str]:
    out = []
    if old["items"] and new["items"] < old["items"] * (1 - GUARD_ITEMS):
        out.append(f"items dropped from {old['items']} to {new['items']}")
    for k in ("mounts", "toys", "recipes", "creature names", "set items", "set bonuses"):
        if old[k] and not new[k]:
            out.append(f"all {k} are gone (was {old[k]})")
    if old["size"] and new["size"] < old["size"] * (1 - GUARD_SIZE):
        out.append(f"Data.lua shrank from {old['size'] // 1024} KB to {new['size'] // 1024} KB")
    return out


def show(label: str, s: dict) -> None:
    print(f"{label}: " + ", ".join(f"{k} {v // 1024 if k == 'size' else v}{' KB' if k == 'size' else ''}"
                                   for k, v in s.items()))


def committed_data() -> str | None:
    r = subprocess.run(["git", "-C", str(ROOT), "show", "HEAD:GearGuide/Data.lua"], capture_output=True)
    return r.stdout.decode("utf-8", "replace") if r.returncode == 0 else None


def rebuild(wow: Path) -> bool:
    BACKUP.mkdir(parents=True, exist_ok=True)
    for f in (DATA, WORLD):
        shutil.copy2(f, BACKUP / f.name)
    before = summary(DATA.read_text(encoding="utf-8"))
    t0 = time.time()
    r = subprocess.run([sys.executable, str(HERE / "release.py"), "--wow", str(wow), "--bump", "none", "--force"],
                       capture_output=True, text=True)
    lines = [l for l in (r.stdout + r.stderr).splitlines() if not l.startswith(("  correction", "    changed"))]
    print("\n".join(lines[-14:]))
    print(f"(rebuild took {time.time() - t0:.0f} s)")
    if r.returncode != 0:
        print("Rebuild failed: old files put back.")
        restore()
        return False
    after = summary(DATA.read_text(encoding="utf-8"))
    show("before", before)
    show("after ", after)
    bad = problems(before, after)
    if bad:
        print("REBUILD REJECTED: " + "; ".join(bad) + ". Old files put back, nothing synced.")
        restore()
        return False
    return True


def restore() -> None:
    for f in (DATA, WORLD):
        b = BACKUP / f.name
        if b.exists():
            shutil.copy2(b, f)


def file_hash(p: Path) -> str:
    return hashlib.sha256(p.read_bytes()).hexdigest()


def dev_files() -> dict[Path, bytes]:
    """What the game folder gets: the addon, plus the dev-only files in dev_addon/ (listed at the end
    of the game's copy of the TOC). dev_addon/ is outside GearGuide/, so no release can contain it."""
    files = {p.relative_to(ADDON): p.read_bytes() for p in ADDON.rglob("*") if p.is_file()}
    extra = sorted(DEV_ADDON.glob("*.lua"))
    if extra:
        toc = Path("GearGuide.toc")
        text = files[toc].decode("utf-8").rstrip("\r\n")
        files[toc] = (text + "\n# dev copy only\n" + "\n".join(p.name for p in extra) + "\n").encode("utf-8")
        for p in extra:
            files[Path(p.name)] = p.read_bytes()
    return files


def sync(wow: Path) -> bool:
    dst = wow / "Interface" / "AddOns" / "GearGuide"
    dst.mkdir(parents=True, exist_ok=True)
    files = dev_files()
    digest = {rel: hashlib.sha256(b).hexdigest() for rel, b in files.items()}
    copied = removed = 0
    for rel in sorted(files):
        d = dst / rel
        if not d.exists() or d.stat().st_size != len(files[rel]) or file_hash(d) != digest[rel]:
            d.parent.mkdir(parents=True, exist_ok=True)
            d.write_bytes(files[rel])
            copied += 1
    for p in sorted(dst.rglob("*"), reverse=True):  # files, then emptied folders
        rel = p.relative_to(dst)
        if p.is_file() and rel not in files:
            p.unlink(); removed += 1
        elif p.is_dir() and not any(p.iterdir()):
            p.rmdir()
    bad = [str(rel) for rel in files if file_hash(dst / rel) != digest[rel]]
    dev = [p.name for p in DEV_ADDON.glob("*.lua")]
    print(f"Synced to {dst}: {len(files)} files ({', '.join(dev) or 'no'} dev-only), {copied} copied, "
          f"{removed} removed, {len(bad)} mismatches{': ' + ', '.join(bad) if bad else ''}")
    return not bad


def run_tests(folder: Path, workers: int) -> bool:
    folder = folder.resolve()  # the suites run with the folder as working directory
    suites = sorted(folder.glob("test_*.py")) + sorted(folder.glob("integration.py"))
    t0 = time.time()

    def one(path: Path):
        try:
            r = subprocess.run([sys.executable, str(path)], cwd=folder, capture_output=True, text=True, timeout=1200)
            out = r.stdout + r.stderr
            failed = r.returncode != 0 or "FAIL" in out or "Traceback" in out
            return path.name, failed, [l for l in out.splitlines() if "FAIL" in l or "Error" in l][:4]
        except subprocess.TimeoutExpired:
            return path.name, True, ["timed out"]

    failures = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as pool:
        for name, failed, detail in pool.map(one, suites):
            if failed:
                failures.append(name)
                print(f"== {name}\n   " + "\n   ".join(detail))
    print(f"{len(suites)} suites, {len(failures)} failing ({time.time() - t0:.0f} s, {workers} at a time)")
    return not failures


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    p.add_argument("--wow", type=Path, default=DEFAULT_WOW, help="game folder (the _forever_ folder)")
    p.add_argument("--rebuild", action="store_true", help="rebuild Data.lua first (version unchanged)")
    p.add_argument("--check", action="store_true", help="only compare Data.lua with the last commit")
    p.add_argument("--tests", type=Path, help="folder with the test suites to run (in parallel)")
    p.add_argument("--workers", type=int, default=max(2, (os.cpu_count() or 4) - 1))
    p.add_argument("--no-sync", action="store_true", help="don't copy the addon into the game")
    args = p.parse_args()

    if args.check:
        old = committed_data()
        new = summary(DATA.read_text(encoding="utf-8"))
        if old is None:
            show("Data.lua", new)
            return 0
        old = summary(old)
        show("committed", old)
        show("now      ", new)
        bad = problems(old, new)
        print("PROBLEMS: " + "; ".join(bad) if bad else "OK")
        return 1 if bad else 0

    if args.rebuild and not rebuild(args.wow):
        return 1
    if args.tests and not run_tests(args.tests, args.workers):
        print("Tests failed: not synced.")
        return 1
    if not args.no_sync and not sync(args.wow):
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
