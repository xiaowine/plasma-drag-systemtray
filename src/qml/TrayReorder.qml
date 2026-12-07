// SPDX-License-Identifier: LGPL-2.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQml.Models
import org.kde.plasma.core as PlasmaCore

import "ReorderGeometry.js" as ReorderGeometry

Item {
    id: reorder

    required property GridView grid
    required property DelegateModel delegateModel
    required property QtObject applet
    required property SystemTrayState trayState
    required property bool vertical

    readonly property string trayInstanceId: "systray-" + applet.id + "-" + Math.random().toString(36).slice(2)
    property bool active: false
    property string draggedRuntimeKey: ""
    property bool dropAccepted: false

    function runtimeKeyForModel(modelData): string {
        if (!modelData) {
            return "";
        }
        if (modelData.itemType === "StatusNotifier") {
            return "sni:" + (modelData.DataEngineSource || modelData.itemId || "");
        }
        if (modelData.itemType === "Plasmoid") {
            return "plasmoid:" + (modelData.itemId ?? "");
        }
        if (modelData.itemType === "BackgroundApp") {
            return "bg:" + (modelData.itemId ?? "");
        }
        return (modelData.itemType ?? "") + ":" + (modelData.itemId ?? "");
    }

    function findVisualIndexByRuntimeKey(runtimeKey: string): int {
        if (!runtimeKey) {
            return -1;
        }
        const count = delegateModel.items.count;
        for (let i = 0; i < count; ++i) {
            const entry = delegateModel.items.get(i);
            if (entry && runtimeKeyForModel(entry.model) === runtimeKey) {
                return i;
            }
        }
        return -1;
    }

    function restoreVisualOrder(): void {
        const count = delegateModel.items.count;
        for (let i = 1; i < count; ++i) {
            const entryI = delegateModel.items.get(i);
            const rowI = entryI && entryI.model ? entryI.model.index : i;
            let j = i;
            while (j > 0) {
                const entryPrev = delegateModel.items.get(j - 1);
                const rowPrev = entryPrev && entryPrev.model ? entryPrev.model.index : (j - 1);
                if (rowPrev <= rowI) {
                    break;
                }
                j--;
            }
            if (j !== i) {
                delegateModel.items.move(i, j, 1);
            }
        }
        Qt.callLater(grid.updateStackingOrder);
    }

    function updatePreviewForPoint(px: real, py: real): void {
        if (!active) {
            return;
        }
        const currentIdx = findVisualIndexByRuntimeKey(draggedRuntimeKey);
        if (currentIdx < 0) {
            restoreVisualOrder();
            return;
        }
        const targetIdx = ReorderGeometry.targetIndex(px, py, currentIdx, delegateModel.items.count, grid,
            vertical, grid.effectiveLayoutDirection === Qt.RightToLeft,
            grid.verticalLayoutDirection === GridView.BottomToTop);
        if (targetIdx >= 0 && targetIdx !== currentIdx) {
            delegateModel.items.move(currentIdx, targetIdx, 1);
        }
    }

    function startNativeDrag(sourceItem: Item, grabResult: var, hotSpot: point, runtimeKey: string, itemId: string): void {
        // Native drag events stop at the bounds of the receiving window. Use a
        // temporary surface around the grid instead of polling global cursor state.
        const margin = 2 * Math.max(grid.cellWidth, grid.cellHeight);
        const topLeft = grid.mapToGlobal(-margin, -margin);
        const bottomRight = grid.mapToGlobal(grid.width + margin, grid.height + margin);
        const screenLeft = grid.Screen.virtualX;
        const screenTop = grid.Screen.virtualY;
        dropSurface.x = Math.max(screenLeft, Math.floor(topLeft.x));
        dropSurface.y = Math.max(screenTop, Math.floor(topLeft.y));
        outsideDropArea.width = Math.max(1, Math.min(screenLeft + grid.Screen.width, Math.ceil(bottomRight.x)) - dropSurface.x);
        outsideDropArea.height = Math.max(1, Math.min(screenTop + grid.Screen.height, Math.ceil(bottomRight.y)) - dropSurface.y);
        dropSurface.visible = true;

        let accepted = false;
        try {
            accepted = applet.startItemDrag(sourceItem, grabResult, hotSpot, trayInstanceId, runtimeKey, itemId);
        } finally {
            dropSurface.visible = false;
            if (accepted && dropAccepted && findVisualIndexByRuntimeKey(runtimeKey) >= 0) {
                commitDrag();
            } else {
                cancelDrag();
            }
        }
    }

    function beginDrag(sourceItem: Item, iconContainer: Item, hotSpot: point, runtimeKey: string, itemId: string): void {
        if (active || !sourceItem || !iconContainer || !runtimeKey) {
            return;
        }
        if (trayState.expanded) {
            trayState.expanded = false;
        }

        active = true;
        draggedRuntimeKey = runtimeKey;
        dropAccepted = false;

        const dpr = sourceItem.Window.window ? sourceItem.Window.window.devicePixelRatio : 1;
        const grabW = Math.max(1, Math.round(iconContainer.width * dpr));
        const grabH = Math.max(1, Math.round(iconContainer.height * dpr));
        const grabbed = iconContainer.grabToImage(result => {
            if (!active || draggedRuntimeKey !== runtimeKey || findVisualIndexByRuntimeKey(runtimeKey) < 0) {
                cancelDrag();
                return;
            }
            startNativeDrag(sourceItem, result, hotSpot, runtimeKey, itemId);
        }, Qt.size(grabW, grabH));

        if (!grabbed) {
            startNativeDrag(sourceItem, null, hotSpot, runtimeKey, itemId);
        }
    }

    function commitDrag(): void {
        const visibleItemIds = [];
        const visibleRuntimeKeys = [];
        const count = delegateModel.items.count;
        for (let i = 0; i < count; ++i) {
            const entry = delegateModel.items.get(i);
            if (entry && entry.model) {
                visibleItemIds.push(entry.model.itemId ?? "");
                visibleRuntimeKeys.push(runtimeKeyForModel(entry.model));
            }
        }

        active = false;
        draggedRuntimeKey = "";
        dropAccepted = false;
        applet.commitVisibleIconOrder(visibleItemIds, visibleRuntimeKeys);
        Qt.callLater(restoreVisualOrder);
    }

    function cancelDrag(): void {
        active = false;
        draggedRuntimeKey = "";
        dropAccepted = false;
        restoreVisualOrder();
    }

    function clearPreviewIfOutside(): void {
        if (active && !dropAccepted && !insideDropArea.containsDrag && !outsideDropArea.containsDrag) {
            restoreVisualOrder();
        }
    }

    component ReorderDropArea: DropArea {
        id: area
        keys: ["application/x-kde-plasma-systemtray-reorder"]

        function isOwnDrag(drag): bool {
            if (!reorder.active) {
                return false;
            }
            const raw = drag.getDataAsString("application/x-kde-plasma-systemtray-reorder");
            if (!raw) {
                return false;
            }
            try {
                const data = JSON.parse(raw);
                return data.trayInstanceId === reorder.trayInstanceId && data.runtimeKey === reorder.draggedRuntimeKey;
            } catch (e) {
                return false;
            }
        }

        function updatePreview(drag): void {
            const point = reorder.grid.mapFromItem(area, drag.x, drag.y);
            reorder.updatePreviewForPoint(point.x, point.y);
        }

        onEntered: drag => {
            drag.accepted = isOwnDrag(drag);
            if (drag.accepted) {
                updatePreview(drag);
            }
        }
        onPositionChanged: drag => {
            drag.accepted = isOwnDrag(drag);
            if (drag.accepted) {
                updatePreview(drag);
            }
        }
        onExited: Qt.callLater(reorder.clearPreviewIfOutside)
        onDropped: drop => {
            if (!isOwnDrag(drop)) {
                drop.accepted = false;
                return;
            }
            updatePreview(drop);
            reorder.dropAccepted = true;
            drop.accept(Qt.MoveAction);
        }
    }

    // Keep the original panel drop target; the extra surface extends it only
    // while dragging and never affects normal input.
    ReorderDropArea {
        id: insideDropArea
        parent: reorder.grid
        anchors.fill: parent
    }

    PlasmaCore.Dialog {
        id: dropSurface
        type: PlasmaCore.Dialog.AppletPopup
        flags: Qt.WindowDoesNotAcceptFocus | Qt.WindowStaysOnTopHint
        location: PlasmaCore.Types.Floating
        backgroundHints: PlasmaCore.Dialog.NoBackground
        transientParent: reorder.grid.Window.window
        visible: false

        mainItem: ReorderDropArea {
            id: outsideDropArea
        }
    }
}
