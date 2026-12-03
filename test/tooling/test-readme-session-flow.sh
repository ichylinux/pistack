#!/usr/bin/env bash
# README のセッションの流れ（mermaid flowchart 1つ）を機械判定する。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
readme="$ROOT/README.md"
self_abs="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
self_rel="${self_abs#"$ROOT"/}"

fail() {
  echo "test-readme-session-flow: FAIL: $*" >&2
  exit 1
}

[[ -f "$readme" ]] || fail "README.md not found"

case "$self_rel" in
  test/tooling/test-*.sh) ;;
  *) fail "path is not test/tooling/test-*.sh: ${self_rel}" ;;
esac
[[ -x "$self_abs" ]] || fail "not executable: ${self_rel}"

open_n="$(grep -c '^```mermaid$' "$readme" || true)"
[[ "$open_n" -eq 1 ]] || fail "expected one mermaid fence, got ${open_n}"

block="$(awk '
  /^```mermaid$/ { in_block = 1; next }
  in_block && /^```$/ { exit }
  in_block { print }
' "$readme")"
[[ -n "$block" ]] || fail "mermaid block is empty"

first="$(awk 'NF { print; exit }' <<<"$block")"
[[ "$first" == "flowchart TD" ]] || fail "first non-empty line is [$first]"

flow_n="$(grep -c 'flowchart' <<<"$block" || true)"
[[ "$flow_n" -eq 1 ]] || fail "expected one flowchart keyword, got ${flow_n}"

set +e
awk '
  /^## / {
    section = $0
    in_skills = (section == "## スキル一覧")
    in_flow = (section == "## セッションの流れ")
  }
  /^```mermaid$/ {
    if (in_skills) exit 2
    if (!in_flow) exit 3
    found = 1
  }
  END { if (found) exit 0; exit 4 }
' "$readme"
place=$?
set -e
case "$place" in
  0) ;;
  2) fail "mermaid is inside ## スキル一覧" ;;
  3) fail "mermaid is outside ## セッションの流れ" ;;
  *) fail "mermaid section was not found" ;;
esac

expected_h='## 由来
## レイアウト
## セットアップ
## pistack スキルの表示
## スキル一覧
## セッションの流れ
## スキルを追加する
## ライセンス'
got_h="$(grep '^## ' "$readme")"
[[ "$got_h" == "$expected_h" ]] || fail "section headings differ"

expected_s='ichy-review
ichy-fix
ichy-cleanup
ichy-retrospective
ichy-ask
ichy-execute
ichy-mode
ichy-setup'
got_s="$(awk '
  /^## スキル一覧$/ { f = 1; next }
  /^## / && f { exit }
  f && /^### / { sub(/^### /, ""); print }
' "$readme")"
[[ "$got_s" == "$expected_s" ]] || fail "skill headings differ"

lead="$(awk '
  /^## セッションの流れ$/ { f = 1; next }
  f && /^```mermaid$/ { exit }
  f && /^## / { exit }
  f { print }
' "$readme")"
grep -qF -- '説明' <<<"$lead" || fail "lead missing 説明"
grep -qF -- '正本' <<<"$lead" || fail "lead missing 正本"
grep -qF -- '](skills/ichy-mode/SKILL.md)' <<<"$lead" || fail "lead missing link to skills/ichy-mode/SKILL.md"
grep -qF -- '依頼の種類は入口で一度決まり、序盤ゲートのあとも同じ依頼の続きである' <<<"$lead" || fail "lead missing the single-choice sentence"

while IFS= read -r edge || [[ -n "$edge" ]]; do
  [[ -n "$edge" ]] || continue
  grep -qF -- "$edge" <<<"$block" || fail "missing edge: $edge"
done <<'EOF'
fetch -->|失敗| halt
fetch -->|成功| kind
kind -->|レビューして| revOnly
kind -->|解決済みを掃除して| dry
kind -->|指摘に対応して| gate
kind -->|レビューして直して| gate
kind -->|実装して| gate
kind -->|セッション完了まで進める| gate
kind -->|仕様だけ先に| gate
gate -->|質問が無い| noAsk
gate -->|質問がある| ask
route -->|指摘に対応して| pick
route -->|レビューして直して| loopRev
route -->|実装して| exec
route -->|セッション完了まで進める| exec
route -->|仕様だけ先に| specOnly
loopMust -->|1行以上。最大3周| loopFix
loopMust -->|空| loopRetro
loopMust -->|残ったまま打切| loopStop
implMust -->|1行以上。最大3周| implFix
implMust -->|空| implRetro
implMust -->|残ったまま打切| implStop
implRetro -->|保存できた| tail
implRetro -->|失敗| retroFail
tail -->|実装して| keep
tail -->|セッション完了まで進める| clean
loopRetro -->|保存できた| loopKeep
loopRetro -->|失敗| loopRetroFail
confirm -->|承認| apply
confirm -->|承認しない| noDel
loopFix --> loopRev
implFix --> implRev
exec --> implRev
specOnly --> specRev
EOF

while IFS= read -r needle || [[ -n "$needle" ]]; do
  [[ -n "$needle" ]] || continue
  grep -qF -- "$needle" <<<"$block" || fail "missing text: $needle"
done <<'EOF'
origin を取得
子を起動しない
序盤ゲート
序盤ゲートは走らない
ichy-ask は子にしない
ASK は作らない
質問と回答
.pistack/sessions/
目的、スコープ、要件、受け入れ基準
指摘の正
同タイトル
周回しない
ichy-execute
ichy-review
ichy-fix
ichy-cleanup
ドライラン
PdM は直接削除しない
決定と学び
.pistack/retrospecives/
ichy-retrospective
RETRO は残す
序盤ゲートはやり直さない
EOF

# ノード定義のラベルだけを取り出す。ブロック全体の部分一致では判定しない。
label_of() {
  awk -v id="$1" '
    {
      s = $0
      while (length(s) > 0) {
        p = index(s, id "[\"")
        q = index(s, id "{\"")
        if (p == 0 && q == 0) next
        if (p == 0 || (q > 0 && q < p)) {
          pos = q
          closer = "\"}"
        } else {
          pos = p
          closer = "\"]"
        }
        if (pos > 1) {
          prev = substr(s, pos - 1, 1)
          if (prev ~ /[A-Za-z0-9_]/) {
            s = substr(s, pos + 1)
            continue
          }
        }
        rest = substr(s, pos + length(id) + 2)
        end = index(rest, closer)
        if (end == 0) next
        print substr(rest, 1, end - 1)
        exit
      }
    }
  ' <<<"$block"
}

exec_label="$(label_of exec)"
spec_only_label="$(label_of specOnly)"
impl_rev_label="$(label_of implRev)"
spec_end_label="$(label_of specEnd)"
[[ -n "$exec_label" ]] || fail "exec label missing"
[[ -n "$spec_only_label" ]] || fail "specOnly label missing"
[[ -n "$impl_rev_label" ]] || fail "implRev label missing"
[[ -n "$spec_end_label" ]] || fail "specEnd label missing"
printf '%s\n' "$exec_label" | grep -qF -- '初回実装' || fail "exec label missing 初回実装"
if printf '%s\n' "$spec_only_label" | grep -qF -- '初回実装'; then
  fail "specOnly label contains 初回実装"
fi
printf '%s\n' "$impl_rev_label" | grep -qF -- 'SPEC と変更差分をレビュー' || fail "implRev label missing SPEC and diff review"
printf '%s\n' "$spec_end_label" | grep -qF -- 'SPEC のパスを渡し' || fail "specEnd label missing SPEC path handoff"

echo "test-readme-session-flow: OK"
