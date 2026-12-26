#!/usr/bin/env bash
# session-scope.sh が、引用されたパスとセッションファイル自身を in、引用されないパスを out に分けること。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SS="$ROOT/skills/ichy-cleanup/scripts/session-scope.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-session-scope: FAIL: $*" >&2
  exit 1
}

w="$tmpd/repo"
mkdir -p "$w/src/lib" "$w/.pistack/sessions"
(
  cd "$w"
  git init -q
  git config user.email t@example.com
  git config user.name t
  printf 'a\n' >src/a.ts
  printf 'b\n' >src/b.ts
  printf 'c\n' >src/lib/c.ts
  git add -A
  git commit -qm init
)
cat >"$w/.pistack/sessions/2026-12-01-sess-a-002-REVIEW.md" <<'MD'
---
status: partial
---

### R-001 [high] x
- 場所: src/a.ts:10
- 状態: open
MD
cat >"$w/.pistack/sessions/2026-12-01-sess-a-001-SPEC.md" <<'MD'
---
status: implemented
---

## 実装メモ

- 触ったファイル: src/lib/
MD
printf -- '---\nstatus: open\n---\n' >"$w/.pistack/sessions/2026-12-02-other-001-REVIEW.md"
printf 'a2\n' >>"$w/src/a.ts"
printf 'b2\n' >>"$w/src/b.ts"
printf 'c2\n' >>"$w/src/lib/c.ts"
printf 'new\n' >"$w/src/new.ts"

out="$(cd "$w" && bash "$SS" --slug sess-a | sort)"
want="$(printf '%s\n' \
  $'in\t.pistack/sessions/2026-12-01-sess-a-001-SPEC.md' \
  $'in\t.pistack/sessions/2026-12-01-sess-a-002-REVIEW.md' \
  $'in\tsrc/a.ts' \
  $'in\tsrc/lib/c.ts' \
  $'out\t.pistack/sessions/2026-12-02-other-001-REVIEW.md' \
  $'out\tsrc/b.ts' \
  $'out\tsrc/new.ts' | sort)"
[[ "$out" == "$want" ]] || fail "in/out split: [$out]"

# 別のセッションから見ると逆になる
out="$(cd "$w" && bash "$SS" --slug other)"
grep -qxF $'in\t.pistack/sessions/2026-12-02-other-001-REVIEW.md' <<<"$out" || fail "other session file is in for other"
grep -qxF $'out\tsrc/a.ts' <<<"$out" || fail "a.ts is out for other"

# ichy-execute の実装メモの書式（バッククォートと読点、括弧）と、ichy-fix の対応ログの「触ったファイル」を引用として読む。
# 実装メモの検証コマンドと残課題の項目、対応ログの説明文の「触ったファイル」とその続きの行は読まない。
# ラベルは空白や注記を含んでよく、項目は空行では終わらない
w="$tmpd/repo2"
paths2=(src/a.ts src/b.ts src/lib/c.ts test/b.sh test/c.sh test/d.sh test/e.sh test/f.sh test/g.sh test/i.sh
  test/j.sh test/l.sh test/m.sh test/n.sh test/o.sh docs/h.md docs/k.md)
mkdir -p "$w/src/lib" "$w/test" "$w/docs" "$w/.pistack/sessions" "$w/.pistack/tmp"
(
  cd "$w"
  git init -q
  git config user.email t@example.com
  git config user.name t
  for p in "${paths2[@]}"; do
    printf 'x\n' >"$p"
  done
  git add -A
  git commit -qm init
)
cat >"$w/.pistack/sessions/2026-12-01-sess-b-001-SPEC.md" <<'MD'
---
status: implemented
---

## 9. 実装メモ

<!-- 初回実装時に追記する。設計から外れた場合は理由を書く。 -->

- 変更ファイル: `src/a.ts`、`src/lib/`（説明）、`test/b.sh`。
- 変更ファイル（新規）: `test/m.sh`
- 検証コマンドと結果: `bash test/g.sh` — OK
  - `bash test/b.sh` — OK
- 検証コマンドと結果（2026-12-03 の時点）: `bash test/j.sh` — OK
- 残課題:

  - docs/k.md は後続で更新する。
- 残課題: `docs/h.md` は後続で更新する。
- 003 R-001: test/l.sh は触っていない。

