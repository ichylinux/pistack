#!/usr/bin/env bash
# session-commit.sh が、控えた session-scope.sh の in だけをコミットし、out と先にステージ済みの変更の index を変えないこと。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SC="$ROOT/skills/ichy-mode/scripts/session-commit.sh"
SS="$ROOT/skills/ichy-cleanup/scripts/session-scope.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-session-commit: FAIL: $*" >&2
  exit 1
}

OUT_FILE="$tmpd/out"
ERR_FILE="$tmpd/err"
CODE=0
run_sc() {
  local cwd="$1"
  shift
  set +e
  (cd "$cwd" && bash "$SC" "$@" >"$OUT_FILE" 2>"$ERR_FILE")
  CODE=$?
  set -e
}

has_line() {
  grep -qxF -- "$1" "$OUT_FILE" || fail "$2: missing line [$1] in [$(cat "$OUT_FILE")]"
}

lacks_line() {
  if grep -qxF -- "$1" "$OUT_FILE"; then
    fail "$2: unexpected line [$1]"
  fi
}

new_repo() {
  local w="$1"
  mkdir -p "$w/src" "$w/app/[id]" "$w/app/i" "$w/.pistack/sessions" "$w/.pistack/retrospecives"
  (
    cd "$w"
    git init -q
    git config user.email t@example.com
    git config user.name t
    git config commit.gpgsign false
    printf 'a\n' >src/a.ts
    printf 'b\n' >src/b.ts
    printf 'c\n' >src/c.ts
    printf 'id\n' >'app/[id]/page.tsx'
    printf 'i\n' >app/i/page.tsx
    printf 'o\n' >other.txt
    git add -A
    git commit -qm init
  )
}

head_files() {
  git -C "$1" show --name-only --format= HEAD | sort
}

# ichy-execute の書式の実装メモで引用したパスだけが in になり、glob の文字を含むパスも literal に扱う
w="$tmpd/main"
new_repo "$w"
cat >"$w/.pistack/sessions/2026-12-01-sess-001-SPEC.md" <<'MD'
---
status: implemented
---

## 9. 実装メモ

- 変更ファイル: `src/a.ts`、`app/[id]/page.tsx`（動的ルート）。
MD
printf 'a2\n' >>"$w/src/a.ts"
printf 'id2\n' >>"$w/app/[id]/page.tsx"
printf 'i2\n' >>"$w/app/i/page.tsx"
printf 'o2\n' >>"$w/other.txt"
git -C "$w" add -- other.txt
(cd "$w" && bash "$SS" --slug sess) >"$tmpd/scope-main"
grep -qxF $'in\tapp/[id]/page.tsx' "$tmpd/scope-main" || fail "session-scope must put the cited app/[id]/page.tsx in"
grep -qxF $'out\tapp/i/page.tsx' "$tmpd/scope-main" || fail "session-scope must put app/i/page.tsx out"
rm -f "$w/.pistack/sessions/2026-12-01-sess-001-SPEC.md"
printf 'retro\n' >"$w/.pistack/retrospecives/2026-12-01-sess-RETRO.md"
head_before="$(git -C "$w" rev-parse HEAD)"
run_sc "$w" --scope "$tmpd/scope-main" --subject 'feat(x): セッション' \
  --add "$w/.pistack/retrospecives/2026-12-01-sess-RETRO.md"
[[ "$CODE" -eq 0 ]] || fail "main commit exit $CODE ($(cat "$ERR_FILE"))"
[[ "$(git -C "$w" rev-parse HEAD~1)" == "$head_before" ]] || fail "exactly one commit on top of HEAD"
want="$(printf '%s\n' '.pistack/retrospecives/2026-12-01-sess-RETRO.md' 'app/[id]/page.tsx' 'src/a.ts' | sort)"
[[ "$(head_files "$w")" == "$want" ]] || fail "HEAD has only the targets: [$(head_files "$w")]"
[[ "$(git -C "$w" log -1 --format=%s)" == 'feat(x): セッション' ]] || fail "commit subject"
has_line "commit=$(git -C "$w" rev-parse --short HEAD)"$'\tfeat(x): セッション' "main commit"
has_line $'out\tapp/i/page.tsx' "main commit"
has_line $'out\tother.txt' "main commit"
lacks_line $'out\t.pistack/retrospecives/2026-12-01-sess-RETRO.md' "main commit"
[[ "$(git -C "$w" diff --cached --name-only)" == "other.txt" ]] || fail "only the earlier staged other.txt stays staged"
[[ "$(git -C "$w" status --porcelain=v1 -- app/i/page.tsx)" == " M app/i/page.tsx" ]] ||
  fail "app/i/page.tsx stays unstaged"
