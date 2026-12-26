#!/usr/bin/env bash
# 強制終了で残ったタイトルを、同じ端末の次の起動が戻してから積むことを確かめる。
# 実物の擬似端末で hook（hooks/pistack-title.mjs）と pi の拡張を動かし、端末の模型でタイトルとスタックを追う。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
HOOK="$ROOT/hooks/pistack-title.mjs"
EXT="$ROOT/extensions/pistack-title.ts"

fail() {
  echo "test-title-stack: FAIL: $*" >&2
  exit 1
}

command -v node >/dev/null 2>&1 || fail "node is required"

# --- README ---
section() {
  awk -v head="$2" '$0 == head { f = 1; next } f && /^## / { exit } f' "$1"
}
ja="$(section "$ROOT/README.md" '## pistack スキルの表示')"
en="$(section "$ROOT/README.en.md" '## Skill display in the title')"
[[ "$(grep -cF '次の起動' <<<"$(grep -F '前のタイトルに戻してから積む' <<<"$ja")")" == 2 ]] ||
  fail "README.md: the next-launch restore must be described for pi and the hooks"
[[ "$(grep -cF 'next launch in the same terminal' <<<"$(grep -F 'restores the previous title before pushing' <<<"$en")")" == 2 ]] ||
  fail "README.en.md: the next-launch restore must be described for Pi and the hooks"

if ! command -v python3 >/dev/null 2>&1 || [[ ! -r /proc/self/stat ]]; then
  echo "test-title-stack: OK (README only; e2e needs python3 and /proc)"
  exit 0
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# pi の拡張を偽の API で動かすホスト。stdin の1行が1操作で、終わるごとに ACK_FD へ1バイト書く
cat >"$tmp/pi-host.mjs" <<'JS'
import fs from "node:fs";
import path from "node:path";
import readline from "node:readline";
import { pathToFileURL } from "node:url";

const [ext, repo, cwd, hasUI] = process.argv.slice(2);
const handlers = {};
const factory = (await import(pathToFileURL(ext).href)).default;
factory({ on: (name, fn) => { handlers[name] = fn; } });
const ctx = {
  cwd,
  hasUI: hasUI === "1",
  isIdle: () => true,
  ui: { setTitle: (title) => process.stdout.write(`\x1b]0;${title}\x07`) },
  sessionManager: { getSessionId: () => `stack-${process.pid}`, getCwd: () => cwd, getSessionName: () => undefined },
};
const ack = () => fs.writeSync(Number(process.env.ACK_FD), ".");
for await (const line of readline.createInterface({ input: process.stdin })) {
  if (line === "start") {
    await handlers.session_start({ reason: "startup" }, ctx);
    const skills = [{ name: "ichy-mode", filePath: path.join(repo, "skills/ichy-mode/SKILL.md") }];
    await handlers.before_agent_start({ systemPromptOptions: { skills } }, ctx);
    await handlers.input({ text: "/skill:ichy-mode", source: "interactive" }, ctx);
    await handlers.agent_start({}, ctx);
    ack();
  } else if (line === "quit") {
    await handlers.session_shutdown({ reason: "quit" }, ctx);
    process.exit(0);
  }
}
JS

strip=""
if node --experimental-strip-types -e '0' >/dev/null 2>&1; then strip="--experimental-strip-types"; fi

mkdir -p "$tmp/proj"
ROOT="$ROOT" HOOK="$HOOK" EXT="$EXT" WORK="$tmp" STRIP="$strip" python3 -I - <<'PY' || fail "e2e"
import glob, json, os, pty, re, select, shutil, signal, subprocess, sys, tempfile, time

root, hook, ext, work, strip = (os.environ[k] for k in ("ROOT", "HOOK", "EXT", "WORK", "STRIP"))
proj = os.path.join(work, "proj")
PUSH, POP = "\x1b[22t", "\x1b[23t"
DROP = ("PI_", "CLAUDE", "CURSOR_", "ICHY_", "PISTACK_")

# 代わりの Claude Code。シェルでないプロセスで、本物と同じように sh -c から hook を起動する
HOOK_HOST = r"""
import json, os, subprocess, sys
hook, cwd = sys.argv[1], sys.argv[2]
ack = int(os.environ["ACK_FD"])
def run(event, **extra):
    payload = json.dumps(dict(session_id="stack-%d" % os.getpid(), cwd=cwd, hook_event_name=event, **extra))
    r = subprocess.run(["sh", "-c", 'node "$1"; exit $?', "sh", hook], input=payload.encode(), stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=30)
    if r.returncode != 0 or r.stdout:
        sys.exit("hook: exit %d, stdout %r, stderr %r" % (r.returncode, r.stdout, r.stderr))
for line in sys.stdin:
    if line == "start\n":
        run("SessionStart", source="startup")
        run("UserPromptSubmit", prompt="/skill-ichy-mode x")
        os.write(ack, b".")
    elif line == "quit\n":
        run("SessionEnd", reason="prompt_input_exit")
        break
"""

