#!/usr/bin/env bash
# PdM が起動直前のステップの難易度を判断し、軽いときは自分でやってよい、という契約。
# 依頼は権限であり、義務ではない。判断が付かないときは渡す。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

fail() {
  echo "test-pdm-self-step: FAIL: $*" >&2
  exit 1
}

section() {
  awk -v start="$2" '
    $0 == start { f=1; next }
    f && /^## / { exit }
    f { print }
  ' "$1"
}

has_text() {
  grep -qF -- "$2" <<<"$1" || fail "$3 should mention: $2"
}

lacks_text() {
  if grep -qF -- "$2" <<<"$1"; then
    fail "$3 still has: $2"
  fi
}

skill="skills/ichy-mode/SKILL.md"
body="$(cat "$skill")"
principles="$(section "$skill" '## 原則')"
steps="$(section "$skill" '## 手順')"
avoid="$(section "$skill" '## やらないこと')"
seat="$(section "$skill" '## 席を外せる一言')"
failsec="$(section "$skill" '## 失敗時')"
gate="$(section "$skill" '## セッショントーク')"

[[ -n "$principles" ]] || fail "missing ## 原則"
[[ -n "$steps" ]] || fail "missing ## 手順"
[[ -n "$avoid" ]] || fail "missing ## やらないこと"
[[ -n "$seat" ]] || fail "missing ## 席を外せる一言"
[[ -n "$failsec" ]] || fail "missing ## 失敗時"
[[ -n "$gate" ]] || fail "missing ## セッショントーク"

has_text "$principles" '依頼は、そのステップを自分でやる権限であり、必ず自分でやる義務ではない。' '原則'
# 原則は手順の3を指すだけにする（判断の正本は手順の3）。
has_text "$principles" '判断は手順の3（起動する直前）に従う。' '原則'
lacks_text "$principles" '自分でやってよい側の例は' '原則'
has_text "$principles" '席を外せる一言は「席を外せる一言」の節に従う。' '原則'

has_text "$steps" '起動直前に、自分でやるかを判断する。' '手順'
has_text "$steps" '依頼は権限であり義務ではない。' '手順'
has_text "$steps" '対象はそのステップだけ。' '手順'
has_text "$steps" 'ロール名だけでは決めない。' '手順'
has_text "$steps" '難易度は上のエフォート判断と同じ。' '手順'
has_text "$steps" '自分でやった方が効率的なら、確認せず自分でやる。' '手順'
has_text "$steps" '軽い例は自分でやってよい。' '手順'
has_text "$steps" '重い例は渡す。' '手順'
has_text "$steps" '軽い例: ドライランだけの cleanup、箇所が明らかな小さい fix、差分が小さい再レビュー、短いセッションの retro。' '手順'
has_text "$steps" '重い例: 新規の仕様と実装、広い差分のレビュー、同じ指摘が残った再修正、ハーネス差分とスクリプトとテストにまたがる変更。' '手順'
has_text "$steps" '明らかに軽いサブエージェントは下げる。' '手順'
has_text "$steps" '判断が付かないときは開始時エフォート（`effort=`。`range` の `baseline_effort=`）。' '手順'
has_text "$steps" '段数の表は作らない。' '手順'
has_text "$steps" '判断が付かないときは渡す。' '手順'
has_text "$steps" 'この判断ではユーザに確認しない。' '手順'
has_text "$steps" '自分でやったステップは起動しない。' '手順'
has_text "$steps" '自分でやるときも、そのステップのサブエージェントが作る成果物と完了条件に従う。' '手順'
has_text "$steps" 'ループの起動条件（must-fix、retro、cleanup）は変えない。' '手順'
has_text "$steps" 'サブエージェントを起動するときのエフォート選択は残す。' '手順'
has_text "$steps" '前提不足で起動できないときは、この判断をせず、失敗時の代行禁止に従う。' '手順'
has_text "$steps" '次の `fix` は、渡したレポートの `list-findings.sh --must-fix` が1行以上のときだけ。' '手順'

has_text "$avoid" '「席を外せる一言」' 'やらないこと'
has_text "$avoid" '手順の3の自分でやる判断' 'やらないこと'
has_text "$avoid" 'ドライランだけの cleanup を、`cleanup --apply` を自分で行うことに読み替えること。' 'やらないこと'
has_text "$avoid" '前提不足でサブエージェントを起動できないときに、このプロセスで代行すること。' 'やらないこと'
has_text "$avoid" '「セッショントーク」に反すること。' 'やらないこと'
has_text "$avoid" '「手順」の5のループ起動条件（must-fix、retro、cleanup）を変えること。' 'やらないこと'
has_text "$avoid" '直接削除すること。' 'やらないこと'

