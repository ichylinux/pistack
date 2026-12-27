#!/usr/bin/env bash
# hooks/pistack-title.mjs: 制御端末が無い（/dev/tty が開けない）とき、祖先プロセスの端末へ書くことを確かめる。
#  - unit: 祖先の探索と安全検査を、差し替えた /proc と ps で確かめる
#  - e2e : python3 の pty と新しいセッションで、制御端末の無い hook を作り、祖先の pty にタイトルが届くことを確かめる
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
HOOK="$ROOT/hooks/pistack-title.mjs"

fail() {
  echo "test-hook-title-ancestor: FAIL: $*" >&2
  exit 1
}

command -v node >/dev/null 2>&1 || fail "node is required"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# open が止まる不具合でテストが固まらないようにする（timeout が無い環境はそのまま実行する）
timeout_cmd() {
  if command -v timeout >/dev/null 2>&1; then timeout 60 "$@"; else "$@"; fi
}

# --- unit ---
HOOK="$HOOK" TMP_DIR="$tmp" timeout_cmd node --input-type=module -e '
import assert from "node:assert/strict";
const { ancestorTerminals, writeAncestorTerminal, isOwnTerminal } = await import(process.env.HOOK);

// /proc 版: pid 100 (hook) -> 90 (sh) -> 80 (claude, fd 0,1,2 が pts/7) -> 1
const procs = {
  100: { ppid: 90, fds: { 0: "pipe:[1]", 1: "pipe:[2]", 2: "/dev/null" } },
  90: { ppid: 80, fds: { 0: "pipe:[3]" } },
  80: { ppid: 1, fds: { 0: "/dev/pts/7", 1: "/dev/pts/7", 2: "/dev/pts/7" } },
};
const procDeps = {
  pid: 100,
  hasProc: true,
  readLink: (p) => {
    const m = /^\/proc\/(\d+)\/fd\/(\d)$/.exec(p);
    const v = m && procs[m[1]] && procs[m[1]].fds[m[2]];
    if (!v) throw new Error("ENOENT");
    return v;
  },
  readFile: (p) => {
    const m = /^\/proc\/(\d+)\/stat$/.exec(p);
    if (!m || !procs[m[1]]) throw new Error("ENOENT");
    // comm に空白と ) を含めても親を読めること
    return `${m[1]} (we ird) name) S ${procs[m[1]].ppid} 1 1 0`;
  },
  ps: () => { throw new Error("ps must not be used with /proc"); },
};
assert.deepEqual(ancestorTerminals(procDeps), ["/dev/pts/7"]);

// /proc が無い版（macOS）: ps を1回だけ起動し、表から辿る。桁揃えの空白と ?? を読める
let psCalls = 0;
const psText = ["  PID  PPID TTY", "  200   190 ??", "  190   150 ttys003", "  150     1 ttys001"].join("\n");
const psDeps = { pid: 200, hasProc: false, ps: () => { psCalls += 1; return psText; } };
assert.deepEqual(ancestorTerminals(psDeps), ["/dev/ttys003"]);
assert.equal(psCalls, 1);
// ps が例外を投げる、空文字を返す、/dev の外を返す → 空
assert.deepEqual(ancestorTerminals({ ...psDeps, ps: () => { throw new Error("timeout"); } }), []);
assert.deepEqual(ancestorTerminals({ ...psDeps, ps: () => "" }), []);
assert.deepEqual(ancestorTerminals({ ...psDeps, ps: () => "200 1 ../../etc\n" }), []);
// ps の表で循環していても止まる
assert.deepEqual(ancestorTerminals({ ...psDeps, ps: () => "200 190 ??\n190 200 ??\n" }), []);

