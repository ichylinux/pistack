#!/usr/bin/env bash
# scripts/verify.sh を bash 3.2（macOS 既定）でも実行する。
#
#   ./scripts/verify-bash32.sh
#
# 依存: docker が必須。無い場合は黙って skip せず exit 1（偽の緑を作らない）。
# bash:3.2.57 は Alpine (musl) ベースで、ランナーがマウントする node (glibc) を
# 実行できないため、GitHub Actions では container: ではなくこのスクリプトを呼ぶ。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IMAGE="${VERIFY_BASH32_IMAGE:-bash:3.2.57}"

if ! command -v docker >/dev/null 2>&1; then
  echo "verify-bash32: FAIL: docker is required (install docker or run ./scripts/verify.sh only)" >&2
  exit 1
fi

# コンテナ内は root なので、マウントした repo の所有権差を safe.directory で許可する。
# quota-fallback のテストは python3 を、テストリソースのロックのテストは sqlite を要求する。
# どちらも nodejs には含まれない。
# test-skill-shape は tiktoken (o200k_base) を要求するので、pip で入れる。
# test-hook-title-ancestor.sh は README が案内する `setsid -f` を使う。busybox の setsid には -f が無いので、
# util-linux 版（util-linux-misc）を入れる。
# 同じテストは実物の `ps` の TTY 列から端末のパスを得る。busybox の ps は `pts/0` でなく `136,0`（デバイス番号）を
# 出すので、procps 版（procps-ng）を入れる。hook が ps を使うのは /proc の無い環境だけで、busybox の ps は使わない。
# session-claim は pid 1 を見ない。--init の pid 1 は docker-init、その子の shell も pid を残さないので、
# verify は python3 の下で動かす。--init は、親が先に死んだ子を回収し、kill -0 が zombie を生存と見ないようにする。
exec docker run --rm --init -v "$ROOT":/repo -w /repo "$IMAGE" sh -c '
  apk add --no-cache git nodejs python3 py3-pip sqlite util-linux-misc procps-ng >/dev/null &&
  python3 -m pip install --no-cache-dir --quiet --break-system-packages tiktoken &&
  git config --global --add safe.directory /repo &&
  python3 -c "import subprocess, sys; sys.exit(subprocess.call([\"bash\", \"./scripts/verify.sh\"]))"'
