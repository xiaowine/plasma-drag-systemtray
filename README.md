# 系统托盘（拖拽排序）— KDE Plasma 6 独立插件

简体中文 | [English](./README.en.md)

一个独立的 KDE Plasma 6 系统托盘小部件（`io.github.dragtray.systemtray`），提供类似 Windows 11 的左键直接拖拽排序体验。

> 开发者、二次编译与上游 KDE 同步指南请查看 [DEVELOPMENT.md](./DEVELOPMENT.md)。

---

## 核心特性

- **基于官方源码、紧跟 KDE 上游**：并非另起炉灶重写，而是直接基于 KDE Plasma 官方 `systemtray` 源码做最小增量修改，通过独立 `upstream` 分支与同步脚本紧跟上游修复与特性，完整保留原生外观与全部官方能力。
- **左键直接拖拽排序**：在任务栏托盘中按住左键超过系统拖拽阈值即可自由拖动，覆盖内置 Plasma 小部件（音量、网络、通知、剪贴板等）和第三方应用图标。
- **半透明虚影跟手**：拖动时显示半透明（0.75）图标虚影，自动适配 HiDPI 与鼠标按压热点，可拖出面板边界。
- **实时平滑让位**：拖动过程中其他图标平滑让位预览插入位置，支持横向、纵向、多行、反转排列与 RTL，并带防抖处理。
- **顺序持久化**：松手后保存顺序，重启 Plasma 后自动恢复，同时保留隐藏图标与未运行应用的顺序记录。
- **首尾拖拽容错与随时取消**：拖到托盘边缘外约两个图标格的范围内仍可预览并松手排序；按 `Esc` 或拖离该范围松手可取消操作，自动恢复原顺序。
- **不覆盖官方组件**：以独立小部件形式安装到用户目录，无需 `sudo`，不修改系统 `/usr/lib64` 文件。
- **冲突自动避让**：检测到任务栏已有其他系统托盘或外部 D-Bus 通知服务时自动待机，移除默认系统托盘后立即自动启用。
- **既有交互无回归**：普通左键点击（含折叠已展开弹窗）、右键菜单、中键、滚轮和键盘 Tab 导航均保持正常。

---

## 适用环境（预编译 Release）

[Releases](https://github.com/xiaowine/plasma-drag-systemtray/releases/latest) 中附带的预编译插件适用于：

- **CPU 架构**：`x86_64`
- **KDE Plasma**：`6.8.x`
- **Qt**：`6.11.x`
- **glibc**：`>= 2.38`
- **桌面管理**：`systemd --user`（`plasma-plasmashell.service`）

> 若您的系统 Qt 或 Plasma 版本不同，可参考 [DEVELOPMENT.md](./DEVELOPMENT.md) 从源码快速编译。

---

## 快速安装

### 1. 从 Releases 下载并安装（无需 `sudo`）

前往 [GitHub Releases](https://github.com/xiaowine/plasma-drag-systemtray/releases/latest) 下载 `plasma-drag-systemtray-1.0.0-x86_64.tar.gz`，或直接执行：

```bash
curl -LO https://github.com/xiaowine/plasma-drag-systemtray/releases/download/v1.0.0/plasma-drag-systemtray-1.0.0-x86_64.tar.gz
tar -xzf plasma-drag-systemtray-1.0.0-x86_64.tar.gz
cd plasma-drag-systemtray
./install.sh
```

安装脚本会自动检查依赖、安装用户级插件、自动链接系统自带的多语言翻译文件（如简体中文），并重启 `plasmashell`。

### 2. 在任务栏切换为本插件

1. 右键任务栏面板 → **进入编辑模式**
2. 移除默认的 **系统托盘**
3. 点击 **添加部件** → 搜索并添加 **系统托盘（拖拽排序）**

> 如果先添加了本插件、后移除默认系统托盘：本插件会先显示一个待机感叹号图标以避免 D-Bus 冲突；一旦移除默认系统托盘，它会自动启用并显示所有托盘图标。

---

## 卸载与恢复

```bash
./uninstall.sh
```

卸载后，右键任务栏 → **进入编辑模式** → **添加部件**，重新添加系统默认的 **系统托盘** 即可。

---

## 常见问题

### Q：拖乱了想恢复默认自动排序怎么办？
打开 `~/.config/plasma-org.kde.plasma.desktop-appletsrc`，找到 `io.github.dragtray.systemtray` 对应的配置节，删除 `manualIconOrder` 与 `iconOrder` 两行（或将 `manualIconOrder=true` 改为 `false`），再重启面板：
```bash
systemctl --user restart plasma-plasmashell.service
```

### Q：为什么面板上显示一个感叹号图标？
表示当前系统中仍有另一个系统托盘（例如默认“系统托盘”）或其他进程占用了 `org.freedesktop.Notifications` D-Bus 服务。将默认“系统托盘”从面板移除后，本插件会自动解除待机并正常工作。

### Q：安装脚本提示缺少动态库依赖怎么办？
说明当前系统的 Qt 或 Plasma 大版本与预编译二进制不匹配，请按照 [DEVELOPMENT.md](./DEVELOPMENT.md) 中的编译步骤在本机或容器内重新编译。
