# System Tray (Drag Reorder) — Standalone KDE Plasma 6 Plugin

[简体中文](./README.md) | English

A standalone KDE Plasma 6 System Tray widget (`io.github.dragtray.systemtray`) that brings Windows 11-style direct left-click drag-and-drop icon reordering to your panel.

> For building from source, running tests, and syncing with upstream KDE updates, see [DEVELOPMENT.md](./DEVELOPMENT.md).

---

## Features

- **Built on Official Upstream Code (Not a Rewrite)**: Based directly on KDE Plasma's official `systemtray` source with minimal incremental patches, tracked via a dedicated `upstream` branch and sync script so you keep 100% native look, feel, and upstream bug fixes.
- **Direct Left-Click Drag Reordering**: Press and drag any tray icon past the system drag threshold to reorder freely — works for both built-in Plasma applets (Volume, Network, Notifications, Clipboard, etc.) and third-party StatusNotifierItem apps.
- **Translucent Drag Ghost**: Displays a semi-transparent (0.75 opacity) icon ghost following the pointer with proper HiDPI scaling and cursor hotspot, rendered cleanly even outside panel bounds.
- **Smooth Live Displacement Preview**: Other icons smoothly animate out of the way to preview the drop slot, supporting horizontal, vertical, multi-row, reversed order, and RTL layouts with anti-jitter hysteresis.
- **Persistent Order**: Saves the custom order on drop and restores it across Plasma restarts, while preserving the positions of hidden and offline items.
- **Forgiving Edge Drops and Easy Cancel**: Preview and drop within roughly two icon cells beyond the tray edges. Press `Esc` or release beyond that range to cancel and restore the previous order.
- **Non-Invasive User Install**: Installed as an independent widget in your home directory — no `sudo` required, never overwrites `/usr/lib64` system files.
- **Automatic Conflict Standby**: Automatically stands by if another System Tray or external `org.freedesktop.Notifications` D-Bus owner is active, and activates immediately once the default System Tray is removed.
- **Zero Input Regressions**: Normal left-click (including collapsing an open popup), right-click context menu, middle-click, mouse wheel, and keyboard Tab navigation all work as expected.

---

## Prebuilt Release Requirements

The prebuilt binary in [Releases](https://github.com/xiaowine/plasma-drag-systemtray/releases/latest) targets:

- **Architecture**: `x86_64`
- **KDE Plasma**: `6.8.x`
- **Qt**: `6.11.x`
- **glibc**: `>= 2.38`
- **Session**: `systemd --user` (`plasma-plasmashell.service`)

> If your distro ships a different Qt or Plasma version, please build from source following [DEVELOPMENT.md](./DEVELOPMENT.md).

---

## Quick Installation

### 1. Download from Releases & Install (no `sudo`)

Download `plasma-drag-systemtray-1.0.0-x86_64.tar.gz` from [GitHub Releases](https://github.com/xiaowine/plasma-drag-systemtray/releases/latest), or run:

```bash
curl -LO https://github.com/xiaowine/plasma-drag-systemtray/releases/download/v1.0.0/plasma-drag-systemtray-1.0.0-x86_64.tar.gz
tar -xzf plasma-drag-systemtray-1.0.0-x86_64.tar.gz
cd plasma-drag-systemtray
./install.sh
```

The installer checks library compatibility, installs the plugin under `~/.local/share/plasma-drag-systemtray/`, links system locale `.mo` translations automatically, and restarts `plasmashell`.

### 2. Switch to This Widget on Your Panel

1. Right-click your panel → **Enter Edit Mode**
2. Remove the default **System Tray**
3. Click **Add Widgets** → search for and add **System Tray (Drag Reorder)**

> If you add this widget before removing the default System Tray, it will safely display a standby warning icon to avoid D-Bus conflicts, and activate automatically as soon as the default System Tray is removed.

---

## Uninstall

```bash
./uninstall.sh
```

Then re-add the default **System Tray** widget from your panel's **Add Widgets** menu.

---

## FAQ

### Q: How do I reset back to automatic default ordering?
Open `~/.config/plasma-org.kde.plasma.desktop-appletsrc`, locate the `io.github.dragtray.systemtray` section, remove `manualIconOrder` and `iconOrder` (or set `manualIconOrder=false`), then restart the shell:
```bash
systemctl --user restart plasma-plasmashell.service
```

### Q: Why does the widget show a warning icon?
Another System Tray (such as the default one) or an external process owning `org.freedesktop.Notifications` is still active. Remove the default System Tray from your panel and this widget will activate automatically.

### Q: `install.sh` reports missing shared libraries?
Your Qt or Plasma major/minor version differs from the prebuilt binary. Please build from source using the instructions in [DEVELOPMENT.md](./DEVELOPMENT.md).
