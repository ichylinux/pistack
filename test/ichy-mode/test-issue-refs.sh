#!/usr/bin/env bash
# 依頼で指定した Issue の番号が、確認、記録、読み出しを経てコミットの件名の末尾に付くこと。
# gh は PATH に置いた偽物だけを使い、ネットワークに出ない。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
IR="$ROOT/skills/ichy-mode/scripts/issue-refs.sh"
SC="$ROOT/skills/ichy-mode/scripts/session-commit.sh"
ASK_DIR_SCRIPTS="$ROOT/skills/ichy-ask/scripts"
unset ASK_DIR ICHY_GH_TIMEOUT
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-issue-refs: FAIL: $*" >&2
  exit 1
}

OUT=""
CODE=0
run() { # <command...> : stdout は OUT、stderr は $tmpd/err、終了コードは CODE
  CODE=0
  OUT="$("$@" 2>"$tmpd/err")" || CODE=$?
}

expect() { # <label> <exit code> <stdout>
  [[ "$CODE" -eq "$2" ]] || fail "$1: exit $CODE, want $2 ($(cat "$tmpd/err"))"
  [[ "$OUT" == "$3" ]] || fail "$1: stdout [$OUT], want [$3]"
}

# --- subject ---
subject() { run bash "$IR" subject "$@"; }
subject --subject 'feat(x): 件名' 65
expect "one number" 0 'feat(x): 件名 (refs #65)'
subject --subject 'feat(x): 件名' '#65' 66 65
expect "several numbers, one repeated" 0 'feat(x): 件名 (refs #65, #66)'
subject --subject 'feat(x): 件名 (refs #65)' 65
expect "already there" 0 'feat(x): 件名 (refs #65)'
subject --subject 'feat(x): 件名'
expect "no number" 0 'feat(x): 件名'
subject --subject $'fix(x): 件名\n\n本文' 65
expect "body stays below the subject" 0 $'fix(x): 件名 (refs #65)\n\n本文'
for bad in 0 065 abc -1 '' '#' 'owner/repo#65' '65 66'; do
  subject --subject 'feat(x): 件名' "$bad"
  expect "bad number [$bad]" 2 ''
done
run bash "$IR"
expect "no mode" 2 ''
run bash "$IR" subject 65
expect "no subject" 2 ''

# --- check ---
# 本物の gh が PATH に残らないように、要るコマンドだけを並べる
bin="$tmpd/bin"
mkdir -p "$bin"
for c in bash sed tr cat sleep; do
  ln -s "$(command -v "$c")" "$bin/$c"
done
cat >"$tmpd/gh" <<'GH'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$GH_LOG"
case "$3" in
  65) echo "https://github.com/o/r/issues/65" ;;
  70) echo "https://github.com/o/r/pull/70" ;;
  71) echo "https://github.com/o/issues/pull/71" ;;
  99) echo "GraphQL: Could not resolve to an issue or pull request with the number of 99. (repository.issue)" >&2; exit 1 ;;
  98) echo "GraphQL: Could not resolve to an Issue with the number of 98. (repository.issue)" >&2; exit 1 ;;
  1) echo "To get started with GitHub CLI, please run:  gh auth login" >&2; exit 4 ;;
  2) printf 'error connecting to api.github.com\ncheck your internet connection\n' >&2; exit 1 ;;
  3) echo "GraphQL: Could not resolve to a Repository with the name 'o/r'. (repository)" >&2; exit 1 ;;
  4) echo "none of the git remotes configured for this repository point to a known GitHub host." >&2; exit 1 ;;
  5) exit 1 ;;
  6) sleep 5 ;;
  7) exit 143 ;; # BusyBox の timeout が打ち切ったときの終了コード
esac
GH
chmod +x "$tmpd/gh"
export GH_LOG="$tmpd/gh.log"
check() { run env PATH="$bin" bash "$IR" check "$@"; }

check 65
expect "gh is missing" 0 $'#65\tunverified\tgh not found'

