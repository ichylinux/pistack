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

canonical='保存先は `<cwd>/.pistack/sessions/`。ディレクトリは書き込み側が自動作成する。`.pistack/.gitignore` は ichy-mode の起動時にだけ作る。ほかでは git add も .gitignore も書かない。cleanup は git 管理下かどうかを削除条件にしない。'
for doc in \
  skills/ichy-review/SKILL.md \
  skills/ichy-execute/SKILL.md \
  skills/ichy-ask/SKILL.md \
  skills/ichy-fix/SKILL.md \
  skills/ichy-cleanup/SKILL.md \
  skills/ichy-mode/SKILL.md
do
  has "$doc" "$canonical"
  lacks "$doc" '--allow-tracked'
  lacks "$doc" '追跡しないなら、そのリポジトリの .gitignore'
  lacks "$doc" '追跡するかは各リポジトリの判断'
done

for doc in README.md README.en.md; do
  has "$doc" '.pistack/tmp/runs/<id>/queue'
  has "$doc" '.pistack/tmp/runs/<id>/summary.txt'
done
has README.md '対話が終わると同じ `ichy-durable` がそのまま無人の実行に入り'
has README.en.md 'continues into the unattended run as soon as the session ends'
has README.md 'チャットでは分割案の確認とフェーズごとの ASK 作成まで行い、続きは端末の `ichy-durable` で全フェーズを queue に入れて進める。'
has README.md 'フェーズに分けた依頼は全フェーズを番号順に queue へ入れる'
has README.en.md 'chat only confirms the split plan and creates an ASK for each phase; then run `ichy-durable` in a terminal to put all phases in the queue and work through them.'
lacks README.en.md 'That session finishes only the first phase'
has README.en.md 'Requests split into phases are all put in the queue in phase order'
lacks README.md 'そのセッションでは最初のフェーズだけを進め'
lacks README.md 'queue を作って終わる'
lacks README.en.md 'write the queue, and exit'
lacks README.md 'この対話ではサブエージェントも実装も起動せず、取得した claim をすべて解放する。'
lacks README.en.md 'This session starts neither workers nor implementation and releases every acquired claim.'
lacks README.md '## レイアウト'
lacks README.en.md '## Layout'
lacks README.md '### 記号の決まり方'
lacks README.en.md '### How the mark is chosen'
lacks README.md '「記号の決まり方」'
lacks README.en.md '"How the mark is chosen"'
lacks README.md '内部スキル8つ（`ichy-adr`'
lacks README.en.md 'The eight internal skills (`ichy-adr`'
lacks README.md 'Claude Code 向けの補足'
for doc in README.md README.en.md; do
  lacks "$doc" '.pistack/tmp/titles/'
  lacks "$doc" 'session-claim.sh'
  lacks "$doc" 'dispatch.sh'
  lacks "$doc" 'runner.log'
  lacks "$doc" 'ichy-autonomous'
