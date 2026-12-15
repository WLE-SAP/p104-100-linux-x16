#!/usr/bin/env bash
# =============================================================================
#  install-boot.sh — P104-100 Linux x16（P10xGen2 EFI + GRUB）安装
#
#  做三件事：
#    1. 把 P10xGen2.efi 放到 ESP 的 \EFI\P10x\
#    2. 用 GRUB 的副本替换 \EFI\Microsoft\Boot\bootmgfw.efi
#       （P10xGen2 开机解锁后只会 chainload 这个路径）
#    3. 新增 UEFI 启动项 P10xGen2 x16，并放到 BootOrder 最前
#
#  备份/恢复：/var/lib/p104-x16/，卸载用 uninstall-boot.sh。
#  适用：Linux-only 机器，或愿意让 B 启动链暂时接管 Windows Boot Manager 的机器。
# =============================================================================
set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
EFI_SRC="$SCRIPT_DIR/efi/P10xGen2-V3.19.efi"
EFI_SHA256="619f22a7946ea6ab4debf361198f0a177afa42d190b01155fb248c1e022e95c7"
ESP="${ESP:-/boot/efi}"
STATE="${STATE:-/var/lib/p104-x16}"
LABEL="P10xGen2 x16"

DRY_RUN=0
FORCE=0
usage() { sed -n '2,15p' "$0"; }
die() { printf '错误: %s\n' "$*" >&2; exit 1; }
warn() { printf '警告: %s\n' "$*" >&2; }

while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) DRY_RUN=1; shift;;
    --force) FORCE=1; shift;;
    -h|--help) usage; exit 0;;
    *) die "未知参数：$1（--help 看用法）";;
  esac
done

[ "$(id -u)" -eq 0 ] || die "需要 root：sudo bash $0"
[ -d /sys/firmware/efi ] || die "不是 UEFI 启动环境，不能使用 P10xGen2 EFI"
[ -d "$ESP/EFI" ] || die "找不到 ESP：$ESP"
[ -f "$EFI_SRC" ] || die "缺少 $EFI_SRC"
command -v efibootmgr >/dev/null || die "缺少 efibootmgr"
command -v lsblk >/dev/null || die "缺少 lsblk"
command -v findmnt >/dev/null || die "缺少 findmnt"
command -v lspci >/dev/null || die "缺少 lspci"
GRUB="$ESP/EFI/ubuntu/grubx64.efi"
GRUB_CFG="$ESP/EFI/ubuntu/grub.cfg"
[ -f "$GRUB" ] || die "找不到 Ubuntu GRUB：$GRUB"
[ -f "$GRUB_CFG" ] || die "找不到 Ubuntu GRUB 配置：$GRUB_CFG"
[ "$(sha256sum "$EFI_SRC" | awk '{print $1}')" = "$EFI_SHA256" ] \
  || die "P10xGen2 EFI 校验值不符；请使用仓库里测试过的 V3.19"

# Secure Boot 必须关闭，P10xGen2 是未签名 EFI。
if command -v mokutil >/dev/null 2>&1; then
  if mokutil --sb-state 2>/dev/null | grep -qi 'SecureBoot enabled'; then
    die "Secure Boot 仍开启；请先在 BIOS 关闭，否则 P10xGen2 不会运行"
  fi
fi

lspci -Dnn 2>/dev/null | grep -qi '10de:1b87' || die "没有找到 P104-100（10de:1b87）"
if ! lspci -s 00:01.0 -n 2>/dev/null | grep -qi '8086:0c01'; then
  warn "上游根端口不是 8086:0c01（Haswell PEG）；这个方案只在一台 B85 上验证过"
fi

# 如果当前已经有 Windows/其他 bootmgfw，且不是我们放的 GRUB 副本，默认拒绝。
MS_DIR="$ESP/EFI/Microsoft"
MS_BOOT="$MS_DIR/Boot/bootmgfw.efi"
if [ -f "$MS_BOOT" ] && ! cmp -s "$MS_BOOT" "$GRUB"; then
  if [ "$FORCE" -ne 1 ]; then
    die "已存在非 GRUB 的 bootmgfw.efi（可能是 Windows Boot Manager）。
       B 会替换这个路径，默认不覆盖；确认要接管再用 --force。
       卸载时会从备份恢复。"
  fi
fi

# 已有安装时默认不重复叠加；先卸载或显式 --force。
if [ -f "$STATE/installed" ] && [ "$FORCE" -ne 1 ]; then
  die "检测到已安装记录：$STATE/installed。先运行 uninstall-boot.sh，或加 --force 重装"
fi

