SKIPUNZIP=1

# Module information
MODVER=$(grep_prop version "$TMPDIR/module.prop")
MODAUTH=$(grep_prop author "$TMPDIR/module.prop")

# System information
LANG=$(settings get system system_locales)
BRAND=$(getprop ro.product.vendor.brand)
[ -z "$BRAND" ] && BRAND=$(getprop ro.product.brand)
SOC=$(getprop ro.board.platform)
[ -z "$SOC" ] && SOC=$(getprop ro.hardware)
[ -z "$SOC" ] && SOC=$(getprop ro.soc.model | tr '[:upper:]' '[:lower:]')

# RAM information
total_ram_kb=$(grep MemTotal /proc/meminfo | tr -cd '[:digit:]')
total_ram_mb=$((total_ram_kb / 1024))

# Current settings
current_profile=$(getprop sys.perfmtk.current_profile)
current_thermal=$(getprop sys.perfmtk.thermal_state)

# Logging function
log_info() {
  case "$LANG" in
    es*)
      ui_print "- $1"
      ui_print " "
      ;;
    *)
      ui_print "- $2"
      ui_print " "
      ;;
  esac
}

# Error handling function
abort_install() {
  case "$LANG" in
    es*) abort "× $1" ;;
    *)   abort "× $2" ;;
  esac
}

print_sel() {
  case "$LANG" in
    es*) ui_print "✓ $1" ;;
    *)   ui_print "✓ $2" ;;
  esac
  ui_print " "
}

# Function to verify system requirements
verify_requirements() {
  # Verify installation environment
  if ! $BOOTMODE; then
    abort_install \
      "Instalación desde Recovery no soportada." \
      "Installation from Recovery is not supported."
  fi

  # Verify SOC compatibility across diverse OEMs (Xiaomi, Samsung, Vivo, Oplus, Transsion, Moto)
  local is_mtk=false
  local hw_prop soc_model soc_mfg
  hw_prop=$(getprop ro.hardware)
  soc_model=$(getprop ro.soc.model | tr '[:upper:]' '[:lower:]')
  soc_mfg=$(getprop ro.soc.manufacturer | tr '[:upper:]' '[:lower:]')
  case "$SOC" in
    mt*) is_mtk=true ;;
  esac
  if ! $is_mtk; then
    case "$hw_prop" in
      mt*) SOC="$hw_prop"; is_mtk=true ;;
    esac
  fi
  if ! $is_mtk; then
    case "$soc_model" in
      mt*) SOC="$soc_model"; is_mtk=true ;;
    esac
  fi
  if ! $is_mtk; then
    if grep -qi "mediatek" /proc/cpuinfo 2>/dev/null; then
      is_mtk=true
    else
      case "$soc_mfg" in
        *mediatek*) is_mtk=true ;;
      esac
    fi
  fi

  if ! $is_mtk; then
    abort_install \
      "[$SOC] no es compatible (Se requiere un SoC MediaTek)." \
      "[$SOC] is not supported (A MediaTek SoC is required)."
  fi

  # Verify architecture
  case "$ARCH" in
    arm*) ;;
    *)
      abort_install \
        "Arquitectura [$ARCH] no soportada." \
        "Architecture [$ARCH] not supported."
      ;;
  esac

  log_info \
    "Dispositivo: $(toupper "$BRAND") | SOC: $SOC" \
    "Device: $(toupper "$BRAND") | SOC: $SOC"

  log_info \
    "RAM Total: ${total_ram_mb} MB" \
    "Total RAM: ${total_ram_mb} MB"
}

# Function to replace (or uncomment/append) a property in system.prop
replace_property() {
  local property="$1"
  local value="$2"
  local file="$3"

  if [ ! -f "$file" ]; then
    abort_install \
      "Archivo $file no encontrado." \
      "File $file not found."
  fi

  if grep -qE "^[#[:space:]]*$property=" "$file" 2>/dev/null; then
    if ! sed -i "s|^[#[:space:]]*$property=.*|$property=$value|g" "$file"; then
      abort_install \
        "Error al modificar $property en $file." \
        "Error modifying $property in $file."
    fi
  else
    printf "\n%s=%s\n" "$property" "$value" >> "$file" || abort_install \
      "Error al agregar $property en $file." \
      "Error appending $property to $file."
  fi
}

