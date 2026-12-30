# PocketCHIP VICE

The `main` component provides `pocketchip-vice`, an armhf build of VICE 3.11
for the PocketCHIP's Cortex-A8 with SDL2, FastSID and ALSA. It depends on
Debian's `vice` package for runtime data. Enable Debian trixie's `contrib`
component and supply your own C64 ROMs. The package leaves Debian's `x64`
in place.

```sh
sudo apt-get update
sudo apt-get install pocketchip-vice
pocketchip-x64
```

Run `./build.sh --vice-only` on amd64 with Docker, curl and jq. This clears
`debs/` and collects `debs/pocketchip-vice_3.11-4_armhf.deb`. The build
checks `dcache/vice/<digest>/` and the matching `deb-vice-<digest>` release
before cross-compiling. The digest covers the files in `packaging/vice/`.

Remove `pocketchip-vice` to return to Debian's emulator alone.

## Starting programs

The launcher starts with hardware emulation of drive 8 off and loads
standalone PRGs directly into RAM. The launcher enables hardware emulation
for disk image names, disk attachment options, `-drive8idle` and PRG disk
mode. Explicit VICE arguments follow the defaults and take precedence.

```sh
pocketchip-x64
pocketchip-x64 -autostart standalone.prg
pocketchip-x64 -autostart game.d64
pocketchip-x64 -8 data.d64 -autostart loader.prg
pocketchip-x64 -drive8truedrive -drive8idle 0
```

For a PRG that requires loading through a drive, use
`-autostartprgmode 2`. For an image without a recognized disk suffix
use `-8 filename` or `-drive8truedrive`. When attaching a disk later,
enable true drive emulation for unit 8 in the F12 menu first. Use
`+drive8truedrive` to force hardware emulation off. The launcher does
not edit saved configuration files.

## Runtime

The wrapper keeps settings under `$XDG_CONFIG_HOME/pocketchip/vice` (by
default `~/.config/pocketchip/vice`). Press F12 for the SDL menu. FastSID
trades sound fidelity for CPU time. Pass `-sidenginemodel resid` to use
reSID. The default ALSA device shares the 44.1 kHz mixer with Pocket Home.

When emulation falls a frame behind, the renderer can skip display updates
until it catches up. CPU and SID emulation continue. The maximum interval
between requested updates uses VICE's warp render interval. Set
`POCKETCHIP_VICE_STATS=1` to report speed, emulated frame rate and skipped
updates for each complete 250-frame window. A sync reset starts a new window.
The [on-device benchmark](https://github.com/anarkiwi/pocketrechip/blob/main/tools/vice-bench.sh)
enables these counters.

## Source

The [VICE 3.11 source](https://downloads.sourceforge.net/project/vice-emu/releases/vice-3.11.tar.gz)
is pinned by SHA-256 in the [build recipe](../packaging/vice/Dockerfile).
Version 3.11-4 uses GCC link-time optimization for the Cortex-A8.
The build applies the [timing patch](../packaging/vice/stats.patch) and
SHA-256 pinned Revice patches for [drive dispatch](https://github.com/anarkiwi/revice/pull/27)
and [1541 rotation](https://github.com/anarkiwi/revice/pull/28).
The CPU skips drive dispatch while no drive needs instruction-level timing.
Simple disk images avoid redundant division at the default drive speed.
See the [hardware comparisons](https://github.com/anarkiwi/revice/blob/main/integration/vice/pocketchip-next.md).
No ROMs are installed by this package.
