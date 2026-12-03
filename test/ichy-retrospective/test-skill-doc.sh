#!/usr/bin/env bash
# SKILL.md と new-retro-file.sh の usage が、同一セッション判定の実際の挙動を
# 説明していることの契約テスト。文字列契約なので grep -qF で固定する。
# 対象の挙動: session_id の一致 / 旧 RETRO の sources 交差 / 開始点が増減しても1本。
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

# 判定: 名前と ID は初回で固定され、開始点が増減しても同じ RETRO に寄る
need '開始点が後から増減しても' 'the fixed-start-point rule'
need '`session_date` も初回の値のまま' 'the fixed session date'
need '`--force` は同じセッションの再蒸留にだけ効き' 'the --force scope'
need '既知の限界' 'the legacy sources limitation'

# 旧挙動（開始日が違えば別 RETRO、--force は無条件の上書き）が戻っていない
forbid '同じ slug でも開始日が違えば別の RETRO' 'the superseded naming rule'
forbid '`--force`（既存 RETRO の上書き）' 'the superseded --force scope'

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
need_usage 'is matched by the intersection of its `sources`' 'the legacy sources rule'
forbid_usage 'overwrite an existing RETRO (default: skip it)' 'the superseded --force scope'

echo "test-skill-doc: OK"