# Configure system properties based on device specs
configure_system_props() {
  local prop_file="$1"

  if [ "$total_ram_mb" -le 2200 ]; then
    # ----------------------------------------------------------------
    #  2 GB RAM or lower (Low-RAM Target)
    # ----------------------------------------------------------------
    replace_property "ro.config.low_ram" "true" "$prop_file"
    replace_property "dalvik.vm.usap_pool_enabled" "false" "$prop_file"
    replace_property "dalvik.vm.heapstartsize" "8m" "$prop_file"
    replace_property "dalvik.vm.heapmaxfree" "8m" "$prop_file"
    replace_property "dalvik.vm.dex2oat-Xmx" "256m" "$prop_file"

  elif [ "$total_ram_mb" -le 3500 ]; then
    # ----------------------------------------------------------------
    #  3 GB RAM (Mid-Low Target)
    # ----------------------------------------------------------------
    replace_property "ro.config.low_ram" "false" "$prop_file"
    replace_property "dalvik.vm.usap_pool_enabled" "true" "$prop_file"
    replace_property "dalvik.vm.usap_pool_size_max" "3" "$prop_file"
    replace_property "dalvik.vm.heapstartsize" "8m" "$prop_file"
    replace_property "dalvik.vm.heapmaxfree" "8m" "$prop_file"
    replace_property "dalvik.vm.dex2oat-Xmx" "512m" "$prop_file"

  elif [ "$total_ram_mb" -le 5200 ]; then
    # ----------------------------------------------------------------
    #  4 GB RAM (Standard Mid Target)
    # ----------------------------------------------------------------    
    replace_property "ro.config.low_ram" "false" "$prop_file"
    replace_property "dalvik.vm.usap_pool_enabled" "true" "$prop_file"
    replace_property "dalvik.vm.usap_pool_size_max" "4" "$prop_file"
    replace_property "dalvik.vm.heapstartsize" "8m" "$prop_file"
    replace_property "dalvik.vm.heapmaxfree" "16m" "$prop_file"
    replace_property "dalvik.vm.dex2oat-Xmx" "1024m" "$prop_file"

  else
    # ----------------------------------------------------------------
    #  6 GB - 8 GB RAM or higher (High-End Target)
    # ----------------------------------------------------------------
    replace_property "ro.config.low_ram" "false" "$prop_file"
    replace_property "dalvik.vm.usap_pool_enabled" "true" "$prop_file"
    replace_property "dalvik.vm.usap_pool_size_max" "5" "$prop_file"
    replace_property "dalvik.vm.heapstartsize" "16m" "$prop_file"
    replace_property "dalvik.vm.heapmaxfree" "32m" "$prop_file"
    replace_property "dalvik.vm.dex2oat-Xmx" "1024m" "$prop_file"
  fi

  # Set graphics driver only if the MediaTek game driver APK/package is present
  local gfx_driver="com.mediatek.$SOC.gamedriver"
  local has_gamedriver=false
  local gd_path
  for gd_path in /vendor/app/*gamedriver* /system/priv-app/*gamedriver*; do
    if [ -e "$gd_path" ]; then
      has_gamedriver=true
      break
    fi
  done
  if ! $has_gamedriver && [ -n "$(pm path "$gfx_driver" 2>/dev/null)" ]; then
    has_gamedriver=true
  fi
  if $has_gamedriver; then
    replace_property "ro.gfx.driver.0" "$gfx_driver" "$prop_file"
  fi

  # Set module configuration
  set_mod_config "$prop_file"
}

# Function to set the module configuration
set_mod_config() {
  replace_property "sys.perfmtk.current_profile" "${current_profile:-balanced}" "$1"
  replace_property "sys.perfmtk.thermal_state"   "${current_thermal:-enabled}" "$1"

  # Enable Xiaomi/HyperOS memory killer disabler props ONLY on Xiaomi/Redmi/POCO/MIUI/HyperOS
  local brand_lc is_xiaomi=false
  brand_lc=$(printf '%s' "$BRAND" | tr '[:upper:]' '[:lower:]')
  case "$brand_lc" in
    xiaomi|redmi|poco) is_xiaomi=true ;;
  esac
  if ! $is_xiaomi; then
    if [ -n "$(getprop ro.miui.ui.version.name 2>/dev/null)" ] || \
       [ -n "$(getprop ro.mi.os.version.name 2>/dev/null)" ]; then
      is_xiaomi=true
    fi
  fi
  if $is_xiaomi; then
    replace_property "persist.sys.mms.use_integrated_memory_reclaim" "false" "$1"
    replace_property "persist.sys.imr.memfree.limit" "0" "$1"
    replace_property "persist.sys.mmms.switch" "false" "$1"
    replace_property "persist.sys.mmms.cwpm.enable" "false" "$1"
  fi
}

# Helper for volume key polling loops
wait_volume_key() {
  local delay="${1:-10}"
  local ev_file="$TMPDIR/events"
  : > "$ev_file"

  local vol_devs
  vol_devs=$(/system/bin/getevent -lp 2>/dev/null | awk '
    /^add device/ { dev=$NF }
    /KEY_VOLUME(UP|DOWN)/ { if (dev != "" && !seen[dev]++) print dev }
  ')

  if [ -z "$vol_devs" ]; then
    local end_ts=$(( $(date +%s) + delay ))
    while [ "$(date +%s)" -lt "$end_ts" ]; do
      timeout 1 /system/bin/getevent -lqc 1 >"$ev_file" 2>&1
      if grep -q 'KEY_VOLUMEUP.*DOWN' "$ev_file"; then
        return 1
      elif grep -q 'KEY_VOLUMEDOWN.*DOWN' "$ev_file"; then
        return 2
      fi
    done
    return 0
  fi

  local pids=""
  local dev
  for dev in $vol_devs; do
    (
      while :; do
        /system/bin/getevent -lqc 1 "$dev" >>"$ev_file" 2>/dev/null || break
      done
    ) &
    pids="$pids $!"
  done

  local rc=0
  local end_ts=$(( $(date +%s) + delay ))
  while [ "$(date +%s)" -lt "$end_ts" ]; do
    if grep -q 'KEY_VOLUMEUP.*DOWN' "$ev_file" 2>/dev/null; then
      rc=1
      break
    elif grep -q 'KEY_VOLUMEDOWN.*DOWN' "$ev_file" 2>/dev/null; then
      rc=2
      break
    fi
    sleep 0.1
  done

  local p
  for p in $pids; do
    pkill -P "$p" 2>/dev/null
    kill "$p" 2>/dev/null
  done
  wait $pids 2>/dev/null
  return "$rc"
}

# Installation Mode Selector
choose_install_mode() {
  local delay=10
  ui_print "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  case "$LANG" in
    es*)
      ui_print "       Modo de Instalación        "
      ui_print "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
      ui_print " [⚡] Modo Express (Recomendado):"
      ui_print "     Instalación óptima automática."
      ui_print "     (Por defecto al agotarse el tiempo)"
      ui_print " "
      ui_print " [🛠️] Modo Personalizado:"
      ui_print "     Presiona [VOL+] para elegir componentes."
      ui_print "     O presiona [VOL-] para iniciar Express ya."
      ui_print "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
      ui_print "  ⏳ Esperando selección (${delay}s)..."
      ;;
    *)
      ui_print "        Installation Mode         "
      ui_print "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
      ui_print " [⚡] Express Mode (Recommended):"
      ui_print "     Full optimal automatic install."
      ui_print "     (Default when timer expires)"
      ui_print " "
      ui_print " [🛠️] Custom Mode:"
      ui_print "     Press [VOL+] to select components."
      ui_print "     Or press [VOL-] to start Express now."
      ui_print "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
      ui_print "  ⏳ Waiting for selection (${delay}s)..."
      ;;
  esac

  local custom_mode=false
  local manual_express=false
  
  wait_volume_key "$delay"
  case "$?" in
    1) custom_mode=true ;;
    2) manual_express=true ;;
  esac

  # Pause to avoid key bounce and let user release key
  sleep 0.4

  if $custom_mode; then
    print_sel "Modo Personalizado activado [VOL+]" "Custom Mode activated [VOL+]"
    return 1
  elif $manual_express; then
    print_sel "Modo Express activado [VOL-]" "Express Mode activated [VOL-]"
    return 0
  else
    print_sel "Modo Express activado por defecto (Óptimo)" "Express Mode activated by default (Optimal)"
    return 0
  fi
}

# Volume Key Selector (used in Custom Mode)
select_option() {
  local key="$1"
  local delay="${2:-10}"

  local title="" opt1="" desc1="" opt2="" desc2=""

  case "$LANG" in
    es*)
      case "$key" in
        system.prop)
          title="Configuración de system.prop"
          opt1="Ajustes completos"
          desc1="Incluye optimizaciones de render y memoria"
          opt2="Ajustes esenciales"
          desc2="Solo configuración base para estabilidad"
          ;;
        post-fs-data.sh)
          title="Instalación de post-fs-data.sh"
          opt1="Instalar script"
          desc1="Aplica optimizaciones tempranas de VM y red"
          opt2="No instalar script"
          desc2="Omitir post-fs-data"
          ;;
        hal_hooks)
          title="PowerHook y ThermalHook (HAL Overlay)"
          opt1="Instalar hooks HAL"
          desc1="Intercepción PowerHAL/ThermalHAL (recomendado en Android 14-16)"
          opt2="Omitir hooks HAL (Modo seguro)"
          desc2="Recomendado en MIUI 14 / Android 13 / Android 17 o si hubo bootloop"
          ;;
        service.sh)
          title="Configuración de service.sh"
          opt1="Ajustes completos"
          desc1="Tweaks de PPM legacy y arranque del daemon"
          opt2="Ajustes esenciales"
          desc2="Solo arranque esencial del daemon"
          ;;
      esac
      ;;
    *)
      case "$key" in
        system.prop)
          title="system.prop Configuration"
          opt1="Complete settings"
          desc1="Includes rendering and memory optimizations"
          opt2="Essential settings only"
          desc2="Basic configuration for stability"
          ;;
        post-fs-data.sh)
          title="post-fs-data.sh Installation"
          opt1="Install script"
          desc1="Applies early VM and network optimizations"
          opt2="Don't install script"
          desc2="Skip post-fs-data"
          ;;
        hal_hooks)
          title="PowerHook & ThermalHook (HAL Overlay)"
          opt1="Install HAL hooks"
          desc1="PowerHAL/ThermalHAL interception (recommended on Android 14-16)"
          opt2="Skip HAL hooks (Safe mode)"
          desc2="Recommended on MIUI 14 / Android 13 / Android 17 or after bootloop"
          ;;
        service.sh)
          title="service.sh Configuration"
          opt1="Complete settings"
          desc1="Legacy PPM tweaks and daemon startup"
          opt2="Essential settings only"
          desc2="Only essential daemon launch"
          ;;
      esac
      ;;
  esac

  ui_print "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  ui_print "   $title"
  ui_print "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  ui_print ""
  ui_print "[1] ⬆️  VOL+ : $opt1"
  ui_print "    $desc1"
  ui_print ""
  ui_print "[2] ⬇️  VOL- : $opt2"
  ui_print "    $desc2"
  ui_print "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  case "$LANG" in
    es*) ui_print "  ⏳ Esperando selección (${delay}s)..." ;;
    *)   ui_print "  ⏳ Waiting for selection (${delay}s)..." ;;
  esac

  local chosen=0
  wait_volume_key "$delay"
  chosen="$?"

  # Pause to avoid key bounce and let user release key
  sleep 0.4

  if [ "$chosen" -eq 1 ]; then
    print_sel "Opción 1 seleccionada [VOL+]" "Option 1 selected [VOL+]"
    return 0
  elif [ "$chosen" -eq 2 ]; then
    print_sel "Opción 2 seleccionada [VOL-]" "Option 2 selected [VOL-]"
    return 1
  else
    print_sel "Sin tecla detectada. Usando opción por defecto [1]..." "No key detected. Using default option [1]..."
    return 0
  fi
}

# Restore configuration
restore_config() {
  local config_dir="$MODPATH/config"
  local live_config="/data/adb/modules/perfmtk/config"

  if [ -d "$live_config" ]; then
    log_info \
      "Restaurando configuración anterior..." \
      "Restoring previous configuration..."

    mkdir -p "$config_dir"

    if cp -af "$live_config/." "$config_dir/" 2>/dev/null; then
      log_info \
        "Configuración restaurada exitosamente" \
        "Configuration restored successfully"
    fi
  fi

  # Migrate unmodified 8GB performance VM presets to refault-resistant gaming defaults (60/30/1000/60)
  if [ "${total_ram_mb:-0}" -gt 0 ] && [ "$total_ram_mb" -le 8192 ]; then
    for perf_conf in "$config_dir/profiles/performance.conf" "$config_dir/performance.conf"; do
      [ -f "$perf_conf" ] || continue
      if (grep -q '^SWAPPINESS=20$' "$perf_conf" 2>/dev/null && grep -q '^WATERMARK_SCALE_FACTOR=35$' "$perf_conf" 2>/dev/null && grep -q '^MGLRU_MIN_TTL_MS=0$' "$perf_conf" 2>/dev/null && grep -q '^VFS_CACHE_PRESSURE=100$' "$perf_conf" 2>/dev/null) || \
         (grep -q '^SWAPPINESS=50$' "$perf_conf" 2>/dev/null && grep -q '^WATERMARK_SCALE_FACTOR=60$' "$perf_conf" 2>/dev/null && grep -q '^MGLRU_MIN_TTL_MS=1000$' "$perf_conf" 2>/dev/null && grep -q '^VFS_CACHE_PRESSURE=80$' "$perf_conf" 2>/dev/null) || \
         (grep -q '^SWAPPINESS=30$' "$perf_conf" 2>/dev/null && grep -q '^WATERMARK_SCALE_FACTOR=40$' "$perf_conf" 2>/dev/null && grep -q '^MGLRU_MIN_TTL_MS=500$' "$perf_conf" 2>/dev/null && grep -q '^VFS_CACHE_PRESSURE=60$' "$perf_conf" 2>/dev/null) || \
         (grep -q '^SWAPPINESS=25$' "$perf_conf" 2>/dev/null && grep -q '^WATERMARK_SCALE_FACTOR=35$' "$perf_conf" 2>/dev/null && grep -q '^MGLRU_MIN_TTL_MS=500$' "$perf_conf" 2>/dev/null && grep -q '^VFS_CACHE_PRESSURE=50$' "$perf_conf" 2>/dev/null) || \
         (grep -q '^SWAPPINESS=60$' "$perf_conf" 2>/dev/null && grep -q '^WATERMARK_SCALE_FACTOR=35$' "$perf_conf" 2>/dev/null && grep -q '^MGLRU_MIN_TTL_MS=500$' "$perf_conf" 2>/dev/null && grep -q '^VFS_CACHE_PRESSURE=50$' "$perf_conf" 2>/dev/null) || \
         (grep -q '^SWAPPINESS=60$' "$perf_conf" 2>/dev/null && grep -q '^WATERMARK_SCALE_FACTOR=100$' "$perf_conf" 2>/dev/null && grep -q '^MGLRU_MIN_TTL_MS=1000$' "$perf_conf" 2>/dev/null && grep -q '^VFS_CACHE_PRESSURE=60$' "$perf_conf" 2>/dev/null) || \
         (grep -q '^SWAPPINESS=5$' "$perf_conf" 2>/dev/null && grep -q '^WATERMARK_SCALE_FACTOR=20$' "$perf_conf" 2>/dev/null && grep -q '^MGLRU_MIN_TTL_MS=2000$' "$perf_conf" 2>/dev/null && grep -q '^VFS_CACHE_PRESSURE=50$' "$perf_conf" 2>/dev/null); then
        sed -i \
          -e 's/^SWAPPINESS=.*$/SWAPPINESS=60/' \
          -e 's/^WATERMARK_SCALE_FACTOR=.*$/WATERMARK_SCALE_FACTOR=30/' \
          -e 's/^MGLRU_MIN_TTL_MS=.*$/MGLRU_MIN_TTL_MS=1000/' \
          -e 's/^VFS_CACHE_PRESSURE=.*$/VFS_CACHE_PRESSURE=60/' \
          "$perf_conf" 2>/dev/null || true
        log_info \
          "Migrando ajustes VM de performance a valores gaming anti-refault (60/30/1000/60)..." \
          "Migrating performance VM preset to refault-resistant gaming defaults (60/30/1000/60)..."
      fi
    done
  fi

  # Migrate unmodified legacy balanced VM presets to stock zRAM retention defaults (100/50/0/0/100)
  for bal_conf in "$config_dir/profiles/balanced.conf" "$config_dir/balanced.conf"; do
    [ -f "$bal_conf" ] || continue
    if (grep -q '^SWAPPINESS=60$' "$bal_conf" 2>/dev/null || grep -q '^SWAPPINESS=50$' "$bal_conf" 2>/dev/null) && \
       grep -q '^MGLRU_MIN_TTL_MS=500$' "$bal_conf" 2>/dev/null; then
      sed -i \
        -e 's/^SWAPPINESS=.*$/SWAPPINESS=100/' \
        -e 's/^WATERMARK_SCALE_FACTOR=.*$/WATERMARK_SCALE_FACTOR=50/' \
        -e 's/^MGLRU_MIN_TTL_MS=.*$/MGLRU_MIN_TTL_MS=0/' \
        -e 's/^COMPACTION_PROACTIVENESS=.*$/COMPACTION_PROACTIVENESS=0/' \
        -e 's/^VFS_CACHE_PRESSURE=.*$/VFS_CACHE_PRESSURE=100/' \
        "$bal_conf" 2>/dev/null || true
      log_info \
        "Migrando ajustes VM de balanced a valores óptimos de retención zRAM..." \
        "Migrating balanced VM preset to zRAM retention defaults..."
    fi
    if grep -q '^WRITE_BOOSTER=0$' "$bal_conf" 2>/dev/null; then
      sed -i 's/^WRITE_BOOSTER=0$/WRITE_BOOSTER=1/' "$bal_conf" 2>/dev/null || true
      log_info \
        "Migrando WRITE_BOOSTER=1 en balanced.conf..." \
        "Migrating WRITE_BOOSTER=1 in balanced.conf..."
    fi
  done

  # Migrate legacy device.conf where store_mode was saved as CHARGE_BYPASS_NODE
  local dev_conf="$config_dir/device.conf"
  if [ -f "$dev_conf" ] && grep -q '^CHARGE_BYPASS_NODE=.*store_mode' "$dev_conf" 2>/dev/null; then
    sed -i 's|^CHARGE_BYPASS_NODE=.*store_mode.*$|CHARGE_BYPASS_NODE=none|' "$dev_conf" 2>/dev/null || true
    log_info \
      "Migrando CHARGE_BYPASS_NODE legacy (store_mode -> none) en device.conf..." \
      "Migrating legacy CHARGE_BYPASS_NODE (store_mode -> none) in device.conf..."
  fi

  # Migrate legacy v17.3 performance.conf where both bypass flags were enabled
  for perf_conf in "$config_dir/profiles/performance.conf" "$config_dir/performance.conf"; do
    [ -f "$perf_conf" ] || continue
    if grep -q '^BYPASS_CHARGE_THROTTLE=true$' "$perf_conf" 2>/dev/null && \
       grep -q '^HARDWARE_CHARGE_BYPASS=true$' "$perf_conf" 2>/dev/null; then
      sed -i 's/^BYPASS_CHARGE_THROTTLE=true$/BYPASS_CHARGE_THROTTLE=false/' "$perf_conf" 2>/dev/null || true
      log_info \
        "Migrando performance.conf legacy (BYPASS_CHARGE_THROTTLE=false con bypass por hardware)..." \
        "Migrating legacy performance.conf (BYPASS_CHARGE_THROTTLE=false with hardware bypass enabled)..."
    fi
  done
}

# Resolve PowerHAL / ThermalHAL binaries & matching ELF ABI (Android 12+, 32-bit or 64-bit)
POWERHOOK_ABI=""
POWERHOOK_TARGET=""
THERMALHOOK_ABI=""
THERMALHOOK_TARGET=""

resolve_binary_elf_abi() {
  local sdk
  sdk=$(getprop ro.build.version.sdk 2>/dev/null | tr -cd '[:digit:]')
  [ -n "$sdk" ] && [ "$sdk" -ge 31 ] || return 1

  local bin="" cand
  for cand in $1; do
    if [ -x "$cand" ]; then
      bin="$cand"
      break
    fi
  done
  [ -n "$bin" ] || return 1

  local elf_class=""
  elf_class=$(od -An -tx1 -j4 -N1 "$bin" 2>/dev/null | tr -cd '0-9a-fA-F')
  if [ "$elf_class" = "02" ]; then
    [ "$ABI" = "arm64-v8a" ] || return 1
    RESOLVED_HAL_ABI="arm64-v8a"
  elif [ "$elf_class" = "01" ]; then
    RESOLVED_HAL_ABI="armeabi-v7a"
  else
    RESOLVED_HAL_ABI="$ABI"
  fi
  RESOLVED_HAL_TARGET="${bin##*/}"
  return 0
}

