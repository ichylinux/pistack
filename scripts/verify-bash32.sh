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
# test-hook-title-ancestor.sh は README が案内する `setsid -f` を使う。busybox の setsid には -f が無いので、
# util-linux 版（util-linux-misc）を入れる。
exec docker run --rm -v "$ROOT":/repo -w /repo "$IMAGE" sh -c '
  apk add --no-cache git nodejs python3 sqlite util-linux-misc >/dev/null &&
  git config --global --add safe.directory /repo &&
  bash ./scripts/verify.sh'
