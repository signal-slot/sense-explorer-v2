#!/usr/bin/env bash
# SPDX-License-Identifier: BSD-3-Clause
# Build the firmware image for the Raspberry Pi 4 (rpi_4b/bcm2711) with the OpenGL ES (YakoGL) settings.
#
# Usage: ./build-board.sh [build-directory]     (default: ./build-board, or ./build-board-net
#                                                with WITH_NETWORK=1)
#
# Required environment variables (no defaults; the paths are specific to each machine):
#   ZEPHYR_WORKSPACE     west workspace that contains zephyr/ (ZEPHYR_BASE is $ZEPHYR_WORKSPACE/zephyr)
#   ZEPHYR_VENV          python venv of that workspace (the one that has west)
#   ZEPHYR_SDK_DIR       Zephyr SDK install directory
#   QT6_FOR_ZEPHYR       the zephyr-module directory of signal-slot/qt6-for-zephyr
#   QT_ZEPHYR_PREFIX     install prefix of the static Qt 6.12 cross build for Zephyr (Graphs enabled)
#   QT_HOST_PATH         install prefix of the host Qt of the same version
#   YAKOGL               YakoGL source tree (see "YakoGL" in README.md: the Qt Graphs lines need a change)
# Optional:
#   RUSTUP_TOOLCHAIN     Rust toolchain for YakoGL (default: nightly)
#   WITH_NETWORK         1 adds Ethernet with DHCP (zephyr/network.conf) and shows the
#                        network interfaces on the System page; QT_ZEPHYR_PREFIX must then
#                        be a Qt built with QtNetwork. Default 0.
#
# The output is <build-directory>/zephyr/zephyr.bin. Writing it to the SD card is not done here.
set -euo pipefail

for v in ZEPHYR_WORKSPACE ZEPHYR_VENV ZEPHYR_SDK_DIR QT6_FOR_ZEPHYR QT_ZEPHYR_PREFIX QT_HOST_PATH YAKOGL; do
  if [ -z "${!v:-}" ]; then
    echo "error: $v is not set (see the header of $0)" >&2
    exit 1
  fi
done

# The script changes into the Zephyr tree below, so every path must be absolute by then.
for v in ZEPHYR_WORKSPACE ZEPHYR_VENV ZEPHYR_SDK_DIR QT6_FOR_ZEPHYR QT_ZEPHYR_PREFIX QT_HOST_PATH YAKOGL; do
  if [ ! -d "${!v}" ]; then
    echo "error: $v is not a directory: ${!v}" >&2
    exit 1
  fi
  # CDPATH= keeps cd quiet; the explicit check stops the script if cd fails.
  abs=$(CDPATH= cd -- "${!v}" && pwd -P) || { echo "error: cannot enter $v: ${!v}" >&2; exit 1; }
  printf -v "$v" '%s' "$abs"
done
if [ ! -d "$ZEPHYR_WORKSPACE/zephyr" ]; then
  echo "error: $ZEPHYR_WORKSPACE/zephyr does not exist" >&2
  exit 1
fi

WITH_NETWORK=${WITH_NETWORK:-0}
case $WITH_NETWORK in
  0|1) ;;
  *) echo "error: WITH_NETWORK must be 0 or 1 (got '$WITH_NETWORK')" >&2; exit 1 ;;
esac
if [ "$WITH_NETWORK" = 1 ] && [ ! -f "$QT_ZEPHYR_PREFIX/lib/libQt6Network.a" ]; then
  echo "error: WITH_NETWORK=1, but $QT_ZEPHYR_PREFIX has no lib/libQt6Network.a" >&2
  exit 1
fi

APP=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
if [ "$WITH_NETWORK" = 1 ]; then B=${1:-$APP/build-board-net}; else B=${1:-$APP/build-board}; fi
case $B in /*) ;; *) B=$PWD/$B ;; esac
# The module keeps QT_ZEPHYR_PREFIX in the CMake cache, and a later run with another Qt
# would still use the cached one.
if [ -f "$B/CMakeCache.txt" ]; then
  cached=$(sed -n 's/^QT_ZEPHYR_PREFIX:PATH=//p' "$B/CMakeCache.txt")
  if [ -n "$cached" ] && [ "$cached" != "$QT_ZEPHYR_PREFIX" ]; then
    echo "error: $B was configured with QT_ZEPHYR_PREFIX=$cached; use another build directory or remove it" >&2
    exit 1
  fi
fi
M=$QT6_FOR_ZEPHYR
CONF="$M/qt-app/boards/rpi_4b_bcm2711_gl.conf;$APP/zephyr/sensehat.conf"
[ "$WITH_NETWORK" = 1 ] && CONF="$CONF;$APP/zephyr/network.conf"

# shellcheck disable=SC1091
source "$ZEPHYR_VENV/bin/activate"
cd "$ZEPHYR_WORKSPACE/zephyr"
export ZEPHYR_BASE=$PWD ZEPHYR_TOOLCHAIN_VARIANT=zephyr
export ZEPHYR_SDK_INSTALL_DIR=$ZEPHYR_SDK_DIR
export RUSTUP_TOOLCHAIN=${RUSTUP_TOOLCHAIN:-nightly}
export QT_ZEPHYR_PREFIX

west build -p auto -b rpi_4b/bcm2711 -d "$B" "$M/qt-app" -- \
  -DZEPHYR_EXTRA_MODULES="$M;$YAKOGL" \
  -DQT_APP_DIR="$APP" \
  -DQT_HOST_PATH="$QT_HOST_PATH" \
  "-DEXTRA_CONF_FILE=$CONF" \
  "-DEXTRA_DTC_OVERLAY_FILE=$M/qt-app/boards/rpi_4b_bcm2711_gl.overlay;$APP/zephyr/sensehat.overlay"
