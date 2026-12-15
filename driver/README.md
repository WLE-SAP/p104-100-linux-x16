# 雨糖 Linux 版（RainCandy / NVIDIA-patcher 路线）驱动

> 这一层**不是** B 开机解锁的一部分。B 的 x16 是 P10xGen2 在 UEFI 里完成的；
> 这里只是把我实测能保住 x16、并且能跑 OpenGL/Vulkan 的 Linux 驱动过程记下来。
>
> **已实测：RainCandy Linux 580.142 补丁版**（即官方 580.142 + P1xx 阻止列表补丁）。
> 来源：<https://github.com/RainCandyTech/NVIDIA-patcher>。
> 该仓库没有声明许可证；本目录只包含我自己写的补丁脚本和从 580.142 复制出来的
> 140 字节 `nvidia_icd.json`，不包含 NVIDIA 安装包或 RainCandy 的脚本。

## 为什么需要这一步

P104-100 的官方 Linux 驱动支持随版本变化；RainCandy 的 Linux 方案本质上是：

1. 下载 NVIDIA 官方 580.142 `.run`；
2. 把 `kernel/nvidia/nv-kernel.o_binary` 里的 P1xx 阻止列表设备 ID 改成 `0xFFFF`；
3. 用这个补丁后的 580.142 安装。

它是“解除阻止列表”，不是把 580.142 变成另一个驱动，也不会改变 PCIe 速度/宽度。
真正的 x16 由 B（P10xGen2 EFI）完成。

## 文件

- `apply-p1xx-patch.sh`：解压官方 `.run` 并给 `nv-kernel.o_binary` 打 P1xx 补丁
- `nvidia_icd.json`：580.142 的 Vulkan ICD 配置；安装器/失败安装后如果 Vulkan 找不到
  P104，就复制它
- `rollback-to-ubuntu.sh`：卸载 runfile 驱动，回到 Ubuntu 官方 `nvidia-driver-580`

## 安装（实测流程）

前提：Ubuntu 22.04，UEFI，Secure Boot 关闭，显示器接 iGPU，P104 被识别。

### 1. 下载官方 580.142

```bash
cd ~/Downloads
wget https://download.nvidia.com/XFree86/Linux-x86_64/580.142/NVIDIA-Linux-x86_64-580.142.run
```

### 2. 打 P1xx 补丁

```bash
bash /path/to/repo/driver/apply-p1xx-patch.sh ./NVIDIA-Linux-x86_64-580.142.run
```

脚本会在同目录解压出 `NVIDIA-Linux-x86_64-580.142/`，并修改
`kernel/nvidia/nv-kernel.o_binary`（原文件保留 `.backup`）。

### 3. 先切到 iGPU、重启

```bash
sudo prime-select intel
sudo reboot
```

重启后桌面在核显上，P104 不被 Xorg 使用。不要在 P104 正在跑桌面/游戏时换驱动。

### 4. 移除 Ubuntu 的 nvidia 驱动包

```bash
sudo apt-get purge -y \
  nvidia-driver-580 nvidia-dkms-580 nvidia-kernel-common-580 \
  nvidia-kernel-source-580 nvidia-utils-580 nvidia-compute-utils-580 \
  nvidia-firmware-580-580.196.07 nvidia-settings \
  libnvidia-cfg1-580 libnvidia-common-580 libnvidia-compute-580 libnvidia-compute-580:i386 \
  libnvidia-decode-580 libnvidia-decode-580:i386 \
  libnvidia-encode-580 libnvidia-encode-580:i386 \
  libnvidia-extra-580 libnvidia-fbc1-580 libnvidia-fbc1-580:i386 \
  libnvidia-gl-580 libnvidia-gl-580:i386 xserver-xorg-video-nvidia-580
```

`nvidia-prime` 是独立包，保留；`prime-select` 还在。

### 5. 设置 on-demand，再装补丁驱动

```bash
sudo prime-select on-demand

cd ~/Downloads/NVIDIA-Linux-x86_64-580.142
sudo ./nvidia-installer --no-x-check --no-nouveau-check \
  --no-check-for-alternate-installs --no-questions
```

> 我实测时先用的 `prime-select intel`，安装器最后一步会报
> `ERROR: Unable to load the 'nvidia-drm' kernel module`：因为 `prime-select intel`
> 生成了 `alias nvidia off`。驱动文件其实已经装好。后来执行
> `prime-select on-demand` + `modprobe nvidia` 就正常了。
> 因此这里建议在运行 installer 前先把 `prime-select on-demand` 设好；如果仍报同样的
> 错误，检查 `/lib/modprobe.d/blacklist-nvidia.conf` 是否还有 `alias nvidia off`，
> 切回 on-demand 后继续下一步即可。

### 6. 确保 Vulkan ICD、nouveau 黑名单、nvidia 自动加载

安装器失败退出时可能没有装 Vulkan ICD。运行：

```bash
sudo install -Dm644 /path/to/repo/driver/nvidia_icd.json \
  /usr/share/vulkan/icd.d/nvidia_icd.json

sudo tee /etc/modprobe.d/blacklist-nouveau.conf >/dev/null <<'EOF'
blacklist nouveau
options nouveau modeset=0
EOF

sudo tee /etc/modules-load.d/nvidia-p104.conf >/dev/null <<'EOF'
nvidia
nvidia_modeset
nvidia_drm
nvidia_uvm
EOF

sudo update-initramfs -u
sudo reboot
```

重启后：

```bash
nvidia-smi -L
nvidia-smi --query-gpu=pcie.link.gen.current,pcie.link.width.current --format=csv,noheader
vulkaninfo --summary | grep -i 'NVIDIA P104'
```

`nvidia-smi` 应显示 580.142 / P104-100；如果 B 启动链正常，PCIe 仍为 `2, 16`
（Gen2 x16）。`vulkaninfo` 应能枚举到 P104。

## 关键限制

- P104 没有 NVENC/NVDEC：`nvidia-smi -q` 的 `Encoder`/`Decoder` 是 `N/A`；
  ffmpeg 编进了 `h264_nvenc` 也跑不了。
- HD4600 核显只有 H.264/MPEG2 的 VAAPI；没有 HEVC/VP9 硬解。
- 这是未签名内核模块，必须关闭 Secure Boot；修改版驱动可能触发部分网游反作弊。
- 内核升级后 runfile 驱动若没有重编译，`nvidia` 模块可能失效；先检查再升级。

## 回滚

```bash
sudo bash /path/to/repo/driver/rollback-to-ubuntu.sh
sudo reboot
```

脚本会卸载 runfile 驱动、重新安装 Ubuntu `nvidia-driver-580` 并恢复
`prime-select on-demand`。这会回到 580.196（或 apt 当前版本），而不是 RainCandy 580.142。
