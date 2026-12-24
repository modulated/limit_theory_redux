#!/bin/bash
# Assembles what a Windows or Linux player downloads, from a build in bin/:
# the game at the top, the folders it reads beside it, and the licenses.
#   tools/ci/stage_release.sh <new folder>
set -euo pipefail
source ./utils.sh

dest="${1:?usage: stage_release.sh <new folder>}"
if [[ -e "${dest}" ]]; then
    echo "${dest} is already there; name a new folder." >&2
    exit 1
fi

# (Windows first: Git Bash also answers to bin/meridian for bin/meridian.exe)
if [[ -f bin/meridian.exe ]]; then
    binaries=(bin/meridian.exe bin/phx.dll)
else
    binaries=(bin/meridian bin/libphx.so)
fi
for file in "${binaries[@]}"; do
    if [[ ! -f "${file}" ]]; then
        echo "${file} is missing: build first." >&2
        exit 1
    fi
done

mkdir -p "${dest}/licenses"
cp "${binaries[@]}" "${dest}/"
copy_game_files "${dest}"
cp LICENSE-APACHE-2.0 LICENSE-MIT UNLICENSE-ORIGINAL.txt NOTICE "${dest}/licenses/"
