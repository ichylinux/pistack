#!/usr/bin/env bash
# SKILL.md と new-retro-file.sh の usage が、同一セッション判定の実際の挙動を
# 説明していることの契約テスト。文字列契約なので grep -qF で固定する。
# 対象の挙動: sessions / session_id の一致 / 開始ファイルが残っていれば1本 /
# 新しい RETRO はセッションファイルを参照しない / 旧 RETRO の sources 交差 /
# 同じタイトルは1本（追記・統合・統合済みへの --force 拒否）。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SKILL="$ROOT/skills/ichy-retrospective/SKILL.md"
NR="$ROOT/skills/ichy-retrospective/scripts/new-retro-file.sh"

fail() {
  echo "test-skill-doc: FAIL: $*" >&2
  exit 1
}

need() { # <needle> <label>
  grep -qF -- "$1" "$SKILL" || fail "SKILL.md is missing $2: $1"
}

forbid() { # <needle> <label>
  if grep -qF -- "$1" "$SKILL"; then
    fail "SKILL.md still describes $2: $1"
  fi
}

[[ -f "$SKILL" ]] || fail "missing $SKILL"
[[ -x "$NR" ]] || fail "missing $NR"

# 手順: 記録済みの条件と、同じタイトルの後続セッションの扱い
need '`sessions`（無ければ `session_id`。値は `<slug>/<開始日>/<最小 NNN>`）が一致するか' 'the identifier match rule'
need '`sources` が交差するかで決める' 'the legacy sources rule'
need 'どちらも成り立たないときは同じタイトルの後続セッションとして追記する' 'the append condition'
need '`append: <path>`' 'the append message'
need '`merge: <from> -> <into>`' 'the merge message'
need '`refusing to overwrite a merged RETRO`' 'the merged RETRO refusal'
need '**同じタイトル（同じ slug）の RETRO は1本**' 'one RETRO per title'
need '既存の最大の `D-###` の次の番号から振る' 'decision numbering on append'
need '<最初のセッション開始日>-<slug>-RETRO.md' 'the first start date in the name'
need '| SPEC / REVIEW が解決済みで、最新の SPEC が `ready` でも `implementing` でもなく、`done` でない ASK が残る（cleanup は `ASK not done` で KEEP） | 対象 |' 'resolved sessions kept for an ASK that is not done'
need '| SPEC / REVIEW が解決済みで、最新の SPEC が `ready` か `implementing`（cleanup は `SPEC not implemented` で KEEP。ASK の `status` は問わない） | 対象外 |' 'unimplemented sessions'
need 'ただし、最新の SPEC が `ready` か `implementing` のセッションは、まだ実装が終わっていないので、ASK の `status` を問わず対象外である' 'the unimplemented input rule'
need '名指しでも、最新の SPEC（`superseded` を除く）が `ready` か `implementing` なら RETRO を作らず' 'the named unimplemented session rule'
if grep -qF -- '| SPEC / REVIEW が解決済みで、`done` でない ASK が残る（cleanup は `ASK not done` で KEEP） | 対象 |' "$SKILL"; then
  fail "SKILL.md still has the unqualified ASK row"
fi
need '`created` / `appended` / `skipped` / `failed`' 'the appended state'
need 'TARGET は slug ごとに1行' 'one TARGET per slug'
forbid '開始日の古い順に1つずつ処理し' 'oldest-first TARGET processing'
for phrase in 'fix-retro-start-date.sh' '--distilled' 'undistilled:' 'later-work:' 'RETRO date mismatch' 'multiple RETROs record a moved start date'; do
  need "$phrase" 'the date-fix contract'
done
forbid '`skip (other session): <path>`' 'the old other-session skip'
forbid '`refusing to overwrite another session`' 'the old other-session refusal'
forbid '開始日ごとに別の RETRO を作る' 'one RETRO per start date'
forbid '1セッション1ファイル' 'one RETRO per session'

# 判定: 名前と ID は初回で固定され、同じ開始日の小さい NNN なら同じ RETRO に寄る
need '開始ファイルが残ったまま開始点が下がっても' 'the fixed-start-point rule'
need '同じ開始日でより小さい NNN の SPEC / REVIEW がまだ残っているか' 'the same-date start file rule'
need '新しい RETRO にセッションのファイルパスもファイル名も書かない' 'no session file references'
need '`session_date` も初回の値のまま' 'the fixed session date'
need '`--force` は、そのセッションだけを記録した RETRO の再蒸留にだけ効く' 'the --force scope'
need '既知の限界' 'the legacy sources limitation'