// 端末を持つ最初の祖先で止まる。近い pts/7 が検査に落ちても、遠い pts/8 へは行かない
const twoPts = { 300: { ppid: 290, fds: { 0: "/dev/pts/7" } }, 290: { ppid: 280, fds: { 0: "/dev/pts/8" } }, 280: { ppid: 1, fds: {} } };
const mk = (table, pid) => ({
  pid,
  hasProc: true,
  readLink: (p) => { const m = /^\/proc\/(\d+)\/fd\/(\d)$/.exec(p); const v = m && table[m[1]] && table[m[1]].fds[m[2]]; if (!v) throw new Error("ENOENT"); return v; },
  readFile: (p) => { const m = /^\/proc\/(\d+)\/stat$/.exec(p); if (!m || !table[m[1]]) throw new Error("ENOENT"); return `${m[1]} (x) S ${table[m[1]].ppid} 1`; },
  ps: () => { throw new Error("no ps"); },
});
assert.deepEqual(ancestorTerminals(mk(twoPts, 300)), ["/dev/pts/7"]);
// open / fstat / write / close の差し替え。fd はパスごとに分け、書いた先と閉じ忘れを記録する
const fakeIo = (statOf, openFails = []) => {
  const paths = [];
  const io = { written: [], open: 0 };
  io.openSync = (p) => { if (openFails.includes(p)) throw new Error("EACCES"); io.open += 1; return paths.push(p) - 1; };
  io.fstatSync = (fd) => statOf(paths[fd]);
  io.writeSync = (fd, buffer, offset) => { io.written.push(paths[fd]); return buffer.length - offset; };
  io.closeSync = () => { io.open -= 1; };
  return io;
};
const notChr = fakeIo(() => ({ isCharacterDevice: () => false, uid: process.getuid() }));
assert.equal(writeAncestorTerminal("x", mk(twoPts, 300), notChr), null);
assert.deepEqual([notChr.written, notChr.open], [[], 0]);

// 遠い祖先の VT（/dev/tty2）は拾わない。端末の無い鎖は null
const vt = { 400: { ppid: 390, fds: {} }, 390: { ppid: 380, fds: { 0: "/dev/null" } }, 380: { ppid: 1, fds: { 0: "/dev/tty2" } } };
assert.deepEqual(ancestorTerminals(mk(vt, 400)), []);
assert.equal(writeAncestorTerminal("x", mk(vt, 400), fakeIo(() => ({ isCharacterDevice: () => true, uid: process.getuid() }))), null);

// 深さ 16 段で打ち切る: 17 段目にだけ pts がある鎖は見つけない。16 段目なら見つける
const chain = (ptsAt) => { const t = {}; for (let i = 1; i <= 20; i += 1) t[1000 + i] = { ppid: i === 20 ? 1 : 1000 + i + 1, fds: i === ptsAt ? { 0: "/dev/pts/3" } : {} }; return t; };
assert.deepEqual(ancestorTerminals(mk(chain(17), 1001)), []);
assert.deepEqual(ancestorTerminals(mk(chain(16), 1001)), ["/dev/pts/3"]);
// 自分を親にする、循環する鎖でも止まる
assert.deepEqual(ancestorTerminals(mk({ 500: { ppid: 500, fds: {} } }, 500)), []);
assert.deepEqual(ancestorTerminals(mk({ 500: { ppid: 501, fds: {} }, 501: { ppid: 500, fds: {} } }, 500)), []);

// 端末が無い（全部 pipe / ?? ）なら空
assert.deepEqual(ancestorTerminals({ ...procDeps, readLink: () => "pipe:[9]" }), []);
// /dev の外や通常ファイルのような名前は拾わない
assert.deepEqual(ancestorTerminals({ ...procDeps, readLink: () => "/tmp/pts/1" }), []);
assert.deepEqual(ancestorTerminals({ ...procDeps, readLink: () => "/dev/null" }), []);
assert.deepEqual(ancestorTerminals({ ...procDeps, readLink: () => "/dev/tty2" }), []);

// 安全検査: 文字デバイスで所有者が自分のものだけ
const stat = (chr, uid) => ({ isCharacterDevice: () => chr, uid });
assert.equal(isOwnTerminal(stat(true, 1000), 1000), true);
assert.equal(isOwnTerminal(stat(true, 0), 1000), false);
assert.equal(isOwnTerminal(stat(false, 1000), 1000), false);

// 同じ祖先が持つ複数の端末のうち、検査に落ちたものは飛ばして次を選ぶ
const uid = process.getuid();
const same = mk({ 600: { ppid: 1, fds: { 0: "/dev/pts/9", 1: "/dev/pts/8" } } }, 600);
assert.deepEqual(ancestorTerminals(same), ["/dev/pts/9", "/dev/pts/8"]);
const check = (io, want) => {
  assert.equal(writeAncestorTerminal("x", same, io), want);
  assert.deepEqual([io.written, io.open], [want ? [want] : [], 0]);
};
check(fakeIo((p) => (p === "/dev/pts/9" ? stat(true, uid + 1) : stat(true, uid))), "/dev/pts/8");
check(fakeIo(() => stat(true, uid), ["/dev/pts/9"]), "/dev/pts/8");
check(fakeIo(() => stat(false, uid)), null);
check(fakeIo(() => { throw new Error("EBADF"); }), null);

