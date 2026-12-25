#!/usr/bin/env bash
# リポジトリの .pistack/adr の superseded の契約。
# superseded-by は同じファイルにある ADR id を指し、superseded の ADR には superseded-by がある。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fail() {
  echo "test-superseded-refs: FAIL: $*" >&2
  exit 1
}

# 違反を1行ずつ出す。メタ行は、ADR の見出しから次の小見出しまでの行頭の行である。
check_file() {
  awk -v file="$1" '
    { sub(/\r$/, "") }
    /^ ? ? ?## / {
      id = ""
      if ($0 ~ /^ ? ? ?## ADR-[0-9]+( |$)/) {
        line = $0
        sub(/^ *## /, "", line)
        sub(/ .*/, "", line)
        id = line
        ids[++n] = id
        known[id] = 1
      }
      sub_section = 0
      next
    }
    /^### / { sub_section = 1; next }
    id == "" || sub_section { next }
    /^- status:/ {
      v = $0
      sub(/^- status:[[:space:]]*/, "", v)
      sub(/[[:space:]]+$/, "", v)
      if (v == "superseded") superseded[id] = 1
      next
    }
    /^- superseded-by:/ {
      v = $0
      sub(/^- superseded-by:[[:space:]]*/, "", v)
      sub(/[[:space:]]+$/, "", v)
      m++
      from[m] = id
      to[m] = v
      has[id] = 1
    }
    END {
      for (i = 1; i <= m; i++)
        if (!(to[i] in known))
          printf "%s: %s: superseded-by not in file: %s\n", file, from[i], to[i]
      for (i = 1; i <= n; i++)
        if ((ids[i] in superseded) && !(ids[i] in has))
          printf "%s: %s: superseded without superseded-by\n", file, ids[i]
    }
  ' "$1"
}

# 分割したジャンル（<slug>/<part>.md）も1ファイルずつ見る。
check_dir() {
  local f out bad=0
  while IFS= read -r f; do
    out="$(check_file "$f")" || return 2
    if [[ -n "$out" ]]; then
      printf '%s\n' "$out"
      bad=1
    fi
  done < <(find "$1" -type f -name '*.md' ! -iname 'README.md' | LC_ALL=C sort)
  return "$bad"
}

canon="$ROOT/.pistack/adr"
grep -rqE '^## ADR-[0-9]+' "$canon" || fail "no ADR under $canon"
out="$(check_dir "$canon")" || fail "repo ADR: $out"

# 壊した固定の ADR で失敗すること（実データの置き方に依存しない）
expect_broken() { # <label> <expected message>
  local rc=0
  out="$(check_dir "$work")" || rc=$?
  [[ "$rc" -eq 1 ]] || fail "$1: broken ADR passed (rc=$rc)"
  [[ "$out" == *"$2"* ]] || fail "$1: unexpected report: $out"
}

fresh_dir() {
  work="$tmp/$1"
  mkdir "$work"
}

fresh_dir dangling
printf '## ADR-999997 old\n\n- status: superseded\n- superseded-by: ADR-999999\n' >"$work/a.md"
expect_broken dangling "superseded-by not in file: ADR-999999"

fresh_dir missing
printf '## ADR-999997 old\n\n- status: superseded\n' >"$work/a.md"
expect_broken missing "superseded without superseded-by"

# 参照先が別のファイルにしか無いときも失敗する
fresh_dir elsewhere
mkdir "$work/split"
printf '## ADR-999998 elsewhere\n\n- status: accepted\n' >"$work/split/a.md"
printf '## ADR-999997 old\n\n- status: superseded\n- superseded-by: ADR-999998\n' >"$work/split/b.md"
expect_broken elsewhere "ADR-999997: superseded-by not in file: ADR-999998"

echo "test-superseded-refs: OK"
