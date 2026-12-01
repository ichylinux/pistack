#!/usr/bin/env bash
# レポートの保存先・探索先が README と各 SKILL.md で揃っていることの契約テスト
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

fail() {
  echo "test-docs-tmp-pistack: FAIL: $*" >&2
  exit 1
}

has() { # <file> <needle>
  grep -qF -- "$2" "$1" || fail "$1 should mention: $2"
}

lacks() { # <file> <needle>
  if grep -qF -- "$2" "$1"; then
    fail "$1 still has the old wording: $2"
  fi
}

for skill in ichy-review ichy-fix ichy-cleanup ichy-mode; do
  has "skills/$skill/SKILL.md" 'tmp/pistack'
done
has README.md 'tmp/pistack'

# SPEC も REVIEW と同じ tmp/pistack/・同じ連番を使う（docs/specs の既定は廃止）
has skills/ichy-execute/SKILL.md 'tmp/pistack'
has skills/ichy-execute/SKILL.md 'YYYY-MM-DD-<slug>-<NNN>-SPEC.md'
has README.md 'YYYY-MM-DD-<slug>-<NNN>-SPEC.md'
lacks skills/ichy-execute/SKILL.md 'docs/specs/YYYY-MM-DD-<slug>.md'
lacks README.md 'docs/specs/YYYY-MM-DD-<slug>.md'
lacks skills/ichy-execute/SKILL.md '5. <cwd>/docs/specs (created)'

# 旧既定 docs/specs の SPEC は自動移行されない旨と移行手順を README に残す — R-002
has README.md 'docs/specs'
has README.md '自動移行されない'
has README.md '--dir docs/specs'

# slug の上限（60文字）を README と SPEC/REVIEW の SKILL.md に明記する — R-001
has README.md '最大60文字'
has skills/ichy-review/SKILL.md '最大60文字'
has skills/ichy-execute/SKILL.md '最大60文字'

# ASK も tmp/pistack/・同じ共有連番・同じ slug 上限を使う
has skills/ichy-ask/SKILL.md 'tmp/pistack'
has skills/ichy-ask/SKILL.md 'YYYY-MM-DD-<slug>-<NNN>-ASK.md'
has skills/ichy-ask/SKILL.md '最大60文字'
has skills/ichy-ask/SKILL.md '共有連番'
has README.md 'YYYY-MM-DD-<slug>-<NNN>-ASK.md'
# ASK の記録はスクリプト経由（チャットにだけ残る経路を塞ぐ）— 追記・確定の必須化
has skills/ichy-ask/SKILL.md 'append-ask-answer.sh'
has skills/ichy-ask/SKILL.md 'finalize-ask.sh'
has README.md 'append-ask-answer.sh'
has README.md 'finalize-ask.sh'
has skills/ichy-ask/SKILL.md '最初の質問より前に'
grep -qxF -- '### ichy-ask' README.md || fail "README.md should mention: ### ichy-ask"
# README と SKILL.md の Q ブロック要素語彙を集合比較する。
# テンプレート側は test/ichy-ask/test-new-ask-file.sh。002-REVIEW R-002
q_block_elements() { # <file> <marker>
  local file="$1" marker="$2" hits line rest
  hits="$(grep -cF -- "$marker" "$file" || true)"
  [[ "$hits" -eq 1 ]] || fail "$file should have exactly one Q-block element list, got $hits"
  line="$(grep -F -- "$marker" "$file")"
  rest="${line#*"$marker"}"
  case "$marker" in
    '`Q-###` ブロック:')
      rest="$(printf '%s\n' "$rest" | sed 's/）.*//' | sed 's/・/\n/g')"
      ;;
    '`Q-###` ブロックを追記する:')
      rest="$(printf '%s\n' "$rest" | sed 's/。.*//' | sed -e 's/`//g' -e 's/ \/ /\n/g')"
      ;;
    *)
      fail "unknown Q-block marker"
      ;;
  esac
  printf '%s\n' "$rest" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e '/^$/d' | sort -u
}
readme_q="$(q_block_elements README.md '`Q-###` ブロック:')"
skill_q="$(q_block_elements skills/ichy-ask/SKILL.md '`Q-###` ブロックを追記する:')"
[[ -n "$readme_q" && -n "$skill_q" ]] || fail "Q-block element list is empty"
if [[ "$readme_q" != "$skill_q" ]]; then
  printf 'README:\n%s\nSKILL.md:\n%s\n' "$readme_q" "$skill_q" >&2
  fail "Q-block element lists differ"
fi
# ASK は cleanup の探索・削除対象外（知識の記録）
has skills/ichy-cleanup/SKILL.md '*-ASK.md'
has README.md '*-ASK.md'

lacks README.md 'レポート保存先: 実行ディレクトリに `tmp/` があれば `tmp/`、なければ `/tmp/`'
lacks README.md '既定の対象: カレントの `tmp/`（無ければ `/tmp/`）で最新の'
lacks README.md 'カレントの `tmp/` 配下のみ（`tmp/` が無いときだけ `/tmp/`）'
lacks README.md '子のレポートはそのディレクトリの `tmp/` に出る'
lacks README.md '両方から数える'
lacks README.md '両方を1つの集合として'
lacks skills/ichy-review/SKILL.md '両方から数える'
lacks skills/ichy-review/SKILL.md '旧レポートはそのまま読める'
lacks skills/ichy-fix/SKILL.md 'と `tmp/`（旧）の両方を非再帰で探索'
lacks skills/ichy-cleanup/SKILL.md '両方をまたぐ'