// 短い書き込みと EAGAIN は続きを書く。詰まったままなら上限で諦める
const eagain = () => Object.assign(new Error("EAGAIN"), { code: "EAGAIN" });
const slow = fakeIo(() => stat(true, uid));
let calls = 0;
let got = "";
slow.writeSync = (fd, buffer, offset) => { calls += 1; if (calls === 2) throw eagain(); got += buffer.toString("utf8", offset, offset + 1); return 1; };
assert.equal(writeAncestorTerminal("abc", same, slow), "/dev/pts/9");
assert.deepEqual([got, slow.open], ["abc", 0]);
const stuck = fakeIo(() => stat(true, uid));
stuck.writeSync = () => { throw eagain(); };
let opened = 0;
const openStuck = stuck.openSync;
stuck.openSync = (p) => { opened += 1; return openStuck(p); };
assert.equal(writeAncestorTerminal("x", same, stuck), null);
assert.deepEqual([opened, stuck.open], [1, 0]);

// 実際の open と fstat: 候補が通常ファイルや FIFO でも、止まらず、書かない
const { default: fs } = await import("node:fs");
const { execFileSync } = await import("node:child_process");
const plain = `${process.env.TMP_DIR}/plain`;
const fifo = `${process.env.TMP_DIR}/fifo`;
fs.writeFileSync(plain, "");
execFileSync("mkfifo", [fifo]);
let wrote = 0;
const spy = (target) => ({
  openSync: (p, flags) => fs.openSync(target, flags),
  fstatSync: fs.fstatSync,
  writeSync: () => { wrote += 1; return 1; },
  closeSync: fs.closeSync,
});
assert.equal(writeAncestorTerminal("x", same, spy(plain)), null);
assert.equal(writeAncestorTerminal("x", same, spy(fifo)), null);
const reader = fs.openSync(fifo, fs.constants.O_RDONLY | fs.constants.O_NONBLOCK);
assert.equal(writeAncestorTerminal("x", same, spy(fifo)), null);
fs.closeSync(reader);
assert.equal(wrote, 0);
' || fail "unit checks failed"

# --- 実物の ps ---
# pty を制御端末に持つ python の下で、制御端末の無い node を起動する。実物の ps の表から親の pty を見つけて書けること
if command -v python3 >/dev/null 2>&1 && command -v ps >/dev/null 2>&1; then
  HOOK="$HOOK" OUT="$tmp/real-ps.json" python3 -I - <<'PY' || fail "real ps: ancestor terminal not found"
import json, os, pty, select, subprocess, sys, time

hook, out = os.environ["HOOK"], os.environ["OUT"]

NODE = r"""
const { ancestorTerminals, writeAncestorTerminal, systemDeps } = await import(process.env.HOOK);
const fs = await import("node:fs");
const deps = () => ({ ...systemDeps(), hasProc: false });
let found = [];
// ps の時間切れは空になるので、数回だけやり直す
for (let i = 0; i < 5 && found.length === 0; i += 1) found = ancestorTerminals(deps());
let written = null;
for (let i = 0; i < 5 && written === null; i += 1) written = writeAncestorTerminal("real-ps-marker", deps());
fs.writeFileSync(process.env.OUT, JSON.stringify({ found, written }));
"""

pid, master = pty.fork()
if pid == 0:
    try:
        tty = os.ttyname(0)
        rc = subprocess.run(["node", "--input-type=module", "-e", NODE], start_new_session=True, stdin=subprocess.DEVNULL,
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=30).returncode
        with open(out + ".tty", "w") as f:
            f.write(tty)
        os._exit(rc)
    finally:
        os._exit(1)
data = b""
deadline = time.monotonic() + 60
while time.monotonic() < deadline:
    if not select.select([master], [], [], 0.3)[0]:
        continue
    try:
        chunk = os.read(master, 4096)
    except OSError:
        break
    if not chunk:
        break
    data += chunk
else:
    sys.exit("terminal did not close")
os.close(master)
if os.waitpid(pid, 0)[1] != 0:
    sys.exit("node failed")
with open(out + ".tty") as f:
    tty = f.read()
with open(out) as f:
    got = json.load(f)
if got != {"found": [tty], "written": tty}:
    sys.exit("expected %s, got %r" % (tty, got))
if b"real-ps-marker" not in data:
    sys.exit("marker did not reach the terminal: %r" % data)
PY
else
  echo "test-hook-title-ancestor: skip real ps check (needs python3 and ps)"
fi

