#!/usr/bin/env bash
set -euo pipefail

rm -f "$HOME/.config/systemd/user/plasma-plasmashell.service.d/95-plasma-drag-systemtray.conf"
rm -rf "$HOME/.local/share/plasma-drag-systemtray"
rm -f "$HOME"/.local/share/locale/*/LC_MESSAGES/plasma_applet_io.github.dragtray.systemtray.mo

systemctl --user daemon-reload
systemctl --user restart plasma-plasmashell.service

echo "已卸载独立插件 io.github.dragtray.systemtray。"
echo "如需使用官方托盘，请在面板“添加部件”中重新添加默认“系统托盘”。"
