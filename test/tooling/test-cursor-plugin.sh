#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"

fail() {
  echo "test-cursor-plugin: FAIL: $*" >&2
  exit 1
}

resolve() {
  node -e 'const fs=require("fs"); console.log(fs.realpathSync(process.argv[1]))' "$1"
}

front_name() {
  awk '
    BEGIN { in_fm = 0 }
    /^---$/ { in_fm++; next }
    in_fm == 1 && /^name:[[:space:]]*/ {
      sub(/^name:[[:space:]]*/, "")
      sub(/[[:space:]]*$/, "")
      print
      exit
    }
  ' "$1"
}

run_node() {
  local file="$1" expr="$2" out
  if ! out="$(node -e "$expr" "$file" 2>&1)"; then
    fail "$file: node failed ($out)"
  fi
  printf '%s\n' "$out"
}

plugin_json="$ROOT/.cursor-plugin/plugin.json"
market_json="$ROOT/.cursor-plugin/marketplace.json"
[[ -f "$plugin_json" ]] || fail "missing $plugin_json"
[[ -f "$market_json" ]] || fail "missing $market_json"

plugin_name="$(run_node "$plugin_json" 'const fs=require("fs"); const d=JSON.parse(fs.readFileSync(process.argv[1],"utf8")); console.log(d.name)')"
[[ "$plugin_name" == "pistack" ]] || fail "plugin name: $plugin_name"

market_meta="$(run_node "$market_json" 'const fs=require("fs"); const d=JSON.parse(fs.readFileSync(process.argv[1],"utf8")); const p=d.plugins[0]; console.log(d.name+"\t"+p.source+"\t"+p.name)')"
market_name="${market_meta%%$'\t'*}"
market_rest="${market_meta#*$'\t'}"
market_source="${market_rest%%$'\t'*}"
market_plugin="${market_rest#*$'\t'}"
[[ "$market_name" == "pistack" ]] || fail "marketplace name: $market_name"
[[ "$market_source" == "." ]] || fail "marketplace source: $market_source"
[[ "$market_plugin" == "pistack" ]] || fail "marketplace plugin name: $market_plugin"

skills_rel="$(run_node "$plugin_json" 'const fs=require("fs"); const d=JSON.parse(fs.readFileSync(process.argv[1],"utf8")); console.log(d.skills)')"
agents_rel="$(run_node "$plugin_json" 'const fs=require("fs"); const d=JSON.parse(fs.readFileSync(process.argv[1],"utf8")); console.log(d.agents)')"
[[ -d "$ROOT/$skills_rel" ]] || fail "plugin skills path is not a directory: $skills_rel"
[[ -d "$ROOT/$agents_rel" ]] || fail "plugin agents path is not a directory: $agents_rel"

skill_count=0
for skill_md in "$ROOT"/skills/*/SKILL.md; do
  [[ -e "$skill_md" ]] || fail "no skills"
  skill_dir="$(dirname "$skill_md")"
  skill_name="$(basename "$skill_dir")"
  got="$(front_name "$skill_md")"
  [[ "$got" == "$skill_name" ]] || fail "skill frontmatter name '$got' != $skill_name"
  link="$ROOT/.cursor/skills/$skill_name"
  [[ -L "$link" ]] || fail "$link is not a symlink"
  [[ "$(resolve "$link")" == "$(resolve "$skill_dir")" ]] || fail "$link does not resolve to $skill_dir"
  skill_count=$((skill_count + 1))
done
[[ "$skill_count" -gt 0 ]] || fail "no skills linked"

for name in ichy-mode ichy-setup; do
  if [[ -e "$ROOT/agents/$name.md" || -L "$ROOT/agents/$name.md" ]]; then
    fail "unexpected agent file: agents/$name.md"
  fi
done

worker_count=0
for agent in "$ROOT"/agents/*.md; do
  [[ -e "$agent" ]] || fail "no worker agents"
  stem="$(basename "$agent" .md)"
  got="$(front_name "$agent")"
  [[ "$got" == "$stem" ]] || fail "agent frontmatter name '$got' != $stem"
  link="$ROOT/.cursor/agents/$stem.md"
  [[ -L "$link" ]] || fail "$link is not a symlink"
  [[ "$(resolve "$link")" == "$(resolve "$agent")" ]] || fail "$link does not resolve to $agent"
  worker_count=$((worker_count + 1))
done
[[ "$worker_count" -gt 0 ]] || fail "no worker agents"

echo "test-cursor-plugin: OK"
