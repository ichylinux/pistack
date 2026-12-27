#!/usr/bin/env bash
# ichy-adr の技能文書と、隣接スキルへの最小追記の契約テスト。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SKILL="$ROOT/skills/ichy-adr/SKILL.md"
RETRO="$ROOT/skills/ichy-retrospective/SKILL.md"
MODE="$ROOT/skills/ichy-mode/SKILL.md"

fail() {
  echo "test-skill-doc: FAIL: $*" >&2
  exit 1
}

need() {
  grep -qF -- "$1" "$2" || fail "$2 is missing: $1"
}

[[ -f "$SKILL" ]] || fail "missing $SKILL"
[[ -L "$ROOT/skills/ichy-adr/HOSTS.md" ]] || fail "HOSTS.md is not a symlink"
[[ "$(readlink "$ROOT/skills/ichy-adr/HOSTS.md")" == "../../shared/hosts.md" ]] || fail "HOSTS.md target"
[[ -e "$ROOT/skills/ichy-adr/HOSTS.md" ]] || fail "HOSTS.md is dangling"

need 'HOSTS.md' "$SKILL"
need 'を先に読む' "$SKILL"
need '.pistack/adr' "$SKILL"
need '--new-genre' "$SKILL"
need 'refusing new genre' "$SKILL"
need '### 経緯' "$SKILL"
need '閾値は設けない' "$SKILL"
need 'インプレース' "$SKILL"
need '--supersedes' "$SKILL"
need 'superseded' "$SKILL"
need '`横断`' "$SKILL"
need '`局所`' "$SKILL"
need 'superseded-by: ' "$SKILL"
need 'superseded adr not in file' "$SKILL"
need '`明確` かつ `横断`' "$SKILL"
need 'ADR に書かない決定があるファイルも、評価が終われば消す' "$SKILL"
if grep -qF 'superseded 連鎖は既定にしない' "$SKILL"; then
  fail "SKILL.md still says a superseded chain is not the default"
fi
if grep -qF 'superseded 連鎖を既定で作ること' "$SKILL"; then
  fail "SKILL.md still forbids superseded chains as the default"
fi
need '`明確` かつ `横断` の決定がすべて ADR へ書け' "$SKILL"
need '`不明確` と `局所` は `--skipped` に渡せるとき' "$SKILL"
if grep -qF '同じ規範はインプレースで書き換える。' "$SKILL"; then
  fail "SKILL.md still rewrites an overturned norm in place"
fi
need '0 retros' "$SKILL"
need 'list-genres.sh' "$SKILL"
need 'list-retros.sh' "$SKILL"
need 'parse-retro.sh' "$SKILL"
need 'apply-adr.sh' "$SKILL"
need 'split-genre.sh' "$SKILL"
need 'render-index.sh' "$SKILL"
need 'source must not be a path' "$SKILL"
need '複数の RETRO' "$SKILL"
need '1つの RETRO' "$SKILL"
need '最後の手段' "$SKILL"
need '既存を最優先' "$SKILL"
need '全文置換' "$SKILL"
need '既存の経緯を含めて渡す' "$SKILL"
need '既存が無いのに' "$SKILL"
need 'adr is in another part' "$SKILL"
need '再実行する' "$SKILL"
need 'list-retros.sh` を呼ばない' "$SKILL"
need 'パスを渡されたときも `list-genres.sh` を実行する' "$SKILL"
need 'その列挙を省かない' "$SKILL"
need '全部の part の表示名' "$SKILL"
need '--new-genre` と `--part` は同時に渡さない' "$SKILL"
awk '
  BEGIN { in_block = 0; saw = 0; bad = 0; retros = 0 }
  /パスが無いときは/ { saw = 1; next }
  saw && !in_block && /^[[:space:]]*```/ { in_block = 1; next }
  in_block && /^[[:space:]]*```/ { exit }
  in_block && /list-genres\.sh/ { bad = 1 }
  in_block && /list-retros\.sh/ { retros = 1 }
  END { if (!saw || !retros || bad) exit 1 }
' "$SKILL" || fail "no-path block should list retros only"
if grep -qF '既存があるのに' "$SKILL"; then
  fail "new-genre sentence is reversed"
fi

if grep -qF 'dispatch.sh' "$SKILL"; then
  fail "SKILL.md names dispatch.sh"
fi
if grep -qF 'subagent_type' "$SKILL"; then
  fail "SKILL.md names subagent_type"
fi
if grep -qF '/skill:' "$SKILL"; then
  fail "SKILL.md contains a host invocation"
