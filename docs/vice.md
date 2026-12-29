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
`debs/` and collects `debs/pocketchip-vice_3.11-2_armhf.deb`. The build
checks `dcache/vice/<digest>/` and the matching `deb-vice-<digest>` release
before cross-compiling. The digest covers the files in `packaging/vice/`.

Remove `pocketchip-vice` to return to Debian's emulator alone.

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
The [timing patch](../packaging/vice/stats.patch) applies to that release.
No ROMs are installed by this package.
