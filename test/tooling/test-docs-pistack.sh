#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

fail() {
  echo "test-docs-pistack: FAIL: $*" >&2
  exit 1
}

has() {
  grep -qF -- "$2" "$1" || fail "$1 should mention: $2"
}

lacks() {
  if grep -qF -- "$2" "$1"; then
    fail "$1 still has the old wording: $2"
  fi
}

canonical='保存先は `<cwd>/.pistack/sessions/`。ディレクトリは書き込み側が自動作成する。スキルは git add も .gitignore も書かない。追跡したファイルは cleanup が既定で消さない（`--allow-tracked` で削除できる）。'
for doc in \
  README.md \
  skills/ichy-review/SKILL.md \
  skills/ichy-execute/SKILL.md \
  skills/ichy-ask/SKILL.md \
  skills/ichy-fix/SKILL.md \
  skills/ichy-cleanup/SKILL.md \
  skills/ichy-mode/SKILL.md
do
  has "$doc" "$canonical"
  lacks "$doc" '追跡しないなら、そのリポジトリの .gitignore'
  lacks "$doc" '追跡するかは各リポジトリの判断'
done

for doc in README.md skills/*/SKILL.md; do
  lacks "$doc" 'NEW_REVIEW_TMP_DIR'
  lacks "$doc" 'LIST_FINDINGS_TMP_DIR'
  lacks "$doc" 'CLEANUP_REVIEWS_TMP_DIR'
done
for doc in skills/*/SKILL.md; do
  lacks "$doc" 'tmp/pistack'
done
for script in \
  skills/ichy-review/scripts/new-review-file.sh \
  skills/ichy-execute/scripts/new-spec-file.sh \
  skills/ichy-ask/scripts/new-ask-file.sh \
  skills/ichy-fix/scripts/list-findings.sh \
  skills/ichy-cleanup/scripts/cleanup-reviews.sh
do
  lacks "$script" 'tmp/pistack'
  lacks "$script" 'NEW_REVIEW_TMP_DIR'
  lacks "$script" 'LIST_FINDINGS_TMP_DIR'
  lacks "$script" 'CLEANUP_REVIEWS_TMP_DIR'
  has "$script" '<cwd>/.pistack/sessions'
done

lacks README.md 'git 管理は任意'
lacks README.md 'git 管理外'
lacks README.md '追跡しないなら、そのリポジトリの .gitignore'
has README.md 'pdir=.pistack/sessions'
has README.md '`tmp/pistack` に残したファイルは読まれず、`mv tmp/pistack/* .pistack/sessions/` で連番は維持される。'
# bash 3.2 のイメージは BusyBox grep で、grep -o は1行に1件しか出さない。
tmp_hits=0
while IFS= read -r line || [[ -n "$line" ]]; do
  rest="$line"
  while [[ "$rest" == *tmp/pistack* ]]; do
    tmp_hits=$((tmp_hits + 1))
    rest="${rest#*tmp/pistack}"
  done
done < README.md
[[ "$tmp_hits" -eq 2 ]] || fail "README.md should mention tmp/pistack only in the leftover sentence (got $tmp_hits)"
lacks README.md 'カレントの `tmp/pistack/`'
lacks README.md '実行ディレクトリに `tmp/` があれば'

line64="$(sed -n '64p' shared/hosts.md)"
line104="$(sed -n '104p' shared/hosts.md)"
[[ "$line64" == *'.pistack/'* ]] || fail "shared/hosts.md line 64 should name .pistack/"
[[ "$line64" != *'tmp/pistack'* ]] || fail "shared/hosts.md line 64 must not name tmp/pistack"
[[ "$line104" == *'tmp/pistack/2026-12-02-q3-ネスト禁止のtools-001.md'* ]] ||
  fail "shared/hosts.md line 104 should keep the historical citation"
host_hits="$(grep -nF 'tmp/pistack' shared/hosts.md)"
host_n="$(printf '%s\n' "$host_hits" | grep -c . || true)"
[[ "$host_n" -eq 1 ]] || fail "shared/hosts.md should mention tmp/pistack once (got $host_n)"
[[ "$host_hits" == 104:* ]] || fail "the only tmp/pistack mention in shared/hosts.md should be line 104 (got $host_hits)"

has skills/ichy-execute/SKILL.md 'YYYY-MM-DD-<slug>-<NNN>-SPEC.md'
has README.md 'YYYY-MM-DD-<slug>-<NNN>-SPEC.md'
lacks skills/ichy-execute/SKILL.md 'docs/specs/YYYY-MM-DD-<slug>.md'
lacks README.md 'docs/specs/YYYY-MM-DD-<slug>.md'
lacks skills/ichy-execute/SKILL.md '5. <cwd>/docs/specs (created)'

