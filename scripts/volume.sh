# shellcheck shell=bash
# Sourced by both scripts. Check each ancestor before looking inside it.
# du -x alone still traverses a mount given as a starting argument.
DATA_DEV=$(stat -f %d /System/Volumes/Data)
MOUNTS=$(mount | sed -n 's/^.* on \(\/.*\) ([^)]*)$/\1/p')

on_data() {
  local path=$1
  [[ "$path" == /* && "$path" != *$'\n'* && "$path" != *$'\r'* ]] || return 1
  case "/$path/" in */../*|*/./*) return 1 ;; esac
  case $'\n'"$MOUNTS"$'\n' in *$'\n'"$path"$'\n'*) return 1 ;; esac
  [[ ! -L "$path" && -e "$path" && "$(stat -f %d "$path")" == "$DATA_DEV" ]]
}

safe_path() {
  local root=$1 path=$2 part rest
  [[ "$path" == "$root/"* ]] || return 1
  rest=${path#"$root/"}
  while [[ -n "$rest" ]]; do
    part=${rest%%/*}
    root="$root/$part"
    on_data "$root" || return 1
    [[ "$rest" == */* ]] || break
    rest=${rest#*/}
  done
}