[[ "$(git -C "$w" show HEAD:other.txt)" == "o" ]] || fail "other.txt is not committed"

# 対象に差分が無く、glob で一致する範囲外のパスにだけ差分があるときは、差分なしでコミットしない
printf 'in\tapp/[id]/page.tsx\nout\tapp/i/page.tsx\n' >"$tmpd/scope-nodiff"
head_before="$(git -C "$w" rev-parse HEAD)"
index_before="$(git -C "$w" ls-files -s)"
run_sc "$w" --scope "$tmpd/scope-nodiff" --subject 'feat(x): 空'
[[ "$CODE" -eq 0 ]] || fail "no-diff exit $CODE ($(cat "$ERR_FILE"))"
has_line $'commit=none\treason=no-diff' "no-diff"
[[ "$(git -C "$w" rev-parse HEAD)" == "$head_before" ]] || fail "no-diff must not commit"
[[ "$(git -C "$w" ls-files -s)" == "$index_before" ]] || fail "no-diff must not change the index"

# in にセッションファイルしか無く、out に .pistack/ 以外があるときは、何もステージせずコミットしない
w="$tmpd/stop"
new_repo "$w"
printf 'b2\n' >>"$w/src/b.ts"
printf 'retro\n' >"$w/.pistack/retrospecives/2026-12-01-sess-RETRO.md"
printf 'in\t.pistack/sessions/2026-12-01-sess-001-SPEC.md\nout\tsrc/b.ts\nout\t.pistack/tmp/task.md\n' >"$tmpd/scope-stop"
head_before="$(git -C "$w" rev-parse HEAD)"
run_sc "$w" --scope "$tmpd/scope-stop" --subject 'feat(x): 止める' \
  --add "$w/.pistack/retrospecives/2026-12-01-sess-RETRO.md"
[[ "$CODE" -eq 0 ]] || fail "safety stop exit $CODE ($(cat "$ERR_FILE"))"
has_line $'commit=none\treason=no-implementation\tout=2' "safety stop"
has_line $'out\tsrc/b.ts' "safety stop"
[[ "$(git -C "$w" rev-parse HEAD)" == "$head_before" ]] || fail "safety stop must not commit"
[[ -z "$(git -C "$w" diff --cached --name-only)" ]] || fail "safety stop must not stage"

# out が .pistack/ だけなら、実装の in が無くても RETRO をコミットする
printf 'in\t.pistack/sessions/2026-12-01-sess-001-SPEC.md\nout\t.pistack/tmp/task.md\n' >"$tmpd/scope-retro"
git -C "$w" checkout -q -- src/b.ts
run_sc "$w" --scope "$tmpd/scope-retro" --subject 'docs(x): 振り返り' \
  --add .pistack/retrospecives/2026-12-01-sess-RETRO.md
[[ "$CODE" -eq 0 ]] || fail "retro only exit $CODE ($(cat "$ERR_FILE"))"
[[ "$(head_files "$w")" == ".pistack/retrospecives/2026-12-01-sess-RETRO.md" ]] ||
  fail "retro only commit: [$(head_files "$w")]"

# 複数 slug の控えは in の和集合をコミットし、どの slug でも in にならなかった out だけを範囲外に出す
w="$tmpd/multi"
new_repo "$w"
printf 'a2\n' >>"$w/src/a.ts"
printf 'b2\n' >>"$w/src/b.ts"
printf 'c2\n' >>"$w/src/c.ts"
printf 'in\tsrc/a.ts\nout\tsrc/b.ts\nout\tsrc/c.ts\n' >"$tmpd/scope-a"
printf 'out\tsrc/a.ts\nin\tsrc/b.ts\nout\tsrc/c.ts\n' >"$tmpd/scope-b"
run_sc "$w" --scope "$tmpd/scope-a" --scope "$tmpd/scope-b" --subject 'feat(x): 二つ'
[[ "$CODE" -eq 0 ]] || fail "multi exit $CODE ($(cat "$ERR_FILE"))"
[[ "$(head_files "$w")" == "$(printf 'src/a.ts\nsrc/b.ts')" ]] || fail "multi commit: [$(head_files "$w")]"
[[ "$(grep -c $'^out\t' "$OUT_FILE")" -eq 1 ]] || fail "multi lists only one outside path"
has_line $'out\tsrc/c.ts' "multi"

