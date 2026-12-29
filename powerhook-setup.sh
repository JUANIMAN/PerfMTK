#!/system/bin/sh
# Shared setup helper for PerfMTK PowerHAL LD_PRELOAD hook overlay.
# Safe to run idempotently at post-fs-data boot or during live deployment.
MODDIR=${0%/*}

TARGET_DIR="/vendor/bin/hw"
# MediaTek AIDL (Android 14+) and HIDL (Android 12-15) PowerHAL candidates.
TARGET_CANDIDATES="
vendor.mediatek.hardware.mtkpower-service.mediatek
vendor.mediatek.hardware.mtkpower-service
vendor.mediatek.hardware.mtkpower@1.0-service.mediatek
vendor.mediatek.hardware.mtkpower@1.0-service
vendor.mediatek.hardware.mtkpower@1.2-service
vendor.mediatek.hardware.mtkpower@1.1-service
"
TARGET_NAME=""
TARGET_BIN=""
TARGET_ORIG=""
HOOK_NAME="libperfmtk_powerhook.so"

THERMAL_CANDIDATES="
android.hardware.thermal-service.mediatek
android.hardware.thermal-service.mtk
android.hardware.thermal-service
android.hardware.thermal@2.0-service.mtk
android.hardware.thermal@1.0-service
"
THERMAL_HOOK_NAME="libperfmtk_thermalhook.so"

STAGE_ROOT="/dev/.perfmtk_pwr"
STAGE_LOWER="$STAGE_ROOT/hw"
STAGE_TARGET_FILE="$STAGE_ROOT/target_orig"
STAGE_THERMAL_FILE="$STAGE_ROOT/thermal_orig"
GATE_DIR="/data/vendor/powerhal"

ACTION="${1:-mount}"

is_overlay_mounted() {
  grep -q " $TARGET_DIR overlay .*lowerdir=$STAGE_LOWER:" /proc/mounts 2>/dev/null
}

umount_powerhook_overlay() {
  local tries=0
  while is_overlay_mounted && [ "$tries" -lt 4 ]; do
    umount "$TARGET_DIR" 2>/dev/null || umount -l "$TARGET_DIR" 2>/dev/null || break
    tries=$((tries + 1))
  done
  rm -rf "$STAGE_LOWER" "$STAGE_ROOT/up" "$STAGE_ROOT/work" 2>/dev/null
  rm -f "$STAGE_TARGET_FILE" "$STAGE_THERMAL_FILE" 2>/dev/null
}

has_any_orig_binary() {
  local cand
  for cand in $TARGET_CANDIDATES $THERMAL_CANDIDATES; do
    [ -e "$TARGET_DIR/$cand.orig" ] && return 0
  done
  return 1
}

detect_candidate_in_list() {
  local cand
  for cand in $1; do
    [ -x "$TARGET_DIR/$cand" ] && {
      echo "$cand"; return 0
    }
  done
  return 1
}

detect_target_name() {
  detect_candidate_in_list "$TARGET_CANDIDATES"
}

detect_thermal_name() {
  detect_candidate_in_list "$THERMAL_CANDIDATES"
}

detect_mounted_file() {
  local state_file="$1"
  local cand_list="$2"
  local recorded="" cand
  if [ -r "$state_file" ]; then
    IFS= read -r recorded < "$state_file" 2>/dev/null
    if [ -n "$recorded" ]; then
      echo "$recorded"
      return 0
    fi
  fi
  for cand in $cand_list; do
    [ -e "$TARGET_DIR/$cand.orig" ] && {
      echo "$TARGET_DIR/$cand.orig"; return 0
    }
  done
  return 1
}

detect_mounted_orig() {
  detect_mounted_file "$STAGE_TARGET_FILE" "$TARGET_CANDIDATES"
}

detect_mounted_thermal_orig() {
  detect_mounted_file "$STAGE_THERMAL_FILE" "$THERMAL_CANDIDATES"
}

read_selinux_ctx() {
  local path="$1"
  local fallback="$2"
  local ctx=""
  ctx="$(stat -c '%C' "$path" 2>/dev/null)"
  case "$ctx" in
    u:object_r:*) echo "$ctx"; return 0 ;;
  esac
  ctx="$(ls -dZ "$path" 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i ~ /^u:object_r:/) {print $i; exit}}')"
  case "$ctx" in
    u:object_r:*) echo "$ctx" ;;
    *) echo "$fallback" ;;
  esac
}

read_elf_class() {
  local bin="$1"
  [ -r "$bin" ] || return 1
  local cls=""
  cls="$(od -An -tx1 -j4 -N1 "$bin" 2>/dev/null | tr -cd '0-9a-fA-F')"
  [ -n "$cls" ] || return 1
  echo "$cls"
  return 0
}

mount_powerhook_overlay() {
  # Guard: respect explicit opt-out / bootloop self-recovery fuse.
  [ -f "$MODDIR/.disable_hal_hooks" ] && return 0

  # Guard: only mount on Android 12+ (SDK >= 31) with a tested AIDL/HIDL PowerHAL binary.
  local sdk
  sdk="$(getprop ro.build.version.sdk 2>/dev/null | tr -cd '[:digit:]')"
  [ -n "$sdk" ] && [ "$sdk" -ge 31 ] || return 0

  # Unmount any existing overlay first so we always read the pure underlying vendor binary.
  if is_overlay_mounted || has_any_orig_binary; then
    umount_powerhook_overlay
  fi

  TARGET_NAME="$(detect_target_name)"
  local thermal_name=""
  thermal_name="$(detect_thermal_name)"

  local has_power=0 has_thermal=0
  if [ -n "$TARGET_NAME" ] && [ -x "$TARGET_DIR/$TARGET_NAME" ] &&
    [ -f "$MODDIR/perfmtk_powerwrap" ] && [ -f "$MODDIR/$HOOK_NAME" ]; then
    has_power=1
  fi
  if [ -n "$thermal_name" ] && [ -x "$TARGET_DIR/$thermal_name" ] &&
    [ -f "$MODDIR/perfmtk_thermalwrap" ] && [ -f "$MODDIR/$THERMAL_HOOK_NAME" ]; then
    has_thermal=1
  fi
  [ "$has_power" -eq 1 ] || [ "$has_thermal" -eq 1 ] || return 0

  mkdir -p "$STAGE_ROOT" "$STAGE_LOWER" 2>/dev/null || true
  if [ -d "$GATE_DIR" ]; then
    rm -f "$STAGE_ROOT/.perfmtk_gate" "$STAGE_ROOT/.perfmtk_thermal_gate" 2>/dev/null || true
  fi
  chmod 0755 "$STAGE_ROOT" 2>/dev/null || true
  chcon "u:object_r:vendor_file:s0" "$STAGE_ROOT" 2>/dev/null || true

  local dir_ctx
  dir_ctx="$(read_selinux_ctx "$TARGET_DIR" "u:object_r:vendor_file:s0")"
  rm -rf "$STAGE_LOWER"/* 2>/dev/null || true
  chown 0:2000 "$STAGE_LOWER" 2>/dev/null || true
  chmod 0751 "$STAGE_LOWER" || return 1
  chcon "$dir_ctx" "$STAGE_LOWER" 2>/dev/null || true

  local staged_any=0

  if [ "$has_power" -eq 1 ]; then
    TARGET_BIN="$TARGET_DIR/$TARGET_NAME"
    TARGET_ORIG="$TARGET_DIR/$TARGET_NAME.orig"
    if grep -q "PERFMTK_PWR_WRAPPED" "$TARGET_BIN" 2>/dev/null; then
      log -t PerfMTK-PowerHook "PowerHAL $TARGET_NAME already contains PERFMTK_PWR_WRAPPED marker; skipping" 2>/dev/null || true
    else
      local target_cls hook_cls wrap_cls bin_ctx
      target_cls="$(read_elf_class "$TARGET_BIN")"
      hook_cls="$(read_elf_class "$MODDIR/$HOOK_NAME")"
      wrap_cls="$(read_elf_class "$MODDIR/perfmtk_powerwrap")"
      if [ -n "$target_cls" ] && [ "$target_cls" = "$hook_cls" ] && [ "$target_cls" = "$wrap_cls" ]; then
        bin_ctx="$(read_selinux_ctx "$TARGET_BIN" "u:object_r:mtk_hal_power_exec:s0")"
        cp -f "$TARGET_BIN" "$STAGE_LOWER/$TARGET_NAME.orig" || return 1
        cp -f "$MODDIR/perfmtk_powerwrap" "$STAGE_LOWER/$TARGET_NAME" || return 1
        cp -f "$MODDIR/$HOOK_NAME" "$STAGE_LOWER/$HOOK_NAME" || return 1
        chown 0:2000 "$STAGE_LOWER/$TARGET_NAME.orig" "$STAGE_LOWER/$TARGET_NAME" 2>/dev/null || true
        chown 0:0 "$STAGE_LOWER/$HOOK_NAME" 2>/dev/null || true
        chmod 0755 "$STAGE_LOWER/$TARGET_NAME.orig" "$STAGE_LOWER/$TARGET_NAME" || return 1
        chmod 0644 "$STAGE_LOWER/$HOOK_NAME" || return 1
        chcon "$dir_ctx" "$STAGE_LOWER/$HOOK_NAME" 2>/dev/null || true
        chcon "$bin_ctx" "$STAGE_LOWER/$TARGET_NAME.orig" "$STAGE_LOWER/$TARGET_NAME" 2>/dev/null || true
        printf '%s\n' "$TARGET_ORIG" > "$STAGE_TARGET_FILE" 2>/dev/null || true
        chmod 0644 "$STAGE_TARGET_FILE" 2>/dev/null || true
        chcon "u:object_r:vendor_file:s0" "$STAGE_TARGET_FILE" 2>/dev/null || true
        staged_any=1
      else
        log -t PerfMTK-PowerHook "PowerHook ELF class mismatch (target=$target_cls hook=$hook_cls wrap=$wrap_cls); skipping" 2>/dev/null || true
      fi
    fi
  fi

  if [ "$has_thermal" -eq 1 ]; then
    local thm_bin="$TARGET_DIR/$thermal_name"
    local thm_orig="$TARGET_DIR/$thermal_name.orig"
    if grep -q "PERFMTK_THM_WRAPPED" "$thm_bin" 2>/dev/null; then
      log -t PerfMTK-ThermalHook "ThermalHAL $thermal_name already contains PERFMTK_THM_WRAPPED marker; skipping" 2>/dev/null || true
    else
      local thm_cls thm_hook_cls thm_wrap_cls thm_ctx
      thm_cls="$(read_elf_class "$thm_bin")"
      thm_hook_cls="$(read_elf_class "$MODDIR/$THERMAL_HOOK_NAME")"
      thm_wrap_cls="$(read_elf_class "$MODDIR/perfmtk_thermalwrap")"
      if [ -n "$thm_cls" ] && [ "$thm_cls" = "$thm_hook_cls" ] && [ "$thm_cls" = "$thm_wrap_cls" ]; then
        thm_ctx="$(read_selinux_ctx "$thm_bin" "u:object_r:hal_thermal_default_exec:s0")"
        cp -f "$thm_bin" "$STAGE_LOWER/$thermal_name.orig" || return 1
        cp -f "$MODDIR/perfmtk_thermalwrap" "$STAGE_LOWER/$thermal_name" || return 1
        cp -f "$MODDIR/$THERMAL_HOOK_NAME" "$STAGE_LOWER/$THERMAL_HOOK_NAME" || return 1
        chown 0:2000 "$STAGE_LOWER/$thermal_name.orig" "$STAGE_LOWER/$thermal_name" 2>/dev/null || true
        chown 0:0 "$STAGE_LOWER/$THERMAL_HOOK_NAME" 2>/dev/null || true
        chmod 0755 "$STAGE_LOWER/$thermal_name.orig" "$STAGE_LOWER/$thermal_name" || return 1
        chmod 0644 "$STAGE_LOWER/$THERMAL_HOOK_NAME" || return 1
        chcon "$dir_ctx" "$STAGE_LOWER/$THERMAL_HOOK_NAME" 2>/dev/null || true
        chcon "$thm_ctx" "$STAGE_LOWER/$thermal_name.orig" "$STAGE_LOWER/$thermal_name" 2>/dev/null || true
        printf '%s\n' "$thm_orig" > "$STAGE_THERMAL_FILE" 2>/dev/null || true
        chmod 0644 "$STAGE_THERMAL_FILE" 2>/dev/null || true
        chcon "u:object_r:vendor_file:s0" "$STAGE_THERMAL_FILE" 2>/dev/null || true
        staged_any=1
      else
        log -t PerfMTK-ThermalHook "ThermalHook ELF class mismatch (target=$thm_cls hook=$thm_hook_cls wrap=$thm_wrap_cls); skipping" 2>/dev/null || true
      fi
    fi
  fi

  if [ "$staged_any" -eq 0 ]; then
    rm -rf "$STAGE_LOWER" 2>/dev/null || true
    return 0
  fi

  if mount -t overlay overlay -o "lowerdir=$STAGE_LOWER:$TARGET_DIR" "$TARGET_DIR" 2>/dev/null; then
    return 0
  fi

  # Fallback for kernels requiring upperdir/workdir on overlayfs
  mkdir -p "$STAGE_ROOT/up" "$STAGE_ROOT/work" 2>/dev/null || true
  chmod 0751 "$STAGE_ROOT/up" "$STAGE_ROOT/work" 2>/dev/null || true
  chcon "$dir_ctx" "$STAGE_ROOT/up" "$STAGE_ROOT/work" 2>/dev/null || true
  if mount -t overlay overlay -o "lowerdir=$STAGE_LOWER:$TARGET_DIR,upperdir=$STAGE_ROOT/up,workdir=$STAGE_ROOT/work" "$TARGET_DIR" 2>/dev/null; then
    return 0
  fi

  rm -rf "$STAGE_LOWER" "$STAGE_ROOT/up" "$STAGE_ROOT/work" 2>/dev/null || true
  rm -f "$STAGE_TARGET_FILE" "$STAGE_THERMAL_FILE" 2>/dev/null || true
  return 1
}

case "$ACTION" in
  mount | --mount)
    mount_powerhook_overlay
    ;;
  umount | unmount | --umount)
    umount_powerhook_overlay
    rm -rf "$STAGE_ROOT" 2>/dev/null || true
    ;;
  status | --status)
    TARGET_ORIG="$(detect_mounted_orig)"
    thm_orig_st="$(detect_mounted_thermal_orig)"
    if is_overlay_mounted; then
      echo "mounted ($TARGET_DIR -> $STAGE_LOWER, power_orig=${TARGET_ORIG:-none}, thermal_orig=${thm_orig_st:-none})"
      exit 0
    fi
    echo "unmounted"
    exit 1
    ;;
  *)
    echo "Usage: $0 [mount|umount|status]" >&2
    exit 2
    ;;
esac