done
has docs/durable.md '内部の設計であり、利用者向けの README には置かない。'
has docs/durable.en.md 'This is internal design and is not kept in the user-facing README.'
has docs/durable.md 'フェーズに分けた依頼は、全フェーズ固有の質問を先に済ませて全フェーズの ASK を `ready` にし、全フェーズを番号順に queue へ入れる。'
has docs/durable.md 'チャットで分割されて `in-progress` のまま残ったフェーズの ASK は、対話で一覧から番号を選んで準備する。'
has docs/durable.en.md 'Requests split into phases have their questions answered first, all of their ASKs are marked ready, and then all phases are put in the queue in phase order.'
has docs/durable.en.md 'Phase ASKs left in-progress by a split in chat are prepared in the interactive session by selecting them by number from the list.'
has docs/durable.md 'runner.log'
has docs/durable.en.md 'runner.log'
lacks README.en.md 'Notes for Claude Code'
has docs/setup.md '内部の設計であり、利用者向けの README には置かない。'
has docs/setup.en.md 'This is internal design and is not kept in the user-facing README.'
[[ -f docs/layout.md ]] || fail "docs/layout.md not found"
[[ -f docs/layout.en.md ]] || fail "docs/layout.en.md not found"
[[ -f docs/title-marks.md ]] || fail "docs/title-marks.md not found"
[[ -f docs/title-marks.en.md ]] || fail "docs/title-marks.en.md not found"
has docs/title-marks.md '# 記号の決まり方'
has docs/title-marks.en.md '# How the mark is chosen'
has docs/title-marks.md '内部の設計であり、利用者向けの README には置かない。'
has docs/title-marks.en.md 'This is internal design and is not kept in the user-facing README.'
has docs/title-marks.md 'self-step-start.sh'
has docs/title-marks.en.md 'self-step-start.sh'
has docs/title-marks.md '| Cursor | 対応 | 非対応（表示を知らせる hook が無い） | 非対応（同じ理由） |'
has docs/title-marks.en.md '| Cursor | Supported | Not supported (no hook reports that it is shown) | Not supported (same reason) |'
has shared/hosts.md 'docs/title-marks.md'
lacks shared/hosts.md 'README の「記号の決まり方」'
lacks README.md 'ctx.model'
lacks README.en.md 'ctx.model'
lacks README.md '/dev/tty'
lacks README.en.md '/dev/tty'
lacks README.md 'CSI 22 t'
lacks README.en.md 'CSI 22 t'
lacks README.md 'agent_settled'
lacks README.en.md 'agent_settled'
[[ -f docs/title.md ]] || fail "docs/title.md not found"
[[ -f docs/title.en.md ]] || fail "docs/title.en.md not found"
has docs/title.md '# タイトルの表示'
has docs/title.en.md '# Title display'
has docs/title.md '内部の設計であり、利用者向けの README には置かない。'
has docs/title.en.md 'This is internal design and is not kept in the user-facing README.'
has docs/title.md 'CSI 22 t'
has docs/title.en.md 'CSI 22 t'
has docs/title.md '/dev/tty'
has docs/title.en.md '/dev/tty'
has docs/title.md 'ctx.model'
has docs/title.en.md 'ctx.model'
has shared/hosts.md 'docs/title.md'
for doc in docs/layout.md docs/layout.en.md; do
  has "$doc" '.pistack/.gitignore'
  has "$doc" 'tmp/db/'
  has "$doc" 'sessions/'
  has "$doc" 'claims/'
done
has docs/layout.md '`.pistack/` 全体を Git に入れない利用者'
has docs/layout.en.md 'add `.pistack/` to their root `.gitignore`'
lacks README.md '.pistack/runs/'
lacks README.en.md '.pistack/runs/'
lacks README.md '.pistack/db/'
lacks README.en.md '.pistack/db/'
lacks README.md '.pistack/.gitignore'
lacks README.en.md '.pistack/.gitignore'
lacks README.md 'tmp/db/'
lacks README.en.md 'tmp/db/'

has skills/ichy-cleanup/SKILL.md '`--apply` で削除に成功した追跡ファイルは、cleanup が `chore(cleanup): 完了した ichy セッションを削除` として1コミットにまとめる。未追跡の削除はコミットしない。`git rev-parse --show-toplevel` が失敗する（リポジトリ外）ときはコミットせず、エラーにもしない。ドライランでは HEAD も index も動かさない。'
lacks skills/ichy-cleanup/SKILL.md '未コミット変更（` D`）として残る'

retro_adr004="$(awk '
  /^## ADR-004 / { on = 1; next }
  /^## / && on { exit }
  on && /^- 影響:/ { print; exit }
' .pistack/adr/retrospective.md)"
[[ -n "$retro_adr004" ]] || fail "retrospective ADR-004 impact line missing"
case "$retro_adr004" in
  *'`KEEP`（git 追跡）'*) fail "retrospective ADR-004 impact still says git-tracked KEEP" ;;
esac
case "$retro_adr004" in
  *'`DELETE` に加え、`no RETRO` の `KEEP` も蒸留対象として読む'*) ;;
  *) fail "retrospective ADR-004 impact should read no RETRO KEEP as a distillation target" ;;
esac
case "$retro_adr004" in
  *'git 追跡は削除条件ではない'*) ;;
  *) fail "retrospective ADR-004 impact should say git tracking is not a delete condition" ;;
esac
lacks .pistack/adr/retrospective.md '`KEEP`（git 追跡）'
lacks skills/ichy-retrospective/SKILL.md 'git 追跡のため KEEP'
has skills/ichy-retrospective/SKILL.md '解決済みだが RETRO がまだ無いため KEEP になるセッション。未保存の RETRO は削除を止めるだけで、蒸留は止めない'