# --- README / docs ---
# 案内する起動方法は、下の e2e（切り離して起動した代わりのプロセス）で確かめる
detach='setsid -f cursor . </dev/null >/dev/null 2>&1'
# $1 の README の見出し $2 の節
section() {
  awk -v head="$2" '$0 == head { f = 1; next } f && /^## / { exit } f' "$1"
}
count="$(section "$ROOT/README.md" '## pistack スキルの表示' | grep -cF 'IDE を端末から起動すると' || true)"
[[ "$count" == 1 ]] || fail "README.md: IDE limitation line count is $count, want 1"
count="$(grep -F 'IDE を端末から起動すると' "$ROOT/docs/title.md" | grep -cF "$detach" || true)"
[[ "$count" == 1 ]] || fail "docs/title.md: detached launch line count is $count, want 1"
count="$(section "$ROOT/README.en.md" '## Skill display in the title' | grep -cF 'IDE started from a terminal' || true)"
[[ "$count" == 1 ]] || fail "README.en.md: IDE limitation line count is $count, want 1"
count="$(grep -F 'IDE started from a terminal' "$ROOT/docs/title.en.md" | grep -cF "$detach" || true)"
[[ "$count" == 1 ]] || fail "docs/title.en.md: detached launch line count is $count, want 1"
count="$(section "$ROOT/README.md" '## pistack スキルの表示' | grep -F 'CLAUDE_CODE_DISABLE_TERMINAL_TITLE' | grep -cF 'pistack のスキルを使わない Claude Code のセッションでは、タイトルが出なくなる' || true)"
[[ "$count" == 1 ]] || fail "README.md: no-skill session note count is $count, want 1"
count="$(section "$ROOT/README.en.md" '## Skill display in the title' | grep -F 'CLAUDE_CODE_DISABLE_TERMINAL_TITLE' | grep -cF 'Claude Code sessions that use no pistack skill get no title' || true)"
[[ "$count" == 1 ]] || fail "README.en.md: no-skill session note count is $count, want 1"

# --- e2e ---
if ! command -v python3 >/dev/null 2>&1 || ! command -v setsid >/dev/null 2>&1 || [[ ! -r /proc/self/stat ]]; then
  echo "test-hook-title-ancestor: OK (unit only; e2e needs python3, setsid and /proc)"
  exit 0
fi

export TMPDIR="$tmp/state"
mkdir -p "$TMPDIR" "$tmp/work/proj"
unset PISTACK_TITLE_TTY TMUX STY PI_CODING_AGENT AI_AGENT CLAUDE_CODE_ENTRYPOINT CLAUDE_CODE_SESSION_ATTENDED || true
export HOOK
export WORKDIR="$tmp/work/proj"

python3 -I - <<'PY' || fail "e2e: title did not reach the ancestor terminal"
import json, os, pty, select, subprocess, sys

hook, work = os.environ["HOOK"], os.environ["WORKDIR"]

MID = r"""
import errno, os, subprocess, sys
# 中間プロセス: fd 0,1,2 は pty の slave だが、新しいセッションで制御端末は無い。
# /dev/tty が開けてしまうと、hook が祖先の端末を経由せず /dev/tty から書くので、前提違反として止める。
try:
    os.close(os.open("/dev/tty", os.O_RDWR))
except OSError:
    pass
else:
    sys.exit(3)
r = subprocess.run(["node", sys.argv[1]], input=sys.argv[2].encode(), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
sys.exit(r.returncode)
"""

def run(event, extra, state_dir):
    master, slave = pty.openpty()
    payload = dict(session_id="e2e", cwd=work, hook_event_name=event, **extra)
    env = dict(os.environ, TMPDIR=state_dir)
    # 端末を開かない中間プロセスを start_new_session で起動する。端末は fd 0,1,2 にだけあり、
    # 制御端末はどこにも無い。その子の node は stdout/stderr を捨てるので、端末は祖先にしか無い。
    p = subprocess.Popen([sys.executable, "-I", "-c", MID, hook, json.dumps(payload)],
                         stdin=slave, stdout=slave, stderr=slave, env=env, close_fds=True, start_new_session=True)
    os.close(slave)
    rc = p.wait(timeout=30)
    if rc != 0:
        sys.exit("middle process exited %d (3 = it still had a controlling terminal)" % rc)
    data = b""
    while select.select([master], [], [], 0.3)[0]:
        try:
            chunk = os.read(master, 4096)
        except OSError:
            break
        if not chunk:
            break
        data += chunk
    os.close(master)
    return data.decode()

