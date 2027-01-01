#!/usr/bin/env bash
# ハーネスごとのモデル一覧1本の規則が、ichy-setup / ichy-mode / ハーネス差分の文書に書かれていることを確認する。
# ロールごとのモデル設定（<role>_pool / <role>_fallback / strength_min など）の旧記述が残っていないことも確かめる。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SETUP="$ROOT/skills/ichy-setup/SKILL.md"
MODE="$ROOT/skills/ichy-mode/SKILL.md"
HOSTS="$ROOT/shared/hosts.md"

tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-pool-docs: FAIL: $*" >&2
  exit 1
}

has() { # <file> <fixed string> <msg>
  grep -qF -- "$2" "$1" || fail "$3 (missing in ${1#"$ROOT"/}: $2)"
}

lacks() { # <file> <fixed string> <msg>
  if grep -qF -- "$2" "$1"; then
    fail "$3 (unexpected in ${1#"$ROOT"/}: $2)"
  fi
}

# --- 旧記述が残っていない（ロールごとの設定は全廃） ---------------------------
for f in "$SETUP" "$MODE" "$HOSTS"; do
  for old in '<role>_pool`' '<role>_cursor_pool' '<role>_claude_pool' 'implementer_pool' 'reviewer_pool' \
    'implementer_cursor_pool' 'reviewer_cursor_pool' 'implementer_fallback' 'role_field=inherit' \
    'ichy-models.sh launch' '--strength-min <' '難易度でプールから選ぶ' 'provider/model[@effort]' \
    '規則は一覧の上から' '手で書いた順は、読み出しでも保存でも並べ替えない'; do
    lacks "$f" "$old" "the retired per-role setting is gone"
  done
done
# AC-009: ichy-mode の SKILL.md と hosts.md は旧ロール設定のキー名を書かない（自動移行の説明もキー名を並べない）
forbidden_keys() { # <file>; prints the first forbidden key name found
  grep -oE '<role>_[a-z_]+|strength_(min|max)|(implementer|reviewer|techlead|staff)_(provider|model|thinking|pool|cursor_model|cursor_pool|claude_model|claude_pool|fallback|strength_min|strength_max)\b|_fallback\b' "$1" | head -n 1 || true
}
for f in "$MODE" "$HOSTS"; do
  hit="$(forbidden_keys "$f")"
  [[ -z "$hit" ]] || fail "AC-009: ${f#"$ROOT"/} names a retired role key: $hit"
done
# 検査そのものの確認: 禁止キーを混ぜた文書は落ち、キー名を並べない移行の説明は通る
probe="$(mktemp)"
trap 'rm -f "$probe"' EXIT
for bad in 'strength_min' '<role>_fallback' '旧 `<role>_strength_max`' 'reviewer_fallback' 'x_fallback'; do
  printf '旧形式の移行: %s\n' "$bad" >"$probe"
  [[ -n "$(forbidden_keys "$probe")" ]] || fail "the AC-009 check misses: $bad"
done
printf '旧形式の扱い: 旧版のロール別の設定行は書き換えず、一覧にも使わない。\n' >"$probe"
[[ -z "$(forbidden_keys "$probe")" ]] || fail "the AC-009 check rejects a key-free note on the old format"
has "$HOSTS" '旧版のロール別の設定行' "hosts.md explains the old format without key names"

lacks "$SETUP" 'ロールごとに1問ずつ聞く' "ichy-setup no longer asks per role"
lacks "$SETUP" '1メッセージで1ロールだけ' "ichy-setup no longer asks per role"
lacks "$SETUP" 'set <role>' "ichy-setup writes no role"