# PdM がコンテキストからセッションに関係すると判断した out のパスは --add で対象に入り、範囲外に出ない
w="$tmpd/judged"
new_repo "$w"
printf 'a2\n' >>"$w/src/a.ts"
printf 'b2\n' >>"$w/src/b.ts"
printf 'o2\n' >>"$w/other.txt"
printf 'retro\n' >"$w/.pistack/retrospecives/2026-12-01-sess-RETRO.md"
printf 'in\tsrc/a.ts\nout\tsrc/b.ts\nout\tother.txt\n' >"$tmpd/scope-judged"
run_sc "$w" --scope "$tmpd/scope-judged" --subject 'feat(x): 判断' \
  --add "$w/.pistack/retrospecives/2026-12-01-sess-RETRO.md" \
  --add src/b.ts
[[ "$CODE" -eq 0 ]] || fail "judged out commit exit $CODE ($(cat "$ERR_FILE"))"
want="$(printf '%s\n' '.pistack/retrospecives/2026-12-01-sess-RETRO.md' 'src/a.ts' 'src/b.ts' | sort)"
[[ "$(head_files "$w")" == "$want" ]] || fail "judged out commit files: [$(head_files "$w")]"
lacks_line $'out\tsrc/b.ts' "judged out is not outside"
has_line $'out\tother.txt' "judged unrelated out stays outside"
[[ "$(git -C "$w" show HEAD:other.txt)" == "o" ]] || fail "unrelated out is not committed"

# セッションファイルしか in に無くても、関係すると判断した out の実装パスを --add すればコミットし、安全弁は止めない
w="$tmpd/judged-stop"
new_repo "$w"
printf 'b2\n' >>"$w/src/b.ts"
printf 'retro\n' >"$w/.pistack/retrospecives/2026-12-01-sess-RETRO.md"
printf 'in\t.pistack/sessions/2026-12-01-sess-001-SPEC.md\nout\tsrc/b.ts\nout\t.pistack/tmp/task.md\n' >"$tmpd/scope-judged-stop"
run_sc "$w" --scope "$tmpd/scope-judged-stop" --subject 'feat(x): 判断' \
  --add "$w/.pistack/retrospecives/2026-12-01-sess-RETRO.md" \
  --add src/b.ts
[[ "$CODE" -eq 0 ]] || fail "judged safety exit $CODE ($(cat "$ERR_FILE"))"
want="$(printf '%s\n' '.pistack/retrospecives/2026-12-01-sess-RETRO.md' 'src/b.ts' | sort)"
[[ "$(head_files "$w")" == "$want" ]] || fail "judged safety files: [$(head_files "$w")]"
has_line $'out\t.pistack/tmp/task.md' "judged safety lists uncommitted pistack out"

# ステージ済みの削除と改名元の削除も、対象のパスならコミットする。範囲外の削除は index に残す
head_status() {
  git -C "$1" -c core.quotePath=false show --no-renames --name-status --format= HEAD
}
w="$tmpd/removed"
new_repo "$w"
cat >"$w/.pistack/sessions/2026-12-01-sess-001-SPEC.md" <<'MD'
## 9. 実装メモ

