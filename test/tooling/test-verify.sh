#!/usr/bin/env bash
# scripts/verify.sh の探索・失敗伝播・test/ レイアウト規約の回帰テスト
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
VERIFY_SRC="$ROOT/scripts/verify.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-verify: FAIL: $*" >&2
  exit 1
}

assert_contains() {
  [[ "$1" == *"$2"* ]] || fail "$3"
}

assert_not_contains() {
  [[ "$1" != *"$2"* ]] || fail "$3"
}

# 最小 repo: verify.sh が通る骨格（スキル ichy-fix + スタブテスト）
skeleton_repo() {
  local d="$1"
  local skill="${2:-ichy-fix}"
  mkdir -p "$d/scripts" "$d/skills/$skill/scripts" "$d/test/$skill"
  cp "$VERIFY_SRC" "$d/scripts/verify.sh"
  chmod +x "$d/scripts/verify.sh"
  cat >"$d/.gitignore" <<'EOF'
/tmp
EOF
  cat >"$d/README.md" <<EOF
# mini

## スキル一覧

### $skill
EOF
  cat >"$d/README.en.md" <<EOF
# mini

## Skills

### $skill
EOF
  printf '%s\n' '#!/usr/bin/env bash' 'true' >"$d/skills/$skill/scripts/stub.sh"
  chmod +x "$d/skills/$skill/scripts/stub.sh"
  git -C "$d" init -q
}

run_verify() {
  local d="$1"
  (cd "$d" && ./scripts/verify.sh 2>&1)
}

# (a) 成功する test-*.sh → verify exit 0 かつ OK 行
case_a() {
  local d="$tmpd/case-a"
  skeleton_repo "$d"
  cat >"$d/test/ichy-fix/test-ok.sh" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
  chmod +x "$d/test/ichy-fix/test-ok.sh"
  out="$(run_verify "$d")" || fail "(a) verify should exit 0"
  assert_contains "$out" "OK: test-ok.sh" "(a) should run test-ok.sh"
}

# (b) 失敗するテスト → verify 非 0、後続未実行の痕跡（2本目の OK が出ない）
case_b() {
  local d="$tmpd/case-b"
  skeleton_repo "$d"
  cat >"$d/test/ichy-fix/test-fail.sh" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF
  chmod +x "$d/test/ichy-fix/test-fail.sh"
  cat >"$d/test/ichy-fix/test-never.sh" <<'EOF'
#!/usr/bin/env bash
echo "should not run"
exit 0
EOF
  chmod +x "$d/test/ichy-fix/test-never.sh"
  set +e
  out="$(VERIFY_JOBS=1 run_verify "$d" 2>&1)"
  ec=$?
  set -e
  [[ "$ec" -ne 0 ]] || fail "(b) verify should fail on test-fail.sh"
  assert_contains "$out" "test/ichy-fix/test-fail.sh (exit 1)" "(b) message names the failed test"
  assert_not_contains "$out" "should not run" "(b) must not run later tests"
  assert_not_contains "$out" "OK: test-never.sh" "(b) must stop after failure"
}

# (c) 実行ビットなし
case_c() {
  local d="$tmpd/case-c"
  skeleton_repo "$d"
  cat >"$d/test/ichy-fix/test-noexec.sh" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
  chmod 644 "$d/test/ichy-fix/test-noexec.sh"
  set +e
  out="$(run_verify "$d" 2>&1)"
  ec=$?
  set -e
  [[ "$ec" -ne 0 ]] || fail "(c) verify should fail"
  assert_contains "$out" "not executable" "(c) message"
}

# (d) test-*.sh が 0 本
case_d() {
  local d="$tmpd/case-d"
  skeleton_repo "$d"
  set +e
  out="$(run_verify "$d" 2>&1)"
  ec=$?
  set -e
  [[ "$ec" -ne 0 ]] || fail "(d) verify should fail with no tests"
  assert_contains "$out" "no test/*/test-*.sh found" "(d) message"
}

# test/foo だけある（skills/foo なし）→ FAIL（R-002）
case_orphan_test_dir() {
  local d="$tmpd/case-orphan"
  skeleton_repo "$d"
  mkdir -p "$d/test/foo"
  cat >"$d/test/foo/test-ok.sh" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
  chmod +x "$d/test/foo/test-ok.sh"
  set +e
  out="$(run_verify "$d" 2>&1)"
  ec=$?
  set -e
  [[ "$ec" -ne 0 ]] || fail "orphan test/foo should fail"
  assert_contains "$out" "test/foo" "orphan dir message"
}

# ネストした test-*.sh → 実行されず規約違反で FAIL（R-003）
case_nested_sh() {
  local d="$tmpd/case-nested"
  skeleton_repo "$d"
  mkdir -p "$d/test/ichy-fix/unit"
  cat >"$d/test/ichy-fix/test-ok.sh" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
  chmod +x "$d/test/ichy-fix/test-ok.sh"
  cat >"$d/test/ichy-fix/unit/test-deep.sh" <<'EOF'
#!/usr/bin/env bash
exit 9
EOF
  chmod +x "$d/test/ichy-fix/unit/test-deep.sh"
  set +e
  out="$(run_verify "$d" 2>&1)"
  ec=$?
  set -e
  [[ "$ec" -ne 0 ]] || fail "nested test-*.sh should fail verify"
  assert_contains "$out" "unexpected shell script" "nested sh message"
}

# fixtures 内の .sh（test- で始まらない）→ FAIL
case_fixture_helper_sh() {
  local d="$tmpd/case-fixture-sh"
  skeleton_repo "$d"
  mkdir -p "$d/test/ichy-fix/fixtures"
  cat >"$d/test/ichy-fix/test-ok.sh" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
  chmod +x "$d/test/ichy-fix/test-ok.sh"
  cat >"$d/test/ichy-fix/fixtures/helper.sh" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
  chmod +x "$d/test/ichy-fix/fixtures/helper.sh"
  set +e
  out="$(run_verify "$d" 2>&1)"
  ec=$?
  set -e
  [[ "$ec" -ne 0 ]] || fail "fixture .sh should fail verify"
  assert_contains "$out" "unexpected shell script" "fixture sh message"
}

# test/ 自体が無い → 明示 FAIL（find の set -e 脱出）
case_no_test_dir() {
  local d="$tmpd/case-notest"
  skeleton_repo "$d"
  rm -rf "$d/test"
  set +e
  out="$(run_verify "$d" 2>&1)"
  ec=$?
  set -e
  [[ "$ec" -ne 0 ]] || fail "missing test/ should fail verify"
  assert_contains "$out" "no test/*/test-*.sh found" "missing test/ message"
}

