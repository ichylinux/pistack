#!/usr/bin/env bash
# SKILL.md と new-retro-file.sh の usage が、同一セッション判定の実際の挙動を
# 説明していることの契約テスト。文字列契約なので grep -qF で固定する。
# 対象の挙動: session_id の一致 / 開始ファイルが残っていれば1本 /
# 新しい RETRO はセッションファイルを参照しない / 旧 RETRO の sources 交差。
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

# 手順: 同一セッションの条件と、別セッションの条件
need '`session_id`（`<slug>/<開始日>/<最小 NNN>`）が一致するか' 'the identifier match rule'
need '`sources` が交差するかで決める' 'the legacy sources rule'
need 'どちらも成り立たないときだけ別セッションとして扱う' 'the other-session condition'
need '`skip (other session): <path>`' 'the other-session message'
need '`refusing to overwrite another session`' 'the other-session refusal'

# 判定: 名前と ID は初回で固定され、同じ開始日の小さい NNN なら同じ RETRO に寄る
need '開始ファイルが残ったまま開始点が下がっても' 'the fixed-start-point rule'
need '同じ開始日でより小さい NNN の SPEC / REVIEW がまだ残っているか' 'the same-date start file rule'
need '新しい RETRO にセッションのファイルパスもファイル名も書かない' 'no session file references'
need '`session_date` も初回の値のまま' 'the fixed session date'
need '`--force` は同じセッションの再蒸留にだけ効き' 'the --force scope'
need '既知の限界' 'the legacy sources limitation'

# 理由が書けない決定は D-### にしない（ichy-adr は理由の無い決定を正典に書かない）
need '理由がセッションから書けない決定は `D-###` にしない' 'the reasonless decision rule'
need '理由が書けない決定を `D-###` にすること' 'the reasonless decision prohibition'
forbid '書けない項目は空欄で残す。' 'the old blank-field rule for every item'

# 別開始日（別の日付の SPEC）は別ファイル。SPEC の無い日の REVIEW は続き。
# 恒久的な契約なので SKILL.md だけを読む（セッション配下の SPEC は cleanup で消える）。
for phrase in \
  '同 slug でもセッション開始日が違えば別ファイルになる' \
  '別の日付で始まった同 slug の別セッションを上書きしない' \
  '同じ日付でより小さい NNN が後から足されたときだけ' \
  'その日付に SPEC が無い、より後の REVIEW は直前のセッションの続きであり' \
  '別の日付の SPEC は別セッションの開始であり'
do
  need "$phrase" "the start-date rule"
done
need '残っている SPEC / REVIEW のうち最小 NNN の日付と NNN' 'the legacy recovery value'
for phrase in \
  'すべての ASK が `status: done` のときだけセッションとして対象になる' \
  '最古の ASK の日付を開始日とし' \
  'SPEC / REVIEW が無いセッションでは ASK）'
do
  need "$phrase" "the ASK-only start rule"
done
need 'その ASK の `title` が RETRO のタイトルになる' 'the ASK-only title rule'
need 'frontmatter に `session_id` を手で足してから `--force` する' 'legacy start-file recovery'
need '対象の日付に限らず、同じ slug の SPEC / REVIEW から探す' 'legacy recorded-date lookup'
need '各 TARGET の直後の ASK 行だけを読む' 'per-session ASK rows'
need '別セッションの ASK は読まない' 'ASK stays with its session'
forbid '日付が変わるファイルは、その日付を開始日とする別の記録として扱う' 'splitting one session by date'

# 旧挙動（--force は無条件の上書き、本文へファイルを並べる）が戻っていない
forbid '`--force`（既存 RETRO の上書き）' 'the superseded --force scope'
forbid '読んだファイルは RETRO の「対象セッション」に並ぶ' 'listing session files in the RETRO'

# SKILL.md が引用する stderr の文言がスクリプトに実在する
for literal in 'skip (exists):' 'skip (other session):' 'refusing to overwrite another session'; do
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
need_usage "another session's RETRO is skipped, and rejected even with --force" 'the other-session refusal'
need_usage 'fixed by the first run' 'the fixed start point'
need_usage 'A RETRO without `session_id`' 'the legacy RETRO rule'
need_usage 'does not record session file paths' 'no session paths'
need_usage 'the recorded start SPEC or REVIEW is still present' 'the start file rule'
need_usage 'lower NNN on the same date' 'the same-date start point rule'
need_usage 'is matched by the intersection of its `sources`' 'the legacy sources rule'
forbid_usage 'overwrite an existing RETRO (default: skip it)' 'the superseded --force scope'

echo "test-skill-doc: OK"
