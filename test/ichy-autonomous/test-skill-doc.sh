#!/usr/bin/env bash
# ichy-autonomous の SKILL.md と HOSTS.md symlink の契約テスト（肯定・否定セット）。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SKILL="$ROOT/skills/ichy-autonomous/SKILL.md"
LINK="$ROOT/skills/ichy-autonomous/HOSTS.md"
DOC="$ROOT/shared/hosts.md"
MODE="$ROOT/skills/ichy-mode/SKILL.md"

tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-skill-doc: FAIL: $*" >&2
  exit 1
}

[[ -f "$SKILL" ]] || fail "missing $SKILL"
[[ -L "$LINK" ]] || fail "HOSTS.md is not a symlink"
[[ "$(readlink "$LINK")" == "../../shared/hosts.md" ]] || fail "unexpected HOSTS.md target: $(readlink "$LINK")"
[[ -e "$LINK" ]] || fail "HOSTS.md is dangling"
resolved="$(cd "$(dirname "$LINK")/$(dirname "$(readlink "$LINK")")" && pwd -P)/$(basename "$(readlink "$LINK")")"
[[ "$resolved" == "$DOC" ]] || fail "HOSTS.md resolves to $resolved, expected $DOC"

TRIGGERS=(
  '夜間実行'
  '夜間キュー'
  'まとめてキューに入れて'
  '寝ている間に進める準備'
  '複数タスクの仕込み'
  'ichy-durable の準備'
)

FORBIDDEN='(\bpi\b|\bcursor\b|\bclaude\b|\bCursor\b|\bClaude\b|\bTask\b|dispatch\.sh|cursor_model|claude_model|/skill:|(^|[[:space:]`])/ichy-[a-z]|run_in_background|subagent_type|ICHY_MODE_CURSOR_MODEL|ICHY_MODE_CLAUDE_MODEL|--cursor-model|--claude-model|--host|\[cursor\]|\[claude\]|ICHY_SETUP_HOST|PI_CODING_AGENT|PI_SESSION_ID|PI_MODEL|CLAUDECODE|TERM_PROGRAM|CURSOR_TRACE_ID|CURSOR_AGENT|CURSOR_SESSION_ID)'

