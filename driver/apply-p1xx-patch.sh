#!/usr/bin/env bash
# =============================================================================
#  apply-p1xx-patch.sh — 解除官方 580.142 nv-kernel 里的 P1xx 阻止列表
#
#  用途：官方 NVIDIA 580.142 的 nv-kernel.o_binary 里有 P102/P104/P106
#  设备 ID 的阻止列表；本脚本把这 5 个 ID 替换成 0xFFFF，等价于
#  RainCandy / dartraiden NVIDIA-patcher 的 P1xx 那一条 pattern。
#
#  用法：
#    bash apply-p1xx-patch.sh ./NVIDIA-Linux-x86_64-580.142.run
#
#  脚本只解压 + 改 nv-kernel.o_binary；不会自动卸载旧驱动或运行安装器。
#  之后按 driver/README.md 里的步骤安装。
# =============================================================================
set -euo pipefail

RUNFILE="${1:-}"
if [ -z "$RUNFILE" ]; then
  RUNFILE=$(ls NVIDIA-Linux-x86_64-580.142.run 2>/dev/null | head -1 || true)
fi
[ -n "$RUNFILE" ] || { echo "用法: $0 ./NVIDIA-Linux-x86_64-580.142.run" >&2; exit 1; }
[ -f "$RUNFILE" ] || { echo "找不到安装包: $RUNFILE" >&2; exit 1; }
command -v python3 >/dev/null || { echo "需要 python3" >&2; exit 1; }

RUNFILE=$(readlink -f "$RUNFILE")
BASE=$(basename "$RUNFILE")
DIR="${RUNFILE%.run}"
chmod +x "$RUNFILE"

if [ ! -d "$DIR" ]; then
  echo "解压 $BASE ..."
  (cd "$(dirname "$RUNFILE")" && "./$BASE" --extract-only)
fi
FILE="$DIR/kernel/nvidia/nv-kernel.o_binary"
[ -f "$FILE" ] || { echo "找不到 $FILE" >&2; exit 1; }

# 5 个 P1xx 设备 ID（P102/P104/P104-101/P106/P106-090）
python3 - "$FILE" <<'PY'
import sys
from pathlib import Path

path = Path(sys.argv[1])
data = path.read_bytes()
old = bytes.fromhex("071b0700871b0700c71b0700071c0700091c0700")
new = bytes.fromhex("ffff0700ffff0700ffff0700ffff0700ffff0700")

count = data.count(old)
print(f"P1xx pattern occurrences: {count}")
if count != 1:
    print("没有找到唯一一个 P1xx pattern；请确认这是 580.142 的官方 runfile。", file=sys.stderr)
    sys.exit(1)

backup = path.with_name(path.name + ".backup")
if not backup.exists():
    backup.write_bytes(data)
    print(f"backup: {backup}")

path.write_bytes(data.replace(old, new, 1))
print(f"patched: {path}")
PY

echo
echo "完成。下一步安装（在 iGPU 桌面里进行）："
echo "  cd \"$DIR\""
echo "  sudo ./nvidia-installer --no-x-check --no-nouveau-check --no-check-for-alternate-installs --no-questions"
echo "更详细的步骤和 Vulkan ICD 修复见 driver/README.md。"