resolve_powerhook_abi() {
  RESOLVED_HAL_ABI=""
  RESOLVED_HAL_TARGET=""
  resolve_binary_elf_abi "
    /vendor/bin/hw/vendor.mediatek.hardware.mtkpower-service.mediatek
    /vendor/bin/hw/vendor.mediatek.hardware.mtkpower-service
    /vendor/bin/hw/vendor.mediatek.hardware.mtkpower@1.0-service.mediatek
    /vendor/bin/hw/vendor.mediatek.hardware.mtkpower@1.0-service
    /vendor/bin/hw/vendor.mediatek.hardware.mtkpower@1.2-service
    /vendor/bin/hw/vendor.mediatek.hardware.mtkpower@1.1-service
  " || return 1
  POWERHOOK_ABI="$RESOLVED_HAL_ABI"
  POWERHOOK_TARGET="$RESOLVED_HAL_TARGET"
  return 0
}

resolve_thermalhook_abi() {
  RESOLVED_HAL_ABI=""
  RESOLVED_HAL_TARGET=""
  resolve_binary_elf_abi "
    /vendor/bin/hw/android.hardware.thermal-service.mediatek
    /vendor/bin/hw/android.hardware.thermal-service.mtk
    /vendor/bin/hw/android.hardware.thermal-service
    /vendor/bin/hw/android.hardware.thermal@2.0-service.mtk
    /vendor/bin/hw/android.hardware.thermal@1.0-service
  " || return 1
  THERMALHOOK_ABI="$RESOLVED_HAL_ABI"
  THERMALHOOK_TARGET="$RESOLVED_HAL_TARGET"
  return 0
}

