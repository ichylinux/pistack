#!/usr/bin/env bash
# Sync ichy-setup models.conf between the Cursor Cloud user store and ~/.config.
#
#   cloud-models-conf.sh pull   # user store -> runtime (~/.config/pistack/models.conf)
#   cloud-models-conf.sh push   # runtime -> user store (after ichy-models.sh set/unset)
#   cloud-models-conf.sh paths  # print store= and runtime= (for docs and debugging)
#   cloud-models-conf.sh active # exit 0 when the user store directory is available
#
# Environment:
#   ICHY_CLOUD_MODELS_STORE  default: /cursor/stores/user/pistack/models.conf
#
# Cursor Cloud Agent environments run `pull` from the environment `start` script on
# every boot. ichy-models.sh runs pull before reads/writes and push after writes.
set -euo pipefail

STORE="${ICHY_CLOUD_MODELS_STORE:-/cursor/stores/user/pistack/models.conf}"
RUNTIME="${ICHY_SETUP_CONFIG:-${ICHY_SETUP_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/pistack}/models.conf}"

usage() {
  sed -n '2,14p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//' >&2
}

die() {
  printf 'cloud-models-conf: %s\n' "$*" >&2
  exit 2
}

store_dir() {
  dirname "$STORE"
}

store_available() {
  local d
  d="$(store_dir)"
  [[ -d "$d" && -w "$d" ]]
}

# Copies next to the destination and renames, so a reader never sees a partial
# file. A failure leaves the destination as it was.
TMP_COPY=""
trap '[[ -z "$TMP_COPY" ]] || rm -f -- "$TMP_COPY"' EXIT
copy_file() { # <source> <destination>
  # mv would put the file into a directory.
  if [[ -e "$2" && ! -f "$2" ]]; then
    die "not a regular file: $2"
  fi
  TMP_COPY="$(mktemp "$(dirname "$2")/.models.conf.XXXXXX")" || die "cannot write next to $2"
  cp -- "$1" "$TMP_COPY" || die "cannot copy $1"
  mv -f -- "$TMP_COPY" "$2" || die "cannot replace $2"
  TMP_COPY=""
}

cmd_paths() {
  printf 'store=%s\n' "$STORE"
  printf 'runtime=%s\n' "$RUNTIME"
}

cmd_active() {
  if store_available; then
    exit 0
  fi
  exit 1
}

cmd_pull() {
  local rdir
  if [[ ! -f "$STORE" ]]; then
    printf 'cloud-models-conf: pull skipped (no store file: %s)\n' "$STORE" >&2
    exit 0
  fi
  rdir="$(dirname "$RUNTIME")"
  mkdir -p -- "$rdir"
  copy_file "$STORE" "$RUNTIME"
  printf 'cloud-models-conf: pull %s -> %s\n' "$STORE" "$RUNTIME" >&2
}

cmd_push() {
  if ! store_available; then
    printf 'cloud-models-conf: push skipped (store dir missing or not writable: %s)\n' "$(store_dir)" >&2
    exit 0
  fi
  if [[ ! -f "$RUNTIME" ]]; then
    printf 'cloud-models-conf: push skipped (no runtime file: %s)\n' "$RUNTIME" >&2
    exit 0
  fi
  mkdir -p -- "$(store_dir)"
  copy_file "$RUNTIME" "$STORE"
  printf 'cloud-models-conf: push %s -> %s\n' "$RUNTIME" "$STORE"
}

main() {
  local cmd="${1:-}"
  case "$cmd" in
    pull) cmd_pull ;;
    push) cmd_push ;;
    paths) cmd_paths ;;
    active) cmd_active ;;
    -h | --help)
      usage
      exit 0
      ;;
    "")
      usage
      exit 2
      ;;
    *)
      die "unknown command: $cmd (expected: pull, push, paths, active)"
      ;;
  esac
}

main "$@"