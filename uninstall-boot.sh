#!/usr/bin/env bash
# =============================================================================
#  uninstall-boot.sh — 撤销 install-boot.sh
#
#  - 删除 P10xGen2 启动项
#  - 删除 \EFI\P10x\
#  - 恢复安装前的 \EFI\Microsoft\ 或移除我们放的 GRUB 副本
#  - 恢复安装前的 BootOrder
#
#  注意：P10xGen2 运行时可能额外创建 “Windows Boot Manager” 启动项；本脚本
#  没有删它（它可能是真实的 Windows 项）。需要时在 efibootmgr 里手动确认。
# =============================================================================
set -euo pipefail

ESP="${ESP:-/boot/efi}"
STATE="${STATE:-/var/lib/p104-x16}"
LABEL="P10xGen2 x16"
GRUB="$ESP/EFI/ubuntu/grubx64.efi"
MS_DIR="$ESP/EFI/Microsoft"
MS_BOOT="$MS_DIR/Boot/bootmgfw.efi"
GRUB_CFG_MS="$MS_DIR/Boot/grub.cfg"

die() { printf '错误: %s\n' "$*" >&2; exit 1; }
[ "$(id -u)" -eq 0 ] || die "需要 root：sudo bash $0"
[ -d "$ESP/EFI" ] || die "找不到 ESP：$ESP"
command -v efibootmgr >/dev/null || die "缺少 efibootmgr"

# 删除所有 P10xGen2 启动项
DELETED=""
while read -r num; do
  [ -n "$num" ] || continue
  DELETED="$DELETED $num"
  efibootmgr -b "$num" -B >/dev/null 2>&1 || true
done < <(efibootmgr 2>/dev/null | sed -n "s/^Boot\\([0-9A-F][0-9A-F][0-9A-F][0-9A-F]\\)\\* $LABEL.*/\\1/p")

# 恢复 Microsoft Boot Manager
if [ -f "$STATE/microsoft-was-present" ]; then
  if [ "$(cat "$STATE/microsoft-was-present")" = "1" ] && [ -f "$STATE/microsoft-EFI-backup.tar.gz" ]; then
    rm -rf "$MS_DIR"
    tar -xzf "$STATE/microsoft-EFI-backup.tar.gz" -C "$ESP"
  else
    # 原本没有 Microsoft：只移除我们放的两个文件，保留目录里的其他文件
    [ -f "$MS_BOOT" ] && cmp -s "$MS_BOOT" "$GRUB" && rm -f "$MS_BOOT" || true
    [ -f "$GRUB_CFG_MS" ] && rm -f "$GRUB_CFG_MS" || true
    rmdir "$MS_DIR/Boot" "$MS_DIR" 2>/dev/null || true
  fi
else
  # 没有安装记录：如果 bootmgfw 就是 Ubuntu GRUB 的副本，稳妥地清掉
  if [ -f "$MS_BOOT" ] && [ -f "$GRUB" ] && cmp -s "$MS_BOOT" "$GRUB"; then
    rm -f "$MS_BOOT"
    [ -f "$GRUB_CFG_MS" ] && rm -f "$GRUB_CFG_MS" || true
    rmdir "$MS_DIR/Boot" "$MS_DIR" 2>/dev/null || true
  fi
fi

rm -rf "$ESP/EFI/P10x"

# 恢复 BootOrder：优先用安装前记录；否则从当前顺序里过滤掉 P10x
if [ -f "$STATE/bootorder.orig" ]; then
  ORIG=$(cat "$STATE/bootorder.orig")
  ORDER=""
  IFS=',' read -r -a arr <<< "$ORIG"
  for id in "${arr[@]}"; do
    [ -n "$id" ] || continue
    case " $DELETED " in *" $id "*) continue;; esac
    ORDER="${ORDER:+$ORDER,}$id"
  done
else
  CUR=$(efibootmgr 2>/dev/null | sed -n 's/^BootOrder: //p' | head -1)
  ORDER=""
  IFS=',' read -r -a arr <<< "$CUR"
  for id in "${arr[@]}"; do
    [ -n "$id" ] || continue
    case " $DELETED " in *" $id "*) continue;; esac
    ORDER="${ORDER:+$ORDER,}$id"
  done
fi
[ -n "$ORDER" ] && efibootmgr -o "$ORDER" >/dev/null || true
efibootmgr -N >/dev/null 2>&1 || true

if [ -d "$STATE" ]; then
  mv "$STATE" "${STATE}.removed.$(date +%Y%m%d-%H%M%S)"
fi

echo "已移除 P10xGen2 启动项与 \\EFI\\P10x\\，并恢复 Microsoft/BootOrder。"
echo "如果恢复后第一次启动失败：开机进固件启动菜单，选择 ubuntu。"
echo "备份已移到 /var/lib/p104-x16.removed.*。"
