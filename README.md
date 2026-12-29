<p align="center">
  <img src="assets/ironarc-modules-banner.svg" alt="IRonarc Modules by IRONHIDE" width="100%" />
</p>

# IRonarc Modules

Companion out-of-tree vendor kernel modules repository for **IRonarc Kernel** (`Linux 6.6.166-IRonarc-4k`) by **IRONHIDE**, targeting **Xiaomi SM4450** (`parrot` / `ravelin` family).

- **Maintainer:** `IRONHIDE`
- **Kernel Base Credit:** **Venkat3620**
- **Companion Kernel:** `IRonarc` (based on `TopexGuy/android_kernel_xiaomi_sm4450`, branch `17`, `android15-6.6`)
- **Upstream Base:** [`xiaomi-ravelin/android_kernel_xiaomi_sm4450-modules`](https://github.com/xiaomi-ravelin/android_kernel_xiaomi_sm4450-modules) (branch `lineage-24.0`)
- **Build System:** Kleaf / Bazel (`BUILD.bazel`, `.bzl`) and Soong (`Android.bp`)

---

## Included Modules

- **`qcom/opensource/` (17 modules):**
  - `audio-kernel`, `bt-kernel`, `camera-kernel`, `data-kernel`, `dataipa`, `datarmnet`, `datarmnet-ext`, `display-drivers`, `dsp-kernel`, `graphics-kernel`, `mm-drivers`, `mmrm-driver`, `securemsm-kernel`, `spu-kernel`, `synx-kernel`, `video-driver`, `wlan`
- **`nxp/opensource/driver`:** NXP driver module
- **`xiaomi/`:**
  - Fingerprint drivers (`fpc`, `goodix`, `silead`, `xiaomi_fp`, `xiaomi_spi_tee`)
  - Misc drivers (`hardware_info`, `ktd3136_bl`, `ocp2131_bias`, panel/touch/headset/USB notifiers)

---

## Notes

- No source-level rebranding was needed in the driver code; `Android.bp` (`kernel/xiaomi/sm4450` Soong namespace) and Kleaf/Makefile checks are kept intact for full build compatibility.
- If you are only flashing the GKI `Image` via AnyKernel3, your ROM's existing `vendor_dlkm` modules are used and you don't need to rebuild this repo.
- Use this repo when performing a full ROM or mixed Kleaf kernel build with **IRonarc**.

---

## Credits

- **Venkat3620** — Kernel base credit
- [`xiaomi-ravelin/android_kernel_xiaomi_sm4450-modules`](https://github.com/xiaomi-ravelin/android_kernel_xiaomi_sm4450-modules) — Out-of-tree modules base
- **IRONHIDE** — IRonarc maintainer