retro_adr004_decision="$(awk '
  /^## ADR-004 / { on = 1; next }
  /^## / && on { exit }
  on && /^- 決定:/ { print; exit }
' .pistack/adr/retrospective.md)"
[[ -n "$retro_adr004_decision" ]] || fail "retrospective ADR-004 decision line missing"
case "$retro_adr004_decision" in
  *'no RETRO` で `KEEP` になるセッション'*) ;;
  *) fail "retrospective ADR-004 decision should include no RETRO KEEP sessions" ;;
esac
case "$retro_adr004_decision" in
  *'`DELETE` 行と `no RETRO` の `KEEP` 行を読む'*) ;;
  *) fail "retrospective ADR-004 decision should enumerate DELETE and no RETRO KEEP lines" ;;
esac
lacks .pistack/adr/retrospective.md 'DELETE 行を読むだけにする'

for doc in README.md skills/*/SKILL.md; do
  lacks "$doc" 'NEW_REVIEW_TMP_DIR'
  lacks "$doc" 'LIST_FINDINGS_TMP_DIR'
  lacks "$doc" 'CLEANUP_REVIEWS_TMP_DIR'
done
for doc in skills/*/SKILL.md; do
  [[ "$doc" == "skills/ichy-review/SKILL.md" ]] && continue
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
lacks skills/ichy-review/SKILL.md 'pdir=.pistack/sessions'
has skills/ichy-review/SKILL.md '`tmp/pistack` に残したファイルは読まれず、`mv tmp/pistack/* .pistack/sessions/` で連番は維持される。'
review_tmp="$(grep -o -- 'tmp/pistack' skills/ichy-review/SKILL.md | wc -l | tr -d ' ')"
[[ "$review_tmp" -eq 2 ]] || fail "ichy-review SKILL.md should mention tmp/pistack only in the leftover sentence (got $review_tmp)"
readme_tmp="$(grep -o -- 'tmp/pistack' README.md | wc -l | tr -d ' ' || true)"
[[ "${readme_tmp:-0}" -eq 0 ]] || fail "README.md should not mention tmp/pistack (got $readme_tmp)"
lacks README.md 'カレントの `tmp/pistack/`'
lacks README.md '実行ディレクトリに `tmp/` があれば'

# 行番号は文書の追記で動くので、内容で確かめる（セッション採番の行は .pistack/ を名指し、tmp/pistack を名指さない）。
sessions_line="$(grep -F '`.pistack/sessions/` の採番' shared/hosts.md || true)"
[[ "$sessions_line" == *'.pistack/'* ]] || fail "shared/hosts.md session numbering line should name .pistack/"
[[ "$sessions_line" != *'tmp/pistack'* ]] || fail "shared/hosts.md session numbering line must not name tmp/pistack"
grep -qF 'tmp/pistack/2026-12-02-q3-ネスト禁止のtools-001.md' shared/hosts.md ||
  fail "shared/hosts.md should keep the historical citation"
host_hits="$(grep -nF 'tmp/pistack' shared/hosts.md)"
host_n="$(printf '%s\n' "$host_hits" | grep -c . || true)"
[[ "$host_n" -eq 1 ]] || fail "shared/hosts.md should mention tmp/pistack once (got $host_n)"
[[ "$host_hits" == *'tmp/pistack/2026-12-02-q3-ネスト禁止のtools-001.md'* ]] || fail "the only tmp/pistack mention in shared/hosts.md should be the historical nesting-guard citation (got $host_hits)"

has skills/ichy-execute/SKILL.md 'YYYY-MM-DD-<slug>-<NNN>-SPEC.md'
lacks skills/ichy-execute/SKILL.md 'docs/specs/YYYY-MM-DD-<slug>.md'
lacks README.md 'docs/specs/YYYY-MM-DD-<slug>.md'
lacks skills/ichy-execute/SKILL.md '5. <cwd>/docs/specs (created)'

has skills/ichy-execute/SKILL.md 'docs/specs'
has skills/ichy-execute/SKILL.md '自動移行されない'
has skills/ichy-execute/SKILL.md '--dir docs/specs'
has skills/ichy-review/SKILL.md '最大40文字'
has skills/ichy-review/SKILL.md '既定の対象から除く'
has skills/ichy-execute/SKILL.md '最大40文字'

