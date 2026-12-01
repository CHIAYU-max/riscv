#!/usr/bin/env bash
# Makes the board's USB-JTAG visible in WSL. Used by make prog, which passes the id for BOARD (USB_ID in the
# Makefile): Digilent FTDI 0403:6010 on the Basys3 and Nexys A7; the ZedBoard's id is not checked yet (find it
# with usbipd list and set USB_ID). Usage: attach_usb.sh [vendor:product]. Already visible: nothing to do. Otherwise attaches it with usbipd-win (Windows),
# which WSL can run directly. The one-time `usbipd bind` needs an administrator PowerShell, so it is not done here.
set -euo pipefail
ID=${1:-0403:6010}

if lsusb | grep -qi "$ID"; then
    exit 0
fi

if ! command -v usbipd.exe >/dev/null; then
    echo "attach_usb: board not visible in WSL and usbipd.exe not found (install usbipd-win in Windows)" >&2
    exit 1
fi

echo "attach_usb: attaching $ID to WSL with usbipd"
if ! usbipd.exe attach --wsl --hardware-id "$ID"; then
    cat >&2 <<EOF
attach_usb: usbipd attach failed. If the board is plugged in, it is probably not shared yet: in an
administrator PowerShell run once per board
    usbipd list                    (find the bus id of the board's JTAG, e.g. "USB Serial Converter A, B")
    usbipd bind --busid <id>
then run make prog again.
EOF
    exit 1
fi

for _ in $(seq 20); do
    lsusb | grep -qi "$ID" && exit 0
    sleep 0.5
done
echo "attach_usb: attached, but $ID did not show up in WSL within 10 s" >&2
exit 1
