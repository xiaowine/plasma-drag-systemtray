#!/usr/bin/env bash
set -euo pipefail

# Sync ONLY the systemtray-related files from KDE/plasma-workspace into the `upstream` branch,
# then optionally rebase `main` on top of `upstream` to keep all local changes cleanly.
#
# Usage:
#   ./scripts/sync-upstream.sh v6.8.5
#   ./scripts/sync-upstream.sh master

if [[ $# -lt 1 ]]; then
    echo "用法: $0 <plasma-workspace-tag-or-branch> [repo-url]" >&2
    echo "示例: $0 v6.8.5" >&2
    exit 1
fi

REF="$1"
REPO_URL="${2:-https://github.com/KDE/plasma-workspace.git}"
ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"

cd "$ROOT_DIR"

if [[ -n "$(git status --porcelain)" ]]; then
    echo "错误：当前工作区有未提交改动，请先 commit 或 stash。" >&2
    exit 1
fi

ORIG_BRANCH="$(git rev-parse --abbrev-ref HEAD)"
TMP_DIR="$(mktemp -d /tmp/plasma-workspace-sparse.XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "==> 稀疏拉取 KDE/plasma-workspace ($REF) 的系统托盘相关目录..."
git clone --depth 1 --branch "$REF" --filter=blob:none --sparse "$REPO_URL" "$TMP_DIR"
git -C "$TMP_DIR" sparse-checkout set --no-cone \
    /applets/systemtray \
    /libdbusmenuqt \
    /statusnotifierwatcher/systemtraytypedefs.h \
    /libkmpris/dbus/org.freedesktop.DBus.Properties.xml

UPSTREAM_SHA="$(git -C "$TMP_DIR" rev-parse --short HEAD)"
echo "    上游提交：$REF ($UPSTREAM_SHA)"

echo "==> 更新 upstream 分支..."
git checkout upstream

# 清空旧上游追踪文件（保留 .git）
git rm -rfq --ignore-unmatch src third_party autotests
mkdir -p src/qml src/dbus third_party/libdbusmenuqt autotests

cp -a "$TMP_DIR"/applets/systemtray/*.cpp "$TMP_DIR"/applets/systemtray/*.h \
      "$TMP_DIR"/applets/systemtray/main.xml "$TMP_DIR"/applets/systemtray/metadata.json src/
cp -a "$TMP_DIR"/applets/systemtray/qml/*.qml src/qml/
cp -a "$TMP_DIR"/statusnotifierwatcher/systemtraytypedefs.h src/
cp -a "$TMP_DIR"/libkmpris/dbus/org.freedesktop.DBus.Properties.xml src/dbus/
cp -a "$TMP_DIR"/libdbusmenuqt/*.cpp "$TMP_DIR"/libdbusmenuqt/*.h \
      "$TMP_DIR"/libdbusmenuqt/com.canonical.dbusmenu.xml third_party/libdbusmenuqt/
if [[ -d "$TMP_DIR/applets/systemtray/autotests" ]]; then
    cp -a "$TMP_DIR"/applets/systemtray/autotests/*.cpp "$TMP_DIR"/applets/systemtray/autotests/data autotests/ 2>/dev/null || true
fi

git add -A
if git diff --cached --quiet; then
    echo "==> upstream 无变化（已是最新）。"
else
    git commit -m "chore: sync upstream KDE plasma-workspace $REF ($UPSTREAM_SHA)"
    echo "==> upstream 已更新至 $REF ($UPSTREAM_SHA)。"
fi

git checkout "$ORIG_BRANCH"
echo ""
echo "同步完成！下一步将本地改动变基到最新上游："
echo "  git rebase upstream"
echo "如遇冲突，解决后执行 git rebase --continue，再重新编译："
echo "  cmake -B build -G Ninja && cmake --build build -j && ./install.sh"