ln -s "$tmpd/gh" "$bin/gh"
check 65
expect "found" 0 $'#65\tfound'
check 99
expect "no such issue" 1 $'#99\tnot-found\tno such issue'
check 98
expect "no such issue, other wording" 1 $'#98\tnot-found\tno such issue'
check 70
expect "pull request" 1 $'#70\tnot-found\tpull-request'
check 71
expect "pull request in a repository named issues" 1 $'#71\tnot-found\tpull-request'
check 1
expect "not logged in" 0 $'#1\tunverified\tgh not logged in'
check 2
expect "offline" 0 $'#2\tunverified\terror connecting to api.github.com check your internet connection'
check 3
expect "unknown repository" 0 $'#3\tunverified\tGraphQL: Could not resolve to a Repository with the name \'o/r\'. (repository)'
check 4
expect "no GitHub remote" 0 $'#4\tunverified\tnone of the git remotes configured for this repository point to a known GitHub host.'
check 5
expect "silent failure" 0 $'#5\tunverified\tgh exit 1'
check 7
expect "too slow, BusyBox timeout" 0 $'#7\tunverified\tgh timed out'
check 65 99 1
expect "one missing number decides the exit code" 1 $'#65\tfound\n#99\tnot-found\tno such issue\n#1\tunverified\tgh not logged in'
if command -v timeout >/dev/null 2>&1; then
  ln -s "$(command -v timeout)" "$bin/timeout"
  run env PATH="$bin" ICHY_GH_TIMEOUT=1 bash "$IR" check 6
  expect "too slow" 0 $'#6\tunverified\tgh timed out'
fi
check
expect "check without a number" 2 ''
lines="$(grep -cvE '^issue view [0-9]+ --json url --jq \.url$' "$GH_LOG" || true)"
[[ "$lines" -eq 0 ]] || fail "gh must only read issues: $(cat "$GH_LOG")"

# --- record / show ---
w="$tmpd/w"
mkdir -p "$w/src"
cd "$w"
run bash "$IR" show --slug sess
expect "show without a sessions directory" 0 ''
run bash "$IR" record --slug sess 65
expect "record without an ASK" 1 ''
ask="$(bash "$ASK_DIR_SCRIPTS/new-ask-file.sh" "Sess")"
run bash "$IR" show --slug sess
expect "show without a line" 0 ''
before="$(cat "$ask")"
run bash "$IR" record --title "Sess" 65
expect "record by title" 0 "$ask"
run bash "$IR" show --slug sess
expect "show in another process" 0 '#65'
section="$(awk '/^## / { f = ($0 == "## 前提") } f' "$ask")"
grep -qxF -- '- refs を付ける Issue: #65' <<<"$section" || fail "the line must be in the 前提 section"
[[ "$(grep -vxF -- '- refs を付ける Issue: #65' "$ask")" == "$before" ]] || fail "record must keep the other lines"

# 質問の無い依頼でも、番号を1問の回答として残せば閉じられる。閉じたあとも書き直せる
bash "$ASK_DIR_SCRIPTS/append-ask-answer.sh" "$ask" --question '対応内容のコミットに refs を付ける Issue' --answer '#65' >/dev/null
bash "$ASK_DIR_SCRIPTS/finalize-ask.sh" "$ask" --status done >/dev/null || fail "the ASK must close"
run bash "$IR" record --slug sess 70 '#71'
expect "record on a closed ASK" 0 "$ask"
run bash "$IR" show --slug sess
expect "record replaces the numbers" 0 $'#70\n#71'
[[ "$(grep -c '^- refs を付ける Issue:' "$ask")" -eq 1 ]] || fail "record must keep one line"
grep -qx 'status: done' "$ask" || fail "record must keep the status"
run bash "$IR" record --slug sess abc
expect "record refuses a bad number" 2 ''
run bash "$IR" record --slug sess
expect "record needs a number or --none" 2 ''
run bash "$IR" record --slug sess --none
expect "record --none" 0 "$ask"
run bash "$IR" show --slug sess
expect "show after --none" 0 ''
bash "$ASK_DIR_SCRIPTS/finalize-ask.sh" "$ask" --status abandoned >/dev/null
run bash "$IR" record --slug sess 72
expect "record on an abandoned ASK" 0 "$ask"
run bash "$IR" show --slug sess
expect "show on an abandoned ASK" 0 '#72'
bash "$ASK_DIR_SCRIPTS/finalize-ask.sh" "$ask" --status done >/dev/null

