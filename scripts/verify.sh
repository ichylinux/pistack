#!/usr/bin/env bash
# README / .gitignore / list-findings の機械検証
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

run_links=0
links_only=0
for arg in "$@"; do
  case "$arg" in
    --links) run_links=1 ;;
    --links-only) links_only=1; run_links=1 ;;
    -h | --help)
      echo "usage: $(basename "$0") [--links] [--links-only]" >&2
      echo "  default: offline checks only" >&2
      echo "  --links: offline checks + README URL checks" >&2
      echo "  --links-only: README URL checks only" >&2
      exit 0
      ;;
    *)
      echo "unknown argument: $arg" >&2
      exit 1
      ;;
  esac
done

fail() {
  echo "verify: FAIL: $*" >&2
  exit 1
}

ok() {
  echo "verify: OK: $*"
}

run_link_checks() {
  if ! command -v curl >/dev/null 2>&1; then
    fail "curl required for link checks"
  fi
  while IFS= read -r url; do
    code="$(curl -sSI -o /dev/null -w '%{http_code}' -L --max-time 30 "$url" || echo "000")"
    case "$code" in
      2*) ok "link $code $url" ;;
      *) fail "link $code $url" ;;
    esac
  done < <(grep -oE 'https://[^ )]+' README.md | sort -u)
}

if [[ "$links_only" -eq 1 ]]; then
  run_link_checks
  echo "verify: all link checks passed"
  exit 0
fi

# .gitignore: ルートの tmp のみ ignore
git check-ignore -q tmp || fail "tmp should be ignored"
if git check-ignore -q tmpfoo 2>/dev/null; then
  fail "tmpfoo must not be ignored (root-only /tmp)"
fi
ok "git check-ignore tmp / tmpfoo"

# bash -n は実行環境の bash での構文エラーのみ検出（バージョン固有機能は下の grep）
shopt -s nullglob
for shell_script in "$ROOT"/scripts/*.sh "$ROOT"/skills/*/scripts/*.sh; do
  bash -n "$shell_script" || fail "bash -n: $shell_script"
  if grep -qE '\$\{[^}]+\,\,|\$\{[^}]+\^\^' "$shell_script"; then
    fail "bash 4+ parameter expansion in $shell_script"
  fi
done
shopt -u nullglob
ok "bash -n scripts and skills/*/scripts"

if [[ "$run_links" -eq 1 ]]; then
  run_link_checks
else
  ok "README links skipped (use --links or --links-only to check)"
fi

# skills/*/ と README「## スキル一覧」内の ### 見出しのみ突合
skill_dirs="$(find skills -mindepth 1 -maxdepth 1 -type d | sed 's#.*/##' | sort)"
readme_skills="$(awk '
  /^## スキル一覧$/ { f=1; next }
  /^## / && f { exit }
  f && /^### / { sub(/^### /, ""); print }
' README.md | sort)"

if [[ -z "$skill_dirs" ]]; then
  fail "no skills under skills/"
fi

diff <(printf '%s\n' "$skill_dirs") <(printf '%s\n' "$readme_skills") \
  >/dev/null || fail "skills/ dirs and README skill list differ"

ok "skills/ matches README skill list"

skill_tests=0
shopt -s nullglob
for skill_test in "$ROOT"/skills/*/scripts/test-*.sh; do
  [[ -x "$skill_test" ]] || fail "not executable: $skill_test"
  "$skill_test"
  ok "$(basename "$skill_test")"
  skill_tests=1
done
shopt -u nullglob
[[ "$skill_tests" -eq 1 ]] || fail "no skills/*/scripts/test-*.sh found"

echo "verify: all checks passed"