- 変更ファイル: `src/a.ts`、`src/b.ts`、`src/b2.ts`、`src/c.ts`、`app/[id]/page.tsx`
MD
git -C "$w" rm -q -- src/a.ts
git -C "$w" mv src/b.ts src/b2.ts
rm -f "$w/src/c.ts"
git -C "$w" --literal-pathspecs rm -q -- 'app/[id]/page.tsx'
git -C "$w" rm -q -- app/i/page.tsx other.txt
(cd "$w" && bash "$SS" --slug sess) >"$tmpd/scope-removed"
rm -f "$w/.pistack/sessions/2026-12-01-sess-001-SPEC.md"
run_sc "$w" --scope "$tmpd/scope-removed" --subject 'fix(x): 削除'
[[ "$CODE" -eq 0 ]] || fail "removal exit $CODE ($(cat "$ERR_FILE"))"
want="$(printf 'D\tapp/[id]/page.tsx\nD\tsrc/a.ts\nD\tsrc/b.ts\nA\tsrc/b2.ts\nD\tsrc/c.ts')"
[[ "$(head_status "$w")" == "$want" ]] || fail "removal commit: [$(head_status "$w")]"
has_line $'out\tapp/i/page.tsx' "removal"
has_line $'out\tother.txt' "removal"
[[ "$(git -C "$w" diff --cached --name-status)" == "$(printf 'D\tapp/i/page.tsx\nD\tother.txt')" ]] ||
  fail "the outside removals stay staged: [$(git -C "$w" diff --cached --name-status)]"

# 対象がステージ済みの削除だけのときも、ほかの未コミットの変更をステージしない
w="$tmpd/removed-only"
new_repo "$w"
git -C "$w" rm -q -- src/a.ts
printf 'b2\n' >>"$w/src/b.ts"
printf 'new\n' >"$w/src/new.ts"
printf 'in\tsrc/a.ts\nout\tsrc/b.ts\nout\tsrc/new.ts\n' >"$tmpd/scope-removed-only"
run_sc "$w" --scope "$tmpd/scope-removed-only" --subject 'fix(x): 削除だけ'
[[ "$CODE" -eq 0 ]] || fail "removal only exit $CODE ($(cat "$ERR_FILE"))"
[[ "$(head_status "$w")" == $'D\tsrc/a.ts' ]] || fail "removal only commit: [$(head_status "$w")]"
[[ -z "$(git -C "$w" diff --cached --name-only)" ]] || fail "removal only must not stage other changes"
[[ "$(git -C "$w" status --porcelain=v1)" == $' M src/b.ts\n?? src/new.ts' ]] ||
  fail "removal only leaves the other changes: [$(git -C "$w" status --porcelain=v1)]"

# HEAD にも無いパスは対象にしない
head_before="$(git -C "$w" rev-parse HEAD)"
printf 'in\tsrc/gone.ts\n' >"$tmpd/scope-gone"
run_sc "$w" --scope "$tmpd/scope-gone" --subject 'fix(x): 無い'
[[ "$CODE" -eq 0 ]] || fail "gone path exit $CODE ($(cat "$ERR_FILE"))"
has_line $'commit=none\treason=no-diff' "gone path"
[[ "$(git -C "$w" rev-parse HEAD)" == "$head_before" ]] || fail "gone path must not commit"

# 改名元が範囲外なら、改名先だけをコミットし、改名元の削除は index に残す
w="$tmpd/rename-out"
new_repo "$w"
git -C "$w" mv src/b.ts src/b2.ts
printf 'in\tsrc/b2.ts\nout\tsrc/b.ts\n' >"$tmpd/scope-rename-out"
run_sc "$w" --scope "$tmpd/scope-rename-out" --subject 'fix(x): 改名先'
[[ "$CODE" -eq 0 ]] || fail "rename out exit $CODE ($(cat "$ERR_FILE"))"
[[ "$(head_status "$w")" == $'A\tsrc/b2.ts' ]] || fail "rename out commit: [$(head_status "$w")]"
has_line $'out\tsrc/b.ts' "rename out"
[[ "$(git -C "$w" diff --cached --name-status)" == $'D\tsrc/b.ts' ]] || fail "rename out stays staged"

# 改名先をステージ後に消しても、改名元の削除をコミットする。範囲外のステージ済みの変更は index に残す
w="$tmpd/rename-rm"
new_repo "$w"
cat >"$w/.pistack/sessions/2026-12-01-sess-001-SPEC.md" <<'MD'
## 9. 実装メモ