# --- ichy-setup: 一覧1本、2段の対話を1回 ------------------------------------
has "$SETUP" 'ハーネスごとに**利用可能なモデルの一覧**を1本だけ設定する' "ichy-setup sets one list per host"
has "$SETUP" 'ロールごとのモデル設定は無い' "ichy-setup has no role settings"
has "$SETUP" '依頼で設定項目が特定されていないときだけ' "ichy-setup menu only when item unspecified"
has "$SETUP" 'menu build --save' "ichy-setup documents menu build"
has "$SETUP" 'menu resolve --answer' "ichy-setup documents menu resolve"
has "$SETUP" 'menu values language' "ichy-setup documents menu values language"
has "$SETUP" 'menu resolve-value' "ichy-setup documents menu resolve-value"
has "$SETUP" 'ハーネスは検出結果の表示だけで、選択肢には入れない' "ichy-setup host display only"
has "$SETUP" 'ロール単位では聞かない。このハーネスの一覧を1回だけ作る' "ichy-setup asks once"
has "$SETUP" '第1段（モデル名）も第2段（実候補）も番号をカンマで並べて複数選べる（一覧の保存順は選んだ順と無関係で、`set` が昇順に並べる）' "both steps allow several picks; the saved order is sorted by set"
has "$SETUP" 'menu models` のモデル名を全件' "ichy-setup lists every model name"
has "$SETUP" 'menu entries --name "<選んだモデル名>"' "ichy-setup annotates the second step"
has "$SETUP" 'slug を推測して並べない' "ichy-setup does not invent slugs"
has "$SETUP" 'slug をカンマ区切りで書いてもらう（書いた順は保存されない。`set` が昇順に並べる）' "without a list, ichy-setup takes comma-separated slugs"
has "$SETUP" 'どのハーネスで一覧が出せるかは `HOSTS.md` のモデル節に従う' "ichy-setup points the list CLI at hosts.md"
has "$SETUP" '成功（exit 0）したら、2段で確定する' "ichy-setup asks in two steps when a list comes out"
has "$SETUP" '一覧が出せないとき（`menu models` が exit 3。一覧 CLI の不在、失敗、モデル名が0件）は2段にしない' "ichy-setup falls back without a list"
has "$SETUP" '`menu models` の exit 3 を理由に設定を止めない' "a missing list does not stop ichy-setup"
lacks "$SETUP" '一覧 CLI が無いハーネス' "ichy-setup does not fix the list CLI per host"
for cli in 'agent --list-models' 'claude --list-models' 'cursor-agent'; do
  lacks "$SETUP" "$cli" "ichy-setup leaves host CLI names to hosts.md"
done
has "$SETUP" '`menu models` と `menu entries` の出力を全件使う' "ichy-setup uses the full output of both steps"
has "$SETUP" 'ユーザが書いた slug をそのまま使う' "without a list, the slugs the user wrote are used"
has "$SETUP" 'effort は聞かない' "ichy-setup does not ask for effort"
has "$SETUP" '一覧の要素に `@<effort>` を付けない' "ichy-setup keeps effort out of the list"
has "$SETUP" '要素の `@` はモデル ID の一部である' "ichy-setup reads @ as part of the model id"
has "$SETUP" '一覧は effort を持たない' "ichy-setup keeps effort out of the list"
has "$SETUP" '同じモデル ID を別の provider から選んでよい' "ichy-setup allows one model id from several providers"
has "$SETUP" '完全に同じ `provider/モデルID` の重複だけを取り除く' "ichy-setup drops only exact duplicates"
has "$SETUP" '一覧の各要素のモデル名が一致する行に `*` を付ける' "ichy-setup stars every current entry"
# the script numbers, stars and resolves both steps; both languages say so
SETUP_EN="$ROOT/skills/ichy-setup/SKILL.en.md"
for f in "$SETUP" "$SETUP_EN"; do
  has "$f" 'ichy-models.sh menu models --save <' "ichy-setup builds the first step with the script"
  has "$f" 'ichy-models.sh menu entries --name "<' "ichy-setup builds the second step with the script"
  has "$f" 'ichy-models.sh menu resolve-list --answer "<' "ichy-setup resolves the numbers with the script"
  has "$f" '| `menu models [--save <file>]` |' "the script table names menu models"
  has "$f" '| `menu entries --name <' "the script table names menu entries"
  has "$f" '| `menu resolve-list --answer "<' "the script table names menu resolve-list"
  has "$f" '`none=yes`' "ichy-setup reads the no-list result"
  lacks "$f" 'candidates --name "<' "ichy-setup no longer numbers the candidates output itself"
