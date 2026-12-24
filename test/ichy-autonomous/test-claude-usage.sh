#!/usr/bin/env bash
# claude-usage.sh の JSON 解釈、時刻変換、異常系、トークン非漏洩の単体テスト。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
U="$ROOT/skills/ichy-autonomous/scripts/claude-usage.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

unset ICHY_MODE_SUBAGENT ICHY_MODE_PROVIDER ICHY_MODE_MODEL ICHY_MODE_THINKING || true

fail() {
  echo "test-claude-usage: FAIL: $*" >&2
  exit 1
}

assert_eq() {
  [[ "$2" == "$1" ]] || fail "$3 (expected '$1', got '$2')"
}

assert_status() {
  [[ "$2" -eq "$1" ]] || fail "$3 (expected $1, got $2)"
}

# --- valid JSON with fractional seconds and timezone offsets ---------------
cat >"$tmpd/valid.json" <<'JSON'
{
  "five_hour": {
    "utilization": 42.5,
    "resets_at": "2026-12-23T17:40:00.987654+00:00"
  },
  "seven_day": {
    "utilization": 100,
    "resets_at": "2026-12-29T09:00:00+09:00"
  }
}
JSON

out="$(bash "$U" --from "$tmpd/valid.json")"
expected=$'five_hour_utilization=42.5\nfive_hour_resets_at=1798047600\nseven_day_utilization=100\nseven_day_resets_at=1798502400'
assert_eq "$expected" "$out" "valid JSON 4-line output and epoch conversion"

# --- resets_at is null or Z suffix -----------------------------------------
cat >"$tmpd/null-reset.json" <<'JSON'
{
  "five_hour": {
    "utilization": 0,
    "resets_at": null
  },
  "seven_day": {
    "utilization": 12,
    "resets_at": "2026-12-23T17:40:00Z"
  }
}
JSON

out2="$(bash "$U" --from "$tmpd/null-reset.json")"
expected2=$'five_hour_utilization=0\nfive_hour_resets_at=\nseven_day_utilization=12\nseven_day_resets_at=1798047600'
assert_eq "$expected2" "$out2" "null resets_at becomes empty"

# --- malformed JSON, missing keys, bad types -> exit 3, empty stdout -------
printf '{not json\n' >"$tmpd/broken.json"
printf '{"five_hour":{"utilization":10}}\n' >"$tmpd/missing-7d.json"
printf '{"five_hour":{"resets_at":null},"seven_day":{"utilization":1}}\n' >"$tmpd/missing-util.json"
printf '{"five_hour":{"utilization":true,"resets_at":null},"seven_day":{"utilization":1,"resets_at":null}}\n' >"$tmpd/bool-util.json"
printf '{"five_hour":{"utilization":10,"resets_at":"1:50am"},"seven_day":{"utilization":1,"resets_at":null}}\n' >"$tmpd/bad-ts.json"

for bad in \
  "$tmpd/no-such.json" \
  "$tmpd/broken.json" \
  "$tmpd/missing-7d.json" \
  "$tmpd/missing-util.json" \
  "$tmpd/bool-util.json" \
  "$tmpd/bad-ts.json"
do
  set +e
  bout="$(bash "$U" --from "$bad" 2>"$tmpd/bad.err")"
  bec=$?
  set -e
  assert_status 3 "$bec" "bad input $bad exits 3"
  assert_eq "" "$bout" "bad input $bad leaves stdout empty"
done

# --- usage error -> exit 2, empty stdout -----------------------------------
set +e
uout="$(bash "$U" --unknown 2>"$tmpd/u.err")"
uec=$?
set -e
assert_status 2 "$uec" "unknown flag exits 2"
assert_eq "" "$uout" "unknown flag stdout empty"

# --- missing credentials & token non-leakage on every failure --------------
FAKE_TOKEN="sk-ant-oat01-SECRET-FAKE-TOKEN-99887766"

# 1. Missing ~/.claude/.credentials.json
mkdir -p "$tmpd/home-empty"
set +e
hout="$(HOME="$tmpd/home-empty" bash "$U" 2>"$tmpd/h1.err")"
hec=$?
set -e
assert_status 3 "$hec" "missing credentials exits 3"
assert_eq "" "$hout" "missing credentials stdout empty"

