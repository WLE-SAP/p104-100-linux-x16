#!/usr/bin/env bash
# 回滚到 Ubuntu 官方 nvidia-driver-580（580.196.07）
# 仅当 RainCandy 580.142 驱动安装失败/不可用时运行。
set -uo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "需要 root：sudo bash $0" >&2
  exit 1
fi

echo "== 卸载 RainCandy/runfile 驱动（如果存在 nvidia-uninstall）=="
if [ -x /usr/bin/nvidia-uninstall ]; then
  /usr/bin/nvidia-uninstall --silent --no-questions || true
fi

echo "== 重新安装 Ubuntu nvidia-driver-580 =="
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq || true
apt-get install -y nvidia-driver-580 nvidia-prime nvidia-settings

echo "== 恢复 PRIME on-demand =="
prime-select on-demand || true

echo "== 更新 initramfs =="
update-initramfs -u || true

echo
echo "回滚完成。请重启；如果桌面仍走核显，登录后执行："
echo "  nvidia-smi -L"
echo "  prime-select query"