# symlink の test サブディレクトリは規約違反
case_symlink_test_dir() {
  local d="$tmpd/case-symlink"
  local payload="$tmpd/evilpayload"
  skeleton_repo "$d"
  mkdir -p "$payload"
  cat >"$payload/test-hidden.sh" <<'EOF'
#!/usr/bin/env bash
exit 9
EOF
  chmod +x "$payload/test-hidden.sh"
  ln -s "$payload" "$d/test/evil"
  set +e
  out="$(run_verify "$d" 2>&1)"
  ec=$?
  set -e
  [[ "$ec" -ne 0 ]] || fail "symlink test dir should fail verify"
  assert_contains "$out" "must not contain symlinks" "symlink message"
  assert_contains "$out" "test/evil" "symlink rel path"
}

# test/ 自体が symlink → 専用メッセージ
case_symlink_test_root() {
  local d="$tmpd/case-symlink-root"
  local payload="$tmpd/payload-root"
  skeleton_repo "$d"
  mv "$d/test" "$payload"
  ln -s "$payload" "$d/test"
  set +e
  out="$(run_verify "$d" 2>&1)"
  ec=$?
  set -e
  [[ "$ec" -ne 0 ]] || fail "symlink test/ should fail verify"
  assert_contains "$out" "must not be a symlink" "test/ root symlink message"
}

# test/<skill>/test-*.sh が symlink → FAIL（無言スキップ防止）
case_symlink_test_file() {
  local d="$tmpd/case-symlink-file"
  local payload="$tmpd/payload-linkfile"
  skeleton_repo "$d"
  mkdir -p "$payload"
  cat >"$d/test/ichy-fix/test-ok.sh" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
  chmod +x "$d/test/ichy-fix/test-ok.sh"
  cat >"$payload/test-linked.sh" <<'EOF'
#!/usr/bin/env bash
exit 9
EOF
  chmod +x "$payload/test-linked.sh"
  ln -s "$payload/test-linked.sh" "$d/test/ichy-fix/test-linked.sh"
  set +e
  out="$(run_verify "$d" 2>&1)"
  ec=$?
  set -e
  [[ "$ec" -ne 0 ]] || fail "symlink test file should fail verify"
  assert_contains "$out" "test/ichy-fix/test-linked.sh" "symlink test file path"
}

# test/<skill>/<link>/ 配下の symlink ディレクトリ
case_symlink_test_nested_dir() {
  local d="$tmpd/case-symlink-nested"
  local payload="$tmpd/payload-nested"
  skeleton_repo "$d"
  cat >"$d/test/ichy-fix/test-ok.sh" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
  chmod +x "$d/test/ichy-fix/test-ok.sh"
  mkdir -p "$payload"
  cat >"$payload/test-hidden.sh" <<'EOF'
#!/usr/bin/env bash
exit 9
EOF
  chmod +x "$payload/test-hidden.sh"
  ln -s "$payload" "$d/test/ichy-fix/linked"
  set +e
  out="$(run_verify "$d" 2>&1)"
  ec=$?
  set -e
  [[ "$ec" -ne 0 ]] || fail "symlink nested dir should fail verify"
  assert_contains "$out" "test/ichy-fix/linked" "symlink nested dir path"
}

# 構文エラーを含む test-*.sh → bash -n で FAIL
case_bash_n_syntax_error() {
  local d="$tmpd/case-bash-n"
  skeleton_repo "$d"
  cat >"$d/test/ichy-fix/test-broken.sh" <<'EOF'
#!/usr/bin/env bash
if then fi
EOF
  chmod +x "$d/test/ichy-fix/test-broken.sh"
  set +e
  out="$(run_verify "$d" 2>&1)"
  ec=$?
  set -e
  [[ "$ec" -ne 0 ]] || fail "syntax error should fail verify"
  assert_contains "$out" "bash -n" "bash -n message"
  assert_contains "$out" "test-broken.sh" "broken test path"
}

# bash 3.2 互換の検証は scripts/verify-bash32.sh に集約し、CI と README が同じ入口を指す
# （実挙動そのものは docker が要るため CI ジョブで確認する）
case_bash32_wired() {
  local s="$ROOT/scripts/verify-bash32.sh"
  [[ -x "$s" ]] || fail "scripts/verify-bash32.sh missing or not executable"
  grep -qF './scripts/verify-bash32.sh' "$ROOT/.github/workflows/verify.yml" \
    || fail "workflow must run ./scripts/verify-bash32.sh"
  if grep -q 'docker run' "$ROOT/.github/workflows/verify.yml"; then
    fail "workflow must not inline docker run (keep it in scripts/verify-bash32.sh)"
  fi
}

# CI の checkout / setup-node は Node 24 ランナー向けの v7 を使う
case_github_actions_node24_actions() {
  local wf="$ROOT/.github/workflows/verify.yml"
  grep -qE 'actions/checkout@v4|actions/setup-node@v4' "$wf" &&
    fail "workflow must not use checkout/setup-node v4 (Node 20 deprecation)"
  [[ "$(grep -cE 'actions/checkout@v7' "$wf")" -eq 3 ]] ||
    fail "workflow must use actions/checkout@v7 in all three jobs"
  [[ "$(grep -cE 'actions/setup-node@v7' "$wf")" -eq 1 ]] ||
    fail "workflow must use actions/setup-node@v7 once in verify job"
  grep -qE 'actions/setup-node@v7' "$wf" &&
    grep -qF 'node-version: 22' "$wf" ||
    fail "setup-node must keep node-version: 22"
}

# GitHub Actions は main への push と既存の週次 schedule だけ
case_github_actions_main_only_triggers() {
  local wf="$ROOT/.github/workflows/verify.yml"
  grep -qE '^  pull_request:' "$wf" &&
    fail "workflow must not trigger on pull_request"
  grep -qE '^  push:$' "$wf" ||
    fail "workflow must trigger on push"
  awk '
    $0 == "  push:" { in_push=1; next }
    in_push && /^  [A-Za-z0-9_]+:/ { exit }
    in_push && $0 == "    branches:" { branches=1 }
    in_push && $0 == "      - main" { main=1 }
    in_push && /^      - / && $0 != "      - main" { extra=1 }
    END { exit (branches && main && !extra) ? 0 : 1 }
  ' "$wf" || fail "push must be limited to main"
  grep -qE '^  schedule:$' "$wf" ||
    fail "schedule must remain"
  grep -qF 'cron: "0 3 * * 1"' "$wf" ||
    fail "existing weekly cron must remain"
}

# 予約名 test/tooling/ は skills/tooling なしで許可される
case_tooling_reserved() {
  local d="$tmpd/case-tooling"
  skeleton_repo "$d"
  mkdir -p "$d/test/tooling"
  cat >"$d/test/tooling/test-meta.sh" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
  chmod +x "$d/test/tooling/test-meta.sh"
  out="$(run_verify "$d")" || fail "test/tooling should be allowed"
  assert_contains "$out" "OK: test-meta.sh" "tooling test should run"
}

# スキル脚本を壊すとそのスキルの test が落ち、verify が非 0 になる
case_readme_relative_link_ok() {
  local d="$tmpd/case-rel-ok"
  skeleton_repo "$d"
  {
    echo
    echo '## ライセンス'
    echo
    echo '[LICENSE](LICENSE) を参照。'
  } >>"$d/README.md"
  touch "$d/LICENSE"
  cat >"$d/test/ichy-fix/test-ok-rel.sh" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
  chmod +x "$d/test/ichy-fix/test-ok-rel.sh"
  out="$(run_verify "$d")" || fail "README relative link should pass"
  assert_contains "$out" "README relative link: LICENSE" "relative link ok message"
}