lacks skills/ichy-review/SKILL.md '保存先はカレントの `tmp/` があればそこ、なければ `/tmp/`'
lacks skills/ichy-review/SKILL.md 'レポートは `tmp/` 配下に置く。'
lacks skills/ichy-fix/SKILL.md 'レポートは `tmp/` 配下のまま。'
lacks skills/ichy-cleanup/SKILL.md 'レポートはカレントの `tmp/` 配下のみ'
lacks skills/ichy-mode/SKILL.md '子のレポートはそのディレクトリの `tmp/` に出る'

# cleanup は同じセッションの SPEC も REVIEW と一緒に削除する — R-003
# （SPEC は指摘レポートではないので、解決判定と指摘件数には使わない）
has README.md '*-SPEC.md'
has skills/ichy-cleanup/SKILL.md '*-SPEC.md'
has skills/ichy-mode/SKILL.md '*-SPEC.md'
has README.md 'spec only; no REVIEW in session'
has README.md '[SPEC]'
has README.md 'file(s)'
has skills/ichy-cleanup/SKILL.md 'spec only; no REVIEW in session'
has skills/ichy-cleanup/SKILL.md '[REVIEW]'
has skills/ichy-cleanup/SKILL.md '[SPEC]'
has skills/ichy-cleanup/SKILL.md 'file(s)'
has skills/ichy-cleanup/SKILL.md 'セッション全体'
has skills/ichy-cleanup/scripts/cleanup-reviews.sh '*-SPEC.md'
has README.md 'nothing to delete'
has README.md 'ignoring'
has skills/ichy-cleanup/SKILL.md '解決判定には使わない'
# 未レビュー SPEC の KEEP 理由と全 SPEC `superseded` の削除ルールを固定する — R-004 / R-005
has README.md 'newer SPEC pending review'
has README.md 'session has newer SPEC pending review'
has README.md 'すべて `superseded`'
has skills/ichy-cleanup/SKILL.md 'newer SPEC pending review'
has skills/ichy-cleanup/SKILL.md 'すべて `superseded`'
has skills/ichy-cleanup/SKILL.md '`NNN` の数値順'
has README.md '`NNN` の数値順'
# SPEC のみのセッションを無条件に残す旧文言は禁止（全 SPEC `superseded` は削除対象）— R-004
lacks README.md 'REVIEW が1件もない SPEC のみのセッションは削除しない'
lacks README.md '未レビューの SPEC（SPEC のみのセッション、または'
lacks skills/ichy-cleanup/SKILL.md 'SPEC-only sessions are never touched'
lacks skills/ichy-cleanup/SKILL.md '**SPEC だけのセッションは削除しない。**'
lacks skills/ichy-review/SKILL.md 'SPEC のみのセッション、より新しい SPEC は削除対象にならない'
# 呼び出し側スキルも「REVIEW 解決で SPEC ごと削除・未レビュー SPEC は残す」に揃える — R-006
has skills/ichy-review/SKILL.md 'SPEC がまとめて削除'
has skills/ichy-fix/SKILL.md 'SPEC ごと削除'
has skills/ichy-fix/SKILL.md 'SPEC の `状態` は解決判定に使わない'
lacks skills/ichy-review/SKILL.md '全レポートが解決済みになったら'
lacks skills/ichy-fix/SKILL.md '削除する（`open` が残るレポートは対象外）'
lacks README.md '削除対象は `*-REVIEW.md` のみ'
lacks README.md '`*-SPEC.md` は一覧にも削除対象にも出ず'
lacks skills/ichy-cleanup/SKILL.md '削除対象は `*-REVIEW.md` のみ'
lacks skills/ichy-cleanup/SKILL.md '`*-SPEC.md` は対象外'

# レポート名は YYYY-MM-DD-<slug>-<NNN>-REVIEW.md（REVIEW は末尾）
has README.md 'YYYY-MM-DD-<slug>-<NNN>-REVIEW.md'
has README.md '*-REVIEW.md'
has skills/ichy-review/SKILL.md 'YYYY-MM-DD-<slug>-<NNN>-REVIEW.md'
has skills/ichy-fix/SKILL.md '*-REVIEW.md'
has skills/ichy-cleanup/SKILL.md 'YYYY-MM-DD-<slug>-<NNN>-REVIEW.md'
has skills/ichy-mode/SKILL.md '*-REVIEW.md'

# 旧形式は「探索されない・移行にはリネームが必要」と明記する（後方互換なし）。
# 旧形式名を移行手順として説明に含めるのは許可する（現行のファイル名として案内しない）。
for doc in README.md skills/ichy-review/SKILL.md; do
  has "$doc" '旧形式'
  has "$doc" 'リネーム'
done
lacks README.md 'ファイル名: `YYYY-MM-DD-REVIEW-'

# スクリプトは旧形式の glob を探索に使わない（旧形式の検出・ヒント表示は許可）
for script in \
  skills/ichy-review/scripts/new-review-file.sh \
  skills/ichy-fix/scripts/list-findings.sh \
  skills/ichy-cleanup/scripts/cleanup-reviews.sh; do
  has "$script" '*-REVIEW.md'
  if grep -nE '(for [A-Za-z_]+ in|files=\()[^#]*-REVIEW-\*\.md' "$script" >/dev/null; then
    fail "$script scans legacy report globs"
  fi
done

# 明示パスも新形式名が必要（cleanup は検証する。list-findings は読み取り専用で非対称）— R-012
has skills/ichy-cleanup/SKILL.md '明示パス'
has skills/ichy-cleanup/SKILL.md 'not a report name'
has README.md 'not a report name'
lacks skills/ichy-cleanup/SKILL.md '明示パスを渡したときを除く'

# 親継承の記録（--inherit と role_field=inherit）を README と ichy-setup の両方に書く
for doc in README.md skills/ichy-setup/SKILL.md; do
  has "$doc" '--inherit'
  has "$doc" 'role_field=inherit'
done

echo "test-docs-tmp-pistack: OK"
