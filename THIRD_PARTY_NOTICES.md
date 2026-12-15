# Third-party notices

This repository's MIT license applies only to code and documentation written
by the repository contributors. The following files are third-party or
vendor-derived and are not relicensed by MIT:

## `efi/P10xGen2-V3.19.efi`

- Author: bugwr, P10xGen2 V3.19 (2026-12-07)
- SHA-256: `619f22a7946ea6ab4debf361198f0a177afa42d190b01155fb248c1e022e95c7`
- Source: P10xGen2 EFI from the Pascal 控制台 package
- No explicit license was found at the time of packaging. It is included
  **unmodified, as-is**, for personal/hobby use with the author's own P104.
  If you are the rights holder and want it removed, open an issue and it will
  be removed from the repository.

## `driver/nvidia_icd.json`

- From the NVIDIA 580.142 Linux driver package (Vulkan ICD configuration).
- NVIDIA driver files are proprietary; this small configuration file is
  included only to work around installers that fail before installing it.
- Get the complete driver from NVIDIA's official download site.

## `examples/P10xGen2-last.log`

- Runtime log generated on the test machine by P10xGen2.
- Contains hardware/PCI topology information (BDF, root port, VBIOS/GPU
  identification), no personal account credentials.

## Driver patch

- `driver/apply-p1xx-patch.sh` is this repository's own implementation of the
  P1xx blocklist removal described by RainCandyTech/dartraiden NVIDIA-patcher.
- The NVIDIA 580.142 `.run` installer is **not** included; download it from
  NVIDIA and follow `driver/README.md`.

## No Windows tools

PSeriesUnlock.exe, P2UNLOCK, Windows RainCandy builds, and Microsoft Windows
Boot Manager are not included or required.
