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

run_readme_relative_link_checks() {
  local checked=0
  local target
  while IFS= read -r target; do
    [[ -z "$target" ]] && continue
    case "$target" in
      \#* | http://* | https://* | mailto:* | /* ) continue ;;
    esac
    checked=$((checked + 1))
    [[ -e "$ROOT/$target" ]] || fail "README relative link not found: $target"
    ok "README relative link: $target"
  done < <(
    # コードフェンス内の Markdown 例はリンクとして扱わない
    awk '/^[[:space:]]*(```|~~~)/ { fence = !fence; next } !fence' README.md |
      grep -oE '\]\([^)]+\)' |
      # ](URL "title") は URL だけにする
      sed -e 's/^](//' -e 's/)$//' -e 's/[[:space:]].*$//' |
      sort -u
  )
  if [[ "$checked" -eq 0 ]]; then
    ok "README relative links: none"
  else
    ok "README relative links: $checked checked"
  fi
}

if [[ "$links_only" -eq 1 ]]; then
  run_link_checks
  echo "verify: all link checks passed"
  exit 0
fi

git check-ignore -q tmp || fail "tmp should be ignored"
if git check-ignore -q tmpfoo 2>/dev/null; then
  fail "tmpfoo must not be ignored (root-only /tmp)"
fi
if git check-ignore -q .pistack 2>/dev/null; then
  fail ".pistack must not be ignored"
fi
ok "git check-ignore tmp / tmpfoo / .pistack"

# bash -n は実行環境の bash での構文エラーのみ検出（バージョン固有機能は下の grep）
check_shell_script() {
  local shell_script="$1"
  bash -n "$shell_script" || fail "bash -n: $shell_script"
  if grep -qE '\$\{[^}]+\,\,|\$\{[^}]+\^\^' "$shell_script"; then
    fail "bash 4+ parameter expansion in $shell_script"
  fi
}
shopt -s nullglob
for shell_script in "$ROOT"/scripts/*.sh "$ROOT"/skills/*/scripts/*.sh; do
  check_shell_script "$shell_script"
done
shopt -u nullglob
ok "bash -n scripts and skills/*/scripts"

if [[ "$run_links" -eq 1 ]]; then
  run_link_checks
else
  ok "README links skipped (use --links or --links-only to check)"
fi

run_readme_relative_link_checks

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

# test/<name>/ の name は skills/* と一致するか、予約名 tooling のみ。symlink は深さ無制限で禁止
test_dirs="$(
  { find test -mindepth 1 -maxdepth 1 -type d 2>/dev/null || true; } | sed 's#.*/##' | sort
)"
while IFS= read -r tlink; do
  [[ -z "$tlink" ]] && continue
  rel="${tlink#"$ROOT"/}"
  if [[ "$rel" == "test" ]]; then
    fail "test/ must not be a symlink"
  fi
  fail "test/ must not contain symlinks: $rel"
done < <(find "$ROOT/test" -type l 2>/dev/null | sort || true)
ok "test/ has no symlinks"
if [[ -n "$test_dirs" ]]; then
  while IFS= read -r td; do
    [[ -z "$td" ]] && continue
    if [[ "$td" == "tooling" ]]; then
      continue
    fi
    if ! printf '%s\n' "$skill_dirs" | grep -qxF "$td"; then
      fail "test/$td has no matching skills/$td (use test/tooling/ for repo-only tests)"
    fi
  done <<<"$test_dirs"
fi
ok "test/ dir names match skills/ or tooling"

while IFS= read -r shfile; do
  [[ -z "$shfile" ]] && continue
  rel="${shfile#"$ROOT"/}"
  if [[ ! "$rel" =~ ^test/[^/]+/test-[^/]+\.sh$ ]]; then
    fail "unexpected shell script: $rel (only test/<name>/test-*.sh at one level)"
  fi
done < <(find "$ROOT/test" -type f -name '*.sh' 2>/dev/null | sort || true)
ok "test/ has no stray .sh scripts"

repo_test_scripts=()
while IFS= read -r repo_test; do
  [[ -z "$repo_test" ]] && continue
  repo_test_scripts+=("$repo_test")
done < <(find "$ROOT/test" -mindepth 2 -maxdepth 2 -type f -name 'test-*.sh' 2>/dev/null | sort || true)

if [[ ${#repo_test_scripts[@]} -gt 0 ]]; then
  for repo_test in "${repo_test_scripts[@]}"; do
    check_shell_script "$repo_test"
  done
fi
ok "bash -n test/*/test-*.sh"

repo_tests=0
if [[ ${#repo_test_scripts[@]} -gt 0 ]]; then
  for repo_test in "${repo_test_scripts[@]}"; do
    [[ -x "$repo_test" ]] || fail "not executable: $repo_test"
    "$repo_test"
    ok "$(basename "$repo_test")"
    repo_tests=1
  done
fi
[[ "$repo_tests" -eq 1 ]] || fail "no test/*/test-*.sh found"

echo "verify: all checks passed"