# 2. Broken JSON containing token in ~/.claude/.credentials.json
mkdir -p "$tmpd/home-broken/.claude"
printf '{"claudeAiOauth":{"accessToken":"%s"' "$FAKE_TOKEN" >"$tmpd/home-broken/.claude/.credentials.json"
set +e
hout="$(HOME="$tmpd/home-broken" bash "$U" 2>"$tmpd/h2.err")"
hec=$?
set -e
assert_status 3 "$hec" "broken credentials JSON exits 3"
assert_eq "" "$hout" "broken credentials stdout empty"
if grep -qF -- "$FAKE_TOKEN" "$tmpd/h2.err"; then
  fail "token leaked in broken credentials stderr"
fi

# 3. Valid credentials with header-invalid token (newline) or failing network
mkdir -p "$tmpd/home-nl/.claude"
printf '{"claudeAiOauth":{"accessToken":"%s\\nextra"}}\n' "$FAKE_TOKEN" >"$tmpd/home-nl/.claude/.credentials.json"
set +e
hout="$(HOME="$tmpd/home-nl" bash "$U" 2>"$tmpd/h3.err")"
hec=$?
set -e
assert_status 3 "$hec" "newline token exits 3"
assert_eq "" "$hout" "newline token stdout empty"
if grep -qF -- "$FAKE_TOKEN" "$tmpd/h3.err"; then
  fail "token leaked in invalid token stderr"
fi

# 4. Network failure via unreachable proxy never touches real API and never leaks token
mkdir -p "$tmpd/home-net/.claude"
printf '{"claudeAiOauth":{"accessToken":"%s"}}\n' "$FAKE_TOKEN" >"$tmpd/home-net/.claude/.credentials.json"
set +e
hout="$(
  HOME="$tmpd/home-net" \
    https_proxy="http://127.0.0.1:1" HTTPS_PROXY="http://127.0.0.1:1" \
    bash "$U" 2>"$tmpd/h4.err"
)"
hec=$?
set -e
assert_status 3 "$hec" "unreachable proxy exits 3"
assert_eq "" "$hout" "unreachable proxy stdout empty"
if grep -qF -- "$FAKE_TOKEN" "$tmpd/h4.err"; then
  fail "token leaked in network failure stderr"
fi

# 5. Missing python3 exits 3
nopy="$tmpd/nopy"
mkdir -p "$nopy"
for cmd in awk bash env; do
  cmd_path="$(command -v "$cmd")"
  ln -s "$cmd_path" "$nopy/$cmd"
done
set +e
pout="$(PATH="$nopy" bash "$U" --from "$tmpd/valid.json" 2>"$tmpd/nopy.err")"
pec=$?
set -e
assert_status 3 "$pec" "missing python3 exits 3"
assert_eq "" "$pout" "missing python3 stdout empty"

# --- macOS: the Keychain is read first, through stubs of uname and security --------
stub="$tmpd/stub"
mkdir -p "$stub"
cat >"$stub/uname" <<'EOF'
#!/usr/bin/env bash
[[ "${FAKE_UNAME:-}" != "fail" ]] || { echo Darwin; exit 1; }
printf '%s\n' "$FAKE_UNAME"
EOF
cat >"$stub/security" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$$" >>"$SECURITY_LOG.pid"
printf '<%s>' "$@" >>"$SECURITY_LOG"
printf '\n' >>"$SECURITY_LOG"
env >"$SECURITY_LOG.env"
case "$FAKE_SECURITY" in
  json) cat "$FAKE_JSON" ;;
  file:*) cat "${FAKE_SECURITY#file:}" ;;
  hex) od -An -v -tx1 "$FAKE_JSON" | tr -d ' \n'; echo ;;
  notfound)
    echo "security: SecKeychainSearchCopyNext: STDERR-OF-SECURITY" >&2
    exit 44
    ;;
  hang)
    sleep 60 &
    printf '%s\n' "$!" >>"$SECURITY_LOG.pid"
    wait
    ;;
esac
EOF
chmod +x "$stub/uname" "$stub/security"

printf '{"claudeAiOauth":{"accessToken":"%s"}}\n' "$FAKE_TOKEN" >"$tmpd/keychain.json"
printf '{"claudeAiOauth":{"accessToken":"%s"' "$FAKE_TOKEN" >"$tmpd/keychain-broken.json"
printf '{"other":{"accessToken":"%s"}}\n' "$FAKE_TOKEN" >"$tmpd/keychain-other.json"

