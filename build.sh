#!/bin/bash -ex

# Build every package from the submodules under packages/ and collect their
# .debs into ./debs (for reprepro). Run on a host with docker -- the CI runner
# or locally. Needs the submodules checked out (git submodule update --init).
#
# Caching: each package's built .debs are cached under dcache/<pkg>/<submodule-sha>/.
# A package is only rebuilt when its submodule pointer (HEAD sha) changes;
# otherwise the cached .debs are reused. dcache/ is what CI persists via
# actions/cache, so an unchanged package -- i.e. a version already built and
# uploaded on a prior run -- is never rebuilt. Each rebuild prunes the package's
# older sha slots, so the cache only holds the current debs.
#
# Build split: the kernel uses its OWN amd64 cross-compile image+Makefile (fast);
# the simple userspace packages share one native-armhf image
# (Dockerfile.userspace), pulling Build-Depends from their debian/control.

HERE=$(cd "$(dirname "$0")" && pwd); cd "$HERE"

DEBS="$HERE/debs";     rm -rf "$DEBS"; mkdir -p "$DEBS"
DCACHE="$HERE/dcache"; mkdir -p "$DCACHE"

# Userspace submodules (kebab-case dirs). Missing ones are skipped, so this can
# name repos that aren't wired up yet.
# PocketCHIP-pocket-home is kept LAST: JUCE 4.1.0 vs gcc-14 may still need compile
# fixes, and this script is `set -e` -- a failure aborts the run, so keeping it
# last means every other package is already built + collected in ./debs first.
# Heads up: while pocket-home fails to build, a CI run of this script also aborts
# before reprepro, so don't push to CI until it builds clean locally.
USERSPACE="chip-exit chip-power chip-hwtest chip-dt-overlays chip-configs chip-desktop-configs pocketchip-configs pocketchip-batt pocketchip-load pocketchip-onboard tic80 PocketCHIP-pocket-home"

USERSPACE_IMAGE_BUILT=

# $1 = deb-src sources file, $2 = Debian source package.
debian_source_version() {
    local ver
    ver=$(docker run --rm -v "$PWD/$1:/etc/apt/sources.list.d/build.sources:ro" debian:trixie \
        sh -c 'apt-get -qq --error-on=any update && apt-get source --print-uris "$1"' sh "$2" \
        | sed -n "s/.* ${2}_\(.*\)\.dsc .*/\1/p")
    [ -n "$ver" ] || { echo "ERROR: cannot resolve Debian $2 source version" >&2; exit 1; }
    echo "$ver"
}

