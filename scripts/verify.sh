#!/usr/bin/env bash
# README / .gitignore / list-findings の機械検証
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

run_links=0
links_only=0
selectors=()
for arg in "$@"; do
  case "$arg" in
    --links) run_links=1 ;;
    --links-only) links_only=1; run_links=1 ;;
    -h | --help)
      echo "usage: $(basename "$0") [--links] [--links-only] [test/<name> | test/<name>/test-*.sh ...]" >&2
      echo "  default: offline checks only" >&2
      echo "  test paths (from the repo root): run only those tests; the other offline checks still run" >&2
      echo "  --links: offline checks + README URL checks" >&2
      echo "  --links-only: README URL checks only" >&2
      echo "  env VERIFY_JOBS: tests run at once (default: CPU count, at most 8; 1 = one by one)" >&2
      echo "  env VERIFY_TEST_TIMEOUT: seconds per test (default: 600)" >&2
      exit 0
      ;;
    test/* | ./test/* | "$ROOT"/test/*)
      arg="${arg#"$ROOT"/}"
      arg="${arg#./}"
      selectors+=("${arg%/}")
      ;;
    *)
      echo "unknown argument: $arg" >&2
      exit 1
      ;;
  esac
done
if [[ "$links_only" -eq 1 && ${#selectors[@]} -gt 0 ]]; then
  echo "--links-only cannot be combined with test paths" >&2
  exit 1
fi

fail() {
  echo "verify: FAIL: $*" >&2
  exit 1
}

ok() {
  echo "verify: OK: $*"
}

# 検証対象の README は日本語版（README.md）と英語版（README.en.md）。英語版は必須。
# 引数の label は表示用（日本語版は "README"、英語版は "README.en"）。
require_readmes() {
  [[ -f "$ROOT/README.md" ]] || fail "README.md not found"
  [[ -f "$ROOT/README.en.md" ]] || fail "README.en.md not found (English README is required)"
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
  done < <(
    for readme in README.md README.en.md; do
      grep -oE 'https://[^ )]+' "$readme" || true
    done | sort -u
  )
}

# run_readme_relative_link_checks <readme-file> <label>
run_readme_relative_link_checks() {
  local readme="$1"
  local label="$2"
  local checked=0
  local target
  while IFS= read -r target; do
    [[ -z "$target" ]] && continue
    case "$target" in
      \#* | http://* | https://* | mailto:* | /* ) continue ;;
    esac
    checked=$((checked + 1))
    [[ -e "$ROOT/$target" ]] || fail "$label relative link not found: $target"
    ok "$label relative link: $target"
  done < <(
    # コードフェンス内の Markdown 例はリンクとして扱わない
    awk '/^[[:space:]]*(```|~~~)/ { fence = !fence; next } !fence' "$readme" |
      grep -oE '\]\([^)]+\)' |
      # ](URL "title") は URL だけにする
      sed -e 's/^](//' -e 's/)$//' -e 's/[[:space:]].*$//' |
      sort -u
  )
  if [[ "$checked" -eq 0 ]]; then
    ok "$label relative links: none"
  else
    ok "$label relative links: $checked checked"
  fi
}

# check_readme_skills <readme-file> <section-heading-regex> <label>
# 直接の入口のスキル名と、README の見出し節内の ### 見出しを突合する
check_readme_skills() {
  local readme="$1"
  local heading_re="$2"
  local label="$3"
  local readme_skills
  readme_skills="$(awk -v re="$heading_re" '
    $0 ~ re { f=1; next }
    /^## / && f { exit }
    f && /^### / { sub(/^### /, ""); print }
  ' "$readme" | sort)"

  if [[ -z "$skill_dirs" ]]; then
    fail "no skills under skills/"
  fi

  diff <(printf '%s\n' "$entry_skills") <(printf '%s\n' "$readme_skills") \
    >/dev/null || fail "entry skills under skills/ and $label skill list differ"

  ok "entry skills match $label skill list"
}

if [[ "$links_only" -eq 1 ]]; then
  require_readmes
  run_link_checks
  echo "verify: all link checks passed"
  exit 0
fi

# root は権限の制限を受けず、読めない・書けないケースのテストが成り立たない。
[[ "$(id -u)" -ne 0 ]] || fail "tests must not run as root (run as a regular user)"

require_readmes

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
for shell_script in "$ROOT"/bin/* "$ROOT"/scripts/*.sh "$ROOT"/skills/*/scripts/*.sh; do
  [[ -f "$shell_script" ]] || continue
  check_shell_script "$shell_script"
done
shopt -u nullglob
ok "bash -n bin, scripts and skills/*/scripts"

if [[ "$run_links" -eq 1 ]]; then
  run_link_checks
else
  ok "README links skipped (use --links or --links-only to check)"
fi

run_readme_relative_link_checks README.md README
run_readme_relative_link_checks README.en.md README.en

# README の一覧に載せるのは直接の入口だけで、内部スキルは載せない。
# 内部スキルは、SKILL.md の description に「not a direct entry point」と書いたスキルである。
is_internal_skill() { # <skill-name>
  local skill_md="$ROOT/skills/$1/SKILL.md"
  [[ -f "$skill_md" ]] || return 1
  grep -qE '^description: .*not a direct entry point' "$skill_md"
}

