#!/bin/sh
# Install or remove asus-kbd-breathe.
#   sudo ./install.sh            install
#   sudo ./install.sh uninstall  remove everything this script installed
set -eu

here=$(cd "$(dirname "$0")" && pwd)
HELPER=/usr/local/libexec/asus-kbd-breathe
COMMAND=/usr/local/bin/kbd-breathe
UNIT=/etc/systemd/system/asus-kbd-breathe.service
RULE=/etc/polkit-1/rules.d/50-asus-kbd-breathe.rules
FADE_UNIT=/etc/systemd/system/asus-kbd-fade.service
SLEEP_HOOK=/usr/lib/systemd/system-sleep/asus-kbd-fade

action=${1:-install}
if [ "$(id -u)" -ne 0 ]; then
	echo "Please run this with sudo:  sudo ./install.sh $action"
	exit 1
fi

case "$action" in
install)
	if ! command -v python3 >/dev/null 2>&1; then
		echo "python3 is required. Install it first."
		exit 1
	fi
	install -Dm755 "$here/asus-kbd-breathe" "$HELPER"
	install -Dm755 "$here/kbd-breathe" "$COMMAND"
	install -Dm644 "$here/systemd/asus-kbd-breathe.service" "$UNIT"
	install -Dm644 "$here/polkit/50-asus-kbd-breathe.rules" "$RULE"
	install -Dm644 "$here/systemd/asus-kbd-fade.service" "$FADE_UNIT"
	install -Dm755 "$here/systemd/system-sleep/asus-kbd-fade" "$SLEEP_HOOK"
	systemctl daemon-reload
	systemctl try-restart asus-kbd-fade.service
	echo "Installed."
	echo
	if [ ! -d /sys/module/acpi_call ] && ! modinfo acpi_call >/dev/null 2>&1; then
		echo "One more step: install the acpi_call kernel module."
		echo "  Arch:          sudo pacman -S acpi_call   (other kernels: acpi_call-dkms)"
		echo "  Debian/Ubuntu: sudo apt install acpi-call-dkms"
		echo
	fi
	python3 -IB "$HELPER" status || true
	echo
	echo "Try it:  kbd-breathe on     Stop it:  kbd-breathe off"
	if ! systemctl is-enabled --quiet asus-kbd-fade.service; then
		echo "Smooth Fn+F4 fades (optional):  sudo systemctl enable --now asus-kbd-fade"
	fi
	;;
uninstall)
	systemctl disable --now asus-kbd-fade.service 2>/dev/null || true
	systemctl stop asus-kbd-breathe.service 2>/dev/null || true
	rm -f "$SLEEP_HOOK" "$FADE_UNIT" "$RULE" "$UNIT" "$COMMAND" "$HELPER"
	rmdir /usr/local/libexec 2>/dev/null || true
	systemctl daemon-reload
	echo "Removed asus-kbd-breathe."
	;;
*)
	echo "usage: sudo ./install.sh [install|uninstall]"
	exit 2
	;;
esac