done
has "$SETUP" '番号と `*` はスクリプトが付ける' "ichy-setup leaves numbers and stars to the script"
has "$SETUP_EN" 'The script assigns the numbers and `*`' "SKILL.en.md leaves numbers and stars to the script"
has "$SETUP" '同じ要素について聞き直すのは1回だけである' "ichy-setup limits re-asking to once per element"
has "$SETUP" 'set --<一覧のフラグ> "<要素>, <要素>"' "ichy-setup writes the list through the host's flag"
has "$SETUP" 'set --<一覧のフラグ> ""' "ichy-setup clears the list for 一覧なし"
has "$SETUP" '一覧が空か未設定なら、サブエージェントは全員 PdM のモデルを継承する' "an empty list inherits the PdM"
has "$SETUP" '| `list` |' "ichy-setup's script table names list"
has "$SETUP" '| `candidates [--name N] [--provider P] [--annotate]` |' "ichy-setup's script table names candidates"
has "$SETUP" '[--cursor-pool LIST]' "ichy-setup's script table names --cursor-pool"
has "$SETUP" '[--claude-pool LIST]' "ichy-setup's script table names --claude-pool"
has "$SETUP" '候補を数件に絞ること' "ichy-setup forbids a shortlist"
has "$SETUP" 'ロールごとにモデルを聞く・書き込むこと' "ichy-setup forbids per-role questions"
has "$SETUP" '書式はバージョン v2 で、git config 形式である' "ichy-setup documents format v2"
has "$SETUP" '  [pistack]' "ichy-setup shows the version section"
has "$SETUP" '      model = <要素>' "ichy-setup shows one entry per line"
has "$HOSTS" $'\tmodel = <slug>' "hosts.md shows the v2 file with every host"
has "$SETUP" 'v1（最初のセクションより前に `version=1` の行がある、カンマ区切りの旧形式）は未対応で、未知のバージョンと同じ扱いである' "ichy-setup treats v1 as an unsupported version"
has "$SETUP" '`set` / `unset` は exit 2 で何も書かず、`validate` は exit 2 になる。ファイルを別の名前に退避してから、一覧を v2 として作り直す' "ichy-setup tells how to recover from v1"
has "$SETUP" '`convert` と `migrate` は廃止したままで、実行すると exit 2 で何も変えない' "ichy-setup: convert is retired"
lacks "$SETUP" '| `convert` |' "ichy-setup's script table has no convert"
lacks "$SETUP" '`ichy-models.sh convert`' "ichy-setup gives no convert command"
lacks "$SETUP" 'v2 へ変換するかを1回だけ聞く' "ichy-setup asks no conversion question"
lacks "$SETUP" 'ユーザの承諾なしに v1 を変換する' "ichy-setup no longer converts v1"
has "$SETUP" '構文エラーは未設定と区別し' "ichy-setup separates syntax errors from unset lists"
has "$SETUP" '書き込みに要る `git` の不在' "ichy-setup names the exit code without git"
has "$SETUP" 'さらに古い形式（暗黙の v0）' "ichy-setup names v0"
has "$SETUP" 'v0 は互換なし' "ichy-setup says v0 has no compatibility"
has "$SETUP" '一覧として読まず、移行も変換も削除もせず、検査・報告もしない' "ichy-setup ignores v0 completely"
has "$SETUP" '設定を読むコマンド（`show` / `list` / `get` / `set` / `unset`）は stderr に v0 の警告を1回出し' "ichy-setup warns once on v0 reads"
has "$SETUP" '`set` は v0 の内容を捨てて指定した一覧だけの v2 ファイルで置き換える' "ichy-setup rebuilds v0 with set"
has "$SETUP" '`unset` は v0 のファイルを書き換えない' "ichy-setup leaves v0 on unset"
has "$SETUP" '`migrate` は廃止したままで、実行すると exit 2 で何も変えない' "ichy-setup: migrate is retired"
has "$SETUP" '途中の読取エラーを EOF や未設定と区別する' "ichy-setup separates read errors from EOF"
has "$SETUP" '`set` / `unset` は exit 2 で何も書かない（`mv` を呼ばず、一時ファイルも残さない）' "ichy-setup stops writes on read errors"
has "$SETUP" '一覧はこのあと手順3で v2 として作り直す' "ichy-setup rebuilds a v0 list instead of converting"
has "$SETUP" '`set` に進む前に、次のどちらで直すかをユーザに確認する' "ichy-setup asks how to fix an unsupported version"
has "$SETUP" '`[pistack]` の `version = 2` を直す' "ichy-setup offers to fix the version line"
has "$SETUP" 'ファイルを別の名前に退避してから、手順3で一覧を作り直す' "ichy-setup offers to move the file aside"
has "$SETUP" '承諾なしにファイルを書き換えない、退避しない、消さない' "ichy-setup keeps the file without consent"
has "$SETUP" '版の行を直すときは、ストアの側のファイルを直す' "ichy-setup fixes the version line in the store"
has "$SETUP" '退避するときは、ストアの側と手元の両方のファイルを退避する' "ichy-setup moves both files aside with a store"
lacks "$SETUP" '旧い行を残したまま' "ichy-setup no longer keeps old lines"
lacks "$SETUP" '旧設定行を保持' "ichy-setup does not promise to preserve old lines"
lacks "$SETUP" '| `migrate` |' "ichy-setup's script table has no migrate"
lacks "$SETUP" '一覧へ畳む' "ichy-setup folds nothing"
lacks "$SETUP" '読み込み時に一覧へ自動で畳み' "ichy-setup no longer folds on read"
lacks "$SETUP" '旧形式はここで畳まれる' "path no longer folds"
has "$MODE" '書式は v2（git config 形式）' "ichy-mode documents the v2 format"
has "$MODE" 'v1 は未対応（未知のバージョンと同じ）で読まれない。`ichy-setup` でファイルを退避してから v2 として作り直す' "ichy-mode treats v1 as an unsupported version"
lacks "$MODE" 'v1 は読めるが' "ichy-mode does not read v1"
has "$MODE" 'さらに古い形式 v0 は読まれない' "ichy-mode says v0 is not read"