detect_hal_domain() {
  local path="$1"
  local fallback="$2"
  local ctx="" dom=""
  ctx=$(stat -c '%C' "$path" 2>/dev/null)
  case "$ctx" in
    u:object_r:*_exec:*) ;;
    *) ctx=$(ls -dZ "$path" 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i ~ /^u:object_r:.*_exec:/) {print $i; exit}}') ;;
  esac
  case "$ctx" in
    u:object_r:*_exec:*)
      dom=${ctx#u:object_r:}
      dom=${dom%%_exec:*}
      case "$dom" in
        ''|*[!a-zA-Z0-9_]*) echo "$fallback" ;;
        *) echo "$dom" ;;
      esac
      ;;
    *) echo "$fallback" ;;
  esac
}

append_hal_sepolicy() {
  local rule_file="$1"
  local dom="$2"
  local is_thermal="$3"
  [ -f "$rule_file" ] || return 0
  [ -n "$dom" ] || return 0
  {
    printf '\n# PerfMTK HAL hook (%s)\n' "$dom"
    printf 'allow %s vendor_file dir { read open getattr search }\n' "$dom"
    printf 'allow %s vendor_file file { read open getattr map execute execute_no_trans }\n' "$dom"
    printf 'allow %s %s_exec file { execute execute_no_trans read open getattr map }\n' "$dom" "$dom"
    if [ "$is_thermal" -eq 1 ]; then
      printf 'allow %s thermal_data_file dir { read open getattr search }\n' "$dom"
      printf 'allow %s thermal_data_file file { read open getattr map }\n' "$dom"
    fi
    printf 'allow %s mtk_powerhal_data_file dir { read open getattr search }\n' "$dom"
    printf 'allow %s mtk_powerhal_data_file file { read open getattr map }\n' "$dom"
    printf 'allow %s vendor_data_file dir { read open getattr search }\n' "$dom"
    printf 'allow %s vendor_data_file file { read open getattr map }\n' "$dom"
  } >> "$rule_file" 2>/dev/null || true
}

