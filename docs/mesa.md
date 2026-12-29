# PocketCHIP Mesa

The optional `mesa` component provides armhf EGL, GBM, GLX, DRI and Gallium
from Debian trixie Mesa. It supports Lima with KMSRO and softpipe software
rendering. It excludes LLVM, Vulkan and video acceleration drivers.

Build on amd64 with Docker, curl and jq. Use `./build.sh --mesa-only` in
a dedicated checkout. It resets `debs/` and writes five packages to
`debs/mesa/`. The cache and prebuilt release key include the Debian source
version and packaging digest. The weekly publisher resolves Debian's current
source and builds on cache and release misses. Bump the local package revision
in the changelog generator and collector when changing the build for the same
Debian source version.

Use `trixie main mesa` with the same signing key as the main repository.
Keep all five packages at a matching version. Normal APT ordering allows
a newer Debian revision to take precedence. Review removals before installing,
especially on systems with VA or Vulkan packages. Restart the desktop after
the update. Check Xorg for Mali400 glamor and verify that `glxinfo -B` reports
accelerated Mali400. With `LIBGL_ALWAYS_SOFTWARE=true` it should report softpipe.

To roll back, remove the component, refresh indexes and install all five
Debian versions together with explicit versions and `--allow-downgrades`.
Restore previously installed video packages and restart the desktop.
