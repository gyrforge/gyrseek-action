#!/usr/bin/env bash

# check-locks.sh: every pinned version must be complete and consistent.
#
# Each support/locks/gyrseek-X.Y.Z.txt must name exactly the four release
# archives of X.Y.Z, each with a 64-digit SHA-256, and nothing else. Releases
# from 1.4.5 also ship Debian packages; a lock pins both of them or neither, so
# the older four-archive locks stay valid. Run by CI and by tag.sh, so a
# half-written or hand-edited lock never reaches a tag.

set -euo pipefail

locks="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/locks"
targets=(
    aarch64-apple-darwin
    aarch64-unknown-linux-gnu
    x86_64-apple-darwin
    x86_64-unknown-linux-gnu
)
debs=(
    amd64
    arm64
)

fail=0
count=0
for lock in "${locks}"/gyrseek-*.txt; do
    [[ -e "${lock}" ]] || { echo "no lock files in ${locks}" >&2; exit 1; }
    count=$((count + 1))
    version="$(basename "${lock}" .txt)"
    version="${version#gyrseek-}"
    if [[ ! "${version}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        echo "${lock}: the file name is not gyrseek-X.Y.Z.txt" >&2
        fail=1
        continue
    fi

    expected=()
    for target in "${targets[@]}"; do
        expected+=("gyrseek-v${version}-${target}.tar.gz")
    done

    # The Debian packages are optional, but all-or-nothing: a lock that pins one
    # must pin both, so a partially written set is still caught.
    if grep -q '\.deb$' "${lock}"; then
        for arch in "${debs[@]}"; do
            expected+=("gyrseek_${version}-1_${arch}.deb")
        done
    fi

    actual="$(awk '{ print $2 }' "${lock}" | sort | tr '\n' ' ')"
    wanted="$(printf '%s\n' "${expected[@]}" | sort | tr '\n' ' ')"
    if [[ "${actual}" != "${wanted}" ]]; then
        echo "${lock}: expected exactly ${wanted}but found ${actual}" >&2
        fail=1
    fi

    if grep -qvE '^[0-9a-f]{64}  (gyrseek-v[0-9.]+-[a-z0-9_-]+\.tar\.gz|gyrseek_[0-9.]+-[0-9]+_[a-z0-9]+\.deb)$' "${lock}"; then
        echo "${lock}: a line is not '<sha256>  <archive>'" >&2
        fail=1
    fi
done

[[ "${fail}" -eq 0 ]] || exit 1
echo "${count} pinned version(s) are complete"