has README.md 'docs/specs'
has README.md '自動移行されない'
has README.md '--dir docs/specs'

has README.md '最大60文字'
has skills/ichy-review/SKILL.md '最大60文字'
has skills/ichy-review/SKILL.md '既定の対象から除く'
has skills/ichy-execute/SKILL.md '最大60文字'

has skills/ichy-ask/SKILL.md 'YYYY-MM-DD-<slug>-<NNN>-ASK.md'
has skills/ichy-ask/SKILL.md '最大60文字'
has skills/ichy-ask/SKILL.md '共有連番'
has README.md 'YYYY-MM-DD-<slug>-<NNN>-ASK.md'
has skills/ichy-ask/SKILL.md 'append-ask-answer.sh'
has skills/ichy-ask/SKILL.md 'finalize-ask.sh'
has README.md 'append-ask-answer.sh'
has README.md 'finalize-ask.sh'
has skills/ichy-ask/SKILL.md '最初の質問より前に'
grep -qxF -- '### ichy-ask' README.md || fail "README.md should mention: ### ichy-ask"
q_block_elements() {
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
has README.md 'newer SPEC pending review'
has README.md 'session has newer SPEC pending review'
has README.md 'すべて `superseded`'
has skills/ichy-cleanup/SKILL.md 'newer SPEC pending review'
has skills/ichy-cleanup/SKILL.md 'すべて `superseded`'
has skills/ichy-cleanup/SKILL.md '`NNN` の数値順'
has README.md '`NNN` の数値順'
lacks README.md 'REVIEW が1件もない SPEC のみのセッションは削除しない'
lacks README.md '未レビューの SPEC（SPEC のみのセッション、または'
lacks skills/ichy-cleanup/SKILL.md 'SPEC-only sessions are never touched'
lacks skills/ichy-cleanup/SKILL.md '**SPEC だけのセッションは削除しない。**'
lacks skills/ichy-review/SKILL.md 'SPEC のみのセッション、より新しい SPEC は削除対象にならない'
has skills/ichy-review/SKILL.md 'SPEC がまとめて削除'
has skills/ichy-fix/SKILL.md 'SPEC ごと削除'
has skills/ichy-fix/SKILL.md 'SPEC の `状態` は解決判定に使わない'
lacks skills/ichy-review/SKILL.md '全レポートが解決済みになったら'
lacks skills/ichy-fix/SKILL.md '削除する（`open` が残るレポートは対象外）'
lacks README.md '削除対象は `*-REVIEW.md` のみ'
lacks README.md '`*-SPEC.md` は一覧にも削除対象にも出ず'
lacks skills/ichy-cleanup/SKILL.md '削除対象は `*-REVIEW.md` のみ'
lacks skills/ichy-cleanup/SKILL.md '`*-SPEC.md` は対象外'

has README.md 'YYYY-MM-DD-<slug>-<NNN>-REVIEW.md'
has README.md '*-REVIEW.md'
has skills/ichy-review/SKILL.md 'YYYY-MM-DD-<slug>-<NNN>-REVIEW.md'
has skills/ichy-fix/SKILL.md '*-REVIEW.md'
has skills/ichy-cleanup/SKILL.md 'YYYY-MM-DD-<slug>-<NNN>-REVIEW.md'
has skills/ichy-mode/SKILL.md '*-REVIEW.md'

for doc in README.md skills/ichy-review/SKILL.md; do
  has "$doc" '旧形式'
  has "$doc" 'リネーム'
done
lacks README.md 'ファイル名: `YYYY-MM-DD-REVIEW-'

for script in \
  skills/ichy-review/scripts/new-review-file.sh \
  skills/ichy-fix/scripts/list-findings.sh \
  skills/ichy-cleanup/scripts/cleanup-reviews.sh; do
  has "$script" '*-REVIEW.md'
  if grep -nE '(for [A-Za-z_]+ in|files=\()[^#]*-REVIEW-\*\.md' "$script" >/dev/null; then
    fail "$script scans legacy report globs"
  fi
done

has skills/ichy-cleanup/SKILL.md '明示パス'
has skills/ichy-cleanup/SKILL.md 'not a report name'
has README.md 'not a report name'
lacks skills/ichy-cleanup/SKILL.md '明示パスを渡したときを除く'

for doc in README.md skills/ichy-setup/SKILL.md; do
  has "$doc" '--inherit'
  has "$doc" 'role_field=inherit'
done

echo "test-docs-pistack: OK"