class Terminal:
    """擬似端末と、OSC 0 / CSI 22 t / CSI 23 t だけを解釈する端末の模型。"""
    def __init__(self):
        self.master, self.slave = pty.openpty()
        self.tmp = tempfile.mkdtemp(dir=work)
        self.title, self.stack, self.data, self.seen = "shell", [], b"", 0
        st = os.stat(os.ttyname(self.slave))
        self.id = "%d-%d" % (st.st_dev, st.st_ino)
        self.env = {k: v for k, v in os.environ.items() if not k.startswith(DROP) and k not in ("AI_AGENT", "TMUX", "STY")}
        self.env["TMPDIR"] = self.tmp
        self.hosts = []

    def ops(self):
        """前回からの出力を模型に反映し、PUSH と POP の並びを返す。"""
        while select.select([self.master], [], [], 0.3)[0]:
            self.data += os.read(self.master, 4096)
        text = self.data[self.seen:].decode()
        self.seen = len(self.data)
        ops = []
        for m in re.finditer(r"\x1b\]0;([^\x07]*)\x07|\x1b\[2[23]t", text):
            if m.group(1) is not None:
                self.title = m.group(1)
                continue
            ops.append("PUSH" if m.group(0) == PUSH else "POP")
            if m.group(0) == PUSH:
                self.stack.append(self.title)
            elif self.stack:
                self.title = self.stack.pop()
        return ops

    def spawn(self, kind, has_ui=True, stdout=None):
        r, w = os.pipe()
        if kind == "hook":
            cmd = [sys.executable, "-I", "-c", HOOK_HOST, hook, proj]
        else:
            cmd = ["node"] + ([strip] if strip else []) + [os.path.join(work, "pi-host.mjs"), ext, root, proj, "1" if has_ui else "0"]
        out = self.slave if stdout is None else stdout
        p = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=out, stderr=subprocess.DEVNULL,
                             env=dict(self.env, ACK_FD=str(w)), pass_fds=(w,), start_new_session=True)
        os.close(w)
        p.ack = r
        self.hosts.append(p)
        return p

    def send(self, p, command):
        p.stdin.write((command + "\n").encode())
        p.stdin.flush()

    def start(self, kind, **kw):
        p = self.spawn(kind, **kw)
        self.send(p, "start")
        if not select.select([p.ack], [], [], 30)[0] or os.read(p.ack, 1) != b".":
            sys.exit("%s host did not start" % kind)
        return p

    def quit(self, p):
        self.send(p, "quit")
        if p.wait(timeout=30) != 0:
            sys.exit("host exited %d" % p.returncode)

    def records(self):
        return sorted(glob.glob(os.path.join(self.tmp, "pistack-title-stack-*")))

    def close(self):
        for p in self.hosts:
            if p.poll() is None:
                p.kill()
                p.wait()
        os.close(self.master)
        os.close(self.slave)

def check(label, got, want):
    if got != want:
        sys.exit("%s: expected %r, got %r" % (label, want, got))

def kill(p):
    p.send_signal(signal.SIGKILL)
    p.wait()

# AC-001, AC-002, AC-003: 強制終了のあとの起動は、戻してから積み、終了で元のタイトルになる
for first, second, ac in (("hook", "hook", "AC-001"), ("pi", "pi", "AC-002"), ("pi", "hook", "AC-003"), ("hook", "pi", "AC-003")):
    t = Terminal()
    label = "%s %s -> %s" % (ac, first, second)
    p = t.start(first)
    check(label + " first start", t.ops(), ["PUSH"])
    if "ichy-mode" not in t.title:
        sys.exit("%s: no pistack title: %r" % (label, t.title))
    check(label + " record", [os.path.basename(f) for f in t.records()], ["pistack-title-stack-%s-%d" % (t.id, p.pid)])
    kill(p)
    p = t.start(second)
    check(label + " second start", t.ops(), ["POP", "PUSH"])
    t.quit(p)
    check(label + " end", t.ops(), ["POP"])
    check(label + " title", (t.title, t.stack), ("shell", []))
    check(label + " records", t.records(), [])
    # AC-004: 正常終了のあとの起動は積むだけ
    p = t.start(second)
    check("AC-004 " + second, t.ops(), ["PUSH"])
    t.quit(p)
    check("AC-004 " + second + " end", (t.ops(), t.records()), (["POP"], []))
    t.close()