- 変更ファイル: `src/b.ts`、`src/b2.ts`
MD
git -C "$w" mv src/b.ts src/b2.ts
rm -f "$w/src/b2.ts"
printf 'o2\n' >>"$w/other.txt"
git -C "$w" add -- other.txt
(cd "$w" && bash "$SS" --slug sess) >"$tmpd/scope-rename-rm"
grep -qxF $'in\tsrc/b2.ts' "$tmpd/scope-rename-rm" || fail "session-scope must put the deleted src/b2.ts in"
rm -f "$w/.pistack/sessions/2026-12-01-sess-001-SPEC.md"
run_sc "$w" --scope "$tmpd/scope-rename-rm" --subject 'fix(x): 改名後に削除' --issue 65
[[ "$CODE" -eq 0 ]] || fail "rename then rm exit $CODE ($(cat "$ERR_FILE"))"
[[ "$(head_status "$w")" == $'D\tsrc/b.ts' ]] || fail "rename then rm commit: [$(head_status "$w")]"
[[ "$(git -C "$w" log -1 --format=%s)" == 'fix(x): 改名後に削除 (refs #65)' ]] || fail "rename then rm subject"
[[ "$(git -C "$w" diff --cached --name-status)" == $'M\tother.txt' ]] ||
  fail "rename then rm keeps the outside change staged: [$(git -C "$w" diff --cached --name-status)]"

# git mv のあと別名へ mv したときは、改名元の削除と最後の名前の追加をコミットする
w="$tmpd/rename-mv"
new_repo "$w"
git -C "$w" mv src/b.ts src/b2.ts
mv "$w/src/b2.ts" "$w/src/b3.ts"
printf 'in\tsrc/b.ts\nin\tsrc/b2.ts\nin\tsrc/b3.ts\n' >"$tmpd/scope-rename-mv"
run_sc "$w" --scope "$tmpd/scope-rename-mv" --subject 'fix(x): 二度の改名'
[[ "$CODE" -eq 0 ]] || fail "rename then mv exit $CODE ($(cat "$ERR_FILE"))"
[[ "$(head_status "$w")" == $'D\tsrc/b.ts\nA\tsrc/b3.ts' ]] || fail "rename then mv commit: [$(head_status "$w")]"
[[ -z "$(git -C "$w" status --porcelain=v1)" ]] || fail "rename then mv leaves nothing"

# 新規ファイルを git add してから消しても、ほかの対象の編集をコミットする
w="$tmpd/add-rm"
new_repo "$w"
printf 'new\n' >"$w/src/new.ts"
git -C "$w" add -- src/new.ts
rm -f "$w/src/new.ts"
printf 'a2\n' >>"$w/src/a.ts"
printf 'in\tsrc/new.ts\nin\tsrc/a.ts\n' >"$tmpd/scope-add-rm"
run_sc "$w" --scope "$tmpd/scope-add-rm" --subject 'fix(x): 編集だけ'
[[ "$CODE" -eq 0 ]] || fail "add then rm exit $CODE ($(cat "$ERR_FILE"))"
[[ "$(head_status "$w")" == $'M\tsrc/a.ts' ]] || fail "add then rm commit: [$(head_status "$w")]"
[[ -z "$(git -C "$w" status --porcelain=v1)" ]] || fail "add then rm leaves nothing"

# 消した新規ファイルのほかに .pistack/ の変更しか無ければ、refs を付けない
printf 'new\n' >"$w/src/new.ts"
git -C "$w" add -- src/new.ts
rm -f "$w/src/new.ts"
printf 'retro\n' >"$w/.pistack/retrospecives/2026-12-01-sess-RETRO.md"
run_sc "$w" --scope "$tmpd/scope-add-rm" --subject 'docs(x): 振り返り' --issue 65 \
  --add .pistack/retrospecives/2026-12-01-sess-RETRO.md
[[ "$CODE" -eq 0 ]] || fail "add then rm with retro exit $CODE ($(cat "$ERR_FILE"))"
[[ "$(head_files "$w")" == ".pistack/retrospecives/2026-12-01-sess-RETRO.md" ]] ||
  fail "add then rm with retro commit: [$(head_files "$w")]"
[[ "$(git -C "$w" log -1 --format=%s)" == 'docs(x): 振り返り' ]] || fail "a commit of only .pistack/ has no refs"

