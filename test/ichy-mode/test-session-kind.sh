#!/usr/bin/env bash
# feature / bugfix セッション種別の文書契約（AC-005〜AC-010）
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

fail() {
  echo "test-session-kind: FAIL: $*" >&2
  exit 1
}

has_text() {
  local haystack="$1" needle="$2" msg="$3"
  grep -qF -- "$needle" <<<"$haystack" || fail "$msg: $needle"
}

text_has_all_quiet() {
  local haystack="$1"
  shift
  local needle
  for needle; do
    grep -qF -- "$needle" <<<"$haystack" || return 1
  done
}

missing_text() {
  local haystack="$1" needle="$2" msg="$3"
  if grep -qF -- "$needle" <<<"$haystack"; then
    fail "$msg"
  fi
}

section_until() { # <file> <start-heading> <stop-heading>
  awk -v start="$2" -v stop="$3" '
    $0 == start { on = 1; next }
    on && $0 == stop { exit }
    on { print }
  ' "$1"
}

# --- lock block lives under Tests and UAT, not under bugfix viewpoints ---
for pair in \
  "skills/ichy-review/SKILL.md|## テストと UAT|## 不具合修正の追加観点|**テストリソースのロック**" \
  "skills/ichy-review/SKILL.en.md|## Tests and UAT|## Additional viewpoints for a bug fix|**Test resource locks**"; do
  IFS='|' read -r f start stop lock <<<"$pair"
  tests_uat="$(section_until "$f" "$start" "$stop")"
  add="$(section_until "$f" "$stop" "## 未完了セッション")"
  case "$f" in
    *.en.md) add="$(section_until "$f" "$stop" "## Unfinished sessions")" ;;
  esac
  has_text "$tests_uat" "$lock" "lock must be in Tests and UAT ($f)"
  missing_text "$add" "$lock" "lock must not be under bugfix viewpoints ($f)"
done

# *_SEC: 種別の節の中にある文（節の各行に1つ以上）。*_REF: 節の外の参照。
MODE_JA_SEC=(
  '種別は、確認の内容だけを切り替える。動かす順序、ループ、ゲートの判定は変えない。「依頼種別」（経路を決める）とは別。'
  '- 値: `bugfix`（不具合修正）は、既にある振る舞いが意図（仕様、文書、テスト、以前の動作）と違うのを直す作業。`feature`（機能追加）はそれ以外のすべて。両方を含むなら `bugfix`。'
  '- 対象: `実装して`、セッション完了、`仕様だけ先に` と、その再開。ほかの依頼では決めず、確認もしない。'
  '- 判断: PdM が、セッショントークの1のあとに、依頼と ASK の内容から決める。言葉の一致だけでは決めない。'
  '- 迷うときだけ、セッショントークの質問の一覧の先頭に種別の質問を入れる。選択肢は 1. `機能追加` 2. `不具合修正`。迷わないときは聞かない。'
  '- 質問できない経路（`ready` か `done` の ASK から始めるとき、再開）で迷うなら `feature` とする。'
  '- 記録: ASK があれば `## 前提` に `- 種別: <feature|bugfix>` を1行書く。閉じた ASK には書き足さない。フェーズに分けたときはフェーズごとに決めて各 ASK に書き、迷うものはそのフェーズの未決の質問に残す。'
  '- 読む順: 最新の SPEC の `kind`、ASK の `- 種別:`、上の判断。先にあるものを使い、決め直さない。`kind` の無い SPEC は `feature`。'
  '- 渡し方: SPEC を新しく作る `spec` / `execute` のタスク文に `種別:` を書く。`review` と `fix` には書かない（SPEC の `kind` を読む）。'
  '- 手動確認: `bugfix` で再現を自動化できず、手動確認が未実施で残っても、検証不足として再起動せず、ループも止めない。`残` に、その操作と合格条件を1行で書く。'
)
MODE_JA_REF=(
  'Issue の番号、セッションの種別、セッショントーク'
  'SPEC を新しく作るか `bugfix` なら `## セッションの種別`。'
  '`bugfix` では、次も一覧の候補にする。再現手順と環境'
  '種別: <spec と、SPEC を新しく作る execute だけ。feature または bugfix'
)

EXECUTE_JA_SEC=(
  'SPEC の `kind` が `bugfix` のときだけ、通常の手順に足して行う'
  'Phase 1 では、症状、期待する動作と根拠'
  '自動化できるかは、対象のプロジェクトのテストで症状を起こせるかで決める'
  '再現を自動化できるときは、次の順で行う'
  '直す前に再現テストを書いて実行し、失敗することを確かめる'
  '失敗の理由が、報告された症状と一致することも確かめる'
  '原因を直す。症状だけを隠さない'
  '同じ再現テストが成功することを確かめる'
  '回帰チェックをする。'
  '再現テストだけを写して失敗を確かめる'
  '再現を自動化できないときは、理由、再現手順、手動確認'
  '推測で直さない'
)
EXECUTE_JA_REF=(
  '種別。新しい SPEC では、タスクの `種別:`'
  'new-spec-file.sh "<仕様タイトル>" --kind <feature|bugfix>'
  '`kind: bugfix` のときは「不具合修正の追加手順」にも従う。'
  '検証が環境要因で実行できない（`bugfix` の手動確認の未実施は除く）'
)