state = os.path.join(os.environ["TMPDIR"], "s")
os.makedirs(state, exist_ok=True)
got = run("UserPromptSubmit", {"prompt": "/skill-ichy-review x"}, state)
want = "\x1b]0;● CC - proj · ichy-review\x07"
if want not in got:
    sys.exit("expected %r in %r" % (want, got))
PY

# 祖先にも端末が無いとき（二重 fork で init の子にし、fd も /dev/null にする）は、何も書かず exit 0。
# 端末のタイトルは書き換えないので、実行者の端末にも何も出ない。
python3 -I - <<'PY' || fail "e2e: hook without any terminal did not exit 0 quietly"
import json, os, sys, time

hook, work, state = os.environ["HOOK"], os.environ["WORKDIR"], os.environ["TMPDIR"]
done = os.path.join(state, "orphan-status")
payload = json.dumps(dict(session_id="e2e2", cwd=work, hook_event_name="UserPromptSubmit", prompt="/skill-ichy-review x"))
if os.fork() == 0:
    os.setsid()
    if os.fork() == 0:
        null = os.open(os.devnull, os.O_RDWR)
        for fd in (0, 1, 2):
            os.dup2(null, fd)
        env = dict(os.environ, PAYLOAD=payload, DONE=done)
        os.execvpe("sh", ["sh", "-c", 'printf %s "$PAYLOAD" | node "$HOOK"; echo $? > "$DONE"'], env)
    os._exit(0)
os.wait()
for _ in range(100):
    if os.path.exists(done) and open(done).read().strip():
        break
    time.sleep(0.1)
if open(done).read().strip() != "0":
    sys.exit("hook did not exit 0")
PY

# IDE を端末から起動した形。pty を制御端末に持つ sh の下で、IDE の代わりの sh を起動し、その子として hook を動かす。
# 端末から切り離して起動すれば起動元の端末に何も出ず、切り離さなければタイトルが出る（受け入れた制限）。
python3 -I - <<'PY' || fail "e2e: IDE started from a terminal"
import json, os, pty, select, sys, time

hook, work, base = os.environ["HOOK"], os.environ["WORKDIR"], os.environ["TMPDIR"]

# 代わりの IDE。hook の stdin はパイプ、stdout と stderr は捨てる。終了コードは一時ファイルに残す
IDE = 'printf %s "$PAYLOAD" | node "$HOOK" >/dev/null 2>&1; echo $? > "$DONE.tmp"; mv "$DONE.tmp" "$DONE"'
# 起動元のシェル。hook が終わるまで（上限10秒）pty を開いたままにする
WAIT = '; n=0; while [ ! -e "$DONE" ] && [ $n -lt 100 ]; do sleep 0.1; n=$((n+1)); done; [ -e "$DONE" ]'
LAUNCH = {
    "detached": 'setsid -f sh -c "$IDE" </dev/null >/dev/null 2>&1',
    "attached": 'sh -c "$IDE"',
}

def run(name):
    state = os.path.join(base, "ide-" + name)
    os.makedirs(state)
    done = os.path.join(state, "status")
    payload = json.dumps(dict(session_id="ide-" + name, cwd=work, hook_event_name="UserPromptSubmit",
                              prompt="/skill-ichy-review x"))
    pid, master = pty.fork()
    if pid == 0:
        env = dict(os.environ, TMPDIR=state, PAYLOAD=payload, DONE=done, IDE=IDE)
        os.execvpe("sh", ["sh", "-c", LAUNCH[name] + WAIT], env)
    data = b""
    deadline = time.monotonic() + 30
    while time.monotonic() < deadline:
        if not select.select([master], [], [], 0.3)[0]:
            continue
        try:
            chunk = os.read(master, 4096)
        except OSError:
            break
        if not chunk:
            break
        data += chunk
    else:
        sys.exit("%s: terminal did not close" % name)
    os.close(master)
    if os.waitpid(pid, 0)[1] != 0:
        sys.exit("%s: hook did not finish" % name)
    with open(done) as f:
        rc = f.read().strip()
    if rc != "0":
        sys.exit("%s: hook exited %s" % (name, rc))
    return data.decode()

got = run("detached")
if "\x1b]0;" in got:
    sys.exit("detached: expected no title, got %r" % got)
got = run("attached")
want = "\x1b]0;● CC - proj · ichy-review\x07"
if want not in got:
    sys.exit("attached: expected %r in %r" % (want, got))
PY

echo "test-hook-title-ancestor: OK"