# 消した新規ファイルだけなら、差分なしでコミットしない
printf 'new\n' >"$w/src/new.ts"
git -C "$w" add -- src/new.ts
rm -f "$w/src/new.ts"
head_before="$(git -C "$w" rev-parse HEAD)"
run_sc "$w" --scope "$tmpd/scope-add-rm" --subject 'fix(x): 無い'
[[ "$CODE" -eq 0 ]] || fail "add then rm only exit $CODE ($(cat "$ERR_FILE"))"
has_line $'commit=none\treason=no-diff' "add then rm only"
[[ "$(git -C "$w" rev-parse HEAD)" == "$head_before" ]] || fail "add then rm only must not commit"

# --add した別タイトルの ASK は実装と同じコミットに入り、渡さない ASK は範囲外に残る
w="$tmpd/memo"
new_repo "$w"
memo='.pistack/sessions/2026-12-01-申し送りの作業-001-ASK.md'
other='.pistack/sessions/2026-12-01-別件-001-ASK.md'
printf 'a2\n' >>"$w/src/a.ts"
printf 'memo\n' >"$w/$memo"
printf 'other\n' >"$w/$other"
printf 'in\tsrc/a.ts\nout\t%s\n' "$other" >"$tmpd/scope-memo"
run_sc "$w" --scope "$tmpd/scope-memo" --subject 'fix(x): 直す' --add "$w/$memo"
[[ "$CODE" -eq 0 ]] || fail "memo exit $CODE ($(cat "$ERR_FILE"))"
files="$(git -C "$w" -c core.quotePath=false show --name-only --format= HEAD | sort)"
[[ "$files" == "$(printf '%s\n' "$memo" src/a.ts | sort)" ]] || fail "memo commit: [$files]"
has_line $'out\t'"$other" "memo"
lacks_line $'out\t'"$memo" "memo"

# ASK だけでは実装の変更とみなさず、範囲外に実装があれば安全弁で止まる
printf 'more\n' >>"$w/$memo"
printf 'b2\n' >>"$w/src/b.ts"
printf 'out\tsrc/b.ts\n' >"$tmpd/scope-memo-only"
head_before="$(git -C "$w" rev-parse HEAD)"
run_sc "$w" --scope "$tmpd/scope-memo-only" --subject 'fix(x): 無い' --add "$w/$memo"
[[ "$CODE" -eq 0 ]] || fail "memo only exit $CODE ($(cat "$ERR_FILE"))"
has_line $'commit=none\treason=no-implementation\tout=1' "memo only"
[[ "$(git -C "$w" rev-parse HEAD)" == "$head_before" ]] || fail "memo only must not commit"

# コミットの失敗（フック）は exit 1 で、成功の行を出さない
w="$tmpd/hook"
new_repo "$w"
printf 'a2\n' >>"$w/src/a.ts"
printf '#!/bin/sh\necho hook says no >&2\nexit 1\n' >"$w/.git/hooks/pre-commit"
chmod +x "$w/.git/hooks/pre-commit"
printf 'in\tsrc/a.ts\n' >"$tmpd/scope-hook"
head_before="$(git -C "$w" rev-parse HEAD)"
run_sc "$w" --scope "$tmpd/scope-hook" --subject 'feat(x): フック'
[[ "$CODE" -eq 1 ]] || fail "hook failure exits 1 (got $CODE)"
grep -q '^session-commit: .*hook says no' "$ERR_FILE" || fail "hook failure stderr: $(cat "$ERR_FILE")"
if grep -q '^commit=' "$OUT_FILE"; then
  fail "hook failure must not print commit="
fi
[[ "$(git -C "$w" rev-parse HEAD)" == "$head_before" ]] || fail "hook failure must not commit"

# 使い方の誤り
run_sc "$w" --subject x
[[ "$CODE" -eq 2 ]] || fail "missing --scope exits 2 (got $CODE)"
run_sc "$w" --scope "$tmpd/scope-hook"
[[ "$CODE" -eq 2 ]] || fail "missing --subject exits 2 (got $CODE)"
run_sc "$w" --scope "$tmpd/no-such" --subject x
[[ "$CODE" -eq 2 ]] || fail "missing scope file exits 2 (got $CODE)"

echo "test-session-commit: OK"