has skills/ichy-ask/SKILL.md 'YYYY-MM-DD-<slug>-<NNN>-ASK.md'
has skills/ichy-ask/SKILL.md '最大40文字'
has skills/ichy-ask/SKILL.md '共有連番'
has skills/ichy-ask/SKILL.md 'append-ask-answer.sh'
has skills/ichy-ask/SKILL.md 'finalize-ask.sh'
has skills/ichy-ask/SKILL.md '最初の質問より前に'
has skills/ichy-cleanup/SKILL.md '*-ASK.md'

lacks README.md 'レポート保存先: 実行ディレクトリに `tmp/` があれば `tmp/`、なければ `/tmp/`'
lacks README.md '既定の対象: カレントの `tmp/`（無ければ `/tmp/`）で最新の'
lacks README.md 'カレントの `tmp/` 配下のみ（`tmp/` が無いときだけ `/tmp/`）'
lacks README.md 'サブエージェントのレポートはそのディレクトリの `tmp/` に出る'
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
lacks skills/ichy-mode/SKILL.md 'サブエージェントのレポートはそのディレクトリの `tmp/` に出る'

has skills/ichy-cleanup/SKILL.md '*-SPEC.md'
has skills/ichy-mode/SKILL.md '*-SPEC.md'
has skills/ichy-cleanup/SKILL.md 'spec only; no REVIEW in session'
has skills/ichy-cleanup/SKILL.md '[REVIEW]'
has skills/ichy-cleanup/SKILL.md '[SPEC]'
has skills/ichy-cleanup/SKILL.md 'file(s)'
has skills/ichy-cleanup/SKILL.md 'セッション全体'
has skills/ichy-cleanup/scripts/cleanup-reviews.sh '*-SPEC.md'
has skills/ichy-cleanup/SKILL.md 'nothing to delete'
has skills/ichy-cleanup/SKILL.md 'ignoring'
has skills/ichy-cleanup/SKILL.md '解決判定には使わない'
has skills/ichy-cleanup/SKILL.md 'newer SPEC pending review'
has skills/ichy-cleanup/SKILL.md 'session has newer SPEC pending review'
has skills/ichy-cleanup/SKILL.md 'すべて `superseded`'
has skills/ichy-cleanup/SKILL.md '`NNN` の数値順'
has skills/ichy-cleanup/SKILL.md 'SPEC / REVIEW が1件も無い ASK だけの slug'
has skills/ichy-cleanup/SKILL.md 'ASK not done (status='
lacks skills/ichy-cleanup/SKILL.md 'ASK だけの slug（SPEC / REVIEW が無い）は探索しない'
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

has skills/ichy-review/SKILL.md 'YYYY-MM-DD-<slug>-<NNN>-REVIEW.md'
has skills/ichy-fix/SKILL.md '*-REVIEW.md'
has skills/ichy-cleanup/SKILL.md 'YYYY-MM-DD-<slug>-<NNN>-REVIEW.md'
has skills/ichy-mode/SKILL.md '*-REVIEW.md'

has skills/ichy-review/SKILL.md '旧形式'
lacks skills/ichy-review/SKILL.md 'リネーム'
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
lacks skills/ichy-cleanup/SKILL.md '明示パスを渡したときを除く'

has skills/ichy-setup/SKILL.md '一覧なし'
lacks skills/ichy-setup/SKILL.md 'role_field=inherit'

intro_name=""
intro_lines=0
intro_body=""
intro_in=0
intro_seen=0
flush_intro() {
  [[ -n "$intro_name" ]] || return 0
  intro_seen=1
  [[ "$intro_lines" -le 8 ]] || fail "README ### $intro_name is a manual ($intro_lines non-empty lines, max 8)"
  case "$intro_body" in
    *"skills/${intro_name}/SKILL.md"*) ;;
    *) fail "README ### $intro_name should link to skills/$intro_name/SKILL.md" ;;
  esac
  case "$intro_body" in
    *'```'*) fail "README ### $intro_name should not contain a code block" ;;
  esac
}
while IFS= read -r intro_line || [[ -n "$intro_line" ]]; do
  if [[ "$intro_line" == "## スキル一覧" ]]; then
    intro_in=1
    continue
  fi
  [[ "$intro_in" -eq 1 ]] || continue
  if [[ "$intro_line" == "## "* ]]; then
    break
  fi
  if [[ "$intro_line" == "### "* ]]; then
    flush_intro
    intro_name="${intro_line#\#\#\# }"
    intro_lines=0
    intro_body=""
    continue
  fi
  [[ -n "$intro_name" ]] || continue
  intro_body="${intro_body}${intro_line}
