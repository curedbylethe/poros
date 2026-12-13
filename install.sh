#!/bin/zsh
set -eu
fail() { print -u2 -- "$*"; exit 1; }

action=${1:-install}
case "$action" in
    install|upgrade|uninstall) ;;
    *) fail "Usage: ./install.sh [install|upgrade|uninstall]" ;;
esac
(( $# <= 1 && EUID != 0 )) || fail "Run as your own user with at most one argument."
apps=${POROS_APP_DIR:-$HOME/Applications}
bin=${POROS_BIN_DIR:-$HOME/.local/bin}
[[ $apps == /* && $bin == /* ]] || fail "Use absolute destination directories."
if [[ $action == install ]]; then mkdir -p "$apps" "$bin"; fi
for dir in "$apps" "$bin"; do
    [[ -d $dir && -O $dir && -w $dir ]] || fail "Expected a writable directory you own: $dir"
done
# mkdir is the atomic lock; a killed run leaves it behind for manual removal.
lock=$apps/.poros.lock
mkdir "$lock" 2>/dev/null ||
    fail "Another install is running. Remove $lock if no install is active."
trap 'rmdir "$lock"' EXIT
app=$apps/Poros.app
link=$bin/poros
cli=Contents/MacOS/poros-cli
check_pair() {
    [[ -d $1 && ! -L $1 && -O $1 && -x $1/$cli && ! -L $1/$cli &&
       -x $1/Contents/MacOS/Poros && ! -L $1/Contents/MacOS/Poros &&
       $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$1/Contents/Info.plist") == local.poros &&
       $(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$1/Contents/Info.plist") == Poros ]] ||
        fail "Expected a matched Poros.app at $1"
    codesign --verify --deep --strict "$1"
}

if [[ $action == install ]]; then
    [[ ! -e $app && ! -L $app && ! -e $link && ! -L $link ]] ||
        fail "Destination occupied. Inspect $app and $link. Use upgrade only for an existing pair."
else
    # Preserve trailing newlines in symlink targets during command substitution.
    [[ -L $link && $(readlink -n "$link" && printf .) == "$app/$cli." ]] || fail "Unexpected link: $link"
    check_pair "$app"
fi
if pgrep -u "$EUID" -x 'Poros|PorosGUI' >/dev/null; then
    fail "Quit Poros first. Quitting discards the in-memory shelf."
else
    [[ $? == 1 ]] || fail "Cannot check for running Poros."
fi

if [[ $action == uninstall ]]; then
    unlink "$link"
    rm -rf "$app"
    exit
fi
source_app=${0:A:h}/build/Poros.app
check_pair "$source_app"
[[ ${app:A} != ${source_app:A} ]] || fail "Choose a destination outside the build output."
stage=$(mktemp -d "$apps/.poros.XXXXXXXX")
trap 'rmdir "$lock"; if [[ -d $stage/old.app ]]; then print -u2 "Previous installation saved at $stage/old.app"; else rm -rf "$stage"; fi' EXIT
ditto "$source_app" "$stage/Poros.app"
check_pair "$stage/Poros.app"
if [[ $action == upgrade ]]; then mv "$app" "$stage/old.app"; fi
mv "$stage/Poros.app" "$app"
if [[ $action == install ]]; then
    ln -s "$app/$cli" "$link" || { mv "$app" "$stage/Poros.app"; exit 1; }
else
    rm -rf "$stage/old.app"
fi
print -r -- "Installed $app and $link"