# --- ichy-mode: サブエージェントを起動するたびに一覧を幅で絞って1件 ------------------------
has "$MODE" 'ハーネスごとの「利用可能なモデルの一覧」1本から選ぶ' "ichy-mode picks from the one list"
has "$MODE" 'サブエージェントを起動する直前に、`bash <ichy-setup-dir>/scripts/ichy-models.sh list` で一覧を読む' "ichy-mode reads the list before a launch"
has "$MODE" '難易度で1件を選ぶ' "ichy-mode picks one entry by difficulty"
has "$MODE" '一覧の外は選ばない' "ichy-mode never picks outside the list"
has "$MODE" '判断が付かないときは `inherit`（モデルを渡さず親を継承' "ichy-mode inherits when undecided"
has "$HOSTS" '判断が付かないときは `inherit`（モデルを渡さず親を継承する' "hosts.md inherits when undecided"
has "$SETUP" '並び順は優先順位ではない' "ichy-setup says the list order is not a priority"
for f in "$MODE" "$HOSTS"; do
  for old in '絞った結果の先頭' '出力の先頭。' '付かなければ先頭'; do
    lacks "$f" "$old" "undecided picks no longer use the first entry"
  done
done
has "$MODE" '一覧が無い（exit 1）、または読めないときは、モデルを渡さず親を継承する' "ichy-mode inherits without a list"
has "$MODE" '`HOSTS.md` の「難易度で一覧から選ぶ」' "ichy-mode points to the host list section"
has "$MODE" '判断が付かないときは開始時エフォート' "ichy-mode falls back to the start effort"
has "$MODE" '`arena.sh prepare` / `pick-judge` は `--parent` が無いときだけスナップショットの `baseline` を親にする' "ichy-mode says prepare reads the snapshot without --parent"
has "$MODE" '`prepare` は `--parent` を付けないときだけ' "ichy-mode prefixes prepare without --parent"
lacks "$MODE" 'arena.sh prepare` 自体には前置を付けない' "stale 'prepare needs no prefix' is gone"

