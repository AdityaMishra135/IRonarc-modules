<p align="center">
  <img src="assets/ironarc-modules-banner.svg" alt="IRonarc Modules by IRONHIDE" width="100%" />
</p>

# IRonarc Modules

Companion out-of-tree vendor kernel modules repository for **IRonarc Kernel** (`Linux 6.6.166-IRonarc-4k`) by **IRONHIDE**, targeting **Xiaomi SM4450** (`parrot` / `ravelin` family).

- **Maintainer:** `IRONHIDE`
- **Kernel Base Credit:** **Venkat3620**
- **Companion Kernel:** [`AdityaMishra135/IRonarc`](https://github.com/AdityaMishra135/IRonarc) (branch `main`, based on `TopexGuy/android_kernel_xiaomi_sm4450`)
- **Upstream Base:** [`xiaomi-ravelin/android_kernel_xiaomi_sm4450-modules`](https://github.com/xiaomi-ravelin/android_kernel_xiaomi_sm4450-modules) (branch `lineage-24.0`)
- **Build System:** Kleaf / Bazel (`BUILD.bazel`, `.bzl`), Soong (`Android.bp`), and Kbuild (`build_vendor_dlkm.sh`)

---

## Included Modules

- **`qcom/opensource/` (17 groups):**
  - `audio-kernel`, `bt-kernel`, `camera-kernel`, `data-kernel`, `dataipa`, `datarmnet`, `datarmnet-ext`, `display-drivers`, `dsp-kernel`, `graphics-kernel`, `mm-drivers`, `mmrm-driver`, `securemsm-kernel`, `spu-kernel`, `synx-kernel`, `video-driver`, `wlan`
- **`nxp/opensource/driver`:** NXP driver module
- **`xiaomi/`:**
  - `fingerprint/`: `fpc`, `goodix`, `silead`, `xiaomi_fp`, `xiaomi_spi_tee`
  - `misc/`: `hardware_info`, `ktd3136_bl`, `ocp2131_bias`, panel/touch/headset/USB notifiers
  - `nfc/`: `tms`
  - `power/`: `byp_charger`
  - `thermal/`: `mi_thermal_interface`
  - `touch/`: `FT8720`, `FT8725`, `NT36672C_SPI`, `NT36672C_SPI_N19`, `goodix_berlin`, `xiaomi_touch`

---

## Building `vendor_dlkm` (GitHub Actions)

Open **Actions → Build IRonarc vendor_dlkm → Run workflow** (`.github/workflows/build-vendor-dlkm.yml`).

### Workflow Inputs

| Input | Default | Description |
| :--- | :--- | :--- |
| `kernel_repo` | `AdityaMishra135/IRonarc` | Companion kernel repository (`owner/repo`) |
| `kernel_branch` | `main` | Companion kernel branch |
| `fs_type` | `erofs` | Filesystem format: `erofs` (`lz4hc,9`) or `ext4` |
| `modules_set` | `all` | `all`, `qcom`, or `xiaomi` |
| `include_intree_modules` | `true` | Include `parrot-perf` in-tree `.ko` modules |
| `strip_modules` | `true` | Strip debug symbols with `llvm-strip --strip-debug` |
| `strict` | `false` | Abort immediately on the first module error |

### Artifacts

- **`IRonarc-vendor_dlkm-<set>-<fs>`:**
  - `vendor_dlkm.img` — packaged `erofs` or `ext4` image with `lib/modules/*.ko`, `modules.dep`, `modules.alias`, `modules.softdep`, `modules.load`, `modules.blocklist`, and `etc/build.prop`
  - `IRonarc-vendor_dlkm-modules-6.6.166-<timestamp>.tar.gz` — staged directory tarball
  - `build-summary.txt` — pass/fail/skip breakdown per module
- **`IRonarc-vendor_dlkm-logs`:** per-module Kbuild logs for quick debugging

---

## Building `vendor_dlkm` Locally

Place `IRonarc` and `IRonarc-modules` side by side (e.g. `kernel/` and `modules/`):

```bash
# Default: build parrot-perf base + all modules + EROFS vendor_dlkm.img
KERNEL_DIR=/path/to/IRonarc ./build_vendor_dlkm.sh

# Build only Xiaomi modules into an ext4 vendor_dlkm.img
KERNEL_DIR=/path/to/IRonarc MODULES_SET=xiaomi FS_TYPE=ext4 ./build_vendor_dlkm.sh

# Strict mode (fail fast on first module error)
KERNEL_DIR=/path/to/IRonarc STRICT=1 ./build_vendor_dlkm.sh
```

> **Note:** On Ubuntu 24.04 / Debian, install `erofs-utils`, `e2fsprogs`, `kmod`, `dwarves`, `libssl-dev`, `libelf-dev`, `bc`, `bison`, `flex`, `device-tree-compiler`, `lz4`, `zip`, `cpio`, and AOSP Clang `r510928`. Some Qualcomm out-of-tree modules may require extra vendor header flags; inspect `out/logs/*.log` and `out/dist/build-summary.txt` after the first run.

---

## Credits

- **Venkat3620** — Kernel base credit
- [`xiaomi-ravelin/android_kernel_xiaomi_sm4450-modules`](https://github.com/xiaomi-ravelin/android_kernel_xiaomi_sm4450-modules) — Out-of-tree modules base
- **IRONHIDE** — IRonarc maintainer