# AC-005: 生きている持ち主の記録には触らない
for first, second in (("hook", "hook"), ("pi", "pi"), ("pi", "hook"), ("hook", "pi")):
    t = Terminal()
    t.start(first)
    t.ops()
    before = t.records()
    p = t.start(second)
    check("AC-005 %s -> %s" % (first, second), t.ops(), ["PUSH"])
    t.quit(p)
    t.ops()
    check("AC-005 %s -> %s record" % (first, second), t.records(), before)
    t.close()

def dead_record(t):
    child = subprocess.Popen(["true"])
    child.wait()
    file = os.path.join(t.tmp, "pistack-title-stack-%s-%d" % (t.id, child.pid))
    with open(file, "w") as f:
        f.write("1\n")
    return file

# AC-010: 記録を置けなくても pi は例外なしで積み、戻す
t = Terminal()
t.env["TMPDIR"] = os.path.join(t.tmp, "no", "such")
p = t.start("pi")
check("AC-010 pi start", t.ops(), ["PUSH"])
t.quit(p)
check("AC-010 pi end", t.ops(), ["POP"])
t.close()

# AC-012: UI の無い pi と、標準出力が端末でない pi は、記録を作らず、死んだ記録も消さない
for label, kw in (("no UI", dict(has_ui=False)), ("not a TTY", dict(stdout=subprocess.DEVNULL))):
    t = Terminal()
    file = dead_record(t)
    p = t.start("pi", **kw)
    t.quit(p)
    check("AC-012 " + label, (t.ops(), t.records()), ([], [file]))
    t.close()

def proc_start(pid):
    with open("/proc/%d/stat" % pid) as f:
        stat = f.read()
    return stat[stat.rfind(")") + 2:].split()[19]

# AC-008, AC-011, ゾンビの判定を hook と pi の両方で確かめる
for kind in ("hook", "pi"):
    # (a) 生きた PID と違う起動時刻の記録は、死んだものとして戻してから積み、消す
    t = Terminal()
    live = subprocess.Popen(["sleep", "60"])
    try:
        stale = os.path.join(t.tmp, "pistack-title-stack-%s-%d" % (t.id, live.pid))
        with open(stale, "w") as f:
            f.write(proc_start(live.pid) + "1\n")
        p = t.start(kind)
        check("AC-008 %s reused pid" % kind, t.ops(), ["POP", "PUSH"])
        if os.path.exists(stale):
            sys.exit("AC-008 %s: stale record left" % kind)
        t.quit(p)
        check("AC-008 %s end" % kind, (t.ops(), t.records()), (["POP"], []))
        t.close()
    finally:
        live.kill()
        live.wait()

    # (b) 死んだ PID の名前の symlink は、リンクもリンク先も変えず、数えない
    t = Terminal()
    child = subprocess.Popen(["true"])
    child.wait()
    target = os.path.join(work, "stack-target-%s" % kind)
    with open(target, "w") as f:
        f.write("1")
    link = os.path.join(t.tmp, "pistack-title-stack-%s-%d" % (t.id, child.pid))
    os.symlink(target, link)
    p = t.start(kind)
    check("AC-011 %s symlink" % kind, t.ops(), ["PUSH"])
    if not os.path.islink(link) or open(target).read() != "1":
        sys.exit("AC-011 %s: symlink or target changed" % kind)
    t.quit(p)
    check("AC-011 %s end" % kind, (t.ops(), os.path.islink(link), open(target).read()), (["POP"], True, "1"))
    t.close()

    # (c) SIGKILL したあと wait せずゾンビのまま残した持ち主は、死んだものとして戻してから積む
    t = Terminal()
    first = t.start(kind)
    t.ops()
    first.send_signal(signal.SIGKILL)
    state = ""
    deadline = time.time() + 30
    while time.time() < deadline:
        try:
            with open("/proc/%d/stat" % first.pid) as f:
                stat = f.read()
            state = stat[stat.rfind(")") + 2:].split()[0]
        except OSError:
            state = ""
        if state == "Z":
            break
        time.sleep(0.01)
    if state != "Z":
        sys.exit("zombie %s: host did not become a zombie: %r" % (kind, state))
    p = t.start(kind)
    check("zombie %s" % kind, t.ops(), ["POP", "PUSH"])
    t.quit(p)
    check("zombie %s end" % kind, (t.ops(), t.records()), (["POP"], []))
    first.wait()
    t.close()
PY

echo "test-title-stack: OK"