# --- shared/hosts.md -----------------------------------------------------------
has "$HOSTS" '## 難易度で一覧から選ぶ' "hosts.md has the list selection section"
has "$HOSTS" '`models.conf` はハーネスごとに「利用可能なモデルの一覧」を1本だけ持つ' "hosts.md keeps one list per host"
has "$HOSTS" '| pi | `[pi]` の `pool` |' "hosts.md names the pi list"
has "$HOSTS" '| Cursor | `[cursor]` の `cursor_pool` |' "hosts.md names the Cursor list"
has "$HOSTS" '| Claude Code | `[claude]` の `claude_pool` |' "hosts.md names the Claude Code list"
has "$HOSTS" '一覧が空か未設定なら、サブエージェントは全員 PdM（親）のモデルを継承する' "hosts.md inherits on an empty list"
has "$HOSTS" '`dispatch.sh` は `models.conf` からモデルもエフォートも解決しない' "hosts.md: dispatch does not default to the list"
has "$HOSTS" '書式の互換性' "hosts.md documents the format compatibility"
has "$HOSTS" '書式はバージョン v2（git config 形式）' "hosts.md documents format v2"
has "$HOSTS" '`pool` が `pi.model`、`cursor_pool` が `cursor.model`、`claude_pool` が `claude.model`' "hosts.md maps the fields to the keys"
has "$HOSTS" 'v1（最初のセクションより前に `version=1` の行がある旧形式）は未対応で、未知のバージョンと同じ扱いである' "hosts.md treats v1 as an unsupported version"
has "$HOSTS" 'ファイルを別の名前に退避してから、一覧を v2 として作り直す' "hosts.md tells how to recover from v1"
has "$HOSTS" '`ichy-models.sh convert` と `migrate` は廃止したままで、実行すると exit 2 で何も変えない' "hosts.md: convert is retired"
has "$HOSTS" '`set` で v2 にする前に、同じユーザストアを使う全環境の pistack を更新する' "hosts.md warns about an old pistack on the store"
lacks "$HOSTS" '有効な v1 を3ハーネス分まとめて v2 に変換する' "hosts.md has no convert command"
has "$HOSTS" 'さらに古い形式（暗黙の v0）で、v0 は互換なし' "hosts.md names v0 and says it is incompatible"
lacks "$HOSTS" '旧形式の移行' "hosts.md has no migration"
lacks "$HOSTS" '旧形式の自動畳み' "hosts.md no longer folds on read"
lacks "$HOSTS" '`range` も設定を読むコマンドなので、同じく畳む' "range no longer folds"
has "$HOSTS" '一覧として読まず、移行も変換も削除もせず、検査・報告もしない' "hosts.md ignores v0 completely"
has "$HOSTS" '設定を読むコマンド（`show` / `list` / `get` / `set` / `unset`）は stderr に v0 の警告を1回出し' "hosts.md warns once on v0 reads"
has "$HOSTS" '`set` は v0 の内容を捨てて指定した一覧だけの新しい v2 ファイルで置き換え' "hosts.md rebuilds v0 with set"
has "$HOSTS" '`unset` は v0 のファイルを書き換えない' "hosts.md leaves v0 on unset"
has "$HOSTS" '`ichy-models.sh convert` と `migrate` は廃止したままで、実行すると exit 2 で何も変えない' "hosts.md: convert and migrate are retired"
has "$HOSTS" '`validate` は v0 をパス付きで報告して exit 2' "hosts.md: validate reports v0"
has "$HOSTS" '一覧は ichy-setup で v2 として作り直す' "hosts.md: the list is rebuilt with ichy-setup"
has "$HOSTS" '途中の読取エラーを EOF や未設定と区別する' "hosts.md separates read errors from EOF"
has "$HOSTS" '`validate` は `ok:` を出さない' "hosts.md: validate never says ok on read errors"
has "$HOSTS" '`set` / `unset` は exit 2 で何も書かず、`mv` を呼ばず一時ファイルも残さない' "hosts.md stops writes on read errors"
has "$HOSTS" 'ロックは取らない' "hosts.md: no lock"
lacks "$HOSTS" '一覧へ畳む' "hosts.md folds nothing"
lacks "$HOSTS" 'ロールのキーをすべて消す' "hosts.md deletes no role key"
has "$HOSTS" '`@` はモデル ID の一部である（例: `cursor/claude-opus-5.5@300k`）' "hosts.md reads @ as part of the model id"
has "$HOSTS" '`pi --list-models` に無い要素を外して返す' "hosts.md drops unlisted entries on read"
has "$HOSTS" '保存された列をそのまま返す' "hosts.md keeps the stored list without a model list"
has "$HOSTS" '一覧のフラグ（`--pool` / `--cursor-pool` / `--claude-pool`）は検出ハーネスに関係なく書ける' "hosts.md says list flags are written on any host"
has "$HOSTS" 'ichy-setup は pi で、`candidates` のモデル名を複数選び' "hosts.md says pi asks in two steps"
has "$HOSTS" '2段を1回だけ行い、選んだ要素で一覧を作る（保存順は `set` が昇順にする）' "hosts.md says the two steps run once"
lacks "$HOSTS" '選んだ順で一覧を作る' "hosts.md does not keep the picked order"
lacks "$SETUP" '意図どおりの順' "ichy-setup does not confirm the picked order"
has "$HOSTS" '同じモデル名を別の provider から選んでよい' "hosts.md allows one model id from several providers"
has "$HOSTS" 'slug はユーザがカンマ区切りで書く' "hosts.md: comma-separated slugs"
has "$HOSTS" 'ichy-models.sh candidates' "hosts.md names the candidates command"
has "$HOSTS" 'その provider の実モデル ID' "hosts.md describes --provider"
has "$HOSTS" 'そのモデル名の実候補' "hosts.md describes --name"
has "$HOSTS" 'Cursor の一覧 CLI は `agent --list-models` である' "hosts.md names the Cursor list CLI"
has "$HOSTS" 'slug を1件以上出せたときだけ、Cursor と同じ形で候補を出し' "hosts.md: claude lists only when its CLI does"
[[ "$(grep -cF '2段にせず、slug はユーザがカンマ区切りで書く' "$HOSTS")" -eq 2 ]] ||
  fail "hosts.md keeps the comma-separated fallback for both Cursor and Claude Code"
