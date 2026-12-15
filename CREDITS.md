# Credits

- **bugwr** — P10xGen2 V3.19 (P102 / P104 / P106), the UEFI unlocker at the
  heart of this repository. It is distributed here unmodified; see
  `THIRD_PARTY_NOTICES.md`.
- **RainCandyTech / dartraiden** — NVIDIA-patcher and the P1xx blocklist patch
  approach for the Linux 580.142 driver. The device ID patch is reimplemented
  in `driver/apply-p1xx-patch.sh`; no RainCandy script or NVIDIA `.run` is
  redistributed here.
- **Qi / Pascal 控制台 contributors** — the P10xGen2 EFI used here was
  originally extracted from the Pascal 控制台 package; thanks for making the
  tooling available to P104 users.
- **NVIDIA, Ubuntu, GRUB and the P104-100 community** — driver, bootloader and
  the many register-level x16 investigations that made this path possible.
