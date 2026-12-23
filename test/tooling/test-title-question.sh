#!/usr/bin/env bash
# 質問で終わったかの判定（asksUser）を、hook と pi の拡張の両方に同じケースで当てる。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"

fail() {
  echo "test-title-question: FAIL: $*" >&2
  exit 1
}

command -v node >/dev/null 2>&1 || fail "node is required (node 22.6+ with TypeScript stripping)"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

cat >"$tmp/check.mjs" <<'JS'
import fs from "node:fs";
import path from "node:path";
import { pathToFileURL } from "node:url";

const repo = process.argv[2];
const cases = JSON.parse(fs.readFileSync(path.join(repo, "test/tooling/title-question-cases.json"), "utf8"));
let failures = 0;
if (!cases.some((c) => c.ask) || !cases.some((c) => !c.ask)) {
  failures += 1;
  console.error("FAIL the cases need both answers");
}
for (const file of ["hooks/pistack-title.mjs", "extensions/pistack-title.ts"]) {
  const { asksUser } = await import(pathToFileURL(path.join(repo, file)).href);
  const others = [undefined, null, 1, {}].map((text) => ({ ask: false, text }));
  for (const { ask, text } of [...cases, ...others]) {
    const got = asksUser(text);
    if (got === ask) continue;
    failures += 1;
    console.error(`FAIL ${file}: expected ${ask}, got ${got}: ${JSON.stringify(text)}`);
  }
  // 閉じないコメントの開始記号が続いても、時間は長さにほぼ比例する（2乗なら数秒かかる）
  const started = performance.now();
  asksUser("<!--".repeat(50000));
  const elapsed = performance.now() - started;
  if (elapsed > 1000) {
    failures += 1;
    console.error(`FAIL ${file}: unclosed comments took ${Math.round(elapsed)}ms`);
  }
}
if (failures > 0) process.exit(1);
console.log(`title-question: ${cases.length} cases passed on both`);
JS

if node --experimental-strip-types -e '0' >/dev/null 2>&1; then
  node --experimental-strip-types "$tmp/check.mjs" "$ROOT" || fail "asksUser cases"
else
  node "$tmp/check.mjs" "$ROOT" || fail "asksUser cases"
fi

echo "test-title-question: OK"