# $1 = owner/repo, $2 = release tag, $3 = dest dir. Fetches the .debs of a
# prebuilt release (tagged with the dcache slot key) and checks them against its
# SHA256SUMS asset; returns non-zero (dest emptied) when there is no such release.
fetch_prebuilt() {
    local api="https://api.github.com/repos/$1/releases/tags/$2" assets name url
    shift
    assets=$(curl -fsSL "$api" 2>/dev/null | jq -r '.assets[] | "\(.name)\t\(.browser_download_url)"') || return 1
    grep -q '^SHA256SUMS'$'\t' <<<"$assets" || return 1
    while IFS=$'\t' read -r name url; do curl -fsSL -o "$2/$name" "$url"; done <<<"$assets"
    if ! (cd "$2" && sha256sum -c --strict SHA256SUMS); then
        rm -f "${2:?}"/*
        return 1
    fi
    rm -f "$2/SHA256SUMS"
}

# $1 = package dir name under packages/ ; $2 = "kernel" | "userspace"
build_pkg() {
    local pkg="$1" kind="$2" sha slot overlay
    [ -d "packages/$pkg" ] || { echo ">> skip $pkg (submodule not present)"; return; }

    sha=$(git -C "packages/$pkg" rev-parse HEAD)

    # Overlay packaging: if this repo carries a debian/ for $pkg under packaging/,
    # the submodule stays PRISTINE upstream and we stage our debian/ into it at
    # build time (below). Lets us bump the upstream submodule at our leisure
    # without maintaining a fork. Fold the overlay's content hash into the cache
    # key so editing our packaging rebuilds even when the submodule sha is the
    # same (the dcache is otherwise keyed on submodule HEAD alone).
    overlay="packaging/$pkg/debian"
    if [ -d "$overlay" ]; then
        sha="${sha}-$(find "$overlay" -type f -exec sha1sum {} + | sort | sha1sum | cut -c1-12)"
    fi
    # Kernel: also key on the Debian `linux` source version that `apt-get source`
    # will fetch through the submodule's own build.sources, so a new Debian or
    # security upload rebuilds and an unchanged one hits the cache.
    if [ "$kind" = kernel ]; then
        sha="${sha}-$(debian_source_version "packages/$pkg/build.sources" linux)"
    fi
    slot="$DCACHE/$pkg/$sha"

    if ls "$slot"/*.deb >/dev/null 2>&1; then
        echo ">> $pkg @ ${sha:0:12}: cache hit -- not rebuilding"
    else
        echo ">> $pkg @ ${sha:0:12}: building"
        rm -rf "${DCACHE:?}/$pkg"         # drop this package's stale sha slot(s)
        mkdir -p "$slot"
        if [ "$kind" = kernel ]; then
            prebuilt_repo=${KERNEL_RELEASES:-anarkiwi/x-chip-linux-deb} prebuilt_tag="kernel-$sha"
        else
            prebuilt_repo=${PREBUILT_RELEASES:-anarkiwi/x-chip-deb-repo} prebuilt_tag="deb-$pkg-$sha"
        fi
        if fetch_prebuilt "$prebuilt_repo" "$prebuilt_tag" "$slot"; then
            echo ">> $pkg @ ${sha:0:12}: using prebuilt release $prebuilt_repo $prebuilt_tag"
        elif [ "$kind" = kernel ]; then
            make -C "packages/$pkg"
            # publish everything except the heavy debug-symbol packages
            for f in "packages/$pkg"/build/*.deb; do
                case "$f" in *dbg*) continue ;; esac
                cp "$f" "$slot/"
            done
        else
            # Locate the Debian source. For an overlay package (packaging/$pkg/
            # debian/ exists) the submodule is pristine upstream: stage our
            # debian/ into the submodule root and build there -- this also avoids
            # find(1) grabbing a vendored submodule's own debian/control. For the
            # rest, find it within the submodule -- some repos nest it below the
            # root (e.g. chip-power/chip-power/debian/). src = the dir containing
            # debian/; out = its parent, where dpkg-buildpackage drops the .debs.
            local control src out
            if [ -d "$overlay" ]; then
                rm -rf "packages/$pkg/debian"
                cp -R "$overlay" "packages/$pkg/debian"
                control="packages/$pkg/debian/control"
            else
                control=$(find "packages/$pkg" -path '*/debian/control' -not -path '*/.git/*' | head -1)
                [ -n "$control" ] || { echo "ERROR: no debian/control under packages/$pkg" >&2; exit 1; }
            fi
            src=$(dirname "$(dirname "$control")")
            out=$(dirname "$src")

            if [ "${USERSPACE_BUILD:-cross}" = emulated ]; then
                image=chip-userspace-armhf platform=linux/arm/v7 dockerfile=Dockerfile.userspace
                build='apt-get build-dep -y ./ && dpkg-buildpackage -b -uc -us'
            else
                image=chip-userspace-cross platform=linux/amd64 dockerfile=Dockerfile.cross
                # shellcheck disable=SC2016 # $(nproc) expands in the container
                build='apt-get build-dep -y -a armhf -P cross,nocheck ./ && DEB_BUILD_OPTIONS="nocheck parallel=$(nproc)" dpkg-buildpackage -aarmhf -Pcross,nocheck -b -uc -us'
            fi
            if [ "$USERSPACE_IMAGE_BUILT" != "$image" ]; then
                docker build --platform "$platform" -t "$image" -f "$dockerfile" .
                USERSPACE_IMAGE_BUILT=$image
            fi
            # -b: build all binaries (arch-dep AND arch:all) -- userspace packages
            # may be Architecture: all (e.g. chip-power), which -B would skip.
            # The EXIT trap hands the source dir + artifacts back to the host
            # user even when the build fails.
            docker run --rm --platform "$platform" \
                -e HOST_UID="$(id -u)" -e HOST_GID="$(id -g)" -e BUILD="$build" \
                -v "$PWD:/work" -w "/work/$src" \
                "$image" bash -euxc '
                    trap '"'"'chown -R "$HOST_UID:$HOST_GID" . ; chown "$HOST_UID:$HOST_GID" ../*.deb ../*.buildinfo ../*.changes 2>/dev/null || true'"'"' EXIT
                    apt-get update
                    eval "$BUILD"
                '
            for f in "$out"/*.deb; do cp "$f" "$slot/"; done
            rm -f "$out"/*.deb "$out"/*.buildinfo "$out"/*.changes "$out"/*.dsc "$out"/*.tar.* 2>/dev/null || true
            # For an overlay package, scrub our injected debian/ + the build tree
            # so the pristine submodule stays clean for `git submodule update`.
            # Single -f keeps nested vendored submodules (they carry a .git).
            if [ -d "$overlay" ]; then git -C "packages/$pkg" clean -fdx >/dev/null 2>&1 || true; fi
        fi
    fi

    cp "$slot"/*.deb "$DEBS/"
}

build_mesa() {
    local src=packaging/mesa version key slot pkg
    version=$(debian_source_version "$src/build.sources" mesa)
    key="$(sha256sum "$src"/* | sha256sum | cut -c1-16)-$version"
    slot="$DCACHE/mesa/$key"
    mkdir -p "$slot" "$DEBS/mesa"
    if [ ! -f "$slot/mesa-libgallium_${version}+chip1_armhf.deb" ]; then
        if ! fetch_prebuilt "${PREBUILT_RELEASES:-anarkiwi/x-chip-deb-repo}" "deb-mesa-$key" "$slot"; then
            docker build --platform linux/amd64 --build-arg "MESA_VERSION=$version" \
                --output "type=local,dest=$slot" "$src"
        fi
    fi
    for pkg in libegl-mesa0 libgbm1 libgl1-mesa-dri libglx-mesa0 mesa-libgallium; do
        cp "$slot/${pkg}_${version}+chip1_armhf.deb" "$DEBS/mesa/"
    done
}

build_vice() {
    local src=packaging/vice key slot deb=pocketchip-vice_3.11-3_armhf.deb
    key=$(sha256sum "$src"/* | sha256sum | cut -c1-16)
    slot="$DCACHE/vice/$key"
    mkdir -p "$slot"
    if [ ! -f "$slot/$deb" ]; then
        if ! fetch_prebuilt "${PREBUILT_RELEASES:-anarkiwi/x-chip-deb-repo}" "deb-vice-$key" "$slot"; then
            docker build --platform linux/amd64 --output "type=local,dest=$slot" "$src"
        fi
    fi
    cp "$slot/$deb" "$DEBS/"
}

case "${1:-}" in
    --mesa-only) build_mesa; exit 0 ;;
    --vice-only) build_vice; exit 0 ;;
esac

build_mesa
build_vice

build_pkg x-chip-linux-deb kernel
# for overrides, also comment out the one above to skip kernel
# USERSPACE="PocketCHIP-pocket-home"
for pkg in $USERSPACE; do
    build_pkg "$pkg" userspace
done

echo ">> collected debs:"; ls -l "$DEBS"