fi
if grep -E 'Q-[0-9]+|(^|[^A-Za-z])R-[0-9]+' "$SKILL" "$ROOT"/skills/ichy-adr/scripts/*.sh >/dev/null; then
  fail "skill sources contain a session id"
fi

need 'ADR へ上げるのは `ichy-adr`' "$RETRO"
need '渡す単位は RETRO の `D-###` である。' "$RETRO"

need '## ADR' "$MODE"
need '.pistack/adr' "$MODE"
need '判断に要るときだけ' "$MODE"
need '矛盾または乖離' "$MODE"
need '報告するためだけに ADR を読み直さない' "$MODE"
need 'このスキルの役割には加えない' "$MODE"
need 'cleanup --apply` が成功したあと' "$MODE"
need 'ichy-adr` をインラインで実行する' "$MODE"
need 'ユーザへの乖離の報告はしない' "$MODE"
need '残` に乖離の行は書かない' "$MODE"
need '乖離に気づいていないときは実行しない' "$MODE"
need '他の RETRO は処理しない' "$MODE"
if grep -qF 'PdM はユーザに報告する' "$MODE"; then
  fail "mode still reports canon divergence to the user"
fi
if grep -qF '報告は要約の `残` に1行書く' "$MODE"; then
  fail "mode still records canon divergence in 残"
fi

need 'cleanup --apply` が成功したあと' "$SKILL"
need 'ユーザへの乖離の報告はしない' "$SKILL"
need 'このスキルをインラインで実行する' "$SKILL"
if grep -qF '乖離する報告は、ichy-mode の PdM が行う' "$SKILL"; then
  fail "adr handoff still reports divergence to the user"
fi

need 'delete-retro.sh' "$SKILL"
need 'list-translation-targets.sh' "$SKILL"
need 'record-translation.sh' "$SKILL"
need '--labels en' "$SKILL"
need '設定が無いときは' "$SKILL"
need '対象一覧にあるファイルだけを訳す' "$SKILL"
need '原本の注記は付けない' "$SKILL"
need 'adr-config.sh' "$ROOT/skills/ichy-setup/SKILL.md"
need '.pistack/config' "$ROOT/skills/ichy-setup/SKILL.md"
need '明確な決定だけを書く。' "$SKILL"
need '評価の終わった RETRO は消す。' "$SKILL"
need '`明確`' "$SKILL"
need '`不明確`' "$SKILL"
need '丸ごと見送り' "$SKILL"
need '--skipped' "$SKILL"
need '評価の終わった RETRO を消す' "$SKILL"
need 'parse 失敗' "$SKILL"
need 'id 重複' "$SKILL"
need 'apply 失敗' "$SKILL"
need '入力に入っていない RETRO は消さない' "$SKILL"
need 'そのファイルが成功したときだけそのファイルを消す' "$SKILL"
need 'パスが無い実行でも、削除は1ファイルずつパスを渡して行う' "$SKILL"
need '列挙が失敗したときは何も消さない' "$SKILL"
need 'ディレクトリ自体は消さない' "$SKILL"
need '`git rm` はしない' "$SKILL"
need '評価が終わっていない RETRO は消さない' "$SKILL"
need '評価の終わった RETRO を消すのはこのスキルである' "$SKILL"
need 'を探索も削除もしない' "$SKILL"
if grep -qF 'It does not delete RETROs' "$SKILL"; then
  fail "SKILL.md still says it does not delete RETROs"
fi
if grep -qF '**RETRO は消さない。**' "$SKILL"; then
  fail "SKILL.md still forbids every RETRO deletion"
fi
if grep -qF 'RETRO を消すのは `ichy-cleanup`' "$SKILL"; then
  fail "SKILL.md still assigns RETRO deletion to cleanup"
fi
if grep -qF 'SPEC / REVIEW / ASK / RETRO の削除' "$SKILL"; then
  fail "SKILL.md still lists RETRO with session-file deletion"
fi

# 申し送りのうち未対応の作業は、RETRO を消す前にタスクメモへ移す
need '未対応の作業は、RETRO を消す前にタスクメモへ移す。' "$SKILL"
need 'parse-handoff.sh' "$SKILL"
need 'new-handoff-memo.sh' "$SKILL"
need '--dropped' "$SKILL"
need '全 RETRO の項目を集めてから分類する' "$SKILL"
need 'ユーザに確認しない' "$SKILL"
need '現在のコード、テスト、ADR、`git log` で確かめる' "$SKILL"
need '申し送りは、丸ごと見送りの RETRO でも手順7で扱う' "$SKILL"
need '要約の下に全項目を1行ずつ書く' "$SKILL"
need 'RETRO を消す前に、作ったメモだけをコミットして' "$SKILL"
need 'commit-mode（`none` / `resolved` / `pr`）にかかわらず' "$SKILL"
need 'その実行で変更したパスだけを1コミットにする' "$SKILL"
need 'git --literal-pathspecs add -A -- <対象パス...>' "$SKILL"
need 'git --literal-pathspecs commit -m "<件名>" -- <対象パス...>' "$SKILL"
need '削除した RETRO もコミットに含める' "$SKILL"
need 'この実行で消す RETRO の申し送りを持つタスクメモのうち、未コミットのもの（前の実行で作ったものを含む）' "$SKILL"
need '前の実行で作って未コミットのまま残ったメモも、手順10のコミットに含める' "$SKILL"
need '作業ツリーにも index にも HEAD にも無いパス（未追跡のまま削除した RETRO など）は除く' "$SKILL"
need 'index と作業ツリーに無く HEAD にあるパス（ステージ済みの削除）は `git add` に渡さず、`git commit` にだけ渡す' "$SKILL"
need '追跡されていないパスで `git check-ignore -q -- <パス>` が exit 0 のものは、ignore されていてコミットできないので対象から外し、そのことを `未解決` に書く' "$SKILL"
need '`git --literal-pathspecs diff --cached --quiet -- <対象の1件>`' "$SKILL"
need 'exit 0（差分なし）の対象を外す' "$SKILL"
need '差分のある対象が1件も無ければコミットしない' "$SKILL"
need '`--no-verify` は使わない' "$SKILL"
need 'docs(adr): ' "$SKILL"
need '作業ブランチのプルリクエストが無ければ作る' "$SKILL"
need '`resolved` と `none` ではプッシュせず、プルリクエストも作らない' "$SKILL"
need '翻訳状態ファイル（`.pistack/adr-translation.state`、この実行で更新したとき）' "$SKILL"
need '設定があるときの翻訳版と翻訳状態ファイル' "$MODE"
need '設定があるときの翻訳版と翻訳状態ファイル' "$ROOT/shared/hosts.md"
memo_line="$(grep -nF '**申し送りをタスクメモへ移す**' "$SKILL" | cut -d: -f1)"
delete_line="$(grep -nF '**評価の終わった RETRO を消す**' "$SKILL" | cut -d: -f1)"
[[ -n "$memo_line" && -n "$delete_line" && "$memo_line" -lt "$delete_line" ]] || fail "memos must be saved before deletion"
need '`ichy-adr` は、commit-mode の `none` / `resolved` / `pr` にかかわらず、実行の最後に、その実行で変更したパス' "$MODE"
need 'PdM の「セッション完了のコミット」には、その `.pistack/adr` のファイルと `ichy-adr` が作ったタスクメモを含めない。' "$MODE"
need '単独の `ADRにまとめる` では「セッション完了のコミット」は行わない。' "$MODE"
need '`ichy-adr` 自身は自身の変更を1コミットする' "$MODE"
need '作ったメモは `ichy-adr` 自身が常に1コミットに含める。' "$MODE"
need '例外は `ichy-adr` で、commit-mode の `none` / `resolved` / `pr` にかかわらず、実行の最後に自身の変更だけを1コミットする（「ADR」）。' "$MODE"
need '`ichy-adr` は commit-mode にかかわらず、実行の最後にその実行で変更したパス' "$ROOT/shared/hosts.md"
need '`ichy-adr` は commit-mode にかかわらず実行の最後に自身の変更だけを1コミットし、`pr` ではそのコミットもプッシュし、作業ブランチにプルリクエストが無ければ作る。' "$ROOT/shared/hosts.md"
need '`ichy-adr` が RETRO の申し送りから作ったタスクメモ' "$ROOT/skills/ichy-ask/SKILL.md"
need 'その質問に `行わない` と答えられたら、回答済みでも `abandoned` にする。' "$ROOT/skills/ichy-ask/SKILL.md"
need '失敗したら、その RETRO は消さず、`未解決` に書く。' "$SKILL"
# 断った作業のサブエージェントを起動しない
decline="$(grep -F 'の質問に `行わない` と答えられたときである' "$MODE" || true)"
for want in '- 申し送り元:' '`ready` や `done` にせず' '--status abandoned' 'サブエージェントを起動せず' 'claim を解放して'; do
  grep -qF -- "$want" <<<"$decline" || fail "declined memo rule is missing: $want"
done

# 「別のタスクを選び直す」は打ち切らず、一覧を出し直す
repick="$(grep -F '`別のタスクを選び直す` と答えられたとき' "$MODE" || true)"
for want in 'ASK を `in-progress` のまま残す' '回答を記録せず' 'session-claim.sh release' 'request-menu.sh build' '打ち切りの報告はしない' 'サブエージェントを起動せず'; do
  grep -qF -- "$want" <<<"$repick" || fail "re-pick rule is missing: $want"
done
grep -qF '`別のタスクを選び直す` と答えられたとき' "$ROOT/skills/ichy-ask/SKILL.md" || fail "ichy-ask does not describe the re-pick answer"
grep -qF -- '--options "この範囲で進める / 範囲を変える / 行わない / 別のタスクを選び直す"' "$ROOT/skills/ichy-adr/scripts/new-handoff-memo.sh" || fail "memo template lacks the re-pick option"

echo "test-skill-doc: OK"
