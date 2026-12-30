#!/usr/bin/env bash
# Build script for IRonarc vendor_dlkm modules & image (Xiaomi SM4450 / parrot)
# Maintained by IRONHIDE | Kernel base credit: Venkat3620
set -euo pipefail

MODULES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KERNEL_DIR="${KERNEL_DIR:-$(cd "${MODULES_DIR}/.." && pwd)/kernel}"
OUT_DIR="${OUT_DIR:-${MODULES_DIR}/out}"
KERNEL_OUT="${KERNEL_OUT:-${OUT_DIR}/kernel-out}"
STAGE_DIR="${STAGE_DIR:-${OUT_DIR}/staging/vendor_dlkm}"
DIST_DIR="${DIST_DIR:-${OUT_DIR}/dist}"
LOG_DIR="${LOG_DIR:-${OUT_DIR}/logs}"
JOBS="${JOBS:-$(nproc --all)}"

FS_TYPE="${FS_TYPE:-erofs}"                         # erofs | ext4
MODULES_SET="${MODULES_SET:-all}"                   # all | qcom | xiaomi
STRICT="${STRICT:-0}"                               # 1 = abort on first module failure
STRIP_MODULES="${STRIP_MODULES:-1}"                 # 1 = llvm-strip --strip-debug
INCLUDE_INTREE_MODULES="${INCLUDE_INTREE_MODULES:-1}"
SKIP_KERNEL_BUILD="${SKIP_KERNEL_BUILD:-0}"         # 1 = reuse existing KERNEL_OUT
CLANG_DIR="${CLANG_DIR:-}"

export ARCH=arm64
export SUBARCH=arm64
export KBUILD_BUILD_USER="${KBUILD_BUILD_USER:-IRONHIDE}"
export KBUILD_BUILD_HOST="${KBUILD_BUILD_HOST:-IRonarc}"
export LOCALVERSION="${LOCALVERSION-}"

if [[ -n "${CLANG_DIR}" ]]; then
    if [[ ! -d "${CLANG_DIR}/bin" ]]; then
        echo "ERROR: CLANG_DIR=${CLANG_DIR} does not contain a bin/ directory" >&2
        exit 1
    fi
    export PATH="${CLANG_DIR}/bin:${PATH}"
elif [[ -d "${MODULES_DIR}/toolchain/clang-r510928/bin" ]]; then
    export PATH="${MODULES_DIR}/toolchain/clang-r510928/bin:${PATH}"
fi

if ! command -v clang >/dev/null 2>&1; then
    echo "ERROR: clang not found. Install AOSP clang-r510928 or set CLANG_DIR." >&2
    exit 1
fi

if [[ ! -d "${KERNEL_DIR}" || ! -f "${KERNEL_DIR}/Makefile" ]]; then
    echo "ERROR: KERNEL_DIR='${KERNEL_DIR}' does not look like a valid kernel tree." >&2
    exit 1
fi

mkdir -p "${OUT_DIR}" "${KERNEL_OUT}" "${DIST_DIR}" "${LOG_DIR}"
rm -rf "${STAGE_DIR}"
mkdir -p "${STAGE_DIR}/lib/modules" "${STAGE_DIR}/etc"