case_readme_relative_link_missing() {
  local d="$tmpd/case-rel-miss"
  skeleton_repo "$d"
  {
    echo
    echo '## ライセンス'
    echo
    echo '[LICENSE](MISSING.md) を参照。'
  } >>"$d/README.md"
  cat >"$d/test/ichy-fix/test-ok-rel.sh" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
  chmod +x "$d/test/ichy-fix/test-ok-rel.sh"
  set +e
  out="$(run_verify "$d" 2>&1)"
  ec=$?
  set -e
  [[ "$ec" -ne 0 ]] || fail "broken README relative link should fail verify"
  assert_contains "$out" "relative link" "relative link failure message"
}

# スキップ対象（アンカー / http / https / mailto）のみの README は検査 0 件で通る
case_readme_relative_link_skip() {
  local d="$tmpd/case-rel-skip"
  skeleton_repo "$d"
  {
    echo
    echo '[a](#section) [b](http://example.com) [c](https://example.com) [d](mailto:a@b.example)'
  } >>"$d/README.md"
  cat >"$d/test/ichy-fix/test-ok-skip.sh" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
  chmod +x "$d/test/ichy-fix/test-ok-skip.sh"
  out="$(run_verify "$d")" || fail "skip-only README should pass verify"
  assert_contains "$out" "README relative links: none" "skip-only README should report none"
  assert_not_contains "$out" "README relative link: #" "anchor must not be checked"
  assert_not_contains "$out" "README relative link: http" "http link must not be checked"
}

# スキップ対象と相対リンクが混在しても、検査されるのは相対リンク 1 本だけ
case_readme_relative_link_mixed() {
  local d="$tmpd/case-rel-mixed"
  local count
  skeleton_repo "$d"
  {
    echo
    echo '[a](#section) [b](https://example.com) [c](mailto:a@b.example) [LICENSE](LICENSE)'
  } >>"$d/README.md"
  touch "$d/LICENSE"
  cat >"$d/test/ichy-fix/test-ok-mixed.sh" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
  chmod +x "$d/test/ichy-fix/test-ok-mixed.sh"
  out="$(run_verify "$d")" || fail "mixed README should pass verify"
  count="$(printf '%s\n' "$out" | grep -c 'README relative link: LICENSE')"
  [[ "$count" -eq 1 ]] || fail "expected exactly one checked relative link, got $count"
  assert_contains "$out" "README relative links: 1 checked" "checked count message"
}

# タイトル付きリンク / コードフェンス内の例 / 絶対パスは誤検知しない
case_readme_relative_link_markdown_edges() {
  local d="$tmpd/case-rel-edges"
  skeleton_repo "$d"
  {
    echo
    echo '[x](LICENSE "MIT")'
    echo '[y](/etc/hostname)'
    echo
    echo '```'
    echo '[z](does-not-exist.md)'
    echo '```'
  } >>"$d/README.md"
  touch "$d/LICENSE"
  cat >"$d/test/ichy-fix/test-ok-edges.sh" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
  chmod +x "$d/test/ichy-fix/test-ok-edges.sh"
  out="$(run_verify "$d")" || fail "markdown link forms must not fail verify"
  assert_contains "$out" "README relative link: LICENSE" "titled link should resolve to LICENSE"
  assert_contains "$out" "README relative links: 1 checked" "only the real relative link is checked"
}

case_skill_script_regression() {
  local d="$tmpd/case-regression"
  local lf="$d/skills/ichy-fix/scripts/list-findings.sh"
  skeleton_repo "$d"
  cat >"$lf" <<'EOF'
#!/usr/bin/env bash
[[ "${2:-}" == "--open" ]] || exit 1
echo "R-001	open	regression-guard"
EOF
  chmod +x "$lf"
  cat >"$d/test/ichy-fix/test-lf.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
out="$("$root/skills/ichy-fix/scripts/list-findings.sh" /dev/null --open)"
[[ "$out" == *"regression-guard"* ]] || exit 1
EOF
  chmod +x "$d/test/ichy-fix/test-lf.sh"
  run_verify "$d" >/dev/null || fail "sanity: should pass before mutation"
  printf '\nexit 1\n' >>"$lf"
  set +e
  ec="$(run_verify "$d" >/dev/null 2>&1; echo $?)"
  set -e
  [[ "$ec" -ne 0 ]] || fail "broken list-findings should fail verify"
}

# README.en.md が無い → FAIL（英語版は必須）
case_en_readme_missing() {
  local d="$tmpd/case-en-missing"
  skeleton_repo "$d"
  rm -f "$d/README.en.md"
  cat >"$d/test/ichy-fix/test-ok.sh" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
  chmod +x "$d/test/ichy-fix/test-ok.sh"
  set +e
  out="$(run_verify "$d" 2>&1)"
  ec=$?
  set -e
  [[ "$ec" -ne 0 ]] || fail "(en-missing) verify should fail without README.en.md"
  assert_contains "$out" "README.en.md" "(en-missing) message"
}

# README.en.md の「## Skills」節と skills/ の不一致 → FAIL
case_en_skill_mismatch() {
  local d="$tmpd/case-en-skill"
  skeleton_repo "$d"
  mkdir -p "$d/skills/ichy-other/scripts"
  cat >"$d/test/ichy-fix/test-ok.sh" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
  chmod +x "$d/test/ichy-fix/test-ok.sh"
  # 日本語版には ichy-other の ### があり、英語版には無い（英語版だけ不一致にする）
  printf '\n### ichy-other\n' >>"$d/README.md"
  set +e
  out="$(run_verify "$d" 2>&1)"
  ec=$?
  set -e
  [[ "$ec" -ne 0 ]] || fail "(en-skill) verify should fail when README.en.md misses a skill"
  assert_contains "$out" "README.en skill list differ" "(en-skill) message"
}

# 内部スキル（description に not a direct entry point）は README に載せない。載せると FAIL
case_internal_skill_unlisted() {
  local d="$tmpd/case-internal" out ec readme
  skeleton_repo "$d"
  mkdir -p "$d/skills/ichy-inner"
  printf '%s\n' '---' 'name: ichy-inner' \
    'description: Inner step. Internal skill; it is not a direct entry point.' '---' \
    >"$d/skills/ichy-inner/SKILL.md"
  printf '#!/usr/bin/env bash\nexit 0\n' >"$d/test/ichy-fix/test-ok.sh"
  chmod +x "$d/test/ichy-fix/test-ok.sh"
  out="$(run_verify "$d")" || fail "(internal) an unlisted internal skill should pass: $out"
  assert_contains "$out" "entry skills match README skill list" "(internal) ja list is checked"
  assert_contains "$out" "entry skills match README.en skill list" "(internal) en list is checked"
  for readme in README.md README.en.md; do
    cp "$d/$readme" "$tmpd/readme-backup"
    printf '\n### ichy-inner\n' >>"$d/$readme"
    set +e
    out="$(run_verify "$d" 2>&1)"
    ec=$?
    set -e
    [[ "$ec" -ne 0 ]] || fail "(internal) $readme must not list an internal skill"
    assert_contains "$out" "${readme%.md} skill list differ" "(internal) message for $readme"
    cp "$tmpd/readme-backup" "$d/$readme"
  done
}

