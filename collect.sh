#!/usr/bin/env bash
# Renames the build files to freetube-VERSION-SYSTEM-portable-touch.TYPE and turns on portable mode in the archives.
# update-page.py finds the files by the part after the version.
# Usage: collect.sh RUNTIME VERSION BUILD_FOLDER OUTPUT_FOLDER RELEASE_URL
set -Eeuo pipefail
# The names start with FreeTube on Windows and freetube on Linux
shopt -s nullglob nocaseglob

log=$(mktemp)

# Shows the reason in the summary of the workflow run
report() {
  local details
  details=$( (tail -n 15 "$log"; ls "$build") 2>&1 | tr -d '\r' | sed 's/%/%25/g' | awk '{ printf "%s%%0A", $0 }')
  echo "::error title=collect.sh line $1::$2%0A$details"
}
trap 'report "$LINENO" "$BASH_COMMAND"' ERR

runtime=$1
version=$2
build=$3
out=$4
release_url=$5
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$out"
out=$(cd "$out" && pwd)

# take PATTERN NAME: there has to be exactly one match
take() {
  # no word splitting, as some names contain spaces
  local IFS= matches
  matches=("$build"/$1)
  if [ "${#matches[@]}" -ne 1 ]; then
    report "${BASH_LINENO[0]}" "Expected one file for $1, found ${#matches[@]}"
    exit 1
  fi
  mv "${matches[0]}" "$out/$2"
}

# make_portable ARCHIVE EXECUTABLE [FILES...]: adds portable.txt, last-update.txt and FILES next to the executable
make_portable() {
  local archive="$out/$1" executable=$2 path folder temp
  shift 2
  path=$(7z l -ba -slt "$archive" | tr -d '\r' | tr '\\' '/' | sed -n 's/^Path = //p' | grep -xE "([^/]+/)?$executable")
  folder=$(dirname "$path")
  temp=$(mktemp -d)
  mkdir -p "$temp/$folder"
  touch "$temp/$folder/portable.txt"
  # The updater compares this with the link on the website, which is always the one of the zip
  echo "$release_url/$(basename "${archive%.*}").zip" > "$temp/$folder/last-update.txt"
  for file in "$@"; do cp "$file" "$temp/$folder/"; done
  (cd "$temp" && 7z a "$archive" ./* > "$log" 2>&1)
  7z l -ba -slt "$archive" | tr -d '\r' | tr '\\' '/' | sed -n 's/^Path = //p' | sed 's|^\./||' > "$temp/list"
  grep -qxF "${path%"$executable"}portable.txt" "$temp/list"
  echo "portable: $archive"
}

case $runtime in
  windows-x64) suffix= ;;
  windows-arm64) suffix=-arm64 ;;
  linux-x64) suffix= deb=amd64 rpm=x86_64 ;;
  linux-arm64) suffix=-arm64 deb=arm64 rpm=aarch64 ;;
  macos) ;;
  *) echo "Unknown runtime: $runtime" >&2; exit 1 ;;
esac

system=${runtime/windows/win}
name=freetube-$version-${system/macos/mac}

case $runtime in
  windows-*)
    take "freetube Setup *.exe" "$name-setup-portable-touch.exe"
    take "freetube [0-9]*.exe" "$name-portable-touch.exe"
    for type in zip 7z; do
      take "freetube-*[0-9]$suffix-win.$type" "$name-portable-touch.$type"
      make_portable "$name-portable-touch.$type" FreeTube.exe "$here/import-from-freetube.bat" "$here/update-freetube.bat"
    done
    ;;
  linux-*)
    take "FreeTube-*[0-9]$suffix.AppImage" "$name-portable-touch.AppImage"
    take "freetube_*_$deb.deb" "$name-portable-touch.deb"
    take "freetube-*.$rpm.rpm" "$name-portable-touch.rpm"
    if [ "$runtime" = linux-x64 ]; then
      take "freetube-*.pacman" "$name-portable-touch.pacman"
    fi
    for type in zip 7z; do
      take "freetube-*[0-9]$suffix.$type" "$name-portable-touch.$type"
      make_portable "$name-portable-touch.$type" freetube "$here/update-freetube.sh"
    done
    ;;
  macos)
    # No portable.txt here: macOS runs downloaded apps from a read-only location until they are moved
    for type in dmg zip; do
      mac=-mac
      [ $type = zip ] || mac=
      # ARM64 has to be first, as the pattern for x64 matches both
      take "freetube-*[0-9]-arm64$mac.$type" "$name-arm64-portable-touch.$type"
      take "freetube-*[0-9]$mac.$type" "$name-x64-portable-touch.$type"
    done
    ;;
esac

ls -l "$out"