# 入口のスキルと各 README の見出し節（日本語版「## スキル一覧」、英語版「## Skills」）内の ### 見出しのみ突合
skill_dirs="$(find skills -mindepth 1 -maxdepth 1 -type d | sed 's#.*/##' | sort)"
entry_skills="$(
  while IFS= read -r skill_name; do
    [[ -n "$skill_name" ]] || continue
    is_internal_skill "$skill_name" || printf '%s\n' "$skill_name"
  done <<<"$skill_dirs"
)"
check_readme_skills README.md '^## スキル一覧$' README
check_readme_skills README.en.md '^## Skills$' README.en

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
    if ! grep -qxF "$td" <<<"$skill_dirs"; then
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

[[ ${#repo_test_scripts[@]} -gt 0 ]] || fail "no test/*/test-*.sh found"
for repo_test in "${repo_test_scripts[@]}"; do
  [[ -x "$repo_test" ]] || fail "not executable: $repo_test"
done

# パスの指定があれば、動かすテストだけをそれに絞る。何にも一致しない指定は、
# 0 本のまま成功に見えないように失敗にする。
total_tests=${#repo_test_scripts[@]}
if [[ ${#selectors[@]} -gt 0 ]]; then
  selected=()
  for selector in "${selectors[@]}"; do
    matched=0
    for repo_test in "${repo_test_scripts[@]}"; do
      rel="${repo_test#"$ROOT"/}"
      if [[ "$rel" == "$selector" || "$rel" == "$selector"/* ]]; then
        matched=1
        break
      fi
    done
    [[ "$matched" -eq 1 ]] || fail "no test matches: $selector"
  done
  for repo_test in "${repo_test_scripts[@]}"; do
    rel="${repo_test#"$ROOT"/}"
    for selector in "${selectors[@]}"; do
      if [[ "$rel" == "$selector" || "$rel" == "$selector"/* ]]; then
        selected+=("$repo_test")
        break
      fi
    done
  done
  repo_test_scripts=("${selected[@]}")
fi

# 同時に動かす本数。CPU 数を超えて起動しない。上限 8 は、負荷で待ちの検査を落とさないため。
default_jobs() {
  local n
  n="$(nproc 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || echo 1)"
  [[ "$n" =~ ^[1-9][0-9]*$ ]] || n=1
  [[ "$n" -le 8 ]] || n=8
  printf '%s\n' "$n"
}
jobs_max="${VERIFY_JOBS:-$(default_jobs)}"
[[ "$jobs_max" =~ ^[1-9][0-9]{0,2}$ ]] || fail "VERIFY_JOBS must be an integer from 1 to 999: $jobs_max"
[[ "$jobs_max" -le ${#repo_test_scripts[@]} ]] || jobs_max=${#repo_test_scripts[@]}

test_timeout="${VERIFY_TEST_TIMEOUT:-600}"
[[ "$test_timeout" =~ ^[1-9][0-9]{0,4}$ ]] || fail "VERIFY_TEST_TIMEOUT must be an integer from 1 to 99999: $test_timeout"
command -v python3 >/dev/null 2>&1 || fail "python3 is required"
# テストが実際のプロジェクトの実績を書かないように、記録は既定で止める。記録を確かめるテストは ICHY_RUN_RECORD=1 を指定する。
export ICHY_RUN_RECORD=0

# テスト1本を別プロセスグループで起動し、上限超過と INT/TERM/HUP をそのグループへ届ける。
# 骨格 repo は verify.sh だけをコピーするので、監視は別ファイルにしない。
watchdog="$(cat <<'PY'
import os
import signal
import subprocess
import sys
import time

limit = int(sys.argv[1])
marker = sys.argv[2]
test = sys.argv[3]

pending = []
proc = None


def forward(sig, _frame):
    pending.append(sig)
    if proc is None:
        return
    try:
        os.killpg(proc.pid, sig)
    except OSError:
        pass


for sig in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
    if signal.getsignal(sig) != signal.SIG_IGN:
        signal.signal(sig, forward)

proc = subprocess.Popen([test], preexec_fn=os.setpgrp)
for sig in pending:
    try:
        os.killpg(proc.pid, sig)
    except OSError:
        pass

started = time.monotonic()
timed_out = False
kill_at = None

while proc.poll() is None:
    now = time.monotonic()
    if (not timed_out) and (not pending) and (now - started >= limit):
        timed_out = True
        try:
            marker_file = open(marker, "w")
            marker_file.close()
        except OSError:
            pass
        try:
            os.killpg(proc.pid, signal.SIGTERM)
        except OSError:
            pass
        if kill_at is None:
            kill_at = now + 5.0
    elif pending and kill_at is None:
        kill_at = now + 5.0
    if kill_at is not None and now >= kill_at:
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except OSError:
            pass
    time.sleep(0.1)

rc = proc.wait()
if timed_out:
    try:
        os.killpg(proc.pid, signal.SIGKILL)
    except OSError:
        pass
    sys.exit(124)
if rc < 0:
    sys.exit(128 - rc)
sys.exit(rc)
PY
)"

work="$(mktemp -d)"
worker_pids=()
stop_workers() {
  local pid
  for pid in ${worker_pids[@]+"${worker_pids[@]}"}; do
    kill -TERM "-$pid" 2>/dev/null || true
  done
  wait 2>/dev/null || true
  worker_pids=()
}

# 並列の1本分。未着手のテストを1つずつ取り、失敗が出たら新しいテストを始めない。
# 取り合いは bash の noclobber（O_EXCL）で決める。外部の mkdir の成否には頼らない。
# 競合で負けても、ディレクトリがあれば成功を返す実装（uutils 0.8）がある。
# 出力は log、終了コードは rc に置き、表示は親に任せる（rc は log が揃ってから現れる）。
run_worker() {
  local i=0 repo_test rc
  for repo_test in "${repo_test_scripts[@]}"; do
    i=$((i + 1))
    [[ ! -e "$work/failed" ]] || return 0
    ( set -C; : >"$work/$i.claim" ) 2>/dev/null || continue
    mkdir "$work/$i"
    rc=0
    python3 -c "$watchdog" "$test_timeout" "$work/$i/timeout" "$repo_test" >"$work/$i/log" 2>&1 </dev/null || rc=$?
    [[ "$rc" -eq 0 ]] || : >"$work/failed"
    printf '%s\n' "$rc" >"$work/$i/rc.tmp"
    mv "$work/$i/rc.tmp" "$work/$i/rc"
  done
}

# まだ出していない結果を出し、passed と failed_tests を数え直す。
# 書くのは親だけなので、テストどうしの出力は混ざらない。
# final では、始めたのに終了コードが無いテスト（中断したか、ワーカーが消えた）も出す。
# 件数と名前は shown の印に頼らないので、表示の途中で中断しても失敗の名前は漏れない。
report_results() { # <live|final>
  local i=0 repo_test rel rc
  passed=0
  failed_tests=""
  for repo_test in "${repo_test_scripts[@]}"; do
    i=$((i + 1))
    rel="${repo_test#"$ROOT"/}"
    rc=""
    if [[ -e "$work/$i/rc" ]]; then
      read -r rc <"$work/$i/rc" || true
    elif [[ "$1" != final || ! -d "$work/$i" ]]; then
      continue
    fi
    if [[ ! -e "$work/$i/shown" ]]; then
      cat "$work/$i/log" 2>/dev/null || true
      if [[ -e "$work/$i/timeout" ]]; then
        echo "verify: FAIL: $rel (timed out after ${test_timeout}s)" >&2
      elif [[ "$rc" == "0" ]]; then
        ok "$(basename "$repo_test")"
      else
        echo "verify: FAIL: $rel (${rc:+exit }${rc:-did not finish})" >&2
      fi
      : >"$work/$i/shown"
    fi
    if [[ -e "$work/$i/timeout" ]]; then
      failed_tests="$failed_tests $rel (timed out after ${test_timeout}s)"
    elif [[ "$rc" == "0" ]]; then
      passed=$((passed + 1))
    else
      failed_tests="$failed_tests $rel (${rc:+exit }${rc:-did not finish})"
    fi
  done
}

# 中断。端末が閉じていると表示は失敗しうるので、失敗しても止める処理まで進む。
interrupted() { # <exit status>
  trap '' HUP INT TERM
  set +e
  # 止められて落ちたテストを、失敗として数えないように、止める前に終わっていた分を出す
  : >"$work/failed"
  report_results final
  stop_workers
  echo "verify: FAIL: interrupted:$failed_tests" >&2
  exit "$1"
}
# EXIT でも止める。INT / TERM / HUP 以外で終わるとき（出力先が閉じたなど）にテストを残さない。
trap 'stop_workers; rm -rf "$work"' EXIT
trap 'interrupted 129' HUP
trap 'interrupted 130' INT
trap 'interrupted 143' TERM

# set -m が無いと、& で起動したテストは SIGINT を無視したまま動き、INT の検査が成り立たない。
# ワーカーごとのプロセスグループにもなり、中断のときにテストの子まで止められる。
set -m
n=0
while [[ "$n" -lt "$jobs_max" ]]; do
  run_worker &
  worker_pids+=("$!")
  n=$((n + 1))
done
set +m

workers_running() {
  local pid
  for pid in "${worker_pids[@]}"; do
    ! kill -0 "$pid" 2>/dev/null || return 0
  done
  return 1
}
while workers_running; do
  report_results live
  sleep 0.1 || true
done
for pid in "${worker_pids[@]}"; do
  wait "$pid" || : >"$work/failed"
done
worker_pids=()
report_results final
[[ -z "$failed_tests" ]] || fail "tests failed:$failed_tests"
[[ ! -e "$work/failed" && "$passed" -eq ${#repo_test_scripts[@]} ]] ||
  fail "only $passed of ${#repo_test_scripts[@]} tests finished"

if [[ ${#selectors[@]} -gt 0 ]]; then
  echo "verify: selected tests passed ($passed of $total_tests; the rest were not run)"
else
  echo "verify: all checks passed"
fi