[[ "$(grep -cF '推測で slug を作らない' "$HOSTS")" -eq 2 ]] || fail "hosts.md forbids guessed slugs on both hosts"
has "$HOSTS" '形式が違うので、slug に写さない' "hosts.md does not map pi model ids to Cursor slugs"
lacks "$HOSTS" '一覧 CLI が無い' "hosts.md does not say a host has no list CLI"
has "$HOSTS" '候補は PdM が一覧を implementer の幅で絞った中から' "hosts.md: arena candidates come from the implementer range"
has "$HOSTS" '`--judge` で PdM が reviewer の幅から選んだ1件' "hosts.md: the judge comes from the reviewer range"
has "$HOSTS" '判断が付かないときは PdM の開始時エフォート' "hosts.md: the start effort is the default"
has "$HOSTS" '`prepare` / `pick-judge` は `--parent` が無いときだけスナップショットを読む' "hosts.md says prepare reads the snapshot without --parent"
# judge は reviewer の幅に実際に入った要素だけから選ぶ。mode=nearest は空の --judge-from で不発
has "$MODE" 'stderr が `strength-range: mode=in-range` のときだけ' "ichy-mode passes only in-range entries as the judge source"
has "$MODE" '`--judge ""` を渡す（exit 3 で不発。別の要素には戻らない）' "ichy-mode sends an empty judge source on nearest"
has "$MODE" '`apply=no` なら一覧全体から同じ規則で選ぶ' "ichy-mode omits --judge-from only without a baseline"
has "$HOSTS" 'stderr が `mode=in-range` のときだけ、その出力から' "hosts.md passes only in-range entries as the judge source"
lacks "$MODE" '`apply=no` やスクリプトが 0 以外のときは `--judge-from` を省き' "the old 'omit on failure' rule is gone"
# pi の arena のサブエージェント: モデルの前置と段
has "$MODE" 'techlead の幅で選んだ1件をこの1回だけ渡す' "frame takes the picked entry"
has "$MODE" 'implementer の幅で選んだ1件をこの1回だけ渡す' "graft takes the picked entry"
has "$MODE" '渡さなければ開始時エフォート' "frame / judge / graft fall back to the start effort"
has "$HOSTS" 'ICHY_MODE_PROVIDER=<p> ICHY_MODE_MODEL=<m> ICHY_MODE_THINKING=<段> ICHY_MODE_PDM_BASELINE_FILE="<snapshot>" bash <skill-dir>/scripts/arena.sh frame' "hosts.md shows the pi prefix for frame"
has "$MODE" '[--efforts "<段>,<段>[,<段>]"]' "fanout takes per-candidate levels"
has "$HOSTS" '`fanout --efforts "<段>,..."`（候補の順。空は既定）' "hosts.md names fanout --efforts"
# Cursor の arena: slug の接尾辞調整と、prepare が残した judge
has "$HOSTS" '`effort-slug.sh --slug <slug> --effort <段>` に渡し、stdout の slug を使う' "the cursor arena adjusts every slug"
has "$HOSTS" '`arena.sh show-judge --run <dir>` の `model=`（`prepare` が保存した judge。C0 の値ではない）' "C6 uses the recorded judge"
has "$HOSTS" '不発の事前判定だけに使い、ここの `model=` は起動に使わない' "C0 is only a pre-check"
lacks "$HOSTS" '`model`: C0 の `model=`' "C6 no longer takes the C0 slug"
# Claude Code の開始時エフォート
has "$HOSTS" 'エフォートは `CLAUDE_CODE_EFFORT_LEVEL`' "hosts.md names the claude start effort input"
has "$HOSTS" 'モデル名から段を補わない' "hosts.md does not guess the effort from the model name"
has "$HOSTS" '`--parent` を付けない `pick-judge` と `prepare` は' "hosts.md prefixes prepare in the cursor arena"