# Install module files
install_module() {
  log_info \
    "Extrayendo archivos del módulo..." \
    "Extracting module files..."

  if ! unzip -o "$ZIPFILE" -x 'META-INF/*' 'LICENSE' -d "$MODPATH" >&2; then
    abort_install \
      "Error al extraer los archivos del ZIP." \
      "Error extracting files from ZIP."
  fi

  # Determine installation mode: Express (default) vs Custom
  local is_express=true
  if ! choose_install_mode; then
    is_express=false
  fi

  # --- system.prop ---
  if $is_express || select_option system.prop 10; then
    log_info \
      "Aplicando configuración completa de system.prop..." \
      "Applying complete system.prop configuration..."
    configure_system_props "$MODPATH/system.prop"
  else
    log_info \
      "Aplicando configuración esencial de system.prop..." \
      "Applying essential system.prop configuration..."
    sed -i '1,/# PerfMTK Config/d' "$MODPATH/system.prop"
    set_mod_config "$MODPATH/system.prop"
  fi

  # Determine HAL hooks (PowerHook/ThermalHook) policy:
  # Express enables them ONLY on verified Android 14-16 (SDK 34-36) to avoid bootloops
  # on legacy MIUI 14 / Android 13 (SDK <= 33) or untested Android 17+ (SDK >= 37).
  local enable_hal_hooks=false
  local install_sdk=""
  install_sdk=$(getprop ro.build.version.sdk 2>/dev/null | tr -cd '[:digit:]')
  if $is_express; then
    if [ -n "$install_sdk" ] && [ "$install_sdk" -ge 34 ] && [ "$install_sdk" -le 36 ]; then
      enable_hal_hooks=true
    else
      enable_hal_hooks=false
      log_info \
        "SDK ${install_sdk:-?} fuera del rango verificado (34-36): omitiendo hooks HAL por seguridad (puedes elegirlos en Modo Personalizado)." \
        "SDK ${install_sdk:-?} outside verified range (34-36): skipping HAL hooks for boot safety (opt in via Custom Mode if desired)."
    fi
  else
    if select_option hal_hooks 10; then
      enable_hal_hooks=true
    else
      enable_hal_hooks=false
    fi
  fi

  # --- post-fs-data.sh ---
  if $is_express || select_option post-fs-data.sh 10; then
    log_info \
      "Instalando post-fs-data.sh..." \
      "Installing post-fs-data.sh..."
  elif $enable_hal_hooks; then
    log_info \
      "Omitiendo tweaks tempranos (solo manteniendo hooks HAL con fusible de recuperación)..." \
      "Skipping early kernel tweaks (keeping HAL hooks with self-recovery fuse only)..."
    cat << 'EOF' > "$MODPATH/post-fs-data.sh"
#!/system/bin/sh
MODDIR=${0%/*}

if [ -f "$MODDIR/powerhook-setup.sh" ] && [ ! -f "$MODDIR/.disable_hal_hooks" ]; then
  if [ -f "$MODDIR/.hook_boot_pending" ]; then
    touch "$MODDIR/.disable_hal_hooks" 2>/dev/null || true
    rm -f "$MODDIR/.hook_boot_pending" 2>/dev/null || true
    log -t PerfMTK-PowerHook "Previous boot did not complete; auto-disabling HAL hooks for safe recovery" 2>/dev/null || true
  else
    touch "$MODDIR/.hook_boot_pending" 2>/dev/null || true
    sh "$MODDIR/powerhook-setup.sh" mount 2>/dev/null || true
  fi
fi
EOF
  else
    log_info \
      "Omitiendo post-fs-data.sh por completo..." \
      "Skipping post-fs-data.sh completely..."
    rm -f "$MODPATH/post-fs-data.sh"
  fi

  # --- service.sh ---
  if $is_express || select_option service.sh 10; then
    log_info \
      "Aplicando configuración completa de service.sh..." \
      "Applying complete service.sh configuration..."
  else
    log_info \
      "Aplicando configuración esencial de service.sh..." \
      "Applying essential service.sh configuration..."
    sed -i '/# BEGIN_OPTIMIZATIONS_PPM/,/# END_OPTIMIZATIONS_PPM/d' "$MODPATH/service.sh"
  fi

  # --- Daemon & CLI Binaries ---
  log_info \
    "Instalando binarios nativos ($ABI)..." \
    "Installing native binaries ($ABI)..."

  # CLI & Daemon placed in system/bin (with module-root symlink for backwards compatibility)
  mkdir -p "$MODPATH/system/bin"
  if [ -f "$MODPATH/common/$ABI/perfmtkd" ]; then
    mv "$MODPATH/common/$ABI/perfmtkd" "$MODPATH/system/bin/perfmtkd"
    ln -sf "system/bin/perfmtkd" "$MODPATH/perfmtkd" 2>/dev/null || \
      cp -f "$MODPATH/system/bin/perfmtkd" "$MODPATH/perfmtkd"
  fi

  if [ -f "$MODPATH/common/$ABI/perfmtk" ]; then
    mv "$MODPATH/common/$ABI/perfmtk" "$MODPATH/system/bin/perfmtk"
  fi

  # Compatibility wrapper for thermal_limit forwarding directly to perfmtk
  cat << 'EOF' > "$MODPATH/system/bin/thermal_limit"
#!/system/bin/sh

exec "${0%/*}/perfmtk" thermal "$@"
EOF

  # Ensure config folder structure
  mkdir -p "$MODPATH/config"
  if [ -f "$MODPATH/app_profiles.conf" ]; then
    mv "$MODPATH/app_profiles.conf" "$MODPATH/config/app_profiles.conf"
  fi

  # Cleanup common architectures directory (install PowerHook & ThermalHook matching HAL ELF ABI)
  rm -f "$MODPATH/.hook_boot_pending" 2>/dev/null || true
  local any_hal_hook=0
  if $enable_hal_hooks; then
    rm -f "$MODPATH/.disable_hal_hooks" 2>/dev/null || true
    if resolve_powerhook_abi && \
       [ -f "$MODPATH/common/$POWERHOOK_ABI/perfmtk_powerwrap" ] && \
       [ -f "$MODPATH/common/$POWERHOOK_ABI/libperfmtk_powerhook.so" ]; then
      mv "$MODPATH/common/$POWERHOOK_ABI/perfmtk_powerwrap" "$MODPATH/perfmtk_powerwrap"
      mv "$MODPATH/common/$POWERHOOK_ABI/libperfmtk_powerhook.so" "$MODPATH/libperfmtk_powerhook.so"
      local pwr_dom
      pwr_dom=$(detect_hal_domain "/vendor/bin/hw/$POWERHOOK_TARGET" "mtk_hal_power")
      append_hal_sepolicy "$MODPATH/sepolicy.rule" "$pwr_dom" 0
      any_hal_hook=1
      log_info \
        "PowerHook instalado ($POWERHOOK_TARGET | ABI: $POWERHOOK_ABI)." \
        "PowerHook installed ($POWERHOOK_TARGET | ABI: $POWERHOOK_ABI)."
    else
      rm -f "$MODPATH/perfmtk_powerwrap" "$MODPATH/libperfmtk_powerhook.so"
      log_info \
        "PowerHook omitido (requiere Android 12+ con PowerHAL MediaTek AIDL/HIDL)." \
        "PowerHook skipped (requires Android 12+ with MediaTek AIDL/HIDL PowerHAL)."
    fi

    if resolve_thermalhook_abi && \
       [ -f "$MODPATH/common/$THERMALHOOK_ABI/perfmtk_thermalwrap" ] && \
       [ -f "$MODPATH/common/$THERMALHOOK_ABI/libperfmtk_thermalhook.so" ]; then
      mv "$MODPATH/common/$THERMALHOOK_ABI/perfmtk_thermalwrap" "$MODPATH/perfmtk_thermalwrap"
      mv "$MODPATH/common/$THERMALHOOK_ABI/libperfmtk_thermalhook.so" "$MODPATH/libperfmtk_thermalhook.so"
      local thm_dom
      thm_dom=$(detect_hal_domain "/vendor/bin/hw/$THERMALHOOK_TARGET" "hal_thermal_default")
      append_hal_sepolicy "$MODPATH/sepolicy.rule" "$thm_dom" 1
      any_hal_hook=1
      log_info \
        "ThermalHook instalado ($THERMALHOOK_TARGET | ABI: $THERMALHOOK_ABI)." \
        "ThermalHook installed ($THERMALHOOK_TARGET | ABI: $THERMALHOOK_ABI)."
    else
      rm -f "$MODPATH/perfmtk_thermalwrap" "$MODPATH/libperfmtk_thermalhook.so"
    fi
  else
    rm -f "$MODPATH/perfmtk_powerwrap" "$MODPATH/libperfmtk_powerhook.so" \
          "$MODPATH/perfmtk_thermalwrap" "$MODPATH/libperfmtk_thermalhook.so"
    : > "$MODPATH/.disable_hal_hooks"
    log_info \
      "Hooks HAL (PowerHook/ThermalHook) omitidos (Modo seguro)." \
      "HAL hooks (PowerHook/ThermalHook) skipped (Safe mode)."
  fi

  if [ "$any_hal_hook" -eq 0 ]; then
    rm -f "$MODPATH/powerhook-setup.sh"
  fi

  rm -rf "$MODPATH/common"

  # Permissions
  set_perm_recursive "$MODPATH"            0 0    0755 0644
  set_perm_recursive "$MODPATH/system/bin" 0 2000 0755 0755
  
  [ -f "$MODPATH/powerhook-setup.sh" ] && set_perm "$MODPATH/powerhook-setup.sh" 0 2000 0755
  [ -f "$MODPATH/perfmtk_powerwrap" ] && set_perm "$MODPATH/perfmtk_powerwrap" 0 2000 0755
  [ -f "$MODPATH/perfmtk_thermalwrap" ] && set_perm "$MODPATH/perfmtk_thermalwrap" 0 2000 0755
  if [ -f "$MODPATH/perfmtkd" ] && [ ! -L "$MODPATH/perfmtkd" ]; then
    set_perm "$MODPATH/perfmtkd" 0 2000 0755
  fi

  # Symlink perfmtk and thermal_limit in root PATH pointing to active module path
  for bin_dir in /data/adb/ksu/bin /data/adb/ap/bin; do
    if [ -d "$bin_dir" ]; then
      ln -sf "/data/adb/modules/perfmtk/system/bin/perfmtk" "$bin_dir/perfmtk" 2>/dev/null || true
      ln -sf "/data/adb/modules/perfmtk/system/bin/thermal_limit" "$bin_dir/thermal_limit" 2>/dev/null || true
    fi
  done
}

# Print module banner
print_banner() {
  ui_print "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  ui_print "            $MODNAME $MODVER      "
  ui_print "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
  ui_print "                            "
  ui_print " ███╗░░░███╗████████╗██╗░░██╗"
  ui_print " ████╗░████║╚══██╔══╝██║░██╔╝"
  ui_print " ██╔████╔██║░░░██║░░░█████═╝░"
  ui_print " ██║╚██╔╝██║░░░██║░░░██╔═██╗░"
  ui_print " ██║░╚═╝░██║░░░██║░░░██║░╚██╗"
  ui_print " ╚═╝░░░░░╚═╝░░░╚═╝░░░╚═╝░░╚═╝"
  ui_print " "
}

# Main
print_banner
verify_requirements
sleep 0.5

log_info \
  "Por $MODAUTH" \
  "By $MODAUTH"

log_info \
  "Desbloquea todo el potencial de tu $(toupper $BRAND)" \
  "Unlock the full potential of your $(toupper $BRAND)"

sleep 1

install_module
restore_config

ui_print "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
case "$LANG" in
  es*)
    ui_print "    ✓ ¡Instalación Completada!    "
    ui_print "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    ui_print " • Daemon : perfmtkd (activo al reiniciar)"
    ui_print " • CLI    : escribe 'su -c perfmtk' en Termux"
    ui_print " • Reinicia el teléfono para aplicar."
    ;;
  *)
    ui_print "   ✓ Installation Completed!      "
    ui_print "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    ui_print " • Daemon : perfmtkd (ready on boot)"
    ui_print " • CLI    : run 'su -c perfmtk' in Termux"
    ui_print " • Reboot your device to apply."
    ;;
esac
ui_print "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
