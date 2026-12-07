# 开发者与维护指南（DEVELOPMENT）

本文档面向需要**从源码编译、运行测试、跟随 KDE 上游更新或二次开发**的开发者。普通用户安装说明请见 [README.md](./README.md)。

---

## 项目结构

本仓库仅包含 KDE `plasma-workspace` 中与系统托盘直接相关的文件（不含其他桌面组件），自包含编译：

```text
.
├── CMakeLists.txt                # 独立插件构建入口（目标：io.github.dragtray.systemtray.so）
├── src/                          # 源自 upstream applets/systemtray/ + 必要头文件
│   ├── qml/                      # 托盘 QML 界面与拖拽交互（main.qml / AbstractItem.qml 等）
│   ├── dbus/                     # org.freedesktop.DBus.Properties.xml
│   ├── systemtray.{h,cpp}        # Containment 入口、原生 QDrag 虚影、D-Bus 冲突监听
│   ├── sortedsystemtraymodel.*   # 手动排序模型、隐藏/离线项合并、重复 ID 处理
│   ├── systemtraysettings.*      # manualIconOrder / iconOrder 持久化
│   └── metadata.json             # 独立插件元数据（CustomEmbedded Containment）
├── third_party/libdbusmenuqt/    # 内联自 plasma-workspace/libdbusmenuqt
├── autotests/                    # 单元测试（systemtraymodeltest / sortedsystemtraymodeltest）
├── scripts/
│   └── sync-upstream.sh          # 仅稀疏拉取上游托盘相关目录并同步到 upstream 分支
├── install.sh / uninstall.sh     # 用户级安装与卸载脚本
└── prebuilt/                     # （.gitignore 忽略）本地存放 strip 后的预编译 .so
```

---

## Git 分支与上游同步策略

仓库采用 **`upstream` + `main`** 双分支结构，清晰隔离 KDE 官方代码与本地改动：

- **`upstream` 分支**：仅存放来自 `KDE/plasma-workspace` 指定 tag（如 `v6.8.4`）的原始未修改托盘文件。
- **`main` 分支**：基于 `upstream`，按功能拆分少量干净提交：
  1. 拖拽排序核心改动（`main.xml`、排序模型、设置持久化、QML 预览与交互、单元测试）
  2. 独立插件化封装（独立 CMake、`metadata.json`、D-Bus 冲突监听、去除 `Qt::GuiPrivate`、安装脚本与文档）

### 查看相对上游的全部改动

```bash
git diff upstream..main
```

### 跟随 KDE 新版本更新（如 `v6.8.5` / `v6.9.0`）

```bash
# 1. 仅稀疏拉取 KDE/plasma-workspace 新 tag 的托盘相关目录并更新 upstream 分支
./scripts/sync-upstream.sh v6.9.0

# 2. 将本地改动变基到新版上游（保留完整三方合并上下文）
git rebase upstream
```

若上游同时改动了相同区域，解决冲突后执行 `git rebase --continue`，再重新编译和测试。

---

## 编译与测试

### 依赖项（以 Fedora 为例）

```bash
sudo dnf install -y gcc-c++ cmake ninja-build extra-cmake-modules \
  qt6-qtbase-devel qt6-qtdeclarative-devel \
  kf6-kconfig-devel kf6-kiconthemes-devel kf6-ki18n-devel \
  kf6-kio-devel kf6-kjobwidgets-devel kf6-kservice-devel \
  kf6-kitemmodels-devel kf6-kwindowsystem-devel kf6-kxmlgui-devel \
  kf6-kstatusnotifieritem-devel libplasma-devel \
  kf6-kdeclarative kf6-kirigami kf6-ksvg
```

### 构建与运行单元测试

```bash
cmake -B build -G Ninja -DBUILD_TESTING=ON -DCMAKE_BUILD_TYPE=RelWithDebInfo
cmake --build build -j
QT_QPA_PLATFORM=offscreen ctest --test-dir build --output-on-failure -V
```

### 隔离窗口调试（不影响当前桌面）

```bash
mkdir -p /tmp/dragtray-debug-cfg
QT_PLUGIN_PATH="$PWD/build/bin:/usr/lib64/qt6/plugins" \
XDG_CONFIG_HOME=/tmp/dragtray-debug-cfg \
QT_LOGGING_RULES="kde.dragtray.debug=true;kde.dragtray.info=true" \
plasmawindowed io.github.dragtray.systemtray
```

> 注意：在已运行系统托盘的桌面会话中启动 `plasmawindowed` 时，若 `org.freedesktop.Notifications` 归属 `plasmashell` 进程（与 `plasmawindowed` 不同 PID），独立托盘会正常进入 D-Bus 冲突待机并输出日志。

---

## 打包发布流程

```bash
mkdir -p prebuilt
cp -f build/bin/plasma/applets/io.github.dragtray.systemtray.so prebuilt/
strip --strip-unneeded prebuilt/io.github.dragtray.systemtray.so

# 打包（排除 .git 与 build）
tar --exclude='.git' --exclude='build' -czf ../plasma-drag-systemtray-1.0.0-x86_64.tar.gz -C .. plasma-drag-systemtray
sha256sum ../plasma-drag-systemtray-1.0.0-x86_64.tar.gz > ../plasma-drag-systemtray-1.0.0-x86_64.tar.gz.sha256
```

---

## 关键设计说明

- **配置兼容上游**：复用 `manualIconOrder`（Bool）与 `iconOrder`（StringList），首次拖拽后启用手动排序；保存可见顺序时通过 `SortedSystemTrayModel::mergeVisibleOrder` 保留隐藏与未运行应用的顺序。
- **运行时身份与重复 ID**：拖动期间通过 `sni:<DataEngineSource>` / `plasmoid:<itemId>` 区分同应用的多个相同 `itemId` 图标；持久化仅写入 `itemId`，不写入临时 D-Bus 服务名。
- **拖拽防误触与边缘容错**：可见托盘项顶部覆盖仅处理 `Qt.LeftButton`、`hoverEnabled: false` 的 `MouseArea`，超过 `startDragDistance()` 启动原生 `QDrag`；拖动期间通过透明的临时原生窗口扩大接收范围（约两个图标格），越过首尾直接预览至第一或最后一项。按 Esc 或离开扩展范围松手仍可取消。非拖拽点击在释放时转发并保留 `wasExpandedOnPress` 折叠状态。
- **D-Bus 与双托盘冲突检测**：监听同进程 `corona()->containments()` 的 `destroyedChanged` / `destroyed` 信号，同时对 `org.freedesktop.Notifications` 仅在归属其他 PID 时判定为外部冲突，避免 `plasmashell` 自身持有通知服务导致误判。
- **ABI 说明**：代码本身不依赖 `Qt::GuiPrivate`，但 `plasma_add_applet` 的 `qmlcachegen` 会链接当前 Qt 小版本的 `Qt_6.x_PRIVATE_API`；因此升级 `plasma-workspace` 小版本无需重编，但升级 Qt 小版本或 `libPlasma` SONAME 后需重新执行 `cmake --build`。