if [ "$DRY_RUN" -eq 1 ]; then
  echo "[dry-run] ESP=$ESP"
  echo "[dry-run] 将备份 ESP/BootOrder 到 $STATE"
  echo "[dry-run] 将安装 $EFI_SRC -> $ESP/EFI/P10x/P10xGen2.efi"
  echo "[dry-run] 将复制 $GRUB -> $ESP/EFI/Microsoft/Boot/bootmgfw.efi"
  echo "[dry-run] 将复制 $GRUB_CFG -> $ESP/EFI/Microsoft/Boot/grub.cfg"
  echo "[dry-run] 将新增启动项 '$LABEL' 并放到 BootOrder 最前（Ubuntu 保留在后面）"
  exit 0
fi

mkdir -p "$STATE"
if [ "$FORCE" -eq 1 ] && [ -d "$STATE" ]; then
  mv "$STATE" "${STATE}.prev.$(date +%Y%m%d-%H%M%S)"
  mkdir -p "$STATE"
fi

# 原 BootOrder / 原 EFI 备份
ORIG_ORDER=$(efibootmgr 2>/dev/null | sed -n 's/^BootOrder: //p' | head -1)
[ -n "$ORIG_ORDER" ] || ORIG_ORDER=""
printf '%s\n' "$ORIG_ORDER" > "$STATE/bootorder.orig"
efibootmgr -v > "$STATE/efibootmgr-before.txt"
tar -czf "$STATE/esp-EFI-backup.tar.gz" -C "$ESP" EFI

if [ -d "$MS_DIR" ]; then
  tar -czf "$STATE/microsoft-EFI-backup.tar.gz" -C "$ESP" EFI/Microsoft
  echo 1 > "$STATE/microsoft-was-present"
else
  echo 0 > "$STATE/microsoft-was-present"
fi

# 删掉旧的 P10xGen2 启动项（若有），避免重复
OLD_LIST=""
while read -r old; do
  [ -n "$old" ] || continue
  OLD_LIST="$OLD_LIST $old"
  efibootmgr -b "$old" -B >/dev/null 2>&1 || true
done < <(efibootmgr 2>/dev/null | sed -n "s/^Boot\([0-9A-F][0-9A-F][0-9A-F][0-9A-F]\)\* $LABEL.*/\1/p")

install -d "$ESP/EFI/P10x" "$ESP/EFI/Microsoft/Boot"
install -m 0644 "$EFI_SRC" "$ESP/EFI/P10x/P10xGen2.efi"
install -m 0644 "$GRUB" "$ESP/EFI/Microsoft/Boot/bootmgfw.efi"
install -m 0644 "$GRUB_CFG" "$ESP/EFI/Microsoft/Boot/grub.cfg"

# 找 ESP 的磁盘/分区号，新增 Boot####
ESP_SRC=$(findmnt -no SOURCE --target "$ESP" | head -1)
[ -n "$ESP_SRC" ] || die "无法确定 ESP 设备"
ESP_DISK=$(lsblk -no PKNAME "$ESP_SRC" | head -1)
[ -n "$ESP_DISK" ] || die "无法确定 ESP 磁盘"
ESP_PART=$(cat "/sys/class/block/$(basename "$ESP_SRC")/partition" 2>/dev/null || true)
[ -n "$ESP_PART" ] || die "无法确定 ESP 分区号"

efibootmgr -c -d "/dev/$ESP_DISK" -p "$ESP_PART" -L "$LABEL" \
  -l '\EFI\P10x\P10xGen2.efi' >/dev/null
NEW=$(efibootmgr 2>/dev/null | sed -n "s/^Boot\([0-9A-F][0-9A-F][0-9A-F][0-9A-F]\)\* $LABEL.*/\1/p" | head -1)
[ -n "$NEW" ] || die "新增 UEFI 启动项失败"

# 新项放最前，其余保持原顺序（去掉旧 P10x）
ORDER="$NEW"
IFS=',' read -r -a OLD_ORDER <<< "$ORIG_ORDER"
for id in "${OLD_ORDER[@]}"; do
  [ -n "$id" ] || continue
  [ "$id" = "$NEW" ] && continue
  case " $OLD_LIST " in *" $id "*) continue;; esac
  ORDER="$ORDER,$id"
done
efibootmgr -N >/dev/null 2>&1 || true
efibootmgr -o "$ORDER" >/dev/null

echo 1 > "$STATE/installed"
echo
echo "已安装："
echo "  ESP: $ESP"
echo "  EFI: $ESP/EFI/P10x/P10xGen2.efi"
echo "  启动项: Boot$NEW  $LABEL"
echo "  BootOrder: $ORDER"
echo "  备份: $STATE"
echo
echo "重启后 P10xGen2 会先解锁 x16，再 chainload GRUB 启动 Ubuntu。"
echo "若新启动项异常：开机进固件启动菜单，选择 ubuntu（或 BootOrder 里的其他项），"
echo "然后运行 sudo ./uninstall-boot.sh 恢复。"
