#!/usr/bin/env bash
# Updates this portable folder to the latest build. Your data folder is not touched.
set -Eeuo pipefail
shopt -s nullglob dotglob

page=https://hattdroid.github.io/Freetube-portable-touch/
releases=https://github.com/HattDroid/Freetube-portable-touch/releases/download/
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
last=$here/last-update.txt
work=
replacing=false

# The update button in FreeTube sets this
restart=${FREETUBE_RESTART:-}
unset FREETUBE_RESTART

# There is no terminal to show messages in when the button was used
notify() {
  if [ -n "$restart" ] && command -v notify-send > /dev/null; then notify-send -a FreeTube 'FreeTube update' "$1" || true; fi
}

fail() {
  echo "$1" >&2
  notify "$1"
  exit 1
}

is_running() {
  local process
  for process in /proc/[0-9]*/exe; do
    if [ "$(readlink "$process" 2> /dev/null)" = "$here/freetube" ]; then return 0; fi
  done
  return 1
}

finish() {
  local code=$? item name
  trap - EXIT
  set +e
  if [ "$code" -ne 0 ]; then
    if $replacing; then
      # Put the old files back
      while IFS= read -r name; do rm -rf "${here:?}/${name:?}"; done < "$work/added"
      for item in "$work"/old/*; do
        mv "$item" "$here/" || { echo "Some old files could not be put back. They are in $work/old" >&2; exit "$code"; }
      done
    fi
    echo 'THE UPDATE DID NOT FINISH. Your current version and your data were not changed.' >&2
  fi
  if [ -n "$work" ]; then rm -rf "$work"; fi
  if [ -n "$restart" ] && ! is_running; then
    cd "$here" && setsid ./freetube > /dev/null 2>&1 < /dev/null &
  fi
  exit "$code"
}

main() {
  local arch html url folder item name
  trap finish EXIT
  trap 'exit 130' INT TERM HUP

  [ "$(uname -s)" = Linux ] || fail 'This file is for Linux. Use update-freetube.bat on Windows.'
  [ -x "$here/freetube" ] || fail 'freetube is not in this folder. Put this file next to it and run it again.'
  for name in curl unzip; do command -v "$name" > /dev/null || fail "Please install $name first."; done
  case $(uname -m) in
    x86_64) arch=x64 ;;
    aarch64 | arm64) arch=arm64 ;;
    *) fail "There are no builds for $(uname -m)." ;;
  esac

  echo "[1/3] Looking for the latest build for Linux $arch..."
  html=$(curl -fsSL --retry 2 "$page") || fail 'The download page could not be opened. Check your internet connection.'
  url=$(sed -n "s|.*href=\"\($releases[^\"]*\)\" data-file=\"linux-$arch-portable-touch\.zip\".*|\1|p" <<< "$html")
  url=${url%%$'\n'*}
  [ -n "$url" ] || fail "No Linux $arch build was found on $page"
  echo "      ${url##*/}"

  if [ -f "$last" ] && [ "$(< "$last")" = "$url" ]; then
    echo 'You already have the latest build.'
    return
  fi
  if [ -n "$restart" ]; then
    for ((i = 0; i < 60; i++)); do is_running || break; sleep 0.5; done
  fi
  if is_running; then fail 'FreeTube is still running. Close it, then run this file again.'; fi

  echo '[2/3] Downloading...'
  notify 'Downloading the latest build. FreeTube starts again when it is done.'
  work=$(mktemp -d "$here/update.partial-XXXXXX")
  mkdir "$work/new" "$work/old"
  : > "$work/added"
  curl -fL --retry 2 --progress-bar -o "$work/new.zip" "$url" || fail 'The download failed.'
  unzip -q "$work/new.zip" -d "$work/new" || fail 'The downloaded file could not be extracted.'
  folder=$(find "$work/new" -maxdepth 2 -type f -name freetube -printf '%h\n')
  [ -d "$folder" ] || fail 'The downloaded file does not contain FreeTube.'
  chmod +x "$folder/freetube"

  # Move the old files away instead of overwriting them, so that they can be put back if something fails
  echo '[3/3] Replacing the old files...'
  if is_running; then fail 'FreeTube was started during the update. Close it, then run this file again.'; fi
  replacing=true
  for item in "$folder"/*; do
    name=${item##*/}
    case $name in data | portable.txt | last-update.txt) continue ;; esac
    if [ -e "$here/$name" ]; then mv "$here/$name" "$work/old/"; fi
    echo "$name" >> "$work/added"
    mv "$item" "$here/"
  done
  echo "$url" > "$last"
  replacing=false

  echo 'DONE. FreeTube is up to date, and your data was not touched.'
}

main "$@"
exit