# Qualcomm/Xiaomi Makefiles do $(KERNEL_SRC)/$(M), so M must be relative to KERNEL_DIR.
M_BASE_REL="$(realpath --relative-to="${KERNEL_DIR}" "${MODULES_DIR}")"
if [[ "${M_BASE_REL}" == /* ]]; then
    echo "ERROR: Could not compute relative path from KERNEL_DIR to MODULES_DIR." >&2
    exit 1
fi

KVERSION="$(awk -F'= *' '/^VERSION *=/ {print $2; exit}' "${KERNEL_DIR}/Makefile")"
KPATCHLEVEL="$(awk -F'= *' '/^PATCHLEVEL *=/ {print $2; exit}' "${KERNEL_DIR}/Makefile")"
KSUBLEVEL="$(awk -F'= *' '/^SUBLEVEL *=/ {print $2; exit}' "${KERNEL_DIR}/Makefile")"
FULL_VER="${KVERSION}.${KPATCHLEVEL}.${KSUBLEVEL}"
BUILD_DATE="$(date -u +%Y%m%d-%H%M)"

cat <<'BANNER'
============================================================
 ___ ____
|_ _|  _ \ ___  _ __   __ _ _ __ ___
 | || |_) / _ \| '_ \ / _` | '__/ __|
 | ||  _ < (_) | | | | (_| | | | (__
|___|_| \_\___/|_| |_|\__,_|_|  \___|
          vendor_dlkm Modules Builder
============================================================
BANNER
echo "  Kernel      : IRonarc (${FULL_VER})"
echo "  Builder     : ${KBUILD_BUILD_USER}@${KBUILD_BUILD_HOST}"
echo "  Base Credit : Venkat3620"
echo "  Kernel dir  : ${KERNEL_DIR}"
echo "  Modules dir : ${MODULES_DIR} (rel: ${M_BASE_REL})"
echo "  Modules set : ${MODULES_SET}"
echo "  FS type     : ${FS_TYPE}"
echo "  Clang       : $(clang --version | head -n 1)"
echo "============================================================"

MAKE_COMMON=(
    -j"${JOBS}"
    O="${KERNEL_OUT}"
    ARCH=arm64
    LLVM=1
    LLVM_IAS=1
    DEPMOD=depmod
    KBUILD_BUILD_USER="${KBUILD_BUILD_USER}"
    KBUILD_BUILD_HOST="${KBUILD_BUILD_HOST}"
    LOCALVERSION="${LOCALVERSION}"
)

# 1. Build kernel base (gki_defconfig + vendor/parrot_perf.config) for Module.symvers & headers
if [[ "${SKIP_KERNEL_BUILD}" != "1" ]]; then
    echo "[vendor_dlkm] Configuring IRonarc parrot-perf (gki_defconfig + vendor/parrot_perf.config)..."
    KCONFIG_CONFIG="${KERNEL_OUT}/.config" "${KERNEL_DIR}/scripts/kconfig/merge_config.sh" \
        -m -r -y \
        "${KERNEL_DIR}/arch/arm64/configs/gki_defconfig" \
        "${KERNEL_DIR}/arch/arm64/configs/vendor/parrot_perf.config"
    make -C "${KERNEL_DIR}" "${MAKE_COMMON[@]}" olddefconfig

    echo "[vendor_dlkm] Building kernel base (Image + in-tree modules)..."
    make -C "${KERNEL_DIR}" "${MAKE_COMMON[@]}" Image modules
fi

if [[ ! -f "${KERNEL_OUT}/include/config/kernel.release" ]]; then
    echo "ERROR: ${KERNEL_OUT}/include/config/kernel.release not found. Run without SKIP_KERNEL_BUILD=1." >&2
    exit 1
fi
KERNEL_RELEASE="$(cat "${KERNEL_OUT}/include/config/kernel.release")"
echo "[vendor_dlkm] Kernel release: ${KERNEL_RELEASE}"

# 2. Optionally install in-tree modules first
if [[ "${INCLUDE_INTREE_MODULES}" == "1" ]]; then
    echo "[vendor_dlkm] Staging in-tree modules..."
    INTREE_TMP="${OUT_DIR}/intree_mod_install"
    rm -rf "${INTREE_TMP}"
    mkdir -p "${INTREE_TMP}"
    make -C "${KERNEL_DIR}" "${MAKE_COMMON[@]}" INSTALL_MOD_PATH="${INTREE_TMP}" modules_install
    while IFS= read -r -d '' ko; do
        cp -f "${ko}" "${STAGE_DIR}/lib/modules/$(basename "${ko}")"
    done < <(find "${INTREE_TMP}/lib/modules/${KERNEL_RELEASE}" -type f -name '*.ko' -print0)
    INTREE_COUNT="$(find "${STAGE_DIR}/lib/modules" -maxdepth 1 -name '*.ko' | wc -l)"
    echo "[vendor_dlkm] Staged ${INTREE_COUNT} in-tree module(s)."
fi

# 3. Build out-of-tree modules in dependency order
# Do NOT seed with ${KERNEL_OUT}/Module.symvers: Kbuild reads that automatically,
# and duplicating it causes modpost "exported twice" errors on every module.
COMBINED_SYMVERS="${OUT_DIR}/combined_Module.symvers"
: > "${COMBINED_SYMVERS}"
WLAN_PROFILE="${WLAN_PROFILE:-adrastea}"
RMNET_CORE_DIR="${MODULES_DIR}/qcom/opensource/datarmnet/core"

declare -a QCOM_MODULES=(
    "qcom/opensource/securemsm-kernel|SSG_MODULE_ROOT=ABS CONFIG_DISABLE_TEST_MODULES=y"
    "qcom/opensource/mmrm-driver|MMRM_ROOT=ABS"
    "qcom/opensource/synx-kernel|SYNX_ROOT=ABS"
    "qcom/opensource/spu-kernel|SPU_ROOT=ABS CONFIG_QCOM_SPSS=m"
    "qcom/opensource/dsp-kernel|DSP_ROOT=ABS"
    "qcom/opensource/mm-drivers/hw_fence|MSM_HW_FENCE_ROOT=PARENT_SLASH"
    "qcom/opensource/mm-drivers/sync_fence|SYNC_FENCE_ROOT=PARENT_SLASH"
    "qcom/opensource/mm-drivers/msm_ext_display|MSM_EXT_DISPLAY_ROOT=PARENT_SLASH"
    "qcom/opensource/graphics-kernel|KGSL_PATH=ABS"
    "qcom/opensource/video-driver|VIDEO_ROOT=ABS"
    "qcom/opensource/display-drivers|DISPLAY_ROOT=ABS CONFIG_ARCH_PARROT=y CONFIG_DRM_MSM=m"
    "qcom/opensource/camera-kernel|CAMERA_KERNEL_ROOT=ABS KERNEL_ROOT=${KERNEL_DIR} MODNAME=camera"
    "qcom/opensource/audio-kernel|AUDIO_ROOT=ABS MODNAME=audio_dlkm"
    "qcom/opensource/wlan/platform|WLAN_PLATFORM_ROOT=ABS"
    "qcom/opensource/bt-kernel|BT_ROOT=ABS"
    "qcom/opensource/wlan/qcacld-3.0|WLAN_ROOT=ABS WLAN_PROFILE=${WLAN_PROFILE} WLAN_CFG_OVERRIDE=CONFIG_QCA_CLD_WLAN=m MODNAME=wlan"
    "qcom/opensource/datarmnet-ext/mem|RMNET_CORE_INC_DIR=${RMNET_CORE_DIR}"
    "qcom/opensource/dataipa|"
    "qcom/opensource/data-kernel/drivers/smem-mailbox|SMEM_MAILBOX_ROOT=ABS"
    "qcom/opensource/datarmnet/core|"
    "qcom/opensource/datarmnet-ext/aps|RMNET_CORE_INC_DIR=${RMNET_CORE_DIR}"
    "qcom/opensource/datarmnet-ext/offload|RMNET_CORE_INC_DIR=${RMNET_CORE_DIR}"
    "qcom/opensource/datarmnet-ext/perf|RMNET_CORE_INC_DIR=${RMNET_CORE_DIR}"
    "qcom/opensource/datarmnet-ext/perf_tether|RMNET_CORE_INC_DIR=${RMNET_CORE_DIR}"
    "qcom/opensource/datarmnet-ext/sch|RMNET_CORE_INC_DIR=${RMNET_CORE_DIR}"
    "qcom/opensource/datarmnet-ext/shs|RMNET_CORE_INC_DIR=${RMNET_CORE_DIR}"
    "qcom/opensource/datarmnet-ext/wlan|RMNET_CORE_INC_DIR=${RMNET_CORE_DIR} KCFLAGS=-Wno-misleading-indentation"
    "nxp/opensource/driver|NFC_ROOT=ABS"
)

declare -a XIAOMI_MODULES=(
    "xiaomi|MODNAME=xiaomi"
)

declare -a SELECTED_MODULES=()
case "${MODULES_SET}" in
    all)    SELECTED_MODULES=("${XIAOMI_MODULES[@]}" "${QCOM_MODULES[@]}") ;;
    qcom)   SELECTED_MODULES=("${QCOM_MODULES[@]}") ;;
    xiaomi) SELECTED_MODULES=("${XIAOMI_MODULES[@]}") ;;
    *)
        echo "ERROR: Invalid MODULES_SET='${MODULES_SET}'. Use all, qcom, or xiaomi." >&2
        exit 1
        ;;
esac

PASSED=()
FAILED=()
SKIPPED=()
OOT_KO_COUNT=0

for entry in "${SELECTED_MODULES[@]}"; do
    rel_sub="${entry%%|*}"
    extra_spec="${entry#*|}"
    abs_sub="${MODULES_DIR}/${rel_sub}"
    parent_abs="$(dirname "${abs_sub}")"
    m_rel="${M_BASE_REL}/${rel_sub}"
    safe_name="${rel_sub//\//_}"
    log_file="${LOG_DIR}/${safe_name}.log"

    if [[ ! -d "${abs_sub}" ]]; then
        SKIPPED+=("${rel_sub} (missing)")
        continue
    fi

    # Expand placeholder tokens for Qualcomm *_ROOT variables
    extra_opts=()
    if [[ -n "${extra_spec}" ]]; then
        for tok in ${extra_spec}; do
            tok="${tok//=PARENT_SLASH/=${parent_abs}/}"
            tok="${tok//=ABS/=${abs_sub}}"
            tok="${tok//=PARENT/=${parent_abs}}"
            extra_opts+=("${tok}")
        done
    fi

    # securemsm-kernel defaults TRACE_INCLUDE_PATH to ../../../../sm4450-modules/...
    if [[ "${rel_sub}" == "qcom/opensource/securemsm-kernel" ]]; then
        extra_opts+=("KCFLAGS=-DSMCINVOKE_TRACE_INCLUDE_PATH=../../${m_rel}/smcinvoke/compat")
    fi

    symvers_opts=()
    if [[ -s "${COMBINED_SYMVERS}" ]]; then
        symvers_opts+=("KBUILD_EXTRA_SYMBOLS=${COMBINED_SYMVERS}")
    fi

    echo "[vendor_dlkm] Building ${rel_sub}..."
    if make -C "${KERNEL_DIR}" "${MAKE_COMMON[@]}" \
        M="${m_rel}" \
        KERNEL_SRC="${KERNEL_DIR}" \
        "${symvers_opts[@]}" \
        "${extra_opts[@]}" \
        modules >"${log_file}" 2>&1; then

        # Collect generated .ko files from both source dir and out-of-tree build dir
        found_kos=0
        for search_dir in "${abs_sub}" "${KERNEL_OUT}/${m_rel}"; do
            [[ -d "${search_dir}" ]] || continue
            while IFS= read -r -d '' ko; do
                cp -f "${ko}" "${STAGE_DIR}/lib/modules/$(basename "${ko}")"
                found_kos=$((found_kos + 1))
            done < <(find "${search_dir}" -type f -name '*.ko' -print0)
        done

        for sym_file in "${abs_sub}/Module.symvers" "${KERNEL_OUT}/${m_rel}/Module.symvers"; do
            if [[ -s "${sym_file}" ]]; then
                cat "${sym_file}" >> "${COMBINED_SYMVERS}"
            fi
        done
        if [[ -s "${COMBINED_SYMVERS}" ]]; then
            sort -u "${COMBINED_SYMVERS}" -o "${COMBINED_SYMVERS}"
        fi

        OOT_KO_COUNT=$((OOT_KO_COUNT + found_kos))
        PASSED+=("${rel_sub} (${found_kos} .ko)")
        echo "  -> OK (${found_kos} .ko)"
    else
        FAILED+=("${rel_sub}")
        echo "  -> FAILED (see ${log_file})"
        tail -n 15 "${log_file}" | sed 's/^/     /'
        if [[ "${STRICT}" == "1" ]]; then
            echo "ERROR: STRICT=1 enabled; aborting on ${rel_sub} failure." >&2
            exit 1
        fi
    fi
done

TOTAL_KO="$(find "${STAGE_DIR}/lib/modules" -maxdepth 1 -name '*.ko' | wc -l)"
echo "[vendor_dlkm] Total staged modules: ${TOTAL_KO} (out-of-tree: ${OOT_KO_COUNT})"

# Write build summary before deciding exit status so logs/summaries are always available
SUMMARY_FILE="${DIST_DIR}/build-summary.txt"
{
    echo "IRonarc vendor_dlkm Build Summary"
    echo "================================="
    echo "Kernel release : ${KERNEL_RELEASE}"
    echo "Builder        : ${KBUILD_BUILD_USER}@${KBUILD_BUILD_HOST}"
    echo "Base credit    : Venkat3620"
    echo "Modules set    : ${MODULES_SET}"
    echo "FS type        : ${FS_TYPE}"
    echo "Total .ko      : ${TOTAL_KO} (out-of-tree: ${OOT_KO_COUNT})"
    echo "Passed (${#PASSED[@]}):"
    for p in "${PASSED[@]}"; do echo "  [OK]   ${p}"; done
    if [[ ${#FAILED[@]} -gt 0 ]]; then
        echo "Failed (${#FAILED[@]}):"
        for f in "${FAILED[@]}"; do echo "  [FAIL] ${f}"; done
    fi
    if [[ ${#SKIPPED[@]} -gt 0 ]]; then
        echo "Skipped (${#SKIPPED[@]}):"
        for s in "${SKIPPED[@]}"; do echo "  [SKIP] ${s}"; done
    fi
} | tee "${SUMMARY_FILE}"

if [[ "${TOTAL_KO}" -eq 0 ]]; then
    echo "ERROR: Zero kernel modules were built; cannot create vendor_dlkm image." >&2
    exit 1
fi

# 4. Strip debug symbols if enabled
if [[ "${STRIP_MODULES}" == "1" ]]; then
    if command -v llvm-strip >/dev/null 2>&1; then
        echo "[vendor_dlkm] Stripping debug symbols with llvm-strip..."
        find "${STAGE_DIR}/lib/modules" -maxdepth 1 -name '*.ko' -print0 \
            | xargs -0 -r llvm-strip --strip-debug
    else
        echo "[vendor_dlkm] WARNING: llvm-strip not found; skipping strip."
    fi
fi

# 5. Generate depmod metadata, modules.load, modules.blocklist, and etc/build.prop
if command -v depmod >/dev/null 2>&1; then
    echo "[vendor_dlkm] Generating depmod metadata..."
    DEPMOD_ROOT="${OUT_DIR}/depmod_root"
    rm -rf "${DEPMOD_ROOT}"
    mkdir -p "${DEPMOD_ROOT}/lib/modules/${KERNEL_RELEASE}"
    cp -f "${STAGE_DIR}"/lib/modules/*.ko "${DEPMOD_ROOT}/lib/modules/${KERNEL_RELEASE}/"
    depmod -b "${DEPMOD_ROOT}" "${KERNEL_RELEASE}"
    for meta in modules.dep modules.alias modules.softdep modules.devname; do
        if [[ -f "${DEPMOD_ROOT}/lib/modules/${KERNEL_RELEASE}/${meta}" ]]; then
            cp -f "${DEPMOD_ROOT}/lib/modules/${KERNEL_RELEASE}/${meta}" "${STAGE_DIR}/lib/modules/${meta}"
        fi
    done
    # Normalize modules.dep entries to Android's flat /vendor_dlkm/lib/modules/ layout
    if [[ -f "${STAGE_DIR}/lib/modules/modules.dep" ]]; then
        sed -E 's#(^|[[:space:]])([^[:space:]/]+\.ko)#\1/vendor_dlkm/lib/modules/\2#g' \
            "${STAGE_DIR}/lib/modules/modules.dep" > "${STAGE_DIR}/lib/modules/modules.dep.tmp"
        mv "${STAGE_DIR}/lib/modules/modules.dep.tmp" "${STAGE_DIR}/lib/modules/modules.dep"
    fi
fi

# modules.blocklist
BLOCKLIST_OUT="${STAGE_DIR}/lib/modules/modules.blocklist"
if [[ -f "${KERNEL_DIR}/modules.vendor_blocklist.msm.parrot" ]]; then
    cp -f "${KERNEL_DIR}/modules.vendor_blocklist.msm.parrot" "${BLOCKLIST_OUT}"
fi

# modules.load (prefer order from modules.list.msm.parrot, then remaining .ko files)
LOAD_OUT="${STAGE_DIR}/lib/modules/modules.load"
: > "${LOAD_OUT}"
if [[ -f "${KERNEL_DIR}/modules.list.msm.parrot" ]]; then
    while IFS= read -r mod; do
        mod="$(echo "${mod}" | tr -d '[:space:]')"
        [[ -z "${mod}" || "${mod}" == \#* ]] && continue
        mod_base="$(basename "${mod}")"
        if [[ -f "${STAGE_DIR}/lib/modules/${mod_base}" ]]; then
            echo "${mod_base}" >> "${LOAD_OUT}"
        fi
    done < "${KERNEL_DIR}/modules.list.msm.parrot"
fi
find "${STAGE_DIR}/lib/modules" -maxdepth 1 -name '*.ko' -printf '%f\n' | sort | while IFS= read -r ko; do
    if ! grep -qxF "${ko}" "${LOAD_OUT}"; then
        echo "${ko}" >> "${LOAD_OUT}"
    fi
done

cat > "${STAGE_DIR}/etc/build.prop" <<EOF
ro.vendor_dlkm.build.date=$(date -u)
ro.vendor_dlkm.build.date.utc=$(date -u +%s)
ro.vendor_dlkm.build.id=IRonarc-${FULL_VER}
ro.vendor_dlkm.build.version.release=${FULL_VER}
ro.vendor_dlkm.build.user=${KBUILD_BUILD_USER}
ro.vendor_dlkm.build.host=${KBUILD_BUILD_HOST}
ro.product.vendor_dlkm.brand=Xiaomi
ro.product.vendor_dlkm.name=IRonarc
ro.product.vendor_dlkm.manufacturer=IRONHIDE
EOF

# 6. Package tarball & vendor_dlkm.img
TAR_NAME="IRonarc-vendor_dlkm-modules-${FULL_VER}-${BUILD_DATE}.tar.gz"
tar -C "${STAGE_DIR}" -czf "${DIST_DIR}/${TAR_NAME}" .

IMG_PATH="${DIST_DIR}/vendor_dlkm.img"
rm -f "${IMG_PATH}"

case "${FS_TYPE}" in
    erofs)
        if ! command -v mkfs.erofs >/dev/null 2>&1; then
            echo "ERROR: mkfs.erofs not found. Install erofs-utils or set FS_TYPE=ext4." >&2
            exit 1
        fi
        echo "[vendor_dlkm] Creating EROFS image: ${IMG_PATH}"
        if mkfs.erofs --help 2>&1 | grep -q -- '--mount-point'; then
            mkfs.erofs -zlz4hc,9 --mount-point=/vendor_dlkm "${IMG_PATH}" "${STAGE_DIR}"
        else
            mkfs.erofs -zlz4hc,9 "${IMG_PATH}" "${STAGE_DIR}"
        fi
        ;;
    ext4)
        if ! command -v mkfs.ext4 >/dev/null 2>&1; then
            echo "ERROR: mkfs.ext4 not found. Install e2fsprogs or set FS_TYPE=erofs." >&2
            exit 1
        fi
        echo "[vendor_dlkm] Creating ext4 image: ${IMG_PATH}"
        STAGE_MB="$(du -sm "${STAGE_DIR}" | awk '{print $1}')"
        IMG_MB=$((STAGE_MB + 32))
        truncate -s "${IMG_MB}M" "${IMG_PATH}"
        mkfs.ext4 -q -F -L vendor_dlkm -d "${STAGE_DIR}" "${IMG_PATH}"
        ;;
    *)
        echo "ERROR: Unsupported FS_TYPE='${FS_TYPE}'. Use 'erofs' or 'ext4'." >&2
        exit 1
        ;;
esac

echo "============================================================"
echo "  vendor_dlkm build complete!"
echo "  Release : ${KERNEL_RELEASE}"
echo "  Image   : ${IMG_PATH}"
echo "  Tarball : ${DIST_DIR}/${TAR_NAME}"
echo "  Summary : ${SUMMARY_FILE}"
echo "============================================================"
ls -lh "${DIST_DIR}"
