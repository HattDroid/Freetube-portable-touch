#!/usr/bin/env bash
# Signs the macOS apps on Linux and packs them as zip and dmg, with the names that electron-builder uses on a Mac.
# Needs rcodesign, mkfs.hfsplus, and hfsplus and dmg from libdmg-hfsplus.
# Usage: pack-macos.sh VERSION BUILD_FOLDER ENTITLEMENTS
set -Eeuo pipefail
trap 'echo "::error title=pack-macos.sh line $LINENO::$BASH_COMMAND"' ERR

version=$1
build=$(cd "$2" && pwd)
entitlements=$(realpath "$3")

# Every program needs the entitlements, or it crashes at the start. Libraries don't have any
sign() {
  local app=$1 file path args=()
  while IFS= read -r -d '' file; do
    path=${file#"$app/"}
    case $path in
      # Has no path in front of its settings
      Contents/MacOS/*) continue ;;
      # Nested apps are addressed by their folder
      *.app/Contents/MacOS/*) path=${path%/Contents/MacOS/*} ;;
    esac
    args+=(--entitlements-xml-file "$path:$entitlements" --code-signature-flags "$path:runtime")
  done < <(programs "$app")
  rcodesign sign --entitlements-xml-file "$entitlements" --code-signature-flags runtime "${args[@]}" "$app"
}

# Lists the executable files, which are type 2 in the header of the file
programs() {
  find "$1" -type f -print0 | while IFS= read -r -d '' file; do
    if [ "$(od -An -tx1 -N4 "$file" | tr -d ' ')" = cffaedfe ] &&
      [ "$(od -An -tu4 -j12 -N4 "$file" | tr -d ' ')" = 2 ]; then
      printf '%s\0' "$file"
    fi
  done
}

# Fails if a program is missing its signature or entitlements
check() {
  local file info
  while IFS= read -r -d '' file; do
    info=$(rcodesign print-signature-info "$file")
    if ! grep -q 'ADHOC | RUNTIME' <<< "$info" || ! grep -q 'disable-library-validation' <<< "$info"; then
      echo "Not signed correctly: $file" >&2
      return 1
    fi
  done < <(programs "$1")
}

make_dmg() {
  local app=$1 dmg=$2 image folder size
  image=$(mktemp)
  folder=$(mktemp -d)
  cp -a "$app" "$folder/"
  ln -s /Applications "$folder/Applications"
  size=$(du -sm --apparent-size "$folder" | cut -f1)
  truncate -s "$((size + size / 10 + 40))M" "$image"
  mkfs.hfsplus -v "FreeTube $version" "$image"
  # Keeps the links as links, and the permissions as they are
  hfsplus --symlinks clone_link --special-modes no "$image" addall "$folder" > /dev/null
  dmg build "$image" "$dmg" > /dev/null
  rm -r "$image" "$folder"
}

for arch in x64 arm64; do
  suffix=
  [ $arch = x64 ] || suffix=-arm64
  app=$build/mac$suffix/FreeTube.app
  sign "$app"
  check "$app"
  (cd "$(dirname "$app")" && zip -qry "$build/freetube-$version$suffix-mac.zip" FreeTube.app)
  [ -n "${SKIP_DMG-}" ] || make_dmg "$app" "$build/freetube-$version$suffix.dmg"
done
