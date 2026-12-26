#!/usr/bin/env bash
# arena と非同期 dispatch の文書規則（AC-012）。HOSTS の run_in_background と、
# ichy-mode SKILL.md の arena の手順・回帰の打ち切りの順序を確かめる。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
HOSTS="$ROOT/shared/hosts.md"
MODE="$ROOT/skills/ichy-mode/SKILL.md"

fail() {
  echo "test-arena-doc: FAIL: $*" >&2
  exit 1
}

has() { # <file> <fixed string> <message>
  grep -qF -- "$2" "$1" || fail "$3"
}

# HOSTS: run_in_background の既定は false。true は arena の候補だけ。pi は使わない。
row="$(grep -F '| `run_in_background` |' "$HOSTS" || true)"
[[ -n "$row" ]] || fail "hosts.md has no run_in_background row"
[[ "$row" == *"使わない（\`dispatch.sh --async\` で並列）"* ]] || fail "pi row should use dispatch.sh --async: $row"
[[ "$row" == *"\`false\`（arena の候補だけ \`true\`）"* ]] || fail "Cursor / Claude should default to false and be true only for arena: $row"
has "$HOSTS" "run_in_background\` は既定 \`false\`" "hosts.md should state the default false"
has "$HOSTS" "例外は arena の候補" "hosts.md should name arena candidates as the only true case"
if grep -qF 'run_in_background` は常に `false`' "$HOSTS"; then
  fail "hosts.md still says run_in_background is always false"
fi
has "$HOSTS" "dispatch-await.sh" "hosts.md should document dispatch-await.sh"
has "$HOSTS" "--async" "hosts.md should document --async"

# ichy-mode: arena の節と手順、回帰の打ち切りとの順序
has "$MODE" "## arena" "ichy-mode SKILL.md needs the arena section"
has "$MODE" "--regression" "ichy-mode SKILL.md should tie arena to --regression"
has "$MODE" "(1) の条件を満たさないときは、「arena」の節の発動条件を見る" "regression stop must check the re-fix, then arena"
has "$MODE" "arena.sh pick-judge" "arena section should name the judge check"
has "$MODE" "arena.sh prepare" "arena section should name prepare"
has "$MODE" "arena.sh fanout" "arena section should name fanout"
has "$MODE" "arena.sh finish" "arena section should name finish (candidates always removed)"
has "$MODE" "partial" "arena result should keep the REVIEW partial"
has "$MODE" "retro も cleanup も起動しない" "arena result must not start retro or cleanup"
has "$HOSTS" "## arena" "hosts.md should have the arena section"
has "$HOSTS" "| cursor |" "hosts.md should have the cursor arena row"
has "$HOSTS" "| claude |" "hosts.md should have the claude row (no arena)"
has "$MODE" 'HOSTS.md` の「arena」の節' "ichy-mode SKILL should point to hosts.md for host rules"

# 順序は再 fix → arena → 停止。発動の行と「回帰の打ち切り」の行の両方で確かめる
row="$(grep -F '**回帰の打ち切り（原因ベース）**' "$MODE")"
[[ "$row" == *'「回帰の再 fix」の条件を見て'*'「arena」の節の発動条件を見る'*'そこで周を止める'* ]] ||
  fail "the order should be re-fix, arena, stop: $row"
has "$MODE" "「回帰の再 fix」を使用済みか、その条件を満たさない周" "arena starts only after the re-fix"

# 同じ周で2回目の arena をしない
has "$MODE" "同じ周で2回目の arena はしない" "arena must run at most once per round"

# hosts.md: 候補の一覧はホストごと（Cursor は cursor_pool）。旧記述（pi だけが持つ、ロール別のプール）は無い
if grep -qF 'プールは pi のホストだけが持つ' "$HOSTS"; then
  fail "hosts.md still says only pi has the pool"
fi
has "$HOSTS" "\`[cursor]\` の \`cursor_pool\` を implementer の幅で絞った最大3件" "hosts.md should name the Cursor candidate list"
if grep -qF "implementer_cursor_pool" "$HOSTS"; then
  fail "hosts.md still names the retired per-role Cursor pool"
fi

# Cursor の手順は HOSTS.md（SKILL.md はホスト語を書かない）。tasks / Task の run_in_background / judge は pick-judge --parent
has "$HOSTS" "### Cursor の arena 手順" "hosts.md should have the Cursor arena procedure"
has "$HOSTS" "arena.sh tasks" "Cursor arena procedure should give the candidate tasks command"
has "$HOSTS" '`run_in_background`: `true`' "Cursor arena procedure should start candidates in the background"
has "$HOSTS" "arena.sh pick-judge --parent" "Cursor arena procedure should pass the parent slug to the judge check"
has "$HOSTS" "--judge-from" "the judge comes from the reviewer range of the list"
has "$HOSTS" "arena.sh task judge" "Cursor arena procedure should give the judge task"
has "$HOSTS" "arena.sh task graft" "Cursor arena procedure should give the graft task"
has "$HOSTS" "prepare --cwd <cwd> --parent" "Cursor prepare should pass --parent"
has "$MODE" "status: skipped" "arena section should say what to do when prepare fails"

# --pick を省いて先頭3件に戻るのは apply=no と、渡す列が先頭3件と完全に一致するときだけ。
# 判断が付かないことを省略の理由にする文は、幅の外の候補を起動させるので書かない。
for f in "$MODE" "$HOSTS"; do
  bad="$(awk '{ n = split($0, a, "。"); for (i = 1; i <= n; i++) if (index(a[i], "判断が付かない") && index(a[i], "`--pick` を省")) print a[i] }' "$f")"
  [[ -z "$bad" ]] || fail "${f#"$ROOT"/} omits --pick when a judgement is missing: $bad"
  has "$f" '`--pick` を省いて一覧の先頭3件を使うのは、`apply=no` のときと、渡す列が一覧の先頭3件と完全に一致するときだけである' \
    "${f#"$ROOT"/} limits omitting --pick to apply=no and an exact first-three match"
done
has "$MODE" '`apply=yes` で強さの判断が付かない要素は、ラベルを付けずに `filter` に渡す' "an unjudged entry stays unlabelled"
has "$MODE" '課金種別の判断が付かないときは、起点を入れ替えずにそのまま `--pick` に渡す' "an unknown billing keeps the start list"

# Cursor の C3〜C7 の各 Task は prompt の先頭に Read 行を持つ。主作業ツリーの確認は diff のハッシュも比べる
for step in C3 C4 C6 C7; do
  line="$(grep -F -- "- ${step}（" "$HOSTS" || true)"
  [[ -n "$line" ]] || fail "hosts.md has no ${step} line"
  [[ "$line" == *'before anything else.'* ]] || fail "${step} Task prompt should start with the Read line"
done
has "$HOSTS" 'git diff HEAD | sha256sum' "Cursor arena should compare the main worktree diff hash"
has "$HOSTS" "失敗の戻りとは、Task がエラーで終わったとき、または戻りに最終要約が無いとき" "Cursor arena should define a failed Task return"

echo "test-arena-doc: OK"
