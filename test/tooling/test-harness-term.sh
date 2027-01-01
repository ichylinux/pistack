#!/usr/bin/env bash
# 用語の検査。エージェントの実行環境は「ハーネス」/ harness、マシンは「ホスト」/ host と書く。
# 定義は shared/hosts.md の「用語」にある。名前（--host、HOSTS.md など）に残る host は対象にしない。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"

fail() {
  echo "test-harness-term: FAIL: $*" >&2
  exit 1
}

# マシンの意味で使う言い方を除いても「ホスト」/ host が残る行を出す。用語の節、コードブロックの
# コマンド、英語版のバッククォートの中は見ない。マシンの意味の新しい言い方は、ここに足す。
stray_lines() { # <file>
  awk '
    /^```/ { fence = !fence }
    !fence && /^## / { terms = ($0 == "## 用語" || $0 == "## Terms") }
    terms { next }
    {
      line = $0
      gsub(/(同じ|別)ホスト|ホスト名/, "", line)
      if (line ~ /ホスト/) { print FILENAME ":" FNR ": " $0; next }
    }
    FILENAME ~ /\.en\.md$/ {
      gsub(/`[^`]*`/, "", line)
      gsub(/[Ss]ame host|[Aa]nother host|[Hh]ost name/, "", line)
      gsub(/hosts(\.en)?\.md|ichy-models\.sh host/, "", line)
      if (line ~ /(^|[^A-Za-z_-])[Hh]osts?([^A-Za-z_]|$)|[Pp]er-host/) print FILENAME ":" FNR ": " $0
    }
  ' "$1"
}

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# 検査器が違反を検出し、マシンの意味と名前を通す
while IFS= read -r line; do
  printf '%s\n' "$line" >"$tmp/bad.en.md"
  [[ -n "$(stray_lines "$tmp/bad.en.md")" ]] || fail "checker missed: $line"
done <<'LINES'
ホストごとに一覧を1本持つ
別ホストから、ホスト差分を読む
One list per host.
Per-host sections
| Host | List |
LINES
cat >"$tmp/good.en.md" <<'LINES'
## Terms

- **Host** (ホスト): a machine.

## Claims

同じホストで pid が生きている。別ホストの行。claim のホスト名。
On the same host, or another host. The claim host name. `--host` and `host:owner` in `HOSTS.md`.
LINES
[[ -z "$(stray_lines "$tmp/good.en.md")" ]] || fail "checker rejected: $(stray_lines "$tmp/good.en.md")"

count=0
for doc in "$ROOT"/README*.md "$ROOT"/AGENTS.md "$ROOT"/docs/*.md "$ROOT"/shared/*.md "$ROOT"/skills/*/SKILL*.md; do
  [[ -f "$doc" ]] || fail "missing $doc"
  hits="$(stray_lines "$doc")"
  [[ -z "$hits" ]] || fail "use ハーネス / harness for the agent environment (shared/hosts.md 「用語」): $hits"
  count=$((count + 1))
done
[[ "$count" -ge 30 ]] || fail "expected at least 30 documents, found $count"

section() { # <file> <heading>
  awk -v h="$2" '$0 == h { f = 1; next } f && /^## / { exit } f' "$1"
}
ja="$(section "$ROOT/shared/hosts.md" '## 用語')"
en="$(section "$ROOT/shared/hosts.en.md" '## Terms')"
for needle in '**ハーネス**' '**ホスト**' '`--host`' '`ICHY_SETUP_HOST`' '`HOSTS.md`'; do
  grep -qF -- "$needle" <<<"$ja" || fail "shared/hosts.md 用語 lacks $needle"
done
for needle in '**Harness**' '**Host**' '`--host`' '`ICHY_SETUP_HOST`' '`HOSTS.md`'; do
  grep -qF -- "$needle" <<<"$en" || fail "shared/hosts.en.md Terms lacks $needle"
done

echo "test-harness-term: OK"
