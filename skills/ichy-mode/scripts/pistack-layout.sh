#!/usr/bin/env bash
# 起動時のレイアウトの後始末。手元の開発環境で、origin を取得せずに、
# .pistack/.gitignore（tmp/）が無ければ作成して1コミットにし、
# 旧 .pistack/{runs,db} の直下の項目を .pistack/tmp/{runs,db} へ移す。
# クラウド環境では fetch-origin.sh が成功時に行う。
#
#   pistack-layout.sh
#
# プロジェクトルートで、引数なしで実行する。
# stdout は空である。stderr に通知や失敗の1行を出す。レイアウトの失敗では起動を止めない（exit 0）。
# Exit: 0 成功 / 1 中止 / 2 引数誤り
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=../../ichy-cleanup/scripts/claim.sh
source "$script_dir/../../ichy-cleanup/scripts/claim.sh"

PISTACK_LAYOUT_PREFIX="pistack-layout"
# shellcheck source=./pistack-layout-lib.sh
source "$script_dir/pistack-layout-lib.sh"

usage() {
  cat <<'END'
Create .pistack/.gitignore and move legacy .pistack/{runs,db} into .pistack/tmp/.

  pistack-layout.sh

Run from the project root. No arguments.
Exit: 0 success / 1 stop / 2 usage
END
}

die() {
  printf '%s: %s\n' "$PISTACK_LAYOUT_PREFIX" "$*" >&2
  exit 1
}

usage_error() {
  printf '%s: usage\n' "$PISTACK_LAYOUT_PREFIX" >&2
  exit 2
}

claims_on_signal() {
  trap '' INT TERM
  exit "$1"
}

if [[ "${ICHY_MODE_SUBAGENT:-}" == "1" ]]; then
  die "refusing nested layout"
fi

if [[ $# -gt 0 ]]; then
  case "$1" in
    -h | --help)
      [[ $# -eq 1 ]] || usage_error
      usage
      exit 0
      ;;
    *)
      usage_error
      ;;
  esac
fi

if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  die "not a git repository"
fi
if [[ "$(git rev-parse --is-inside-work-tree 2>/dev/null || true)" != "true" ]]; then
  die "not a git repository"
fi

pistack_layout_apply
exit 0
