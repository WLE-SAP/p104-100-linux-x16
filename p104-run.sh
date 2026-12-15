#!/usr/bin/env bash
# p104-run — 让命令走 P104-100（PRIME Render Offload）
#
# 用法：
#   p104-run glxinfo -B
#   p104-run vulkaninfo --summary
#   Steam 启动选项：p104-run gamemoderun mangohud %command%
#
# 说明：
#   - __NV_PRIME_RENDER_OFFLOAD / __GLX_VENDOR_LIBRARY_NAME：OpenGL 走 N 卡
#   - __VK_LAYER_NV_optimus=NVIDIA_only：Vulkan 只选 N 卡
#   - DXVK_FILTER_DEVICE_NAME：Proton 的 DXVK 只剩 N 卡（DXVK 默认也会优先独显）
#     如遇 DXVK 找不到设备，可 P104_DXVK_FILTER=0 p104-run ...
set -euo pipefail

if [ "$#" -eq 0 ]; then
  echo "用法: $0 <command> [args...]" >&2
  exit 1
fi

export __NV_PRIME_RENDER_OFFLOAD=1
export __GLX_VENDOR_LIBRARY_NAME=nvidia
export __VK_LAYER_NV_optimus=NVIDIA_only

# 默认只让 DXVK 使用名字里带 NVIDIA 的设备；不想过滤就设 P104_DXVK_FILTER=0。
if [ "${P104_DXVK_FILTER:-1}" != "0" ]; then
  export DXVK_FILTER_DEVICE_NAME="${DXVK_FILTER_DEVICE_NAME:-NVIDIA}"
fi

exec "$@"
