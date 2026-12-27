#!/usr/bin/env bash
# sync-bt-keys-from-windows.sh — make a Bluetooth LE device (Xbox Wireless
# Controller etc.) work in both Linux and the dual-booted Windows.
#
# Symptom: the device is "Paired/Bonded" in Linux but connects and drops
# every few seconds. bluetoothd logs a flood of
#   hog-lib.c:... failed: Request attribute has encountered an unlikely error
# and the D-Bus Disconnected signal says
#   org.bluez.Reason.Authentication
# Root cause: both OSes use the same adapter (same MAC). Pairing the device in
# Windows makes it forget the key it shared with Linux, so the bond stored in
# /var/lib/bluetooth is stale. Re-pairing in Linux only flips the problem to
# Windows. Instead, copy the Windows key into the BlueZ bond so both OSes hold
# the same key.
#
# Usage:
#   sudo ./sync-bt-keys-from-windows.sh <MAC> [path/to/Windows/System32/config/SYSTEM]
#   e.g. sudo ./sync-bt-keys-from-windows.sh 14:CB:65:92:EE:9E
#
# Requirements: the device is paired in Windows *last* (that is the key the
# device holds) and has a bond entry in Linux on the same adapter.
# Key material is never printed.

set -euo pipefail

MAC="${1:?Usage: sudo $0 <MAC> [SYSTEM hive]}"
HIVE="${2:-/windows/Windows/System32/config/SYSTEM}"
BLUEZ_DIR="${BLUEZ_DIR:-/var/lib/bluetooth}" # overridable for testing

die() { echo "!! $*" >&2; exit 1; }

if ! command -v hivexsh >/dev/null; then
    exec nix shell nixpkgs#hivex -c "$0" "$@"
fi

MAC="${MAC^^}"
[[ "$MAC" =~ ^([0-9A-F]{2}:){5}[0-9A-F]{2}$ ]] || die "Not a MAC address: $MAC"
[ -r "$HIVE" ] || die "Cannot read Windows registry hive $HIVE (is /windows mounted?)"
[ -r "$BLUEZ_DIR" ] || die "Cannot read $BLUEZ_DIR — run as root."

hive_lsval() { printf 'cd %s\nlsval\n' "$1" | hivexsh "$HIVE" 2>/dev/null || true; }
# regval <lsval output> <name>  ->  raw data after the type prefix
regval() { sed -nE "s/^\"$2\"=[a-z0-9()]*:(.*)\$/\1/p" <<<"$1" | head -n1; }

CS=$(regval "$(hive_lsval '\Select')" Current)
[ -n "$CS" ] || die "Could not read the current control set from $HIVE"
KEYS="\\ControlSet$(printf '%03d' "$((16#$CS))")\\Services\\BTHPORT\\Parameters\\Keys"

dev_key=$(tr -d : <<<"${MAC,,}")
INFO="" VALS=""
for d in "$BLUEZ_DIR"/*/; do
    [ -f "$d$MAC/info" ] || continue
    adapter=$(basename "$d")
    v=$(hive_lsval "$KEYS\\$(tr -d : <<<"${adapter,,}")\\$dev_key")
    if [ -n "$(regval "$v" LTK)" ]; then
        INFO="$d$MAC/info" VALS="$v"
        echo ">> Found $MAC on adapter $adapter in both Linux and Windows."
        break
    fi
done
[ -n "$INFO" ] || die "No adapter has $MAC bonded in Linux *and* paired (LE) in Windows.
   Pair it once in Linux and then in Windows on the same adapter, then re-run."

LTK=$(regval "$VALS" LTK | tr -d ', ' | tr a-f A-F)
[ ${#LTK} -eq 32 ] || die "Unexpected LTK length in the Windows registry."
ENCSIZE=$((16#$(regval "$VALS" KeyLength)))
EDIV=$((16#$(regval "$VALS" EDIV)))
# ERand is a little-endian qword: reverse the bytes, then hex -> unsigned dec.
RAND=$(printf '%u' "0x$(regval "$VALS" ERand | tr ',' '\n' | tac | tr -d '\n')")
# EDIV = Rand = 0 means LE Secure Connections: one key for both directions.
SC=0; [ "$EDIV" -eq 0 ] && [ "$RAND" = 0 ] && SC=1

TMP=$(mktemp "$INFO.XXXXXX")
trap 'rm -f "$TMP"' EXIT
awk -v ltk="$LTK" -v enc="$ENCSIZE" -v ediv="$EDIV" -v erand="$RAND" -v sc="$SC" '
    /^\[/ { sec = $0; if (sec == "[LongTermKey]") seen = 1 }
    sec == "[LongTermKey]" && /^Key=/     { print "Key=" ltk; next }
    sec == "[LongTermKey]" && /^EncSize=/ { print "EncSize=" enc; next }
    sec == "[LongTermKey]" && /^EDiv=/    { print "EDiv=" ediv; next }
    sec == "[LongTermKey]" && /^Rand=/    { print "Rand=" erand; next }
    sc && (sec == "[PeripheralLongTermKey]" || sec == "[SlaveLongTermKey]") && /^Key=/ { print "Key=" ltk; next }
    { print }
    END {
        if (!seen) {
            # Authenticated: 0 = unauthenticated legacy, 2 = unauthenticated P-256 (SC)
            printf "\n[LongTermKey]\nKey=%s\nAuthenticated=%d\nEncSize=%d\nEDiv=%d\nRand=%s\n", ltk, (sc ? 2 : 0), enc, ediv, erand
        }
    }
' "$INFO" > "$TMP"

if cmp -s "$INFO" "$TMP"; then
    echo ">> Linux already has the same key as Windows — nothing to do."
    echo "   If the device still fails, it was paired with a third host since; re-pair in"
    echo "   Windows and run this script again."
    exit 0
fi

BACKUP="$INFO.bak-$(date +%Y%m%d-%H%M%S)"
cp -p "$INFO" "$BACKUP"
chmod --reference="$INFO" "$TMP"
chown --reference="$INFO" "$TMP"
mv "$TMP" "$INFO"
trap - EXIT
echo ">> Updated the bond in $INFO (backup: $BACKUP)"

if [ "$BLUEZ_DIR" = /var/lib/bluetooth ]; then
    echo ">> Restarting bluetooth.service (other Bluetooth devices reconnect in a moment)"
    systemctl restart bluetooth.service
fi

echo
echo ">> Done. Turn the device on (Xbox button) — it should connect and stay connected."
echo "   Do not re-pair it in either OS afterwards, or the keys diverge again."
