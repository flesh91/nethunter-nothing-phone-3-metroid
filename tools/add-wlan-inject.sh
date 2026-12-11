#!/bin/bash
# Кладе зібраний драйвер вбудованого Wi-Fi qca_cld3_wcn7750.ko у модуль nethunter-kmods
# (тека wlan/), разом зі значеннями прив'язки до прошивки, щоб драйвер увійшов у той самий zip.
#   tools/add-wlan-inject.sh <шлях до .ko>
# Значення прив'язки (ядро, збірка vendor, sha256 стокового драйвера) беруться з ПІДКЛЮЧЕНОГО по adb
# телефона: драйвер прив'язується саме до тієї прошивки, на якій його перевірено.
# Запускати ПЕРЕД tools/build-all.sh (або перепакуванням), щоб wlan/ потрапило у zip.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
KO="${1:?usage: add-wlan-inject.sh <qca_cld3_wcn7750.ko>}"
W="$ROOT/module/nethunter-kmods/wlan"
[ -f "$KO" ] || { echo "no such file: $KO" >&2; exit 1; }

VFP="$(adb shell getprop ro.vendor.build.fingerprint | tr -d '\r')"
SSHA="$(adb shell "su -c 'sha256sum /vendor_dlkm/lib/modules/qca_cld3_wcn7750.ko'" | cut -d' ' -f1 | tr -d '\r')"
[ -n "$VFP" ] && [ "${#SSHA}" = 64 ] || { echo "could not read guard values from the phone (adb/root?)" >&2; exit 1; }

# драйвер зазвичай тієї ж версії qcacld, що й стоковий на телефоні — паритетна збірка.
# Виняток: драйвер попередньої версії може бути бінарно сумісним із новішою прошивкою (той самий
# ABI драйвер<->firmware). Тоді ALLOW_VERSION_MISMATCH=1 пропускає цей гейт — але ЛИШЕ після зеленого
# ko-compare.sh проти стоку (той самий KMI/CRC) і підтвердженого на пристрої inject-test.sh.
# grep без -m1 і awk без раннього виходу читають потік до кінця, щоб pipefail не спрацьовував на SIGPIPE
ver_of() { grep -E '^5\.[0-9]+\.[0-9]+\.[0-9]+[A-Z]*$' | awk 'NR==1{v=$0} END{print v}'; }
STOCKVER="$(adb shell "su -c 'strings /vendor_dlkm/lib/modules/qca_cld3_wcn7750.ko'" | tr -d '\r' | ver_of)"
OURVER="$(strings "$KO" | ver_of)"
[ -n "$STOCKVER" ] || { echo "could not read stock driver version from the phone (adb/root?)" >&2; exit 1; }
if [ "$STOCKVER" != "$OURVER" ]; then
  if [ "${ALLOW_VERSION_MISMATCH:-0}" = 1 ]; then
    echo "WARNING: driver '$OURVER' != stock '$STOCKVER' — proceeding (ALLOW_VERSION_MISMATCH=1)." >&2
    echo "         Only safe after a green ko-compare.sh vs this stock driver and an on-device inject-test." >&2
  else
    echo "driver version '$OURVER' != stock '$STOCKVER'" >&2
    echo "  (if '$OURVER' is proven compatible with this firmware: ALLOW_VERSION_MISMATCH=1 $0 $KO)" >&2
    exit 1
  fi
fi

mkdir -p "$W"
cp "$KO" "$W/qca_cld3_wcn7750.ko"
echo "$VFP" > "$W/vendor.fingerprint"
echo "$SSHA" > "$W/stock.sha256"
echo "[+] staged into module/nethunter-kmods/wlan/"
echo "    driver:  qcacld $OURVER ($(stat -f%z "$KO" 2>/dev/null || stat -c%s "$KO") bytes)"
echo "    vendor:  $VFP"
echo "    stock:   $SSHA"
echo "    next: tools/build-all.sh (or repackage) -> one zip with the injection driver included"
