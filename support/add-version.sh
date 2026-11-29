#!/usr/bin/env bash

# add-version.sh X.Y.Z: pin a gyrseek release in support/locks.
#
# Downloads the release, checks every archive against its SHA256SUMS and against
# its build attestation, and only then writes support/locks/gyrseek-X.Y.Z.txt.
# Review the new file in the pull request: it is what the action trusts.

set -euo pipefail

repo="gyrforge/gyrseek"
version="${1:-}"
[[ "${version}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || {
    echo "usage: $0 X.Y.Z" >&2
    exit 2
}

lock="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/locks/gyrseek-${version}.txt"
[[ ! -e "${lock}" ]] || {
    echo "${lock} already exists: a pinned version is never rewritten" >&2
    exit 1
}

work="$(mktemp -d)"
trap 'rm -rf "${work}"' EXIT

gh release download "v${version}" --repo "${repo}" --dir "${work}"

# The release archives, plus the Debian packages that releases from 1.4.5 also
# ship. nullglob keeps the .deb pattern from expanding to itself on the older
# releases that predate them.
shopt -s nullglob
artifacts=()
for path in "${work}"/gyrseek-v"${version}"-*.tar.gz "${work}"/gyrseek_"${version}"-1_*.deb; do
    artifacts+=("$(basename "${path}")")
done
shopt -u nullglob
[[ "${#artifacts[@]}" -ge 4 ]] || {
    echo "expected at least the four release archives, found ${#artifacts[@]}" >&2
    exit 1
}

(
    cd "${work}"
    if command -v sha256sum >/dev/null 2>&1; then sha256sum -c SHA256SUMS; else shasum -a 256 -c SHA256SUMS; fi
    for archive in "${artifacts[@]}"; do
        gh attestation verify "${archive}" --repo "${repo}" \
            --signer-workflow "${repo}/.github/workflows/release.yml" >/dev/null
        echo "attested: ${archive}"
    done
)

# The lock holds exactly the artifacts attested above, taken from SHA256SUMS, so
# a release asset that was never attested cannot reach it.
: > "${lock}"
for archive in "${artifacts[@]}"; do
    awk -v f="${archive}" '$2 == f { print; found = 1 } END { exit !found }' \
        "${work}/SHA256SUMS" >> "${lock}" || {
        echo "${archive} is missing from SHA256SUMS" >&2
        rm -f "${lock}"
        exit 1
    }
done
echo "wrote ${lock}"