## 10. 変更履歴
MD
cat >"$w/.pistack/sessions/2026-12-01-sess-b-002-REVIEW.md" <<'MD'
---
status: fixed
---

## 指摘事項

### R-001 [high] x
- 場所: src/lib/c.ts:3
- 問題: 触ったファイル: test/f.sh は本文なので引用しない
- 状態: fixed

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->

- 2026-12-02 R-001: 直した。
  - 触ったファイル: test/c.sh
  - 検証: `bash test/d.sh` — OK
- 2026-12-03 R-002: 直した。
  - 触ったファイル:
    - `test/e.sh`（テスト追加）
- 2026-12-04 R-003: 説明文の「触ったファイル」も読み、`.pistack/` 以外の out を数える。
  - 検証: `bash test/i.sh` — OK
- 2026-12-05 R-004: 直した。
  - 触ったファイル（追加分）:

    - `test/n.sh`
  - 検証: `bash test/o.sh` — OK
MD
for p in "${paths2[@]}"; do
  printf 'y\n' >>"$w/$p"
done
printf -- '---\nstatus: open\n---\n' >"$w/.pistack/sessions/2026-12-02-other-001-REVIEW.md"
printf 'tmp\n' >"$w/.pistack/tmp/task.md"
out="$(cd "$w" && bash "$SS" --slug sess-b | sort)"
want="$(printf '%s\n' \
  $'in\t.pistack/sessions/2026-12-01-sess-b-001-SPEC.md' \
  $'in\t.pistack/sessions/2026-12-01-sess-b-002-REVIEW.md' \
  $'in\tsrc/a.ts' \
  $'in\tsrc/lib/c.ts' \
  $'in\ttest/b.sh' \
  $'in\ttest/c.sh' \
  $'in\ttest/e.sh' \
  $'in\ttest/m.sh' \
  $'in\ttest/n.sh' \
  $'out\t.pistack/sessions/2026-12-02-other-001-REVIEW.md' \
  $'out\t.pistack/tmp/task.md' \
  $'out\tdocs/h.md' \
  $'out\tdocs/k.md' \
  $'out\tsrc/b.ts' \
  $'out\ttest/d.sh' \
  $'out\ttest/f.sh' \
  $'out\ttest/g.sh' \
  $'out\ttest/i.sh' \
  $'out\ttest/j.sh' \
  $'out\ttest/l.sh' \
  $'out\ttest/o.sh' | sort)"
[[ "$out" == "$want" ]] || fail "ichy-execute memo and 対応ログ split: [$out]"

# 作業ツリーの外は何も出さない
mkdir -p "$tmpd/plain/.pistack/sessions"
out="$(cd "$tmpd/plain" && bash "$SS" --slug x)"
[[ -z "$out" ]] || fail "outside a work tree prints nothing ($out)"

set +e
bash "$SS" >/dev/null 2>&1
ec1=$?
(cd "$tmpd" && bash "$SS" --slug x >/dev/null 2>&1)
ec2=$?
set -e
[[ "$ec1" -eq 2 ]] || fail "missing --slug exits 2"
[[ "$ec2" -eq 1 ]] || fail "missing dir exits 1"

grep -qF 'session-scope.sh --slug <slug>' "$ROOT/skills/ichy-mode/SKILL.md" || fail "ichy-mode SKILL.md must name session-scope.sh"
grep -qF 'session-scope.sh --slug <slug>' "$ROOT/skills/ichy-review/SKILL.md" || fail "ichy-review SKILL.md must name session-scope.sh"

# --- AC-040: そのセッションの claim は in、別の slug の claim は out -----------------

w="$tmpd/claims"
mkdir -p "$w/.pistack/sessions" "$w/.pistack/claims"
(
  cd "$w"
  git init -q
  git config user.email t@example.com
  git config user.name t
  printf 'mine\n' >.pistack/claims/sess-a.claim
  printf 'other\n' >.pistack/claims/other.claim
  git add -A
  git commit -qm init
)
rm -f "$w/.pistack/claims/sess-a.claim"
printf 'other2\n' >"$w/.pistack/claims/other.claim"
out="$(cd "$w" && bash "$SS" --slug sess-a | sort)"
want="$(printf '%s\n' \
  $'in\t.pistack/claims/sess-a.claim' \
  $'out\t.pistack/claims/other.claim' | sort)"
[[ "$out" == "$want" ]] || fail "claim in/out split: [$out]"

echo "test-session-scope: OK"