# --- commandcode ZDR -----------------------------------------------------------
for f in "$SETUP" "$HOSTS"; do
  has "$f" 'typesafe/jev' "ZDR docs name typesafe/jev"
  has "$f" 'typesafe/jev-1.14.0' "ZDR docs name typesafe/jev-1.14.0"
  has "$f" 'claude-fable-5' "ZDR docs name claude-fable-5"
  has "$f" 'claude-fable-5-1' "ZDR docs name claude-fable-5-1"
  lacks "$f" 'claude-fable-5-2' "ZDR docs leave claude-fable-5-2 out of the table"
  has "$f" '`list` / `get pool` / `candidates` から外し' "ZDR docs drop models from list, get pool and candidates"
  has "$f" 'set --pool ... --check' "ZDR docs name the check rejection"
done
has "$SETUP" '読み取りで保存値は書き換えず' "SKILL.md says ZDR reads keep the stored list"
has "$SETUP" '適用する一覧のハーネス差は `HOSTS.md` のモデル節に従う' "SKILL.md points the ZDR host scope at HOSTS.md"
has "$HOSTS" '読み取りは保存値を書き換えず' "hosts.md says ZDR reads keep the stored list"
has "$HOSTS" 'Cursor / Claude Code の slug 一覧には適用しない' "hosts.md scopes the exclusion to pi commandcode"
# ZDR on/off is the zdr key of models.conf; the env and the pi settings file are not read
for f in "$SETUP" "$HOSTS"; do
  has "$f" '`[pistack]` の `zdr`' "ZDR docs name the pistack zdr key"
  has "$f" '`on` / `off`' "ZDR docs name the on and off values"
  has "$f" '未設定は `on`' "ZDR docs say an unset zdr is on"
  has "$f" '`set --zdr on|off`' "ZDR docs name set --zdr"
  has "$f" '`get zdr`' "ZDR docs name get zdr"
done
has "$SETUP" '`set --zdr ""` で既定に戻す' "SKILL.md says an empty --zdr returns to the default"
has "$SETUP" 'get <pool\|cursor_pool\|claude_pool\|language\|max_effort\|zdr\|machine_name>' "the get row of SKILL.md names zdr"
has "$SETUP" '[--zdr on\|off]' "the set row of SKILL.md names --zdr"
for f in "$SETUP" "$HOSTS"; do
  lacks "$f" 'が優先で' "ZDR docs do not describe the env-first detection"
  lacks "$f" 'リテラル `true`' "ZDR docs do not describe the settings-file detection"