check_autonomous_skill() { # <skill_md> <mode_md>
  local skill_file="$1" mode_file="$2"
  [[ -f "$skill_file" && -f "$mode_file" ]] || return 1

  grep -qF 'HOSTS.md' "$skill_file" || return 1
  grep -qF 'サブエージェントを起動しない' "$skill_file" || return 1
  grep -qF 'バックグラウンドプロセスを起動しない' "$skill_file" || return 1
  grep -qF 'claim を解放する' "$skill_file" || return 1
  grep -qF 'run-queue.sh create' "$skill_file" || return 1
  grep -qF 'request-menu.sh resolve' "$skill_file" || return 1
  grep -qF '別のタスクを選び直す' "$skill_file" || return 1
  grep -qF '外した slug は `run-queue.sh create` に渡さない' "$skill_file" || return 1
  grep -qF '全フェーズ固有の質問を番号順に聞き、全フェーズの ASK を `status: ready` にし、全フェーズを番号順に queue へ入れる' "$skill_file" || return 1
  grep -qF 'チャットで分割されて `in-progress` のまま残ったフェーズの ASK は、一覧から複数の番号' "$skill_file" || return 1
  grep -qF '選ばれた ASK の未回答の質問を選ばれた順に聞き、それぞれ `status: ready` にする' "$skill_file" || return 1
  grep -qF 'その節の「質問」「閉じ方」「進める範囲」「報告」をここに書く内容で置き換える。' "$skill_file" || return 1
  grep -qF '全フェーズ固有の質問より先に、対話で1回だけ聞く。' "$skill_file" || return 1
  grep -qF '回答はそのターンで全フェーズの ASK に記録し、聞いた質問をフェーズ1の未解決から外す。' "$skill_file" || return 1
  grep -qF '全 ASK を `in-progress` のまま残さず `ready` にし、端末で `ichy-durable` を実行する案内は出さない' "$skill_file" || return 1

  # ホスト固有語を含まない（HOSTS.md 参照行は除外して検査）
  local stripped
  stripped="$(awk '!/`HOSTS\.md`/' "$skill_file")"
  if grep -En "$FORBIDDEN" <<<"$stripped" >/dev/null; then
    return 1
  fi

  # セッションローカル ID を含まない
  if grep -E '(^|[^A-Za-z])[QR]-[0-9]{3}' "$skill_file" >/dev/null; then
    return 1
  fi

  # description: チャットのトリガー語を含まず、直接の入口ではないと書く
  local desc trig
  desc="$(grep -m1 '^description:' "$skill_file")" || return 1
  for trig in "${TRIGGERS[@]}"; do
    if grep -qF -- "$trig" <<<"$desc"; then
      return 1
    fi
  done
  grep -qF 'not a direct entry point' <<<"$desc" || return 1
  grep -qF '直接実行の入口ではない' "$skill_file" || return 1

  # 参照している `## <節名>` がすべて ichy-mode/SKILL.md に実在すること
  local refs ref count=0
  refs="$(awk '
    {
      line = $0
      while (match(line, /`## [^`]+`/)) {
        tok = substr(line, RSTART + 1, RLENGTH - 2)
        print tok
        line = substr(line, RSTART + RLENGTH)
      }
    }
  ' "$skill_file")"
  [[ -n "$refs" ]] || return 1
  while IFS= read -r ref; do
    [[ -n "$ref" ]] || continue
    count=$((count + 1))
    grep -qxF -- "$ref" "$mode_file" || return 1
  done <<<"$refs"
  (( count >= 5 )) || return 1
  return 0
}

# 肯定検査: 本番の SKILL.md が通る
check_autonomous_skill "$SKILL" "$MODE" || fail "production SKILL.md failed contract check"
if grep -qF '選ばなかった残りのフェーズの ASK は `in-progress` または `ready` のまま残し、queue には入れない' "$SKILL"; then
  fail "the old phase-split queue wording must be gone"
fi

# 否定検査1: 参照する ichy-mode の節名が実在しないコピーは落ちる
sed 's/`## セッショントーク`/`## 存在しないセッショントーク`/' "$SKILL" >"$tmpd/bad-heading.md"
if check_autonomous_skill "$tmpd/bad-heading.md" "$MODE"; then
  fail "checker accepted a nonexistent ichy-mode section heading"
fi

# 否定検査2: 参照見出しをすべて消したコピーは落ちる
sed 's/`## /`### /g' "$SKILL" >"$tmpd/no-headings.md"
if check_autonomous_skill "$tmpd/no-headings.md" "$MODE"; then
  fail "checker accepted SKILL.md with no referenced ichy-mode headings"
fi

# 否定検査3: 「サブエージェントを起動しない」を消したコピーは落ちる
sed 's/サブエージェントを起動しない/ワーカーを呼ばない/g' "$SKILL" >"$tmpd/no-child-ban.md"
if check_autonomous_skill "$tmpd/no-child-ban.md" "$MODE"; then
  fail "checker accepted SKILL.md missing サブエージェントを起動しない"
fi

# 否定検査4: 「バックグラウンドプロセスを起動しない」を消したコピーは落ちる
sed 's/バックグラウンドプロセスを起動しない/裏のジョブを動かさない/g' "$SKILL" >"$tmpd/no-bg-ban.md"
if check_autonomous_skill "$tmpd/no-bg-ban.md" "$MODE"; then
  fail "checker accepted SKILL.md missing バックグラウンドプロセスを起動しない"
fi

# 否定検査5: 「claim を解放する」を消したコピーは落ちる
sed 's/claim を解放する/所有権を戻す/g' "$SKILL" >"$tmpd/no-claim-release.md"
if check_autonomous_skill "$tmpd/no-claim-release.md" "$MODE"; then
  fail "checker accepted SKILL.md missing claim を解放する"
fi

# 否定検査6: ホスト固有の語を混ぜたコピーは落ちる
cp "$SKILL" "$tmpd/with-host-token.md"
printf '\n起動には dispatch.sh を使う。\n' >>"$tmpd/with-host-token.md"
if check_autonomous_skill "$tmpd/with-host-token.md" "$MODE"; then
  fail "checker accepted SKILL.md containing host-specific token"
fi

# 否定検査7: description にチャットのトリガー語を戻したコピーは、6語のどれでも落ちる
for trig in "${TRIGGERS[@]}"; do
  sed "/^description:/s/\$/ $trig/" "$SKILL" >"$tmpd/with-trigger.md"
  if check_autonomous_skill "$tmpd/with-trigger.md" "$MODE"; then
    fail "checker accepted description containing trigger: $trig"
  fi
done

# 否定検査8: description から not a direct entry point を消したコピーは落ちる
sed '/^description:/s/not a direct entry point/internal skill/' "$SKILL" >"$tmpd/no-entry-note.md"
if check_autonomous_skill "$tmpd/no-entry-note.md" "$MODE"; then
  fail "checker accepted description missing not a direct entry point"
fi

# 否定検査9: 本文から 直接実行の入口ではない を消したコピーは落ちる
sed 's/直接実行の入口ではない/入口ではない/g' "$SKILL" >"$tmpd/no-body-note.md"
if check_autonomous_skill "$tmpd/no-body-note.md" "$MODE"; then
  fail "checker accepted SKILL.md missing 直接実行の入口ではない"
fi

# 否定検査10: 選び直しの扱いを消したコピーは落ちる
sed 's/別のタスクを選び直す/別の候補を選ぶ/g' "$SKILL" >"$tmpd/no-reselect.md"
if check_autonomous_skill "$tmpd/no-reselect.md" "$MODE"; then
  fail "checker accepted SKILL.md missing 別のタスクを選び直す handling"
fi

# 案内している resolve のコマンドが、実際の request-menu.sh で動くこと
check_resolve_command() { # <skill_md>
  local cmd out ask="$tmpd/2026-01-01-alpha-001-ASK.md"
  cmd="$(grep -o '`bash <ichy-mode-dir>/scripts/request-menu\.sh resolve [^`]*`' "$1")" || return 1
  cmd="${cmd//\`/}"
  : >"$tmpd/empty"
  printf 'no open session\n' >"$tmpd/pick"
  printf '2026-01-01\tAlpha\t%s\n' "$ask" >"$tmpd/asks"
  bash "$ROOT/skills/ichy-mode/scripts/request-menu.sh" build --save "$tmpd/menu" \
    --pick-out "$tmpd/pick" --asks-out "$tmpd/asks" --retro-out "$tmpd/empty" \
    --retros-out "$tmpd/empty" --cleanup-out "$tmpd/empty" >/dev/null || return 1
  cmd="${cmd//<ichy-mode-dir>/$ROOT/skills/ichy-mode}"
  cmd="${cmd//<回答>/1}"
  cmd="${cmd//<一覧ファイル>/$tmpd/menu}"
  out="$(bash -c "$cmd" 2>/dev/null)" || return 1
  [[ "$out" == $'kind=ask\tslug=alpha\tpath='"$ask" ]]
}

check_resolve_command "$SKILL" || fail "documented resolve command does not run"

# 案内している build のコマンドが動き、対象外の行を一覧にも保存一覧にも出さないこと
check_build_command() { # <skill_md>
  local cmd out ask="$tmpd/2026-01-01-alpha-001-ASK.md"
  cmd="$(grep -o '`bash <ichy-mode-dir>/scripts/request-menu\.sh build [^`]*`' "$1")" || return 1
  cmd="${cmd//\`/}"
  printf 'busy\nbusy\treview-open\tfoo\t%s/2026-01-01-foo-001-REVIEW.md\th:o\n' "$tmpd" >"$tmpd/pick-busy"
  printf '2026-01-01\tAlpha\t%s\n' "$ask" >"$tmpd/asks"
  printf 'TARGET\tdone\tx\n' >"$tmpd/retro"
  printf 'x-RETRO.md\n' >"$tmpd/retros"
  printf 'DELETE [ASK][abandoned ] x\n' >"$tmpd/cleanup"
  cmd="${cmd//<ichy-mode-dir>/$ROOT/skills/ichy-mode}"
  cmd="${cmd//<一覧ファイル>/$tmpd/built}"
  cmd="$cmd --pick-out $tmpd/pick-busy --asks-out $tmpd/asks --retro-out $tmpd/retro --retros-out $tmpd/retros --cleanup-out $tmpd/cleanup"
  out="$(bash -c "$cmd" 2>/dev/null)" || return 1
  [[ "$out" == $'state=busy\n1\task\tタスクメモ「Alpha」（2026-01-01）\talpha\t'"$ask" ]] || return 1
  [[ "$(cat "$tmpd/built")" == "$out" ]]
}

check_build_command "$SKILL" || fail "documented build command lists out-of-scope rows"

# 否定検査: --kinds を落としたコピーは落ちる
sed 's/ --kinds ask,resume,session//' "$SKILL" >"$tmpd/no-kinds.md"
if check_build_command "$tmpd/no-kinds.md"; then
  fail "checker accepted a build command without --kinds"
fi

# 否定検査11: 存在しないオプションを案内するコピーは落ちる
sed 's/resolve --answer "<回答>" --from <一覧ファイル>/resolve --menu "<一覧ファイル>" --choice <回答>/' "$SKILL" >"$tmpd/bad-option.md"
if check_resolve_command "$tmpd/bad-option.md"; then
  fail "checker accepted a resolve command with nonexistent options"
fi

echo "test-skill-doc: OK"
