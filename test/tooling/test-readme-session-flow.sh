#!/usr/bin/env bash
# README のセッションの流れ（mermaid stateDiagram-v2 1つ）を機械判定する。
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
[[ "$first" == "stateDiagram-v2" ]] || fail "first non-empty line is [$first]"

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
ichy-adr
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
lead_text="$(awk 'NF { gsub(/^[ \t]+|[ \t]+$/, ""); print }' <<<"$lead")"
expected_lead='この図は説明であり、手順の正本は [skills/ichy-mode/SKILL.md](skills/ichy-mode/SKILL.md) である。入口は `ichy-mode` で、利用者は個々のワーカーを直接呼ばない。依頼の種類は `ichy-mode` が入口で一度決まり、序盤ゲートのあとも同じ依頼の続きである。図中のワーカーは `ichy-mode` が1段だけ起動するサブエージェントであり、序盤ゲートの ASK だけは `ichy-mode` が書く。例外は正本にある。'
[[ "$lead_text" == "$expected_lead" ]] || fail "lead differs"

got_lines="$(awk 'NF { gsub(/^[ \t]+|[ \t]+$/, ""); print }' <<<"$block" | sort)"
expected_lines="$(sort <<'EOF'
stateDiagram-v2
state "ichy-mode（PdM）" as mode
state "序盤ゲート（PdM が ASK を書く）" as gate
state "ichy-execute" as execute
state "ichy-review" as review
state "ichy-fix" as fix
state "ichy-retrospective" as retro
state "ichy-cleanup" as cleanup
[*] --> mode
mode --> gate: 実装して / 仕様だけ先に / レビューして直して
mode --> review: レビューして（単独）
mode --> fix: 指摘に対応して
mode --> cleanup: 解決済みを掃除して
gate --> execute
execute --> review
review --> fix: must-fix あり
fix --> review: 同タイトルで再レビュー（最大3周）
review --> retro: must-fix が空
retro --> cleanup
review --> [*]
fix --> [*]
cleanup --> [*]
retro --> [*]
EOF
)"
if [[ "$got_lines" != "$expected_lines" ]]; then
  diff -u <(printf '%s\n' "$expected_lines") <(printf '%s\n' "$got_lines") >&2 || true
  fail "mermaid block lines differ"
fi

echo "test-readme-session-flow: OK"