# セッションの途中で ASK が増えても、前の ASK の番号は読める
ask2="$(bash "$ASK_DIR_SCRIPTS/new-ask-file.sh" "Sess")"
[[ "$ask2" != "$ask" ]] || fail "the second ASK must be another file"
run bash "$IR" show --slug sess
expect "a later ASK does not hide the numbers" 0 '#72'
run bash "$IR" record --slug sess 73
expect "record writes the newest ASK" 0 "$ask2"
run bash "$IR" show --slug sess
expect "show reads the newest line" 0 '#73'
run bash "$IR" record --slug sess --none
expect "record --none with two ASKs" 0 "$ask2"
run bash "$IR" show --slug sess
expect "--none does not bring an older line back" 0 ''
bash "$IR" record --slug sess 74 >/dev/null
bash "$ASK_DIR_SCRIPTS/finalize-ask.sh" "$ask2" --status abandoned >/dev/null
run bash "$IR" show --slug sess
expect "an abandoned ASK is not read while another remains" 0 ''
rm "$ask2"
run bash "$IR" show --slug other
expect "show for another session" 0 ''
bash "$IR" record --slug sess 65 >/dev/null
sed 's/^- refs を付ける Issue: #65$/- refs を付ける Issue: たぶん 65/' "$ask" >"$tmpd/broken"
cp "$tmpd/broken" "$ask"
run bash "$IR" show --slug sess
expect "show does not drop a broken line silently" 1 ''
sed 's/^- refs を付ける Issue: .*/- refs を付ける Issue: #65/' "$tmpd/broken" | awk '{ printf "%s\r\n", $0 }' >"$ask"
run bash "$IR" show --slug sess
expect "show reads an ASK with CRLF" 0 '#65'

# --- session-commit.sh --issue ---
git init -q
git config user.email t@example.com
git config user.name t
git config commit.gpgsign false
printf 'a\n' >src/a.ts
git add -A
git commit -qm init
retro=.pistack/retrospecives/2026-12-01-sess-RETRO.md
mkdir -p .pistack/retrospecives

printf 'a2\n' >>src/a.ts
printf 'in\tsrc/a.ts\n' >"$tmpd/scope"
head_before="$(git rev-parse HEAD)"
for bad in abc 0; do
  run bash "$SC" --scope "$tmpd/scope" --subject 'feat(x): 実装' --issue "$bad"
  expect "session-commit refuses a bad number" 2 ''
done
[[ "$(git rev-parse HEAD)" == "$head_before" ]] || fail "a bad number must not commit"
[[ -z "$(git diff --cached --name-only)" ]] || fail "a bad number must not stage"

printf 'retro\n' >"$retro"
run bash "$SC" --scope "$tmpd/scope" --subject 'feat(x): 実装' --issue 65 --issue '#66' --add "$retro"
expect "session-commit --issue" 0 "commit=$(git rev-parse --short HEAD)"$'\tfeat(x): 実装 (refs #65, #66)'
[[ "$(git log -1 --format=%s)" == 'feat(x): 実装 (refs #65, #66)' ]] || fail "the commit subject must end with the refs"

# 実装の変更が無く、RETRO だけのコミットには付けない
printf 'retro2\n' >>"$retro"
run bash "$SC" --scope "$tmpd/scope" --subject 'docs(x): 振り返り' --issue 65 --add "$retro"
[[ "$CODE" -eq 0 && "$(git log -1 --format=%s)" == 'docs(x): 振り返り' ]] ||
  fail "a RETRO only commit must have no refs: $(git log -1 --format=%s)"

printf 'a3\n' >>src/a.ts
run bash "$SC" --scope "$tmpd/scope" --subject 'feat(x): 番号なし'
[[ "$CODE" -eq 0 && "$(git log -1 --format=%s)" == 'feat(x): 番号なし' ]] ||
  fail "without --issue the subject must not change: $(git log -1 --format=%s)"

# 件名の refs は、コミットに入った変更だけで決まる。git rm だけの変更も実装の変更なので付ける
committed_paths() { git -c core.quotePath=false show --format= --name-only HEAD; }
printf 'b\n' >src/b.ts
git add -- src/b.ts
git commit -qm b
git rm -q src/a.ts
printf 'retro3\n' >>"$retro"
run bash "$SC" --scope "$tmpd/scope" --subject 'fix(x): a を削除' --issue 65 --add "$retro"
[[ "$CODE" -eq 0 ]] || fail "session-commit with a staged removal: exit $CODE ($(cat "$tmpd/err"))"
[[ "$(committed_paths)" == "$retro"$'\n'src/a.ts ]] ||
  fail "the RETRO and the removal must be in the commit: $(committed_paths)"
