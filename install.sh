#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SO_SRC="$SCRIPT_DIR/prebuilt/io.github.dragtray.systemtray.so"
if [[ ! -f "$SO_SRC" ]]; then
    SO_SRC="$SCRIPT_DIR/build/bin/plasma/applets/io.github.dragtray.systemtray.so"
fi

INSTALL_DIR="$HOME/.local/share/plasma-drag-systemtray/qt6/plugins/plasma/applets"
DROPIN_DIR="$HOME/.config/systemd/user/plasma-plasmashell.service.d"
DROPIN_FILE="$DROPIN_DIR/95-plasma-drag-systemtray.conf"

echo "==> 检查环境与依赖..."
if [[ "$(uname -m)" != "x86_64" ]]; then
    echo "错误：预编译插件仅支持 x86_64，请使用 CMake 从本目录源码编译。" >&2
    exit 1
fi

if [[ ! -f "$SO_SRC" ]]; then
    echo "错误：未找到 io.github.dragtray.systemtray.so，请先编译。" >&2
    exit 1
fi

if ldd "$SO_SRC" 2>&1 | grep -q "not found"; then
    echo "错误：当前系统缺少动态库依赖（Qt/Plasma 大版本不匹配），请使用本目录源码重新编译：" >&2
    ldd "$SO_SRC" | grep "not found" >&2
    exit 1
fi

echo "==> 安装独立第三方插件 io.github.dragtray.systemtray ..."
mkdir -p "$INSTALL_DIR" "$DROPIN_DIR"
install -m 0755 "$SO_SRC" "$INSTALL_DIR/io.github.dragtray.systemtray.so"

# 链接系统自带的系统托盘多语言翻译文件，使设置界面与提示自动显示对应语言（如中文）
for mo in /usr/share/locale/*/LC_MESSAGES/plasma_applet_org.kde.plasma.systemtray.mo; do
    if [[ -f "$mo" ]]; then
        lang="$(basename "$(dirname "$(dirname "$mo")")")"
        mkdir -p "$HOME/.local/share/locale/$lang/LC_MESSAGES"
        ln -sf "$mo" "$HOME/.local/share/locale/$lang/LC_MESSAGES/plasma_applet_io.github.dragtray.systemtray.mo"
    fi
done

cat > "$DROPIN_FILE" <<'EOF'
[Service]
Environment=QT_PLUGIN_PATH=%h/.local/share/plasma-drag-systemtray/qt6/plugins:/usr/lib64/qt6/plugins:/usr/lib/qt6/plugins:/usr/lib/x86_64-linux-gnu/qt6/plugins
EOF

echo "==> 重载 systemd --user 并重启 plasmashell..."
systemctl --user daemon-reload
systemctl --user restart plasma-plasmashell.service

echo ""
echo "安装完成！不会修改或覆盖官方系统托盘。"
echo "使用方法："
echo "  1. 右键面板 -> 进入编辑模式"
echo "  2. 移除默认“系统托盘”，点击“添加部件”搜索并添加“系统托盘（拖拽排序）”"
echo "  （若在移除默认托盘前先添加本插件，它会监听 D-Bus 并自动待机，移除默认托盘后自动启用）"