done

README="$ROOT/README.md"
README_EN="$ROOT/README.en.md"
has "$README" '旧形式 v1（`version=1` の行がある）とそれより古い形式の `models.conf` は読まれないので、ファイルを退避してから `ichy-setup` で作り直す' "README says v1 is unsupported and rebuilt"
has "$README_EN" 'A `models.conf` in the old format v1 (with a `version=1` line) or older formats is not read; move it aside and rebuild it with `ichy-setup`.' "README.en says v1 is unsupported and rebuilt"
has "$ROOT/AGENTS.md" '`ichy-models.sh` の `set` / `unset` が `push` し' "AGENTS.md syncs set and unset"
lacks "$ROOT/AGENTS.md" '`convert`' "AGENTS.md has no convert sync"
# 先に pull するコマンドの列挙は、スクリプトの分岐と一致させる
pull_branches="$(grep -B1 -E '^ *cloud_models_conf_pull$' "$ROOT/skills/ichy-setup/scripts/ichy-models.sh" | sed -nE 's/^ *(.*)\)$/\1/p')"
[[ "$pull_branches" == $'show | list | get | set | unset | candidates\nvalues | models | entries' ]] ||
  fail "the commands that pull changed; update the lists in AGENTS.md, hosts.md and hosts.en.md (got: $pull_branches)"
has "$ROOT/AGENTS.md" '`show` / `list` / `get` / `set` / `unset` / `candidates` と、`menu` の `values` / `models` / `entries` が、先に `pull` する' "AGENTS.md lists every command that pulls"
has "$HOSTS" '`show` / `list` / `get` / `set` / `unset` / `candidates` と、`menu` の `values` / `models` / `entries` の前にユーザストアから取り込み' "hosts.md lists every command that pulls"
has "$ROOT/shared/hosts.en.md" 'Before `show` / `list` / `get` / `set` / `unset` / `candidates` and `menu` `values` / `models` / `entries` it pulls from the user store' "hosts.en.md lists every command that pulls"

# --- ホスト名（machine_name）: 正本は shared/hosts.md と shared/hosts.en.md ---
host_section() { # <file> <heading>
  awk -v h="$2" '$0 == h { f = 1; next } f && /^##+ / { exit } f' "$1" >"$tmpd/section"
}
host_section "$ROOT/shared/hosts.md" '### ホスト名'
for want in 'get machine_name' 'set --machine-name' '1〜63文字' '`old-machine-name`' '`<ホスト名>/<ハーネス>:<セッション ID>`' \
  '別ホストの OS 名、いまの名前、旧名を使わない' 'pistack の実行が無いときに変える' '`models.conf` の直接編集と、同期による置き換えでは、旧名が残らない' \
  'Cursor Cloud Agent ではホスト名を設定しないことを勧める'; do
  has "$tmpd/section" "$want" "hosts.md ホスト名: $want"
done
host_section "$ROOT/shared/hosts.en.md" '### Host name'
for want in 'get machine_name' 'set --machine-name' '1 to 63 characters' '`old-machine-name`' '`<host name>/<harness>:<session ID>`' \
  'Do not use the OS name, the current name, or an old name of another host' 'while no pistack session runs' 'does not keep the old name' \
  'On Cursor Cloud Agent, leaving the host name unset is recommended'; do
  has "$tmpd/section" "$want" "hosts.en.md Host name: $want"
done
SETUP_EN="$ROOT/skills/ichy-setup/SKILL.en.md"
for f in "$SETUP" "$SETUP_EN"; do
  has "$f" '`set --machine-name ""`' "$f says how to clear machine_name"
  has "$f" '[--machine-name NAME]' "$f lists --machine-name"
  has "$f" '`old-machine-name`' "$f names the old names"
done
for f in "$README" "$README_EN"; do
  has "$f" '`pistack.machine-name`' "$f names the host name key"
done
for f in "$ROOT/AGENTS.md" "$ROOT/docs/setup.md" "$ROOT/docs/setup.en.md"; do
  has "$f" '`machine_name`' "$f has the Cursor Cloud Agent note"
done

echo "test-pool-docs: OK"
