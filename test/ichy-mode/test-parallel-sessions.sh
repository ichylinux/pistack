#!/usr/bin/env bash
# 他のセッションが並行して動いているのは普通のことであり、
# PdM は自分のセッションの対応分だけを見て、他の動きを問題として報告しない、という契約。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

fail() {
  echo "test-parallel-sessions: FAIL: $*" >&2
  exit 1
}

section() {
  awk -v start="$2" '
    $0 == start { f=1; next }
    f && /^```/ { fence = !fence }
    f && !fence && /^## / { exit }
    f { print }
  ' "$1"
}

has_text() {
  grep -qF -- "$2" <<<"$1" || fail "$3 should mention: $2"
}

skill="skills/ichy-mode/SKILL.md"
principles="$(section "$skill" '## 原則')"
commit="$(section "$skill" '## セッション完了のコミット')"
avoid="$(section "$skill" '## やらないこと')"
report="$(section "$skill" '## 報告フォーマット')"

has_text "$principles" '他のセッションが並行して動いているのは普通のことである。PdM は自分のセッションの対応分だけを見る。' '原則'
has_text "$principles" '経緯を調べず、直さず、ユーザに確認を求めず、問題として報告しない。' '原則'
has_text "$principles" '自分のセッションの変更が他のコミットに一緒に入ったときも、変更が HEAD に残っていれば同じ扱いで、そのまま手順を続ける。' '原則'
has_text "$principles" '例外は、自分の対応分が失われたとき、または自分の手順を先に進められないときだけで、その事実を `残` に1行書く。' '原則'

has_text "$principles" '残っているかの確認は、経緯の調査に当たらない' '原則'

has_text "$commit" 'そのセッションが変えたパスごとに `git show HEAD:<パス>` を読み、実装の内容が HEAD にあることを確かめる' 'セッション完了のコミット'
has_text "$commit" '差分が空であることだけでは、変更が失われた場合と区別できない。' 'セッション完了のコミット'
has_text "$commit" 'スクリプトの出力が `commit=none` なら `結果` に `コミット=なし（変更は既にコミット済み）` と書き、安全弁で止まったときも `残` に `out` の件数を書かない。' 'セッション完了のコミット'
has_text "$commit" '`commit=<短いハッシュ>` なら（RETRO などだけのコミットである）、ハッシュと件名を書き' 'セッション完了のコミット'
has_text "$commit" 'HEAD に無いときは、変更が失われている。`残` にその事実を1行書き、安全弁の規則もそのまま使う。' 'セッション完了のコミット'

has_text "$report" '他のセッションの動きを、`確認してほしい点` などの追記で報告しない。' '報告フォーマット'
has_text "$report" '`他` には slug と状態だけ、`範囲外` にはパスだけを書き、説明も評価も付けない' '報告フォーマット'

has_text "$avoid" '他のセッションやユーザのコミット、プッシュ、未コミットの変更を、問題として報告すること、またはその確認をユーザに求めること' 'やらないこと'

echo "test-parallel-sessions: OK"
