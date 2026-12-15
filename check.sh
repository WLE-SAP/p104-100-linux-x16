#!/usr/bin/env bash
# =============================================================================
#  check.sh — 检查 P104 x16 / 驱动 / OpenGL / Vulkan / 编解码能力
# =============================================================================
set -uo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
BDF="0000:01:00.0"
P104RUN=""
if command -v p104-run >/dev/null 2>&1; then
  P104RUN="p104-run"
elif [ -x "$SCRIPT_DIR/p104-run.sh" ]; then
  P104RUN="$SCRIPT_DIR/p104-run.sh"
fi

echo "=== 1. NVIDIA / PCIe ==="
if command -v nvidia-smi >/dev/null 2>&1 && nvidia-smi -L >/dev/null 2>&1; then
  nvidia-smi --query-gpu=name,memory.total,driver_version,pcie.link.gen.current,pcie.link.width.current,pcie.link.gen.max,pcie.link.width.max --format=csv,noheader
else
  echo "nvidia-smi 不可用：驱动没加载，或 P104 没被 nvidia 驱动绑定"
fi

if [ -r "/sys/bus/pci/devices/$BDF/current_link_speed" ]; then
  printf 'sysfs: %s / x%s\n' \
    "$(cat "/sys/bus/pci/devices/$BDF/current_link_speed")" \
    "$(cat "/sys/bus/pci/devices/$BDF/current_link_width")"
fi

echo
echo "=== 2. B 启动链 ==="
if command -v efibootmgr >/dev/null 2>&1; then
  efibootmgr 2>/dev/null | grep -E '^(BootCurrent|BootOrder|Boot.*P10xGen2 x16)' || true
else
  echo "没有 efibootmgr"
fi

echo
echo "=== 3. OpenGL（应显示 NVIDIA P104-100） ==="
if command -v glxinfo >/dev/null 2>&1 && [ -n "$P104RUN" ]; then
  timeout 20 "$P104RUN" glxinfo -B 2>/dev/null | grep -E 'OpenGL vendor|OpenGL renderer|OpenGL core profile version|Dedicated video memory' || echo "glxinfo 没有返回（需要在 Xorg 会话里）"
else
  echo "缺少 glxinfo 或 p104-run"
fi

echo
echo "=== 4. Vulkan（应出现 NVIDIA P104-100） ==="
if command -v vulkaninfo >/dev/null 2>&1; then
  timeout 20 vulkaninfo --summary 2>/dev/null | grep -E 'deviceName|driverName|apiVersion' | grep -B2 -A1 -i 'NVIDIA P104-100' || echo "Vulkan 没有枚举到 P104；检查 nvidia_icd.json"
else
  echo "缺少 vulkaninfo"
fi

echo
echo "=== 5. P104 硬件编解码 ==="
if command -v nvidia-smi >/dev/null 2>&1; then
  nvidia-smi -q 2>/dev/null | grep -E 'Encoder|Decoder' | head -4
fi
echo "（Encoder/Decoder = N/A 表示 P104 没有 NVENC/NVDEC；ffmpeg 里有 nvenc 编码器也跑不了）"

echo
echo "=== 6. iGPU 的 VAAPI ==="
if command -v vainfo >/dev/null 2>&1; then
  vainfo 2>/dev/null | grep -E 'Driver version|H264ConstrainedBaseline|H264High|HEVC|VP9' | head -12
fi
echo "（HD4600 一般只有 H.264/MPEG2；HEVC/VP9 通常没有硬解）"