[[ "$(git log -1 --format=%s)" == 'fix(x): a を削除 (refs #65)' ]] ||
  fail "a removal must have the refs: $(git log -1 --format=%s)"

# 控えの in に実装のパスがあり、範囲外の削除がステージ済みでも、コミットに実装の変更が入らなければ付けない
printf 'in\tsrc/a.ts\nout\tsrc/b.ts\n' >"$tmpd/scope"
git rm -q src/b.ts
printf 'retro4\n' >>"$retro"
run bash "$SC" --scope "$tmpd/scope" --subject 'docs(x): 削除のあと' --issue 65 --add "$retro"
[[ "$CODE" -eq 0 ]] || fail "session-commit after the removal: exit $CODE ($(cat "$tmpd/err"))"
[[ "$(committed_paths)" == "$retro" ]] || fail "only the RETRO must be in the commit: $(committed_paths)"
[[ "$(git log -1 --format=%s)" == 'docs(x): 削除のあと' ]] ||
  fail "refs must follow the committed paths: $(git log -1 --format=%s)"

# --- 文書の契約 ---
cd "$ROOT"
has() { # <file> <needle>
  grep -qF -- "$2" "$1" || fail "$1 should mention: $2"
}
section() { # <file> <heading>
  awk -v start="$2" '
    $0 == start { f=1; next }
    f && /^## / { exit }
    f { print }
  ' "$1"
}
mode=skills/ichy-mode/SKILL.md
has "$mode" '## Issue の番号'
issue="$(section "$mode" '## Issue の番号')"
[[ -n "$issue" ]] || fail "missing ## Issue の番号"
grep -qF -- 'append-ask-answer.sh' <<<"$issue" || fail "Issue の番号 should mention: append-ask-answer.sh"
grep -qF -- '対応内容のコミットに refs を付ける Issue' <<<"$issue" ||
  fail "Issue の番号 should mention: 対応内容のコミットに refs を付ける Issue"
grep -qF -- 'ユーザには聞かない' <<<"$issue" || fail "Issue の番号 should mention: ユーザには聞かない"
has "$mode" '指定が無ければ refs を付けず、番号も聞かない。'
has "$mode" '依頼を受けた時点（起動時の処理のあと、セッショントーク、claim、ASK の作成、起動より前）に `bash <skill-dir>/scripts/issue-refs.sh check'
has "$mode" '止まらず refs を付け、報告に「未確認」と書く。'
has "$mode" 'フェーズに分けたときは、全フェーズの ASK に、slug ごとに `record` を実行する。'
has "$mode" '使う slug が決まったら `bash <skill-dir>/scripts/issue-refs.sh show --slug <slug>` を実行する。'
has "$mode" '番号は cleanup が消す ASK にあるので、`cleanup --apply` のあとでは読めない。'
has "$mode" '--subject "<件名>" [--issue <番号> ...] --add <RETRO の絶対パス>'
has "$mode" '付けないもの: cleanup の削除コミット、レビュー結果、RETRO、ADR、タスクメモ、ASK だけのコミット。'
has "$mode" 'Issue: <execute と fix で、サブエージェントがコミットし、Issue の番号があるときだけ。'
has "$mode" 'closes / fixes など、Issue を閉じるキーワードは使わない。'
has shared/hosts.md '実装・修正のコミットの件名を `bash <ichy-mode-dir>/scripts/issue-refs.sh subject'
for skill in skills/ichy-execute/SKILL.md skills/ichy-fix/SKILL.md; do
  has "$skill" 'タスクに `Issue:` の行があるときは、'
  has "$skill" 'コミットの件名を `issue-refs.sh subject` で組み立て'
  has "$skill" '行が無ければ付けない。'
done
has README.md '`(refs #65)`'
has README.md '番号はセッションの ASK に残る'
has README.md '作業を始める前に知らせて止まる'
has README.en.md '`(refs #65)`'
has README.en.md 'The number is kept in the ASK of the session'
has README.en.md 'stops before any work starts'

echo "test-issue-refs: OK"