REVIEW_JA_SEC=(
  '対象のセッションの最新の SPEC の `kind` が `bugfix` のときだけ、通常の観点に足して見る'
  '- 再現テスト:'
  '- 原因:'
  '- 回帰チェック:'
  '- 自動化できないとした理由:'
  'SPEC の「不具合の再現と回帰」'
  '自動化できるのに再現テストが無いとき'
  '記録が無いだけで、実行して失敗と成功を確かめられたときは、指摘にしない'
  '手動確認が未実施であることも指摘にしない'
  '修正前後の結果が空欄でも指摘にしない'
  'この観点の不足は `regression` にせず'
)
REVIEW_JA_REF=(
  '「不具合修正の追加観点」も見る。'
)

MODE_EN_SEC=(
  'separate from request kind'
  '`bugfix` (bug fix) is work that corrects behavior'
  'do not decide or ask about session kind'
  'After session talk step 1, the PdM decides'
  'put the kind question at the top'
  'On paths where you cannot ask'
  '- 種別: <feature|bugfix>'
  'Read order:'
  'Handoff:'
  'do not restart for insufficient verification'
)
MODE_EN_REF=(
  'Issue numbers, Session kind, Session talk'
  'When creating a new SPEC or for `bugfix`, `## Session kind`'
  'For `bugfix`, also list as candidates:'
  '種別: <only for spec, and for execute that creates a new SPEC. feature or bugfix. Otherwise omit the whole line>'
)

EXECUTE_EN_SEC=(
  'Do these only when the SPEC `kind` is `bugfix`'
  'In Phase 1, write symptom'
  'Decide whether automation is possible'
  'When repro can be automated, proceed in this order'
  'Before fixing, write and run the repro test'
  'Confirm the failure reason matches the reported symptom'
  'Fix the cause. Do not only hide the symptom'
  'Confirm the same repro test passes'
  'Run regression checks'
  'copy only the repro test into it'
  'When repro cannot be automated'
  'do not fix by guesswork'
)
EXECUTE_EN_REF=(
  'Session kind. For a new SPEC'
  'new-spec-file.sh "<spec title>" --kind <feature|bugfix>'
  'When `kind: bugfix`, also follow "Additional steps for a bug fix".'
  'except unperformed manual checks for `bugfix`'
)

REVIEW_EN_SEC=(
  'Use this only when the latest SPEC'
  '- Repro test:'
  '- Cause:'
  '- Regression check:'
  '- Reason automation was ruled out:'
  'copy only the repro test into it'
  'When automation is possible but there is no repro test'
  'When the record is missing but you ran'
  'do not raise a finding for missing automated tests or unperformed manual checks'
  'do not raise a finding for empty before/after results'
  'not re-review regression'
)
REVIEW_EN_REF=(
  'also use "Additional viewpoints for a bug fix"'
)

# 節の見出しから次の "## " の直前まで。見出しが無ければ空。
section_of() { # <text> <heading>
  awk -v start="$2" '
    $0 == start { on = 1; print; next }
    on && /^## / { exit }
    on { print }
  ' <<<"$1"
}

check_doc() { # <text> <heading> <sec-array-name> <ref-array-name>
  local sec sec_ref="$3[@]" ref_ref="$4[@]"
  sec="$(section_of "$1" "$2")"
  [[ -n "$sec" ]] || return 1
  text_has_all_quiet "$sec" "${!sec_ref}" || return 1
  text_has_all_quiet "$1" "${!ref_ref}" || return 1
}

check_mode_ja() { check_doc "$1" '## セッションの種別' MODE_JA_SEC MODE_JA_REF; }
check_execute_ja() {
  check_doc "$1" '## 不具合修正の追加手順' EXECUTE_JA_SEC EXECUTE_JA_REF || return 1
  [[ "$(grep -cF '「不具合修正の追加手順」にも従う。' <<<"$1")" -eq 2 ]]
}
check_review_ja() { check_doc "$1" '## 不具合修正の追加観点' REVIEW_JA_SEC REVIEW_JA_REF; }

check_mode_en() { check_doc "$1" '## Session kind' MODE_EN_SEC MODE_EN_REF; }
check_execute_en() {
  check_doc "$1" '## Additional steps for a bug fix' EXECUTE_EN_SEC EXECUTE_EN_REF || return 1
  [[ "$(grep -cF 'also follow "Additional steps for a bug fix".' <<<"$1")" -eq 2 ]]
}
check_review_en() { check_doc "$1" '## Additional viewpoints for a bug fix' REVIEW_EN_SEC REVIEW_EN_REF; }