# 英語版の ## Skills 節は、日本語版の見出しでは代わりにならない
case_en_skill_heading_required() {
  local d="$tmpd/case-en-heading"
  skeleton_repo "$d"
  cat >"$d/README.en.md" <<EOF
# mini

## スキル一覧

### ichy-fix
EOF
  set +e
  out="$(run_verify "$d" 2>&1)"
  ec=$?
  set -e
  [[ "$ec" -ne 0 ]] || fail "(en-heading) README.en.md must use ## Skills"
  assert_contains "$out" "README.en skill list differ" "(en-heading) message"
}

# 英語版の相対リンクが無ければ FAIL、実在すれば OK
case_en_relative_link_missing() {
  local d="$tmpd/case-en-rel-miss"
  skeleton_repo "$d"
  printf '\n[x](MISSING.md)\n' >>"$d/README.en.md"
  cat >"$d/test/ichy-fix/test-ok.sh" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
  chmod +x "$d/test/ichy-fix/test-ok.sh"
  set +e
  out="$(run_verify "$d" 2>&1)"
  ec=$?
  set -e
  [[ "$ec" -ne 0 ]] || fail "(en-rel-miss) broken English relative link should fail verify"
  assert_contains "$out" "README.en relative link not found: MISSING.md" "(en-rel-miss) message"
}

case_en_relative_link_ok() {
  local d="$tmpd/case-en-rel-ok"
  skeleton_repo "$d"
  printf '\n[LICENSE](LICENSE)\n' >>"$d/README.en.md"
  touch "$d/LICENSE"
  cat >"$d/test/ichy-fix/test-ok.sh" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
  chmod +x "$d/test/ichy-fix/test-ok.sh"
  out="$(run_verify "$d")" || fail "(en-rel-ok) English relative link should pass"
  assert_contains "$out" "README.en relative link: LICENSE" "(en-rel-ok) message"
}

# --links-only は README.md と README.en.md の外部 URL を両方検査する（curl はスタブ）
case_en_links_only() {
  local d="$tmpd/case-en-links"
  local stub="$tmpd/stub-bin"
  local log="$tmpd/curl-calls.log"
  skeleton_repo "$d"
  printf '\n[ja](https://ja-only.example/)\n' >>"$d/README.md"
  printf '\n[en](https://en-only.example/)\n' >>"$d/README.en.md"
  mkdir -p "$stub"
  cat >"$stub/curl" <<EOF
#!/usr/bin/env bash
echo "\$*" >>"$log"
printf '200'
EOF
  chmod +x "$stub/curl"
  out="$(cd "$d" && PATH="$stub:$PATH" ./scripts/verify.sh --links-only 2>&1)" \
    || fail "(en-links) --links-only should pass with stub curl"
  assert_contains "$out" "all link checks passed" "(en-links) final message"
  grep -qF 'https://en-only.example/' "$log" || fail "(en-links) English README URL must be checked"
  grep -qF 'https://ja-only.example/' "$log" || fail "(en-links) Japanese README URL must be checked"
}

# 並列: 2本が互いの開始を待つ。同時に動かなければ通らない
case_parallel() {
  local d="$tmpd/case-parallel" me other
  skeleton_repo "$d"
  for me in one two; do
    other=two
    [[ "$me" == one ]] || other=one
    cat >"$d/test/ichy-fix/test-$me.sh" <<EOF
#!/usr/bin/env bash
: >"$d/$me.started"
i=0
while [[ ! -e "$d/$other.started" ]]; do
  [[ "\$i" -lt 200 ]] || exit 1
  sleep 0.05
  i=\$((i + 1))
done
echo "output of $me"
EOF
    chmod +x "$d/test/ichy-fix/test-$me.sh"
  done
  out="$(VERIFY_JOBS=2 run_verify "$d")" || fail "(parallel) two tests should run at once: $out"
  assert_contains "$out" $'output of one\nverify: OK: test-one.sh' "(parallel) output stays with its test (one)"
  assert_contains "$out" $'output of two\nverify: OK: test-two.sh' "(parallel) output stays with its test (two)"
}

# 並列でも失敗を伝える。同時に動いていたテストの失敗もすべて名指しする
case_parallel_failure() {
  local d="$tmpd/case-parallel-fail" name ec
  skeleton_repo "$d"
  for name in a b; do
    cat >"$d/test/ichy-fix/test-$name.sh" <<EOF
#!/usr/bin/env bash
: >"$d/$name.started"
i=0
while [[ ! -e "$d/a.started" || ! -e "$d/b.started" ]]; do
  [[ "\$i" -lt 200 ]] || exit 9
  sleep 0.05
  i=\$((i + 1))
done
echo "reason of $name" >&2
exit 3
EOF
    chmod +x "$d/test/ichy-fix/test-$name.sh"
  done
  set +e
  out="$(VERIFY_JOBS=2 run_verify "$d")"
  ec=$?
  set -e
  [[ "$ec" -eq 1 ]] || fail "(parallel-fail) verify should exit 1, got $ec"
  for name in a b; do
    assert_contains "$out" "reason of $name" "(parallel-fail) shows the output of $name"
    assert_contains "$out" "test/ichy-fix/test-$name.sh (exit 3)" "(parallel-fail) names $name"
  done
  assert_not_contains "$out" "all checks passed" "(parallel-fail) must not report success"
}

case_jobs_invalid() {
  local d="$tmpd/case-jobs" value ec
  skeleton_repo "$d"
  printf '#!/usr/bin/env bash\nexit 0\n' >"$d/test/ichy-fix/test-ok.sh"
  chmod +x "$d/test/ichy-fix/test-ok.sh"
  for value in 0 -1 two 1000; do
    set +e
    out="$(VERIFY_JOBS="$value" run_verify "$d")"
    ec=$?
    set -e
    [[ "$ec" -eq 1 ]] || fail "(jobs) VERIFY_JOBS=$value should exit 1, got $ec"
    assert_contains "$out" "VERIFY_JOBS must be" "(jobs) message for $value"
  done
}

# テストの中で SIGINT を trap できる（& の起動で無視されたままにならない）
case_sigint_not_ignored() {
  local d="$tmpd/case-sigint"
  skeleton_repo "$d"
  cat >"$d/test/ichy-fix/test-int.sh" <<'EOF'
#!/usr/bin/env bash
trap 'exit 0' INT
kill -INT "$$"
exit 1
EOF
  chmod +x "$d/test/ichy-fix/test-int.sh"
  out="$(run_verify "$d")" || fail "(sigint) a test must be able to trap SIGINT: $out"
}

