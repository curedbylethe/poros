#!/bin/zsh
# Run from the repository root with Poros stopped.
set -eu
root=$(mktemp -d /private/tmp/poros.XXXXXXXX)
trap 'rm -rf "$root"' EXIT
export POROS_APP_DIR="$root/My Apps" POROS_BIN_DIR="$root/bin"
export PATH="$POROS_BIN_DIR:$PATH"
app=$POROS_APP_DIR/Poros.app
link=$POROS_BIN_DIR/poros
reject() {
    if "$@"; then print -u2 "Unexpected success: $*"; exit 1; fi
}
mkdir "$POROS_BIN_DIR"
ln -s missing "$link"
reject ./install.sh
[[ $(readlink "$link") == missing ]]
unlink "$link"
touch "$app"
reject ./install.sh
[[ -f $app ]]
unlink "$app"
./install.sh
[[ $(command -v poros) == "$link" && $(poros status) == 'stopped 0' ]]
cmp examples/yazi/poros.yazi/main.lua "$app/Contents/Resources/poros.yazi/main.lua"
reject ./install.sh
unlink "$link"
ln -s unrelated "$link"
reject ./install.sh upgrade
reject ./install.sh uninstall
[[ -d $app && $(readlink "$link") == unrelated ]]
ln -sfn "$app/Contents/MacOS/poros-cli"$'\n' "$link"
reject ./install.sh upgrade
reject ./install.sh uninstall
[[ -d $app && -L $link ]]
ln -sfn "$app/Contents/MacOS/poros-cli" "$link"
./install.sh upgrade
cp "$link" "$root/standalone"
reject "$root/standalone" status
mkdir "$root/moved"
mv "$app" "$root/moved/"
reject "$link" status
export POROS_APP_DIR="$root/moved"
ln -sfn "$POROS_APP_DIR/Poros.app/Contents/MacOS/poros-cli" "$link"
ln -s bin/poros "$root/chain"
[[ $("$root/chain" list) == '[]' ]]
./install.sh uninstall
[[ ! -L $link && ! -e $POROS_APP_DIR/Poros.app ]]

# A second install must not disturb one that is already in progress.
overlap=$(mktemp -d "$root/overlap.XXXXXXXX")
export POROS_APP_DIR="$overlap/apps" POROS_BIN_DIR="$overlap/bin"
app=$POROS_APP_DIR/Poros.app
link=$POROS_BIN_DIR/poros
mkdir -p "$overlap/pause"
cat > "$overlap/pause/ditto" <<EOF
#!/bin/sh
: > "$overlap/ditto_entered"
while [[ ! -e $overlap/release ]]; do sleep 0.05; done
exec /usr/bin/ditto "\$@"
EOF
chmod +x "$overlap/pause/ditto"
PATH="$overlap/pause:$PATH" ./install.sh >"$overlap/first.out" 2>"$overlap/first.err" &
first=$!
for _ in {1..200}; do [[ -e $overlap/ditto_entered ]] && break; sleep 0.05; done
[[ -e $overlap/ditto_entered ]] || { print -u2 'First install never reached the pause'; exit 1; }
reject ./install.sh
: > "$overlap/release"
if ! wait $first; then
    print -u2 "First install failed: $(cat "$overlap/first.err")"
    exit 1
fi
[[ -d $app && $(readlink "$link") == "$app/Contents/MacOS/poros-cli" && -x $link ]]
print 'Installation checks passed'