has_text "$principles" '自分でやると決めたら、作業の前に開始の合図を実行する（手順の3）。' '原則'
has_text "$steps" '作業の前に開始の合図 `bash <skill-dir>/scripts/self-step-start.sh` を実行する。' '手順'
has_text "$steps" 'このコマンドだけを1回のシェル呼び出しで実行する。' '手順'
has_text "$steps" '自分でやるステップごとに実行してよい。' '手順'
has_text "$steps" 'セッショントーク中、読むだけの確認、渡すステップ（席を外してよいと伝える前を除く）、`choose` / `busy` の停止では実行しない。' '手順'
has_text "$avoid" '開始の合図' 'やらないこと'
has_text "$avoid" '開始の合図' 'やらないこと'
# ADR のまとめ（ichy-adr のインライン実行）も、どの経路でも合図から始める。
adr="$(section "$skill" '## ADR')"
[[ -n "$adr" ]] || fail "missing ## ADR"
has_text "$adr" '`ichy-adr` をインラインで実行するときは、下のどの経路でも、`ichy-adr` の最初のコマンドの前に開始の合図 `bash <skill-dir>/scripts/self-step-start.sh` を実行する。' 'ADR'
has_text "$steps" '`ichy-adr` の前にも同じ合図を実行する（「ADR」）。' '手順'
has_text "$avoid" '開始の合図' 'やらないこと'

lacks_text "$seat" '自分でやるステップそのものでは出さない。' '席を外せる一言'
has_text "$seat" '自分でやるステップが先なら、この合図がそのステップの開始の合図を兼ねる。一文は合図のあと、作業の前に出す。' '席を外せる一言'
has_text "$seat" 'そのあとの最初のサブエージェントの直前には重ねて出さない。' '席を外せる一言'
has_text "$seat" 'そのセッションで最初に自律走行に入る直前に、PdM はユーザへ一文を出す。' '席を外せる一言'
lacks_text "$seat" '席を外せる一言は、サブエージェントを起動するときだけであり、自分でやるときは出さない。' '席を外せる一言'

has_text "$failsec" '**PdM がこのプロセスで代行しない**。' '失敗時'
has_text "$failsec" '前提不足（exit 3、起動に使うツールか種別が無い）で起動できないときの代行禁止は、起動直前の難易度判断ではない。軽いステップでも、起動できないときは自分でやらない。' '失敗時'

has_text "$gate" 'セッショントーク（ユーザにしか分からない製品判断）は残す。自分でやるかどうかの難易度判断ではない。' 'セッショントーク'
has_text "$gate" '画面に出す文言、互換を壊すかどうか、セキュリティ上の選び方' 'セッショントーク'
has_text "$gate" '判断があるとは、タスクに `判断:` の行があることである。値は ASK の絶対パスか `なし` である。' 'セッショントーク'

lacks_text "$principles" 'その ASK ファイルだけは PdM が書く。' '原則'
has_text "$principles" 'ASK ファイルは PdM が書く。' '原則'
has_text "$gate" '次の2文は、セッショントークのあいだだけに掛かる。出たあとの、起動直前の自分実行には掛からない。' 'セッショントーク'
has_text "$gate" 'PdM はコードを編集しない。REVIEW と SPEC は書かない。' 'セッショントーク'
has_text "$principles" '自分でやるときも、`ichy-adr` を除き、コミットとプッシュはしない。`pr` で、そのステップの完了にコミットまたはプルリクエストが含まれるときは、そのステップは渡す。' '原則'
has_text "$principles" 'この1コミットを除き、PdM 自身はコミットしない。' '原則'
has_text "$principles" '`resolved` のときも、サブエージェントにはコミットもプッシュもさせない。残0件でセッションを完了したときだけ、そのセッションの変更を1コミットにする（「セッション完了のコミット」）。' '原則'
has_text "$avoid" '`ichy-adr` を除き、自分でやるときにコミットまたはプッシュをすること。' 'やらないこと'

# 逆の文が残るフィクスチャは、同じ断言で exit 1 になる。
old_ask='その ASK ファイルだけは PdM が書く。'
new_ask='ASK ファイルは PdM が書く。'
bad_principles="${principles/$new_ask/$old_ask}"
grep -qF -- "$old_ask" <<<"$bad_principles" || fail "fixture should contain the old ASK sentence"
if grep -qF -- "$new_ask" <<<"$bad_principles"; then
  fail "fixture should drop the corrected ASK sentence"
fi
set +e
(
  lacks_text "$bad_principles" "$old_ask" '原則'
) >/dev/null 2>&1
fixture_rc=$?
set -e
[[ "$fixture_rc" -eq 1 ]] || fail "fixture with the old ASK sentence should exit 1 (got ${fixture_rc})"

lacks_text "$body" 'PdM は手を動かさない。' 'SKILL.md'
lacks_text "$body" '実務は必ずサブエージェントに渡す。' 'SKILL.md'
lacks_text "$body" 'PdM 自身はコード編集・レビュー・レポート作成をしない。' 'SKILL.md'
lacks_text "$body" 'PdM 自身によるコード編集・レビュー・レポートの作成/更新・削除。' 'SKILL.md'

echo "test-pdm-self-step: OK"
