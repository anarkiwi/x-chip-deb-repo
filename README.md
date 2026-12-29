# x-chip-deb-repo

Signed Debian trixie armhf packages for CHIP and PocketCHIP.

```sh
curl -fsSL https://anarkiwi.github.io/x-chip-deb-repo/trixie/public.key \
  | sudo tee /usr/share/keyrings/chip.asc >/dev/null
echo 'deb [signed-by=/usr/share/keyrings/chip.asc] https://anarkiwi.github.io/x-chip-deb-repo/trixie trixie main' \
  | sudo tee /etc/apt/sources.list.d/chip.list
```

PocketCHIP owners can opt into [Mesa for Lima](docs/mesa.md) by adding
`mesa` after `main`. Other devices should use only `main`.

Run `git submodule update --init --recursive` and `./build.sh` to build all
packages with Docker. Use `./build.sh --mesa-only` for the graphics stack or
`./build.sh --vice-only` for [PocketCHIP VICE](docs/vice.md).