check_mode_ja "$(cat skills/ichy-mode/SKILL.md)" || fail 'ichy-mode JA'
check_execute_ja "$(cat skills/ichy-execute/SKILL.md)" || fail 'ichy-execute JA'
check_review_ja "$(cat skills/ichy-review/SKILL.md)" || fail 'ichy-review JA'

mode_en="$(cat skills/ichy-mode/SKILL.en.md)"
execute_en="$(cat skills/ichy-execute/SKILL.en.md)"
review_en="$(cat skills/ichy-review/SKILL.en.md)"

check_mode_en "$mode_en" || fail 'ichy-mode EN'
check_execute_en "$execute_en" || fail 'ichy-execute EN'
check_review_en "$review_en" || fail 'ichy-review EN'

missing_text "$mode_en" '「依頼種別」（経路を決める）とは別' 'ichy-mode EN must not copy JA session-kind intro'
missing_text "$mode_en" '種別: <spec と' 'ichy-mode EN task template must describe 種別: in English'
missing_text "$execute_en" '「不具合修正の追加手順」' 'ichy-execute EN must not reference JA section name'
missing_text "$review_en" '「不具合修正の追加観点」' 'ichy-review EN must not reference JA section name in step 3'

# Phase 1 and Phase 2 each reference Additional steps (EN)
p1_en="$(awk '/^## Phase 1 /,/^## Phase 2 /' skills/ichy-execute/SKILL.en.md)"
p2_en="$(awk '/^## Phase 2 /,/^## Additional steps/' skills/ichy-execute/SKILL.en.md)"
has_text "$p1_en" 'also follow "Additional steps for a bug fix"' 'ichy-execute EN phase 1 ref'
has_text "$p2_en" 'also follow "Additional steps for a bug fix"' 'ichy-execute EN phase 2 ref'

# AC-010: 必須文を1つ消した写しでは検査が失敗する
ac010_without_should_fail() { # <file> <needle> <checker>
  local f="$1" needle="$2" checker="$3"
  local one
  one="$(grep -vF -- "$needle" "$f" || true)"
  if $checker "$one"; then
    return 0
  fi
  return 1
}

ac010_each() { # <file> <checker> <heading> <needle...>
  local f="$1" checker="$2" heading="$3" needle
  shift 3
  if $checker "$(grep -vxF -- "$heading" "$f")"; then
    fail "should fail without heading: $heading ($f)"
  fi
  for needle; do
    if ac010_without_should_fail "$f" "$needle" "$checker"; then
      fail "should fail without needle: $needle ($f)"
    fi
  done
}

ac010_each skills/ichy-mode/SKILL.md check_mode_ja '## セッションの種別' "${MODE_JA_SEC[@]}" "${MODE_JA_REF[@]}"
ac010_each skills/ichy-execute/SKILL.md check_execute_ja '## 不具合修正の追加手順' "${EXECUTE_JA_SEC[@]}" "${EXECUTE_JA_REF[@]}"
ac010_each skills/ichy-review/SKILL.md check_review_ja '## 不具合修正の追加観点' "${REVIEW_JA_SEC[@]}" "${REVIEW_JA_REF[@]}"
ac010_each skills/ichy-mode/SKILL.en.md check_mode_en '## Session kind' "${MODE_EN_SEC[@]}" "${MODE_EN_REF[@]}"
ac010_each skills/ichy-execute/SKILL.en.md check_execute_en '## Additional steps for a bug fix' "${EXECUTE_EN_SEC[@]}" "${EXECUTE_EN_REF[@]}"
ac010_each skills/ichy-review/SKILL.en.md check_review_en '## Additional viewpoints for a bug fix' "${REVIEW_EN_SEC[@]}" "${REVIEW_EN_REF[@]}"

one_ref_en="$(
  awk '/also follow .Additional steps for a bug fix./{ if (!d) { d = 1; next } } { print }' \
    skills/ichy-execute/SKILL.en.md
)"
[[ $(grep -cF 'also follow "Additional steps for a bug fix".' <<<"$one_ref_en") -eq 1 ]] ||
  fail 'one_ref_en should leave exactly one phase ref'
if check_execute_en "$one_ref_en"; then
  fail 'should fail when one EN phase ref removed'
fi

p1_only="$(
  awk '
    /^## Phase 1 / { p1 = 1 }
    /^## Phase 2 / { p1 = 0 }
    p1 && /also follow .Additional steps for a bug fix./ { next }
    { print }
  ' skills/ichy-execute/SKILL.en.md
)"
p1_block="$(awk '/^## Phase 1 /,/^## Phase 2 /' <<<"$p1_only")"
missing_text "$p1_block" 'also follow "Additional steps for a bug fix"' \
  'phase 1 EN ref strip must remove phase 1 line'
if check_execute_en "$p1_only"; then
  fail 'should fail when phase 1 EN ref removed (need 2 refs)'
fi

echo "test-session-kind: OK"