mac_path="$stub:$PATH"
run_mac() { # <label> <uname> <security mode> <home> [args...] ; sets mac_ec, mac_err
  local label="$1" os="$2" mode="$3" home="$4" mac_out
  shift 4
  rm -f "$tmpd/security.log" "$tmpd/security.log.pid" "$tmpd/security.log.env"
  set +e
  mac_out="$(
    PATH="$mac_path" HOME="$home" FAKE_UNAME="$os" FAKE_SECURITY="$mode" \
      FAKE_JSON="$tmpd/keychain.json" SECURITY_LOG="$tmpd/security.log" \
      https_proxy="http://127.0.0.1:1" HTTPS_PROXY="http://127.0.0.1:1" \
      bash "$U" "$@" 2>"$tmpd/mac.err"
  )"
  mac_ec=$?
  set -e
  mac_err="$(cat "$tmpd/mac.err")"
  [[ "$mac_out$mac_err" != *"$FAKE_TOKEN"* ]] || fail "$label: token leaked"
  [[ "$mac_err" != *STDERR-OF-SECURITY* ]] || fail "$label: stderr of security was passed on"
  if [[ "${1:-}" != "--from" ]]; then
    assert_status 3 "$mac_ec" "$label: exits 3"
    assert_eq "" "$mac_out" "$label: stdout empty"
  fi
}

for mode in json hex; do
  run_mac "keychain $mode" Darwin "$mode" "$tmpd/home-empty"
  assert_eq "claude-usage: usage API request failed" "$mac_err" "keychain $mode: gets to the API request"
  assert_eq '<find-generic-password><-s><Claude Code-credentials><-w>' "$(cat "$tmpd/security.log")" \
    "keychain $mode: argv of security"
  if grep -qF -- "$FAKE_TOKEN" "$tmpd/security.log.env"; then
    fail "keychain $mode: token is in the environment"
  fi
done

# Every failure of security falls back to the file; without the file it is still exit 3.
for mode in notfound "file:$tmpd/keychain-broken.json" "file:$tmpd/keychain-other.json"; do
  run_mac "fallback $mode" Darwin "$mode" "$tmpd/home-net"
  assert_eq "claude-usage: usage API request failed" "$mac_err" "fallback $mode: reads the file"
  [[ -s "$tmpd/security.log" ]] || fail "fallback $mode: security was not tried first"
  run_mac "no fallback $mode" Darwin "$mode" "$tmpd/home-empty"
  assert_eq "claude-usage: credentials file not found or unreadable" "$mac_err" "no fallback $mode"
done

nosec="$tmpd/nosec"
mkdir -p "$nosec"
for cmd in awk bash env cat python3; do
  ln -s "$(command -v "$cmd")" "$nosec/$cmd"
done
cp "$stub/uname" "$nosec/uname"
mac_path="$nosec"
run_mac "security is missing" Darwin json "$tmpd/home-net"
mac_path="$stub:$PATH"
assert_eq "claude-usage: usage API request failed" "$mac_err" "security is missing: reads the file"

# A dialog that nobody answers: give up after 10 seconds and leave no process behind.
t0="$SECONDS"
run_mac "security hangs" Darwin hang "$tmpd/home-net"
took=$((SECONDS - t0))
assert_eq "claude-usage: usage API request failed" "$mac_err" "security hangs: reads the file"
(( took >= 9 && took <= 20 )) || fail "security hangs: took ${took}s"
assert_eq 2 "$(wc -l <"$tmpd/security.log.pid" | tr -d ' ')" "security hangs: both pids are recorded"
while read -r pid; do
  gone=0
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    if ! kill -0 "$pid" 2>/dev/null; then
      gone=1
      break
    fi
    sleep 0.2
  done
  [[ "$gone" -eq 1 ]] || fail "security hangs: process $pid is still running"
done <"$tmpd/security.log.pid"

for os in Linux fail; do
  run_mac "uname $os" "$os" json "$tmpd/home-net"
  assert_eq "claude-usage: usage API request failed" "$mac_err" "uname $os: reads the file"
  [[ ! -e "$tmpd/security.log" ]] || fail "uname $os: security must not run"
done
run_mac "--from on Darwin" Darwin json "$tmpd/home-empty" --from "$tmpd/valid.json"
assert_status 0 "$mac_ec" "--from on Darwin"
[[ ! -e "$tmpd/security.log" ]] || fail "--from must not run security"

echo "test-claude-usage: OK"