# 大きい出力どうしも混ざらない。読み手が遅いパイプでは、4096 バイトを超える書き込みが分割される
case_parallel_large_output() {
  local d="$tmpd/case-large" name got
  skeleton_repo "$d"
  for name in a b; do
    cat >"$d/test/ichy-fix/test-$name.sh" <<EOF
#!/usr/bin/env bash
awk 'BEGIN { for (i = 0; i < 6000; i++) print "large output line of $name" }'
EOF
    chmod +x "$d/test/ichy-fix/test-$name.sh"
  done
  (cd "$d" && VERIFY_JOBS=2 ./scripts/verify.sh 2>&1) | { sleep 1; cat; } >"$d/out" ||
    fail "(large) verify should pass"
  got="$(grep 'large output' "$d/out" | uniq -c | awk '{ print $1, $NF }' | sort -k2)"
  [[ "$got" == $'6000 a\n6000 b' ]] || fail "(large) outputs are mixed: $got"
}

# 競合で負けた mkdir が成功を返す環境（uutils 0.8）でも、同じテストを二重に動かさない
case_claim_without_mkdir() {
  local d="$tmpd/case-claim" stub="$tmpd/stub-mkdir" real name
  real="$(command -v mkdir)"
  skeleton_repo "$d"
  mkdir -p "$stub"
  cat >"$stub/mkdir" <<EOF
#!/usr/bin/env bash
[[ \$# -eq 1 ]] || exec "$real" "\$@"
[[ ! -e "\$1" ]] || exit 1
sleep 0.3
"$real" "\$1" 2>/dev/null || [[ -d "\$1" ]]
EOF
  chmod +x "$stub/mkdir"
  for name in a b; do
    printf '#!/usr/bin/env bash\necho "%s" >>"%s/runs"\nsleep 0.2\n' "$name" "$d" >"$d/test/ichy-fix/test-$name.sh"
    chmod +x "$d/test/ichy-fix/test-$name.sh"
  done
  out="$(PATH="$stub:$PATH" VERIFY_JOBS=2 run_verify "$d")" || fail "(claim) verify should pass: $out"
  [[ "$(sort "$d/runs")" == $'a\nb' ]] || fail "(claim) each test runs once: $(cat "$d/runs")"
}

# 出力を出したあと、終了コードを読むのに時間がかかる環境。その間に中断が届いても名前は漏れない
slow_cat_dir() {
  local stub="$tmpd/stub-cat" real
  real="$(command -v cat)"
  mkdir -p "$stub"
  cat >"$stub/cat" <<EOF
#!/usr/bin/env bash
case "\$*" in */rc) sleep 1 ;; esac
exec "$real" "\$@"
EOF
  chmod +x "$stub/cat"
  printf '%s\n' "$stub"
}

# verify を止めたら、動いているテストとその子も止まり、一時ディレクトリも残らない。
# 先に失敗していたテストと、止めたときに動いていたテストは名前と出力が分かる。
case_interrupt() { # <signal> <exit status> [PATH に足すディレクトリ]
  local sig="$1" want="$2" extra="${3:-}" d="$tmpd/case-stop-$1${3:+-slow}" pid child i=0 ec
  skeleton_repo "$d"
  cat >"$d/test/ichy-fix/test-long.sh" <<EOF
#!/usr/bin/env bash
echo "progress of long"
sleep 60 &
echo "\$!" >"$d/child.tmp"
mv "$d/child.tmp" "$d/child"
wait
EOF
  cat >"$d/test/ichy-fix/test-bad.sh" <<EOF
#!/usr/bin/env bash
while [[ ! -e "$d/child" ]]; do sleep 0.05; done
echo "reason of bad"
exit 1
EOF
  chmod +x "$d/test/ichy-fix/test-long.sh" "$d/test/ichy-fix/test-bad.sh"
  mkdir -p "$d/work-tmp"
  # set -m: & で起動した verify が SIGINT を無視した状態にならないようにする
  set +e
  (
    cd "$d" || exit 1
    set -m
    PATH="${extra:+$extra:}$PATH" VERIFY_JOBS=2 TMPDIR="$d/work-tmp" ./scripts/verify.sh >"$d/out" 2>&1 &
    pid=$!
    while ! grep -q 'reason of bad' "$d/out" && [[ "$i" -lt 200 ]]; do
      sleep 0.05
      i=$((i + 1))
    done
    kill -s "$sig" "$pid"
    wait "$pid"
  ) 2>/dev/null
  ec=$?
  set -e
  out="$(cat "$d/out")"
  [[ -e "$d/child" ]] || fail "($sig) the test did not start: $out"
  [[ "$ec" -eq "$want" ]] || fail "($sig) verify should exit $want, got $ec"
  child="$(cat "$d/child")"
  i=0
  while kill -0 "$child" 2>/dev/null && [[ "$i" -lt 100 ]]; do
    # 親を失った子は、回収されるまで zombie で残ることがある
    [[ "$(ps -o stat= -p "$child" 2>/dev/null)" != Z* ]] || break
    sleep 0.05
    i=$((i + 1))
  done
  [[ "$i" -lt 100 ]] || { kill "$child" 2>/dev/null || true; fail "($sig) the child of a test is still running"; }
  [[ -z "$(ls -A "$d/work-tmp")" ]] || fail "($sig) verify left its temporary directory"
  assert_contains "$out" "reason of bad" "($sig) shows the output of the failed test"
  assert_contains "$out" "test/ichy-fix/test-bad.sh (exit 1)" "($sig) names the failed test"
  assert_contains "$out" "progress of long" "($sig) shows the output of the running test"
  assert_contains "$out" "test/ichy-fix/test-long.sh (did not finish)" "($sig) names the running test"
}

case_a
case_b
case_parallel
case_parallel_failure
case_jobs_invalid
case_sigint_not_ignored
case_parallel_large_output
case_interrupt TERM 143
case_interrupt INT 130
case_interrupt HUP 129
case_interrupt TERM 143 "$(slow_cat_dir)"
case_claim_without_mkdir
case_c
case_d
case_no_test_dir
case_orphan_test_dir
case_nested_sh
case_fixture_helper_sh
case_symlink_test_dir
case_symlink_test_root
case_symlink_test_file
case_symlink_test_nested_dir
case_bash_n_syntax_error
case_bash32_wired
case_github_actions_node24_actions
case_tooling_reserved
case_readme_relative_link_ok
case_readme_relative_link_missing
case_readme_relative_link_skip
case_readme_relative_link_mixed
case_readme_relative_link_markdown_edges
case_skill_script_regression
case_en_readme_missing
case_en_skill_mismatch
case_internal_skill_unlisted
case_en_skill_heading_required
case_en_relative_link_missing
case_en_relative_link_ok
case_en_links_only

# .pistack/tmp/ は無視され、.pistack と claims と sessions と .gitignore は無視されない
case_runs_gitignore() {
  local p
  for p in .pistack/tmp/runs/x .pistack/tmp/db/locks.db; do
    git -C "$ROOT" check-ignore -q -- "$p" || fail "$p should be ignored"
  done
  for p in .pistack .pistack/claims/example.claim .pistack/sessions/example.md .pistack/.gitignore; do
    if git -C "$ROOT" check-ignore -q -- "$p"; then
      fail "$p must not be ignored"
    fi
  done
  if grep -qF -- '.pistack' "$ROOT/.gitignore"; then
    fail "root .gitignore must not mention .pistack"
  fi
}

# bin/* のスクリプトの構文エラーと bash 4+ 展開を verify.sh が検出する
case_bin_syntax_error() {
  local d="$tmpd/case-bin-syntax"
  skeleton_repo "$d"
  mkdir -p "$d/bin"
  cat >"$d/test/ichy-fix/test-ok.sh" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
  chmod +x "$d/test/ichy-fix/test-ok.sh"
  cat >"$d/bin/bad-cmd" <<'EOF'
#!/usr/bin/env bash
if then fi
EOF
  chmod +x "$d/bin/bad-cmd"
  set +e
  out="$(run_verify "$d" 2>&1)"
  ec=$?
  set -e
  [[ "$ec" -ne 0 ]] || fail "syntax error in bin/ should fail verify"
  assert_contains "$out" "bash -n" "bin syntax error bash -n message"
  assert_contains "$out" "bin/bad-cmd" "bin syntax error path"

  printf '#!/usr/bin/env bash\nx="ABC"\necho "\044{x%s}"\n' ',,' >"$d/bin/bad-cmd"
  set +e
  out="$(run_verify "$d" 2>&1)"
  ec=$?
  set -e
  [[ "$ec" -ne 0 ]] || fail "bash 4+ expansion in bin/ should fail verify"
  assert_contains "$out" "bash 4+ parameter expansion" "bin bash 4+ message"
}

# テストのパスを渡すと、そのテストだけが動く
case_select_tests() {
  local d="$tmpd/case-select" t out ec
  skeleton_repo "$d"
  mkdir -p "$d/test/tooling" "$d/test/ichy-fix"
  for t in ichy-fix/test-a ichy-fix/test-ab ichy-fix/test-b tooling/test-c; do
    printf '#!/usr/bin/env bash\nexit 0\n' >"$d/test/$t.sh"
    chmod +x "$d/test/$t.sh"
  done
  # 選んでいないテストの失敗は結果に出ない
  printf '#!/usr/bin/env bash\nexit 1\n' >"$d/test/tooling/test-c.sh"

  out="$(cd "$d" && ./scripts/verify.sh test/ichy-fix/test-a.sh 2>&1)" || fail "select one file: $out"
  assert_contains "$out" "OK: test-a.sh" "select one file runs it"
  assert_not_contains "$out" "OK: test-ab.sh" "select one file must not match by prefix"
  assert_contains "$out" "selected tests passed (1 of 4;" "select one file reports the count"
  assert_not_contains "$out" "all checks passed" "a partial run must not claim a full pass"
  assert_contains "$out" "entry skills match README skill list" "select keeps the light checks"

  # ディレクトリ、末尾の /、重複、絶対パス。同じテストは1回だけ動く
  out="$(cd "$d" && ./scripts/verify.sh ./test/ichy-fix/ "$(pwd)/test/ichy-fix/test-a.sh" 2>&1)" ||
    fail "select a directory: $out"
  assert_contains "$out" "selected tests passed (3 of 4;" "select a directory without duplicates"

  ec=0
  out="$(cd "$d" && ./scripts/verify.sh test/ichy-fix test/tooling 2>&1)" || ec=$?
  [[ "$ec" -ne 0 ]] || fail "a selected failing test should fail verify"
  assert_contains "$out" "test/tooling/test-c.sh (exit 1)" "selected failure is named"

  ec=0
  out="$(cd "$d" && ./scripts/verify.sh test/ichy-fix test/ichy-fix/test-none.sh 2>&1)" || ec=$?
  [[ "$ec" -ne 0 ]] || fail "a path that matches no test should fail"
  assert_contains "$out" "no test matches: test/ichy-fix/test-none.sh" "unmatched path is named"

  ec=0
  out="$(cd "$d" && ./scripts/verify.sh --links-only test/ichy-fix 2>&1)" || ec=$?
  [[ "$ec" -ne 0 ]] || fail "--links-only with test paths should fail"
  assert_contains "$out" "cannot be combined" "--links-only with test paths message"

  ec=0
  out="$(cd "$d" && ./scripts/verify.sh ichy-fix 2>&1)" || ec=$?
  [[ "$ec" -ne 0 ]] || fail "an argument outside test/ should fail"
  assert_contains "$out" "unknown argument: ichy-fix" "unknown argument message"
}

# 関連テストだけでよいのは CI が全件を実行するときだけ。CI は引数なしで実行する
case_related_tests_doc() {
  local f
  for f in "$ROOT/skills/ichy-execute/SKILL.md" "$ROOT/skills/ichy-fix/SKILL.md"; do
    grep -qF 'CI が全件のテストを実行するリポジトリでは、テストは変更に関連するものだけでよい。' "$f" ||
      fail "related-tests rule missing in $f"
    grep -qF 'CI が無いとき、または CI が全件を実行するか分からないときは全件を実行する。' "$f" ||
      fail "full-run fallback missing in $f"
  done
  grep -qE '^ *- run: \./scripts/verify\.sh$' "$ROOT/.github/workflows/verify.yml" ||
    fail "CI must run verify.sh without test paths"
}

# 上限内で終わらなければ verify を止め、ハングした実装を 30 秒で失敗にする
run_verify_bounded() { # <dir> <seconds> [env assignments...]
  local d="$1" limit="$2" pid i=0 ec=0
  shift 2
  set +e
  (
    cd "$d" || exit 1
    env "$@" ./scripts/verify.sh
  ) >"$d/out" 2>&1 &
  pid=$!
  while kill -0 "$pid" 2>/dev/null && [[ "$i" -lt $((limit * 10)) ]]; do
    sleep 0.1
    i=$((i + 1))
  done
  if kill -0 "$pid" 2>/dev/null; then
    kill -TERM "$pid" 2>/dev/null || true
    sleep 0.2
    kill -KILL "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
    set -e
    fail "verify did not finish within ${limit}s: $(cat "$d/out")"
  fi
  wait "$pid"
  ec=$?
  set -e
  out="$(cat "$d/out")"
  return "$ec"
}

wait_gone() { # <pid> <label> [seconds]
  local pid="$1" label="$2" limit="${3:-5}" i=0 max
  max=$((limit * 20))
  while kill -0 "$pid" 2>/dev/null && [[ "$i" -lt "$max" ]]; do
    [[ "$(ps -o stat= -p "$pid" 2>/dev/null)" != Z* ]] || break
    sleep 0.05
    i=$((i + 1))
  done
  [[ "$i" -lt "$max" ]] || { kill -KILL "$pid" 2>/dev/null || true; fail "$label is still running"; }
}

# ハングするテストは上限で止まり、名前と出力が出て、子も残らない
case_test_timeout_hang() {
  local d="$tmpd/case-timeout-hang" child ec=0
  skeleton_repo "$d"
  cat >"$d/test/ichy-fix/test-hang.sh" <<EOF
#!/usr/bin/env bash
echo "progress of hang"
sleep 60 &
echo "\$!" >"$d/child.tmp"
mv "$d/child.tmp" "$d/child"
wait
EOF
  chmod +x "$d/test/ichy-fix/test-hang.sh"
  run_verify_bounded "$d" 30 VERIFY_TEST_TIMEOUT=2 || ec=$?
  [[ "$ec" -eq 1 ]] || fail "(timeout-hang) verify should exit 1, got $ec: $out"
  [[ -e "$d/child" ]] || fail "(timeout-hang) the test did not start: $out"
  child="$(cat "$d/child")"
  wait_gone "$child" "(timeout-hang) the child of a hung test"
  assert_contains "$out" "progress of hang" "(timeout-hang) shows the test output"
  assert_contains "$out" "test/ichy-fix/test-hang.sh (timed out after 2s)" "(timeout-hang) names the hung test"
  assert_not_contains "$out" "all checks passed" "(timeout-hang) must not report success"
}

# TERM を無視するテストと子は KILL で止まる
case_test_timeout_ignores_term() {
  local d="$tmpd/case-timeout-term" child testpid ec=0
  skeleton_repo "$d"
  cat >"$d/test/ichy-fix/test-term.sh" <<EOF
#!/usr/bin/env bash
trap '' TERM
echo "\$\$" >"$d/testpid.tmp"
mv "$d/testpid.tmp" "$d/testpid"
bash -c 'trap "" TERM; sleep 60' &
echo "\$!" >"$d/child.tmp"
mv "$d/child.tmp" "$d/child"
wait
EOF
  chmod +x "$d/test/ichy-fix/test-term.sh"
  run_verify_bounded "$d" 30 VERIFY_TEST_TIMEOUT=2 || ec=$?
  [[ "$ec" -eq 1 ]] || fail "(timeout-term) verify should exit 1, got $ec: $out"
  [[ -e "$d/testpid" && -e "$d/child" ]] || fail "(timeout-term) the test did not start: $out"
  testpid="$(cat "$d/testpid")"
  child="$(cat "$d/child")"
  wait_gone "$testpid" "(timeout-term) the TERM-ignoring test"
  wait_gone "$child" "(timeout-term) the TERM-ignoring child"
  assert_contains "$out" "test/ichy-fix/test-term.sh (timed out after 2s)" "(timeout-term) names the hung test"
}

# 中断の直後に上限が来ても、TERM を無視するテストは残らない
case_test_timeout_interrupt_then_limit() {
  local d="$tmpd/case-timeout-interrupt-limit" pid testpid i=0 ec
  skeleton_repo "$d"
  cat >"$d/test/ichy-fix/test-term.sh" <<EOF
#!/usr/bin/env bash
trap '' TERM
echo "\$\$" >"$d/testpid.tmp"
mv "$d/testpid.tmp" "$d/testpid"
sleep 40
EOF
  chmod +x "$d/test/ichy-fix/test-term.sh"
  mkdir -p "$d/work-tmp"
  set +e
  (
    cd "$d" || exit 1
    set -m
    VERIFY_TEST_TIMEOUT=4 TMPDIR="$d/work-tmp" ./scripts/verify.sh >"$d/out" 2>&1 &
    pid=$!
    while [[ ! -e "$d/testpid" && "$i" -lt 200 ]]; do
      sleep 0.05
      i=$((i + 1))
    done
    sleep 1
    kill -TERM "$pid"
    wait "$pid"
  ) 2>/dev/null
  ec=$?
  set -e
  out="$(cat "$d/out")"
  [[ -e "$d/testpid" ]] || fail "(timeout-interrupt-limit) the test did not start: $out"
  [[ "$ec" -eq 143 ]] || fail "(timeout-interrupt-limit) verify should exit 143, got $ec: $out"
  testpid="$(cat "$d/testpid")"
  wait_gone "$testpid" "(timeout-interrupt-limit) the TERM-ignoring test" 10
}

# 壁時計が飛んでも、上限内のテストは成功する
case_test_timeout_wall_clock_jump() {
  local d="$tmpd/case-timeout-clock"
  skeleton_repo "$d"
  python3 - "$d/scripts/verify.sh" <<'PY'
import pathlib
import sys

path = pathlib.Path(sys.argv[1])
text = path.read_text()
needle = "import time\n"
insert = needle + (
    "_verify_orig_time = time.time\n"
    "_verify_time0 = _verify_orig_time()\n"
    "def _verify_jumped_time():\n"
    "    now = _verify_orig_time()\n"
    "    if now - _verify_time0 >= 1.0:\n"
    "        return now + 700.0\n"
    "    return now\n"
    "time.time = _verify_jumped_time\n"
)
if needle not in text:
    raise SystemExit("import time not found")
path.write_text(text.replace(needle, insert, 1))
PY
  printf '#!/usr/bin/env bash\nsleep 2\nexit 0\n' >"$d/test/ichy-fix/test-ok.sh"
  chmod +x "$d/test/ichy-fix/test-ok.sh"
  out="$(VERIFY_TEST_TIMEOUT=600 run_verify "$d")" || fail "(timeout-clock) a 2s test should pass when the wall clock jumps: $out"
  assert_contains "$out" "OK: test-ok.sh" "(timeout-clock) success keeps OK"
  assert_not_contains "$out" "timed out" "(timeout-clock) wall clock jump must not time out"
}

# 本体は TERM で終わり、子だけ TERM を無視しても、上限超過のあと子は残らない
case_test_timeout_child_ignores_term() {
  local d="$tmpd/case-timeout-child-term" child ec=0
  skeleton_repo "$d"
  cat >"$d/test/ichy-fix/test-child-term.sh" <<EOF
#!/usr/bin/env bash
bash -c 'trap "" TERM; sleep 60' &
echo "\$!" >"$d/child.tmp"
mv "$d/child.tmp" "$d/child"
wait
EOF
  chmod +x "$d/test/ichy-fix/test-child-term.sh"
  run_verify_bounded "$d" 30 VERIFY_TEST_TIMEOUT=2 || ec=$?
  [[ "$ec" -eq 1 ]] || fail "(timeout-child-term) verify should exit 1, got $ec: $out"
  [[ -e "$d/child" ]] || fail "(timeout-child-term) the test did not start: $out"
  child="$(cat "$d/child")"
  wait_gone "$child" "(timeout-child-term) the TERM-ignoring child"
  assert_contains "$out" "test/ichy-fix/test-child-term.sh (timed out after 2s)" "(timeout-child-term) names the hung test"
}

# TERM を無視するテストを中断しても、verify は 143 で終わり、テストは残らない
case_interrupt_ignores_term() {
  local d="$tmpd/case-interrupt-term" pid testpid i=0 ec
  skeleton_repo "$d"
  cat >"$d/test/ichy-fix/test-term.sh" <<EOF
#!/usr/bin/env bash
trap '' TERM
echo "\$\$" >"$d/testpid.tmp"
mv "$d/testpid.tmp" "$d/testpid"
sleep 60
EOF
  chmod +x "$d/test/ichy-fix/test-term.sh"
  mkdir -p "$d/work-tmp"
  set +e
  (
    cd "$d" || exit 1
    set -m
    TMPDIR="$d/work-tmp" ./scripts/verify.sh >"$d/out" 2>&1 &
    pid=$!
    while [[ ! -e "$d/testpid" && "$i" -lt 200 ]]; do
      sleep 0.05
      i=$((i + 1))
    done
    kill -TERM "$pid"
    wait "$pid"
  ) 2>/dev/null
  ec=$?
  set -e
  out="$(cat "$d/out")"
  [[ -e "$d/testpid" ]] || fail "(interrupt-term) the test did not start: $out"
  [[ "$ec" -eq 143 ]] || fail "(interrupt-term) verify should exit 143, got $ec: $out"
  testpid="$(cat "$d/testpid")"
  wait_gone "$testpid" "(interrupt-term) the TERM-ignoring test" 10
}

# 不正な上限値はテストを始めずに失敗する
case_test_timeout_invalid() {
  local d="$tmpd/case-timeout-invalid" value ec
  skeleton_repo "$d"
  cat >"$d/test/ichy-fix/test-ok.sh" <<EOF
#!/usr/bin/env bash
: >"$d/ran"
exit 0
EOF
  chmod +x "$d/test/ichy-fix/test-ok.sh"
  for value in 0 -1 two 100000; do
    rm -f "$d/ran"
    set +e
    out="$(VERIFY_TEST_TIMEOUT="$value" run_verify "$d")"
    ec=$?
    set -e
    [[ "$ec" -eq 1 ]] || fail "(timeout-invalid) VERIFY_TEST_TIMEOUT=$value should exit 1, got $ec"
    assert_contains "$out" "VERIFY_TEST_TIMEOUT must be" "(timeout-invalid) message for $value"
    [[ ! -e "$d/ran" ]] || fail "(timeout-invalid) tests must not run for $value"
  done
}

# 上限内の成功・失敗・exit 124 は従来の表示のまま
case_test_timeout_within_limit() {
  local d="$tmpd/case-timeout-ok" ec=0
  skeleton_repo "$d"
  printf '#!/usr/bin/env bash\nexit 0\n' >"$d/test/ichy-fix/test-ok.sh"
  chmod +x "$d/test/ichy-fix/test-ok.sh"
  out="$(VERIFY_TEST_TIMEOUT=5 run_verify "$d")" || fail "(timeout-ok) success within the limit should pass: $out"
  assert_contains "$out" "OK: test-ok.sh" "(timeout-ok) success keeps OK"
  assert_not_contains "$out" "timed out" "(timeout-ok) success must not say timed out"

  printf '#!/usr/bin/env bash\nexit 3\n' >"$d/test/ichy-fix/test-ok.sh"
  set +e
  out="$(VERIFY_TEST_TIMEOUT=5 run_verify "$d")"
  ec=$?
  set -e
  [[ "$ec" -eq 1 ]] || fail "(timeout-ok) exit 3 should fail verify, got $ec"
  assert_contains "$out" "test/ichy-fix/test-ok.sh (exit 3)" "(timeout-ok) exit 3 keeps the code"
  assert_not_contains "$out" "timed out" "(timeout-ok) exit 3 must not say timed out"

  printf '#!/usr/bin/env bash\nexit 124\n' >"$d/test/ichy-fix/test-ok.sh"
  set +e
  out="$(VERIFY_TEST_TIMEOUT=5 run_verify "$d")"
  ec=$?
  set -e
  [[ "$ec" -eq 1 ]] || fail "(timeout-ok) exit 124 should fail verify, got $ec"
  assert_contains "$out" "test/ichy-fix/test-ok.sh (exit 124)" "(timeout-ok) exit 124 keeps the code"
  assert_not_contains "$out" "timed out" "(timeout-ok) a test that exits 124 is not a timeout"
}

# --help に VERIFY_TEST_TIMEOUT と既定値がある
case_test_timeout_help() {
  local d="$tmpd/case-timeout-help"
  skeleton_repo "$d"
  printf '#!/usr/bin/env bash\nexit 0\n' >"$d/test/ichy-fix/test-ok.sh"
  chmod +x "$d/test/ichy-fix/test-ok.sh"
  set +e
  out="$(cd "$d" && ./scripts/verify.sh --help 2>&1)"
  set -e
  assert_contains "$out" "VERIFY_TEST_TIMEOUT" "(timeout-help) help names VERIFY_TEST_TIMEOUT"
  assert_contains "$out" "600" "(timeout-help) help names the default"
}

# root では始めない（権限のケースが成り立たないため）。--help は出せる
case_refuses_root() {
  local d="$tmpd/case-root" ec
  skeleton_repo "$d"
  printf '#!/usr/bin/env bash\ntouch "%s/ran"\n' "$d" >"$d/test/ichy-fix/test-ok.sh"
  mkdir "$d/bin"
  printf '#!/bin/sh\necho 0\n' >"$d/bin/id"
  chmod +x "$d/test/ichy-fix/test-ok.sh" "$d/bin/id"
  set +e
  out="$(cd "$d" && PATH="$d/bin:$PATH" ./scripts/verify.sh 2>&1)"
  ec=$?
  set -e
  [[ "$ec" -eq 1 ]] || fail "(root) verify as root exits 1 (got $ec)"
  assert_contains "$out" "must not run as root" "(root) message names root"
  [[ ! -e "$d/ran" ]] || fail "(root) no test may run as root"
  (cd "$d" && PATH="$d/bin:$PATH" ./scripts/verify.sh --help >/dev/null 2>&1) || fail "(root) --help works as root"
}

# 各ジョブに timeout-minutes がある
case_timeout_minutes_jobs() {
  local wf="$ROOT/.github/workflows/verify.yml" job
  for job in verify verify-bash32 verify-links; do
    awk -v job="$job" '
      $0 ~ "^  " job ":" { in_job=1; next }
      in_job && /^  [A-Za-z0-9_-]+:/ { exit }
      in_job && /timeout-minutes:/ { found=1 }
      END { exit found ? 0 : 1 }
    ' "$wf" || fail "job $job must have timeout-minutes"
  done
}

case_select_tests
case_related_tests_doc
case_runs_gitignore
case_bin_syntax_error
case_test_timeout_hang
case_test_timeout_ignores_term
case_test_timeout_interrupt_then_limit
case_test_timeout_wall_clock_jump
case_test_timeout_child_ignores_term
case_interrupt_ignores_term
case_test_timeout_invalid
case_test_timeout_within_limit
case_test_timeout_help
case_refuses_root
case_timeout_minutes_jobs
case_github_actions_main_only_triggers

echo "test-verify: all passed"
