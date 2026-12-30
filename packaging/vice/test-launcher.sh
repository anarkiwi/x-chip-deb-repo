#!/bin/sh
set -eu
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export XDG_CONFIG_HOME="$tmp/config home"
mkdir -p "$tmp/bin" "$tmp/lib/pocketchip-vice"
cp "$(dirname "$0")/pocketchip-x64" "$tmp/bin/"
cat > "$tmp/lib/pocketchip-vice/x64" <<'STUB'
#!/bin/sh
set -eu
test -d "$XDG_CONFIG_HOME"
printf '%s\n' "$XDG_CONFIG_HOME" "$@"
STUB
chmod +x "$tmp/lib/pocketchip-vice/x64"

count=0
check() {
    drive=$1
    shift
    count=$((count + 1))
    printf '[%d] %s %s\n' "$count" "$drive" "$*"
    "$tmp/bin/pocketchip-x64" "$@" > "$tmp/actual"
    printf '%s\n' "$XDG_CONFIG_HOME/pocketchip" \
        +VICIIdsize -VICIIfilter 0 -VICIIfull +VICIIvsync \
        -sidenginemodel fast -sound -sounddev alsa \
        -soundarg default -soundrate 44100 -soundoutput 1 \
        "$drive" -autostartprgmode 1 "$@" > "$tmp/expected"
    diff -u "$tmp/expected" "$tmp/actual"
}

check +drive8truedrive
check +drive8truedrive -pal -autostart 'demo folder/Game.PrG'
check +drive8truedrive -autostartprgmode 0 'demo.d64.backup'
check +drive8truedrive -drive8truedrive -autostartprgmode 1 file.prg
check -drive8truedrive -drive8idle 3
check +drive8truedrive -autostartprgmode 2 -autostartprgmode 1 program.prg
check +drive8truedrive -cartcrt cartridge.crt
check +drive8truedrive -snapshot game.vsf
check -drive8truedrive -autostart "Disk 1.D64.ZIP:demo"
check -drive8truedrive -autostartprgmode 2 file.prg
check -drive8truedrive +drive8truedrive 'my disk.D64:GAME'
check -drive8truedrive -autoload 'my disk.d81.Gz:4'
check -drive8truedrive -autostart file.prg -8 'data disk'
check -drive8truedrive -8 'data disk' file.prg
for unit in 8 9 10 11; do
    check -drive8truedrive "-$unit" disk
    check -drive8truedrive "-${unit}d1" disk
done
for ext in D64 d67 D71 d80 D81 d82 D90 d1M D2m d4m DhD G64 g71 P64 x64; do
    check -drive8truedrive "my disk.$ext"
done