# 理由が書けない決定は D-### にしない（ichy-adr は理由の無い決定を ADR に書かない）
need '理由がセッションから書けない決定は `D-###` にしない' 'the reasonless decision rule'
need '理由が書けない決定を `D-###` にすること' 'the reasonless decision prohibition'
forbid '書けない項目は空欄で残す。' 'the old blank-field rule for every item'

# 別開始日（別の日付の SPEC）は別セッションだが、同じタイトルなので同じ RETRO に追記する。
# SPEC の無い日の REVIEW は続き。
# 恒久的な契約なので SKILL.md だけを読む（セッション配下の SPEC は cleanup で消える）。
for phrase in \
  '同 slug でセッション開始日が違っても同じ RETRO に追記する' \
  '別の日付で始まった同 slug のセッションを上書きしない' \
  '同じ日付でより小さい NNN が後から足されたときだけ' \
  'RETRO の作成後に後日の SPEC / REVIEW が足されたときは'
do
  need "$phrase" "the start-date rule"
done
forbid '同 slug でもセッション開始日が違えば別ファイルになる' 'one RETRO per start date'
forbid '別の日付の SPEC は別セッションの開始' 'a SPEC on another date starting a session'
need '残っている SPEC / REVIEW のうち最小 NNN の日付と NNN' 'the legacy recovery value'
for phrase in \
  'すべての ASK が `status: done` のときだけセッションとして対象になる' \
  '最古の ASK の日付を開始日とし' \
  'SPEC / REVIEW が無いセッションでは ASK）'
do
  need "$phrase" "the ASK-only start rule"
done
need 'その ASK の `title` が新しく作る RETRO のタイトルになる' 'the ASK-only title rule'
need 'frontmatter に `session_id` を手で足してから `--force` する' 'legacy start-file recovery'
need '対象の日付に限らず、同じ slug の SPEC / REVIEW から探す' 'legacy recorded-date lookup'
need 'その直後の ASK 行（その slug の ASK すべて）を読む' 'per-slug ASK rows'
forbid '日付が変わるファイルは、その日付を開始日とする別の記録として扱う' 'splitting one session by date'
need 'エージェントが既存の `D-###` を振り直すこと（統合時にスクリプトが行う振り直しを除く）' 'renumbering is limited to the merge'
forbid 'RETRO の採番し直し' 'an unqualified ban on renumbering'
need '分割した RETRO があるときは統合してから拒否する' 'the --force merge order'

# 旧挙動（--force は無条件の上書き、本文へファイルを並べる）が戻っていない
forbid '`--force`（既存 RETRO の上書き）' 'the superseded --force scope'
forbid '読んだファイルは RETRO の「対象セッション」に並ぶ' 'listing session files in the RETRO'

# SKILL.md が引用する stderr の文言がスクリプトに実在する
for literal in 'skip (exists):' 'append:' 'merge:' 'refusing to overwrite a merged RETRO'; do
  grep -qF -- "$literal" "$NR" || fail "the script no longer prints a message SKILL.md quotes: $literal"
done

# usage: --force の範囲と session_id の意味（旧 RETRO は sources 判定）
usage_out="$("$NR" --help 2>&1)" || fail "--help must succeed"
need_usage() { # <needle> <label>
  [[ "$usage_out" == *"$1"* ]] || fail "usage is missing $2: $1"
}
forbid_usage() { # <needle> <label>
  [[ "$usage_out" != *"$1"* ]] || fail "usage still describes $2: $1"
}
need_usage 'overwrite the existing RETRO of the same session' 'the --force scope'
need_usage 'a merged RETRO is rejected' 'the merged RETRO refusal'
need_usage 'One title (slug) = one RETRO' 'one RETRO per title'
need_usage 'appended to the same RETRO' 'the append rule'
need_usage 'merged' 'the merge rule'
need_usage 'fixed by the first run' 'the fixed start point'
forbid_usage 'gets
its own file' 'one RETRO per start date'
need_usage 'A RETRO without `session_id`' 'the legacy RETRO rule'
need_usage 'does not record session file paths' 'no session paths'
need_usage 'the recorded start SPEC or REVIEW is still present' 'the start file rule'
need_usage 'lower NNN on the same date' 'the same-date start point rule'
need_usage 'is matched by the intersection of its `sources`' 'the legacy sources rule'
forbid_usage 'overwrite an existing RETRO (default: skip it)' 'the superseded --force scope'

echo "test-skill-doc: OK"