"
  case "$intro_line" in
    *[![:space:]]*) intro_lines=$((intro_lines + 1)) ;;
  esac
done < README.md
flush_intro
[[ "$intro_seen" -eq 1 ]] || fail "README skill list has no entries"

diagram_md="${DOCS_PISTACK_DIAGRAM:-.pistack/adr/diagram.md}"
adr004_impact="$(awk '
  /^## ADR-004 / { on = 1; next }
  /^## / && on { exit }
  on && /^- 影響:/ { print; exit }
' "$diagram_md")"
[[ -n "$adr004_impact" ]] || fail "ADR-004 impact line missing in $diagram_md"
case "$adr004_impact" in
  *7依頼*) fail "ADR-004 impact line contains 7依頼" ;;
esac
case "$adr004_impact" in
  *ラベル*) fail "ADR-004 impact line contains ラベル" ;;
esac
case "$adr004_impact" in
  *9本*) ;;
  *) fail "ADR-004 impact line should mention 9本" ;;
esac

if [[ -z "${DOCS_PISTACK_DIAGRAM:-}" ]]; then
  work="$(mktemp -d)"
  trap 'rm -rf "$work"' EXIT
  awk '
    /^## ADR-004 / { on = 1 }
    /^## / && !/^## ADR-004 / { on = 0 }
    on && /^- 影響:/ && !done {
      print "- 影響: 図の7依頼は、動かす順序と一致する。"
      done = 1
      next
    }
    { print }
  ' .pistack/adr/diagram.md >"$work/diagram.md"
  grep -qF -- '- 影響: 図の7依頼は、動かす順序と一致する。' "$work/diagram.md" \
    || fail "negative ADR-004 copy was not written"
  status=0
  DOCS_PISTACK_DIAGRAM="$work/diagram.md" bash "$0" >"$work/out" 2>"$work/err" || status=$?
  if [[ "$status" -ne 1 ]]; then
    cat "$work/err" >&2
    fail "old ADR-004 impact wording should exit 1 (got $status)"
  fi
  grep -qF '7依頼' "$work/err" || fail "old ADR-004 impact wording was not rejected for 7依頼"
  trap - EXIT
  rm -rf "$work"
fi

# サブエージェントを「子」「子エージェント」と呼ぶ旧表現が戻っていないこと。
# 別の意味の語、OS の子プロセス、呼び方の規則の文そのものは除いてから探す。
old_child_wording() { # <file> : 旧表現がある行を出す
  sed -E \
    -e 's/「子」「子エージェント」と呼ばない//g' \
    -e 's/帽子|様子|調子|拡張子|識別子|原子|子孫|子供|入れ子|親子|子プロセス//g' \
    -e 's/bash ツールが子に注入する|`PI_SESSION_ID` を子に注入する//g' \
    "$1" | grep -n '子'
}
for doc in README.md docs/*.md shared/*.md skills/*/SKILL.md; do
  if hit="$(old_child_wording "$doc")"; then
    fail "$doc calls a subagent 子: $hit"
  fi
done
wording_probe="$(mktemp)"
printf '子エージェントを起動する\n' >"$wording_probe"
old_child_wording "$wording_probe" >/dev/null || fail "wording check accepted 子エージェント"
printf '子はユーザに質問できない\n' >"$wording_probe"
old_child_wording "$wording_probe" >/dev/null || fail "wording check accepted 子"
printf '子プロセス、子孫、識別子\n' >"$wording_probe"
if old_child_wording "$wording_probe" >/dev/null; then
  fail "wording check rejected 子プロセス"
fi
rm -f "$wording_probe"
has skills/ichy-mode/SKILL.md 'サブエージェントは、ユーザへの文、タスク文、レポートでも「サブエージェント」と書き、「子」「子エージェント」と呼ばない。'

echo "test-docs-pistack: OK"
