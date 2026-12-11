#!/usr/bin/env python3
"""Build OpenStore-ready ARM64 Ubuntu Touch 24.04-2.x .click package for TeknoSearch using official `click build`."""

from __future__ import annotations

import shutil
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent
BUILD_DIR = ROOT / "build-arm64"
STAGE_DIR = BUILD_DIR / "stage"
DIST_DIR = ROOT / "dist"


def build_openstore_click() -> Path:
    DIST_DIR.mkdir(parents=True, exist_ok=True)
    BUILD_DIR.mkdir(parents=True, exist_ok=True)

    uid = subprocess.check_output(["id", "-u"], text=True).strip()
    gid = subprocess.check_output(["id", "-g"], text=True).strip()

    cmd = [
        "docker",
        "run",
        "--rm",
        "-v",
        f"{ROOT}:/src",
        "-w",
        "/src/build-arm64",
        "fp5-qt6-webengine-sdk:latest",
        "bash",
        "-lc",
        (
            "rm -rf /src/build-arm64/stage && mkdir -p /src/build-arm64/stage && "
            "cmake -G Ninja /src "
            "-DCMAKE_BUILD_TYPE=Release "
            "-DCMAKE_SYSTEM_NAME=Linux "
            "-DCMAKE_SYSTEM_PROCESSOR=aarch64 "
            "-DCMAKE_CXX_COMPILER=aarch64-linux-gnu-g++ "
            "-DCMAKE_PREFIX_PATH=/usr/lib/aarch64-linux-gnu/cmake "
            "-DQT_HOST_PATH=/usr "
            "-DQT_HOST_PATH_CMAKE_DIR=/usr/lib/x86_64-linux-gnu/cmake "
            "-DCLICK_ARCH=arm64 "
            "-DCMAKE_INSTALL_PREFIX=/ && "
            "ninja -v && "
            "aarch64-linux-gnu-strip --strip-unneeded teknosearch && "
            "DESTDIR=/src/build-arm64/stage cmake --install . && "
            "cd /src/dist && click build /src/build-arm64/stage --no-validate && "
            f"chown -R {uid}:{gid} /src/build-arm64 /src/dist && "
            "ls -la /src/dist/teknosearch.ihusky02_*.click"
        ),
    ]
    subprocess.run(cmd, check=True)
    clicks = sorted(DIST_DIR.glob("teknosearch.ihusky02_*_arm64.click"))
    if not clicks:
        raise RuntimeError("click build did not produce teknosearch.ihusky02_*_arm64.click")
    return clicks[-1]


def main() -> int:
    out = build_openstore_click()
    print(f"Built official OpenStore .click package: {out} ({out.stat().st_size} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
