#!/bin/bash
# Creates or removes the deterministic test tree that all interface tests work in.
#
#   scripts/fixtures.sh create          prints the path of a fresh tree
#   scripts/fixtures.sh copy <tree>     prints the path of a second tree with the same contents
#   scripts/fixtures.sh remove <tree>   removes a tree again
#
# The tree lives on its own temporary disk image, so that everything the tests move to the Trash
# ends up in the Trash of that image and never in the Trash of the user.
set -euo pipefail

create() {
    local base volume tree
    base=$(cd "$(mktemp -d "${TMPDIR:-/tmp}/ammonite-fixture.XXXXXX")" && pwd -P)
    volume="$base/volume"
    mkdir "$volume"
    hdiutil create -quiet -size 20g -type SPARSE -fs APFS -volname AmmoniteFixture "$base/image"
    hdiutil attach -quiet -nobrowse -mountpoint "$volume" "$base/image.sparseimage"
    touch "$volume/.metadata_never_index"

    tree="$volume/tree"
    mkdir -p "$tree"/{Alpha,Beta/Inner/Deepest,Gamma,Empty,.hidden-folder} "$tree/Sample.app/Contents"
    cd "$tree"
    printf 'Read me first.\n' > readme.txt
    printf '# Notes\n\n- one\n- two\n' > notes.md
    printf '{"name": "fixture", "count": 3}\n' > data.json
    printf '#!/bin/sh\necho hello\n' > script.sh && chmod +x script.sh
    printf 'hidden\n' > .hidden-file
    printf 'inner\n' > Alpha/inner-1.txt
    printf 'inner\n' > Alpha/inner-2.txt
    printf 'deep\n' > Beta/Inner/Deepest/deep.txt
    printf 'gamma\n' > Gamma/gamma.txt
    printf 'x' > "A very long file name that does not fit into any reasonable column width and has to be truncated in the middle.txt"
    for number in 1 2 10; do printf '%s\n' "$number" > "file $number.txt"; done
    head -c 2500000 /dev/zero > binary.bin
    # A 64 x 64 bitmap in one color, converted to PNG, so that thumbnails have something to show.
    {
        printf 'BM\x36\x30\x00\x00\x00\x00\x00\x00\x36\x00\x00\x00\x28\x00\x00\x00\x40\x00\x00\x00\x40\x00\x00\x00'
        printf '\x01\x00\x18\x00\x00\x00\x00\x00\x00\x30\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00'
        head -c 12288 /dev/zero | tr '\0' '\240'
    } > image.bmp
    sips -s format png image.bmp --out image.png > /dev/null
    ln -s Alpha link-to-alpha
    # All dates are fixed, so that sorting by date is deterministic.
    find . -exec touch -h -t 202601021504.05 {} +
    touch -t 202601031504.05 notes.md
    touch -t 202601011504.05 readme.txt

    mkdir "$volume/large"
    (cd "$volume/large" && seq -f 'file-%05g.txt' 1 50000 | xargs touch)
    echo "$tree"
}

# Much faster than creating another one. The original must not be in use.
copy() {
    local source base
    source=$(dirname "$(dirname "$1")")
    base=$(cd "$(mktemp -d "${TMPDIR:-/tmp}/ammonite-fixture.XXXXXX")" && pwd -P)
    mkdir "$base/volume"
    sync
    cp -c "$source/image.sparseimage" "$base/"
    hdiutil attach -quiet -nobrowse -mountpoint "$base/volume" "$base/image.sparseimage"
    echo "$base/volume/tree"
}

remove() {
    local volume base device
    volume=$(dirname "$1")
    base=$(dirname "$volume")
    [[ $(basename "$base") == ammonite-fixture.* ]] || { echo "Not a fixture: $1" >&2; exit 1; }
    hdiutil detach -quiet -force "$volume"
    # Some tests attach a second image. It can still be attached after its volume was ejected.
    device=$(hdiutil info | awk -v image="$base/second." 'index($0, image) { found = 1 } found && /^\/dev\/disk/ { print $1; exit }')
    [[ -z "$device" ]] || hdiutil detach -quiet -force "$device" || true
    [[ ! -d "$base/second" ]] || rmdir "$base/second"
    rm -f "$base/image.sparseimage" "$base/second.sparseimage"
    rmdir "$volume" "$base"
}

case "${1:-}" in
    create) create ;;
    copy) copy "$2" ;;
    remove) remove "$2" ;;
    *) sed -n '2,9p' "$0"; exit 1 ;;
esac
