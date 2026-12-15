# P104-100 Linux x16

Author: [WLE-SAP](https://github.com/WLE-SAP)

把 NVIDIA P104-100（GP104 矿卡、无视频输出）在 **Ubuntu Linux** 上从出厂
**Gen1 x4** 解锁到 **真·Gen2 x16** 的开机启动链，以及我实测过的驱动/
Vulkan/游戏环境。

> 状态：**在一台机器上实测成功**。不是通用保证；请先读“限制”和“风险”。
>
> 实测环境：Ubuntu 22.04.5 / kernel 6.8.0-149 / i7-4790 / B85（根端口
> `0000:00:01.0`，`8086:0c01`）/ 16GB / P104-100 8GB / VBIOS
> `86.04.7A.00.47` / SubSystem `0x0000` / RainCandy Linux 580.142。
>
> 结果：`5.0 GT/s PCIe`、`Link Width 16`、`OpenGL 4.6`、`Vulkan 1.4.312`。
> P10xGen2 日志：`VERDICT: width=x16 speed=Gen2 full`。

---

## 1. 这是什么 / 不是什么

**是：**

- 用 **P10xGen2 V3.19 EFI** 做 UEFI 开机解锁：
  - 先 SBR、打开 Haswell PEG 通道组、GASKET/aux、Link Disable、COMMIT；
  - 然后 chainload `\EFI\Microsoft\Boot\bootmgfw.efi`；
- 在 Linux-only 机器上，把 `bootmgfw.efi` 替换成 Ubuntu GRUB 的副本，
  所以开机流程是：**P10xGen2 → GRUB → Ubuntu**；
- 提供安装/卸载脚本、备份/恢复、检查脚本；
- 记录我实测的 Linux 驱动（RainCandy 580.142 补丁版）和 Vulkan ICD 修复。

**不是：**

- 不是纯 Linux 运行时解锁。A 路线（Linux 下自己写 SBR/PEG/GASKET/COMMIT）
  在这台机器上不稳定；本仓库不包含 A 脚本，也不建议把 A 和 B 混用。
- 不刷 VBIOS、不动熔丝，也不改显卡硬件。
- 不包含 Windows 的 `PSeriesUnlock.exe`，也不包含 NVIDIA 的 `.run` 安装包
  （580.142 的 Linux 包约 380MB；请按 driver README 从 NVIDIA 下载）。
- 不承诺所有 B85/P104 批次都能成功；P10xGen2 和主板/BIOS 强相关。

---

## 2. 工作原理

```
固件
  └─ Bootxxxx  P10xGen2 x16  (\EFI\P10x\P10xGen2.efi)
       └─ 解锁 P104：Gen1 x4 → Gen2 x16
            └─ chainload \EFI\Microsoft\Boot\bootmgfw.efi
                 └─ 这是 Ubuntu grubx64.efi 的副本
                      └─ grub.cfg 里的 search.fs_uuid + configfile
                           └─ /boot/grub/grub.cfg → Ubuntu
```

- P10xGen2 只认 `\EFI\Microsoft\Boot\bootmgfw.efi` 这个路径，所以 B 需要在
  Linux-only 机器上“借”这个路径放 GRUB。
- 解锁后，Linux 的 nvidia 驱动在这个测试里没有把宽度打回 x4；
  **RainCandy 580.142** 加载后仍保持 `5.0 GT/s x16`。
- P10xGen2 每次开机都会重新执行（寄存器是易失的），所以 x16 能持久。

ESP 里最终会有：

```text
\EFI\P10x\P10xGen2.efi
\EFI\Microsoft\Boot\bootmgfw.efi   # Ubuntu grubx64.efi 的副本
\EFI\Microsoft\Boot\grub.cfg      # Ubuntu /EFI/ubuntu/grub.cfg 的副本
```

---

## 3. 快速开始

### 3.1 先准备驱动（可选，但这是实测过的组合）

B 只负责开机解锁；要真正用 GPU 还需要 Linux nvidia 驱动。我实测的是
**RainCandy Linux 580.142 补丁版**；步骤在
[`driver/README.md`](driver/README.md)。

如果系统已有能正常工作的 nvidia 驱动，可以先跳过驱动，直接装 B；
但请用 `check.sh` 确认驱动加载后 `Link Width` 仍是 16。其他驱动版本
可能会把宽度重置回 x4。

### 3.2 安装 B 启动链

要求：UEFI、Secure Boot 关闭、ESP 在 `/boot/efi`、Ubuntu 的
`/EFI/ubuntu/grubx64.efi` 和 `grub.cfg` 存在、P104 已插上。

```bash
git clone https://github.com/WLE-SAP/p104-100-linux-x16.git p104-100-linux-x16
cd p104-100-linux-x16
chmod +x install-boot.sh uninstall-boot.sh check.sh p104-run.sh
sudo install -m755 p104-run.sh /usr/local/bin/p104-run

sudo ./install-boot.sh --dry-run
sudo ./install-boot.sh
sudo reboot
```

脚本会：

- 备份 ESP / BootOrder 到 `/var/lib/p104-x16/`；
- 复制 P10xGen2 到 `\EFI\P10x\P10xGen2.efi`；
- 复制 GRUB 到 `\EFI\Microsoft\Boot\bootmgfw.efi`，并放 `grub.cfg`；
- 新增 Boot#### `P10xGen2 x16`，放到 BootOrder 最前，Ubuntu 保留在后面；
- 不修改驱动，不下载任何东西。

> 如果检测到已有 Windows Boot Manager（`bootmgfw.efi` 不是 Ubuntu GRUB），
> 默认拒绝。确认要让 B 接管再用 `--force`；卸载时会从备份恢复。
> **Linux + Windows 双系统的机器不要把 B 设为长期默认启动项**，除非你清楚
> 它会替换 Windows Boot Manager 的 chainload 路径。

### 3.3 验证

```bash
./check.sh
```

或手动：

```bash
nvidia-smi -L
nvidia-smi --query-gpu=pcie.link.gen.current,pcie.link.width.current --format=csv,noheader
cat /sys/bus/pci/devices/0000:01:00.0/current_link_speed
cat /sys/bus/pci/devices/0000:01:00.0/current_link_width
```

期望：

```text
NVIDIA-SMI 580.142
NVIDIA P104-100
2, 16
5.0 GT/s PCIe
16
```

P10xGen2 的运行日志在 ESP：

```bash
sudo cat /boot/efi/EFI/P10x/last.log
```

成功时末尾应类似：

```text
RESULT: Gen2 x16 achieved
VERDICT: width=x16 speed=Gen2 full
```

完整样例：[`examples/P10xGen2-last.log`](examples/P10xGen2-last.log)。

### 3.4 卸载 B

```bash
sudo ./uninstall-boot.sh
```

它会删除 P10xGen2 启动项和 `\EFI\P10x\`，并恢复安装前的 Microsoft/BootOrder
备份。`P10xGen2` 运行时可能额外创建名为 `Windows Boot Manager` 的启动项，
脚本不自动删除它（它可能是真实 Windows 项）；需要时自己用 `efibootmgr` 检查。

---

## 4. 游戏 / 剪辑的实际定位

**能用，但这是一张 2017 年的 8GB 矿卡 + 2014 年的 i7-4790：**

- P104-100：1920 CUDA、8GB 显存，约 GTX 1070 级别
- 无视频输出：显示器接 iGPU；P104 只做渲染
- 目标：**1080p / 中低画质**玩现代 3A，老游戏可高画质
- i7-4790（4C/8T）+ 16GB 内存会成为现代 AAA 的 CPU 瓶颈
- Steam/Proton/DXVK：Vulkan 已可用；启动项用：

```bash
p104-run %command%
```

  或（装了 Gamemode/MangoHud 时）：

```bash
p104-run gamemoderun mangohud %command%
```

- OpenGL 4.6 和 Vulkan 1.4.312 都能枚举到 `NVIDIA P104-100`。
- 修改版驱动 + 未签名内核模块；部分网游反作弊可能拦截。

**剪视频：**

- P104 **没有 NVENC/NVDEC**（`nvidia-smi -q` 的 Encoder/Decoder 是 `N/A`）；
  ffmpeg 虽然编进了 `h264_nvenc`/`hevc_nvenc`，但 P104 用不了。
- 核显 HD4600 的 VAAPI 只有 H.264/MPEG2，没有 HEVC/VP9 硬解。
- 8GB 显存 + CUDA 可以加速部分 CUDA/OpenCL 特效；1080p H.264 剪辑可用。
- 4K/HEVC 主要靠 CPU 软解软编，会明显慢；16GB 内存建议用代理剪辑。

**PCIe：**

- P104 最高 Gen2；B 解锁到 Gen2 x16，理论单向约 8GB/s
- 实测 H2D/D2H 需要 `nvbandwidth` 或 CUDA Toolkit；本仓库不内置 benchmark
- 链路检查：

```bash
nvidia-smi --query-gpu=pcie.link.gen.current,pcie.link.width.current --format=csv,noheader
```

  `2, 16` = Gen2 x16。

---

## 5. 风险与限制

- **第三方 EFI**：`efi/P10xGen2-V3.19.efi` 是 bugwr 的 P10xGen2，本仓库未找到
  它的明确许可证，属于按原样分发；如你是权利人并要求移除，请提 issue。
  P10xGen2 不开源；请只用于自己的硬件。
- **修改启动**：B 会替换 `\EFI\Microsoft\Boot\bootmgfw.efi`；默认脚本会对
  非 Ubuntu GRUB 的项拒绝，`--force` 才备份后接管。
- **没有物理验证无卡启动**：P10xGen2 的 no-GPU 分支反汇编显示仍会
  `starting Windows...` 并 chainload；BootOrder 里 Ubuntu 在后面。作者没有做
  实际拔卡测试；如需依赖这一点，请自行测试。失败时进固件启动菜单选 Ubuntu。
- **Secure Boot** 必须关闭；P10xGen2 和补丁驱动均未签名。
- **A 路线不包含**：Linux 下 SBR 在这台驱动上会出现掉总线/D3cold；不要用
  A 脚本和 B 混用。
- **驱动**：运行 580.142 的 runfile 会替换 Ubuntu 的驱动包；请按
  `driver/README.md` 做好备份/回滚。内核升级后可能需要重新编译模块。
- **Vulkan ICD**：安装器失败退出时可能没有安装，按 driver README 复制
  `nvidia_icd.json`；否则 `vulkaninfo` 只看到 iGPU。
- **单一验证环境**：不能保证其他 B85/P104/VBIOS 组合；P10xGen2 也会检查
  PEG 通道组签名。

---

## 6. 故障排查

**启动后不进桌面 / 黑屏**

- 开机进固件启动菜单（F12/ESC 等），选 `ubuntu` 或 BootOrder 里的其他项。
- 如果能进 Ubuntu，运行 `sudo ./uninstall-boot.sh`，回到原启动链。
- P10xGen2 如果卡住，重新插卡/断电 30 秒；不要把卡留在掉总线状态。

**x16 没生效**

- 看 `/boot/efi/EFI/P10x/last.log`，搜索 `RESULT:`、`VERDICT:`、`[HINT]`。
- 确认 UEFI 是 P10xGen2 启动项，不是直接 Ubuntu。
- 确认卡插在 CPU PEG x16 槽（`0000:00:01.0`），不是 PCH 槽。
- 确认 VBIOS 是本仓库测试过的 `.47`（或社区常说的 `.19`）；其他版本可能
  不被 P10xGen2/AutoPEG 支持。
- 先确认 Secure Boot 关闭。

**Vulkan 找不到 P104**

```bash
ls /usr/share/vulkan/icd.d/nvidia_icd.json
sudo install -Dm644 driver/nvidia_icd.json /usr/share/vulkan/icd.d/nvidia_icd.json
```

**`nvidia-smi` 找不到驱动**

- 检查 `lsmod | grep nvidia`、`dmesg | tail`；
- RainCandy 安装失败的最终 `nvidia-drm` 错误通常只是 prime-select 的
  `alias nvidia off` 或 nouveau 抢占；按 driver README 处理；
- 回滚：`sudo bash driver/rollback-to-ubuntu.sh`。

---

## 7. 文件

```text
.
├── install-boot.sh            # 安装 B：P10xGen2 + GRUB chainload + BootOrder
├── uninstall-boot.sh          # 卸载 B，恢复 ESP/BootOrder
├── check.sh                   # 检查 x16/驱动/OpenGL/Vulkan/编解码
├── p104-run.sh                # PRIME Render Offload 包装器（Steam 启动项用）
├── efi/
│   └── P10xGen2-V3.19.efi     # 第三方 EFI（bugwr），按原样分发
├── driver/
│   ├── README.md              # RainCandy 580.142 安装/回滚/Vulkan 修复
│   ├── apply-p1xx-patch.sh    # 官方 580.142 的 P1xx 阻止列表补丁
│   ├── nvidia_icd.json        # 580.142 Vulkan ICD
│   └── rollback-to-ubuntu.sh  # 回到 Ubuntu 官方驱动
├── examples/
│   └── P10xGen2-last.log      # 本机成功解锁日志
├── LICENSE                    # 本仓库脚本 MIT
├── CREDITS.md
└── THIRD_PARTY_NOTICES.md
```

成功路径 **不包含** Linux A 脚本、`PSeriesUnlock.exe`、NVIDIA `.run` 安装包。
NVIDIA 580.142 请按 driver README 从 NVIDIA 官方下载。

---

## 8. 许可与第三方

- 本仓库自己写的脚本/文档：MIT，见 [LICENSE](LICENSE)。
- `efi/P10xGen2-V3.19.efi`：bugwr 的 P10xGen2 V3.19；本仓库没有找到明确许可证。
- `driver/nvidia_icd.json`：从 NVIDIA 580.142 驱动复制，属于 NVIDIA 的配置，
  不在 MIT 范围内。
- P1xx 补丁思路/设备 ID 阻止列表来自
  [RainCandyTech/NVIDIA-patcher](https://github.com/RainCandyTech/NVIDIA-patcher)
  和 dartraiden 的 NVIDIA-patcher；`apply-p1xx-patch.sh` 是本仓库自己实现的
  解压 + 字节替换逻辑。
- 其他致谢见 [CREDITS.md](CREDITS.md) 和 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。

---

## 9. English summary

A Linux-only boot chain to unlock an NVIDIA P104-100 from PCIe Gen1 x4 to
**Gen2 x16**. It installs `P10xGen2-V3.19.efi` to the ESP, puts Ubuntu GRUB
under `\EFI\Microsoft\Boot\bootmgfw.efi` (the only path P10xGen2 chainloads),
and adds a `P10xGen2 x16` UEFI boot entry. The ESP and BootOrder are backed up
to `/var/lib/p104-x16`; `uninstall-boot.sh` restores them.

Tested with Ubuntu 22.04, kernel 6.8, B85 / i7-4790 / P104-100 8GB (VBIOS
86.04.7A.00.47, SubSystem 0), RainCandy Linux 580.142. Result: 5.0 GT/s x16,
OpenGL 4.6, Vulkan 1.4.312. The P104 has no display outputs and no
NVENC/NVDEC; use the iGPU for display and 1080p H.264 hardware encode/decode,
and expect 1080p-class gaming performance.

No Windows support. No pure-Linux SBR unlock path is included. Third-party
EFI binary has no explicit license; see `THIRD_PARTY_NOTICES.md`.
