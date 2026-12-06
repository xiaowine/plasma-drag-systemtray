/*
    SPDX-FileCopyrightText: 2011 Marco Martin <mart@kde.org>
    SPDX-FileCopyrightText: 2020 Konrad Materka <materka@gmail.com>
    SPDX-FileCopyrightText: 2026 Nathaniel Krebs <areyoufeelingitnowmrkrebs@gmail.com>

    SPDX-License-Identifier: LGPL-2.0-or-later
*/
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQml.Models

import org.kde.draganddrop as DnD
import org.kde.kirigami as Kirigami
import org.kde.kitemmodels as KItemModels
import org.kde.ksvg as KSvg
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid

ContainmentItem {
    id: root

    readonly property bool vertical: Plasmoid.formFactor === PlasmaCore.Types.Vertical
    readonly property bool reverseLayout: Plasmoid.configuration.reverseIconOrder

    Layout.minimumWidth: vertical ? Kirigami.Units.iconSizes.small : mainLayout.implicitWidth + Kirigami.Units.smallSpacing
    Layout.minimumHeight: vertical ? mainLayout.implicitHeight + Kirigami.Units.smallSpacing : Kirigami.Units.iconSizes.small

    LayoutMirroring.enabled: !vertical && ((Application.layoutDirection === Qt.RightToLeft) !== reverseLayout)
    LayoutMirroring.childrenInherit: true

    readonly property alias systemTrayState: systemTrayState
    readonly property alias itemSize: tasksGrid.itemSize
    readonly property alias visibleLayout: tasksGrid
    readonly property alias hiddenLayout: expandedRepresentation.hiddenLayout
    readonly property bool oneRowOrColumn: tasksGrid.rowsOrColumns === 1

    readonly property alias hiddenModel: hiddenModel
    readonly property alias dragState: dragState
    readonly property string trayInstanceId: "systray-" + Plasmoid.id + "-" + Math.random().toString(36).slice(2)

    QtObject {
        id: dragState

        property bool active: false
        property string draggedRuntimeKey: ""
        property string draggedItemId: ""
        property bool dropAccepted: false
        property int lastTargetIndex: -1

        function runtimeKeyForModel(modelData): string {
            if (!modelData) {
                return "";
            }
            if (modelData.itemType === "StatusNotifier") {
                if (modelData.DataEngineSource) {
                    return "sni:" + modelData.DataEngineSource;
                }
                return "sni:" + (modelData.itemId ?? "");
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
            const count = visualModel.items.count;
            for (let i = 0; i < count; ++i) {
                const entry = visualModel.items.get(i);
                if (entry && runtimeKeyForModel(entry.model) === runtimeKey) {
                    return i;
                }
            }
            return -1;
        }

        function restoreVisualOrder(): void {
            const count = visualModel.items.count;
            for (let i = 1; i < count; ++i) {
                const entryI = visualModel.items.get(i);
                const rowI = entryI && entryI.model ? entryI.model.index : i;
                let j = i;
                while (j > 0) {
                    const entryPrev = visualModel.items.get(j - 1);
                    const rowPrev = entryPrev && entryPrev.model ? entryPrev.model.index : (j - 1);
                    if (rowPrev <= rowI) {
                        break;
                    }
                    j--;
                }
                if (j !== i) {
                    visualModel.items.move(i, j, 1);
                }
            }
            Qt.callLater(tasksGrid.updateStackingOrder);
        }

        function computeTargetIndex(px: real, py: real, currentIdx: int): int {
            const n = visualModel.items.count;
            if (n <= 1) {
                return 0;
            }

            const lanes = Math.max(1, tasksGrid.rowsOrColumns);
            const majorCount = Math.ceil(n / lanes);
            const cw = Math.max(1, tasksGrid.cellWidth);
            const ch = Math.max(1, tasksGrid.cellHeight);
            const isRtl = tasksGrid.effectiveLayoutDirection === Qt.RightToLeft;
            const isBottomToTop = tasksGrid.verticalLayoutDirection === GridView.BottomToTop;
            const hx = cw * 0.15;
            const hy = ch * 0.15;

            const atEdge = px <= 0 || px >= tasksGrid.width || py <= 0 || py >= tasksGrid.height;
            const cx = Math.max(0, Math.min(tasksGrid.width - 0.001, px));
            const cy = Math.max(0, Math.min(tasksGrid.height - 0.001, py));

            if (!root.vertical) {
                const effX = isRtl ? (tasksGrid.width - cx) : cx;
                const col = Math.max(0, Math.min(majorCount - 1, Math.floor(effX / cw)));
                const row = Math.max(0, Math.min(lanes - 1, Math.floor(cy / ch)));
                const rawIdx = Math.min(n - 1, col * lanes + row);
                if (rawIdx === currentIdx || atEdge) {
                    return rawIdx;
                }

                const curCol = Math.floor(currentIdx / lanes);
                const curRow = currentIdx % lanes;
                const inCellX = effX - col * cw;
                const inCellY = cy - row * ch;
                if ((col > curCol && inCellX < hx)
                    || (col < curCol && (cw - inCellX) < hx)
                    || (row > curRow && inCellY < hy)
                    || (row < curRow && (ch - inCellY) < hy)) {
                    return currentIdx;
                }
                return rawIdx;
            } else {
                const effX = isRtl ? (tasksGrid.width - cx) : cx;
                const effY = isBottomToTop ? (tasksGrid.height - cy) : cy;
                const col = Math.max(0, Math.min(lanes - 1, Math.floor(effX / cw)));
                const row = Math.max(0, Math.min(majorCount - 1, Math.floor(effY / ch)));
                const rawIdx = Math.min(n - 1, row * lanes + col);
                if (rawIdx === currentIdx || atEdge) {
                    return rawIdx;
                }

                const curCol = currentIdx % lanes;
                const curRow = Math.floor(currentIdx / lanes);
                const inCellX = effX - col * cw;
                const inCellY = effY - row * ch;
                if ((col > curCol && inCellX < hx)
                    || (col < curCol && (cw - inCellX) < hx)
                    || (row > curRow && inCellY < hy)
                    || (row < curRow && (ch - inCellY) < hy)) {
                    return currentIdx;
                }
                return rawIdx;
            }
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
            const targetIdx = computeTargetIndex(px, py, currentIdx);
            if (targetIdx >= 0 && targetIdx !== currentIdx) {
                visualModel.items.move(currentIdx, targetIdx, 1);
                lastTargetIndex = targetIdx;
            }
        }

        function beginDrag(sourceItem: Item, iconContainer: Item, hotSpot: point, runtimeKey: string, itemId: string): void {
            if (active || !sourceItem || !iconContainer || !runtimeKey) {
                return;
            }
            if (systemTrayState.expanded) {
                systemTrayState.expanded = false;
            }

            active = true;
            draggedRuntimeKey = runtimeKey;
            draggedItemId = itemId;
            dropAccepted = false;
            lastTargetIndex = findVisualIndexByRuntimeKey(runtimeKey);

            const dpr = sourceItem.Window.window ? sourceItem.Window.window.devicePixelRatio : 1;
            const grabW = Math.max(1, Math.round(iconContainer.width * dpr));
            const grabH = Math.max(1, Math.round(iconContainer.height * dpr));

            const grabbed = iconContainer.grabToImage(result => {
                if (!active || draggedRuntimeKey !== runtimeKey || findVisualIndexByRuntimeKey(runtimeKey) < 0) {
                    cancelDrag();
                    return;
                }

                const accepted = Plasmoid.startItemDrag(sourceItem, result, hotSpot, root.trayInstanceId, runtimeKey, itemId);
                if (accepted && dropAccepted && findVisualIndexByRuntimeKey(runtimeKey) >= 0) {
                    commitDrag();
                } else {
                    cancelDrag();
                }
            }, Qt.size(grabW, grabH));

            if (!grabbed) {
                const accepted = Plasmoid.startItemDrag(sourceItem, null, hotSpot, root.trayInstanceId, runtimeKey, itemId);
                if (accepted && dropAccepted && findVisualIndexByRuntimeKey(runtimeKey) >= 0) {
                    commitDrag();
                } else {
                    cancelDrag();
                }
            }
        }

        function commitDrag(): void {
            const visibleItemIds = [];
            const visibleRuntimeKeys = [];
            const count = visualModel.items.count;
            for (let i = 0; i < count; ++i) {
                const entry = visualModel.items.get(i);
                if (entry && entry.model) {
                    visibleItemIds.push(entry.model.itemId ?? "");
                    visibleRuntimeKeys.push(runtimeKeyForModel(entry.model));
                }
            }

            active = false;
            draggedRuntimeKey = "";
            draggedItemId = "";
            dropAccepted = false;
            lastTargetIndex = -1;

            Plasmoid.commitVisibleIconOrder(visibleItemIds, visibleRuntimeKeys);
            Qt.callLater(restoreVisualOrder);
        }

        function cancelDrag(): void {
            active = false;
            draggedRuntimeKey = "";
            draggedItemId = "";
            dropAccepted = false;
            lastTargetIndex = -1;
            restoreVisualOrder();
        }
    }

    Component.onCompleted: {
        // We need all the plasmoiditems to be there for correct working of shortcuts.
        // Instantiators create the plasmoiditems: ensure this is done after
        // this containmentitem actually  exists so they can be immediately parented properly
        // set active and not the model, as this will cause an assert deep in Qt
        activeInstantiator.active = true;
        hiddenInstantiator.active = true;
    }

    Connections {
        target: Plasmoid
        function onActivated() {
            systemTrayState.expanded = !systemTrayState.expanded;
        }
    }

    KItemModels.KSortFilterProxyModel {
        id: activeModel
        filterRoleName: "effectiveStatus"
        dynamicSortFilter: !systemTrayState.expanded
        filterRowCallback: (sourceRow, sourceParent) => {
            let value = sourceModel.data(sourceModel.index(sourceRow, 0, sourceParent), filterRole);
            return value === PlasmaCore.Types.ActiveStatus;
        }
        Component.onCompleted: sourceModel = Plasmoid.systemTrayModel // avoid unnecessary binding, it causes loops
    }

    KItemModels.KSortFilterProxyModel {
        id: hiddenModel
        filterRoleName: "effectiveStatus"
        dynamicSortFilter: !systemTrayState.expanded
        filterRowCallback: (sourceRow, sourceParent) => {
            let value = sourceModel.data(sourceModel.index(sourceRow, 0, sourceParent), filterRole);
            return value === PlasmaCore.Types.PassiveStatus
        }
        Component.onCompleted: sourceModel = Plasmoid.systemTrayModel // avoid unnecessary binding, it causes loops
    }

    // Re-evaluate filters when the popup closes to apply any status changes
    // that accumulated while the popup was open
    Connections {
        target: systemTrayState
        function onExpandedChanged() {
            if (!systemTrayState.expanded) {
                activeModel.invalidateFilter();
                hiddenModel.invalidateFilter();
            }
        }
    }

    Instantiator {
        id: hiddenInstantiator
        // It's important that those are inactive at creation time
        // to not create plasmoiditems too soon
        active: false
        model: hiddenModel
        delegate: Connections {
            required property QtObject applet
            required property int row
            target: applet
            function onExpandedChanged(expanded: bool) {
                if (expanded) {
                    systemTrayState.setActiveApplet(applet, row)
                }
            }
        }
    }

    Instantiator {
        id: activeInstantiator
        active: false
        model:activeModel
        delegate: Connections {
            required property QtObject applet
            required property int row
            target: applet
            function onExpandedChanged(expanded: bool) {
                if (expanded) {
                    systemTrayState.setActiveApplet(applet, row)
                }
            }
        }
    }

    MouseArea {
        anchors.fill: parent

        onWheel: wheel => {
            // Don't propagate unhandled wheel events
            wheel.accepted = true;
        }

        SystemTrayState {
            id: systemTrayState
        }

        CurrentItemHighLight {
            location: Plasmoid.location
            parent: root
        }

        DnD.DropArea {
            anchors.fill: parent

            preventStealing: true

            /** Extracts the name of the system tray applet in the drag data if present
            * otherwise returns null*/
            function systemTrayAppletName(event) {
                if (event.mimeData.formats.indexOf("text/x-plasmoidservicename") < 0) {
                    return null;
                }
                const plasmoidId = event.mimeData.getDataAsByteArray("text/x-plasmoidservicename");

                if (!Plasmoid.isSystemTrayApplet(plasmoidId)) {
                    return null;
                }
                return plasmoidId;
            }

            onDragEnter: event => {
                if (!systemTrayAppletName(event)) {
                    event.ignore();
                }
            }

            onDrop: event => {
                const plasmoidId = systemTrayAppletName(event);
                if (!plasmoidId) {
                    event.ignore();
                    return;
                }

                if (Plasmoid.configuration.extraItems.indexOf(plasmoidId) < 0) {
                    const extraItems = Plasmoid.configuration.extraItems;
                    extraItems.push(plasmoidId);
                    Plasmoid.configuration.extraItems = extraItems;
                }
            }
        }


        // Standby indicator when another system tray / D-Bus notification service is active
        PlasmaCore.ToolTipArea {
            anchors.fill: parent
            visible: Plasmoid.conflictDetected
            mainText: i18n("System Tray (Drag Reorder) Standby")
            subText: Plasmoid.conflictReason.length > 0
                ? i18n("Detected another system tray or D-Bus service in use. Remove the default System Tray to activate automatically.\n(%1)", Plasmoid.conflictReason)
                : i18n("Detected another system tray or D-Bus service in use. Remove the default System Tray to activate automatically.")

            Kirigami.Icon {
                anchors.centerIn: parent
                width: Math.min(parent.width, parent.height, Kirigami.Units.iconSizes.smallMedium)
                height: width
                source: "dialog-warning"
                opacity: 0.75
            }
        }

        //Main Layout
        GridLayout {
            id: mainLayout
            visible: !Plasmoid.conflictDetected

            rowSpacing: 0
            columnSpacing: 0
            anchors.fill: parent

            flow: root.vertical ? GridLayout.TopToBottom : GridLayout.LeftToRight

            GridView {
                id: tasksGrid

                Layout.row: root.vertical && root.reverseLayout ? 1 : 0 // Explicitly define grid coordinates
                Layout.column: 0                                        // to prevent overlapping

                Layout.alignment: Qt.AlignCenter

                interactive: false //disable features we don't need
                flow: root.vertical ? GridView.LeftToRight : GridView.TopToBottom

                // Tell the grid to populate bottom-to-top when flipped on a vertical panel
                verticalLayoutDirection: (root.vertical && root.reverseLayout) ? GridView.BottomToTop : GridView.TopToBottom

                // The icon size to display when not using the auto-scaling setting
                readonly property int smallIconSize: Kirigami.Units.iconSizes.smallMedium

                readonly property bool autoSize: Plasmoid.configuration.scaleIconsToFit

                readonly property int gridThickness: root.vertical ? root.width : root.height
                // Should change to 2 rows/columns on a 56px panel (in standard DPI)
                readonly property int rowsOrColumns: autoSize ? 1 : Math.max(1, Math.min(count, Math.floor(gridThickness / (smallIconSize + Kirigami.Units.smallSpacing))))

                // Add margins only if the panel is larger than a small icon (to avoid large gaps between tiny icons)
                readonly property int cellSpacing: Kirigami.Units.smallSpacing * Plasmoid.configuration.iconSpacing
                readonly property int smallSizeCellLength: gridThickness < smallIconSize ? smallIconSize : smallIconSize + cellSpacing

                cellHeight: {
                    if (root.vertical) {
                        return autoSize ? itemSize + (gridThickness < itemSize ? 0 : cellSpacing) : smallSizeCellLength
                    } else {
                        return autoSize ? root.height : Math.floor(root.height / rowsOrColumns)
                    }
                }
                cellWidth: {
                    if (root.vertical) {
                        return autoSize ? root.width : Math.floor(root.width / rowsOrColumns)
                    } else {
                        return autoSize ? itemSize + (gridThickness < itemSize ? 0 : cellSpacing) : smallSizeCellLength
                    }
                }

                //depending on the form factor, we are calculating only one dimension, second is always the same as root/parent
                implicitHeight: root.vertical ? cellHeight * Math.ceil(count / rowsOrColumns) : root.height
                implicitWidth: !root.vertical ? cellWidth * Math.ceil(count / rowsOrColumns) : root.width

                readonly property int itemSize: {
                    if (autoSize) {
                        return Kirigami.Units.iconSizes.roundedIconSize(Math.min(Math.min(root.width, root.height) / rowsOrColumns, Kirigami.Units.iconSizes.enormous))
                    } else {
                        return smallIconSize
                    }
                }

                model: DelegateModel {
                    id: visualModel
                    model: activeModel
                    delegate: ItemLoader {
                        id: delegate

                        width: tasksGrid.cellWidth
                        height: tasksGrid.cellHeight

                        Component.onCompleted: {
                            Qt.callLater(tasksGrid.updateStackingOrder);
                        }
                    }
                }

                function updateStackingOrder(): void {
                    for (let i = 1; i < tasksGrid.count; ++i) {
                        const prevItem = tasksGrid.itemAtIndex(i - 1);
                        const currItem = tasksGrid.itemAtIndex(i);
                        if (prevItem && currItem) {
                            Plasmoid.stackItemAfter(currItem, prevItem);
                        }
                    }
                }

                move: Transition {
                    NumberAnimation {
                        properties: "x,y"
                        duration: Kirigami.Units.shortDuration
                        easing.type: Easing.OutCubic
                    }
                }

                moveDisplaced: Transition {
                    NumberAnimation {
                        properties: "x,y"
                        duration: Kirigami.Units.shortDuration
                        easing.type: Easing.OutCubic
                    }
                }

                Connections {
                    target: activeModel
                    function onRowsInserted() {
                        Qt.callLater(tasksGrid.updateStackingOrder);
                    }
                    function onRowsRemoved() {
                        Qt.callLater(tasksGrid.updateStackingOrder);
                    }
                    function onLayoutChanged() {
                        if (!root.dragState.active) {
                            Qt.callLater(root.dragState.restoreVisualOrder);
                        }
                    }
                }

                DropArea {
                    id: reorderDropArea
                    anchors.fill: parent
                    keys: ["application/x-kde-plasma-systemtray-reorder"]

                    function isOwnDrag(drag): bool {
                        if (!root.dragState.active) {
                            return false;
                        }
                        const raw = drag.getDataAsString("application/x-kde-plasma-systemtray-reorder");
                        if (!raw) {
                            return false;
                        }
                        try {
                            const data = JSON.parse(raw);
                            return data.trayInstanceId === root.trayInstanceId
                                && data.runtimeKey === root.dragState.draggedRuntimeKey;
                        } catch (e) {
                            return false;
                        }
                    }

                    onEntered: drag => {
                        if (!isOwnDrag(drag)) {
                            drag.accepted = false;
                            return;
                        }
                        drag.accepted = true;
                        root.dragState.updatePreviewForPoint(drag.x, drag.y);
                    }

                    onPositionChanged: drag => {
                        if (!isOwnDrag(drag)) {
                            drag.accepted = false;
                            return;
                        }
                        drag.accepted = true;
                        root.dragState.updatePreviewForPoint(drag.x, drag.y);
                    }

                    onExited: {
                        if (root.dragState.active && !root.dragState.dropAccepted) {
                            root.dragState.restoreVisualOrder();
                        }
                    }

                    onDropped: drop => {
                        if (!isOwnDrag(drop)) {
                            drop.accepted = false;
                            return;
                        }
                        root.dragState.updatePreviewForPoint(drop.x, drop.y);
                        root.dragState.dropAccepted = true;
                        drop.accept(Qt.MoveAction);
                    }
                }
            }

            ExpanderArrow {
                id: expander

                Layout.row: root.vertical && !root.reverseLayout ? 1 : 0 // Explicitly define grid coordinates
                Layout.column: root.vertical ? 0 : 1                     // to prevent overlapping

                Layout.fillWidth: vertical
                Layout.fillHeight: !vertical
                Layout.alignment: vertical ? Qt.AlignVCenter : Qt.AlignHCenter
                iconSize: tasksGrid.itemSize
                visible: root.hiddenLayout.itemCount > 0
            }
        }

        Timer {
            id: expandedSync
            interval: 100
            onTriggered: systemTrayState.expanded = dialog.visible;
        }

        //Main popup
        PlasmaCore.AppletPopup {
            id: dialog
            objectName: "popupWindow"
            visualParent: root
            popupDirection: switch (Plasmoid.location) {
                case PlasmaCore.Types.TopEdge:
                    return Qt.BottomEdge
                case PlasmaCore.Types.LeftEdge:
                    return Qt.RightEdge
                case PlasmaCore.Types.RightEdge:
                    return Qt.LeftEdge
                default:
                    return Qt.TopEdge
            }
            margin: (Plasmoid.containmentDisplayHints & PlasmaCore.Types.ContainmentPrefersFloatingApplets) ? Kirigami.Units.largeSpacing : 0

            Behavior on margin {
                NumberAnimation {
                    // Since the panel animation won't be perfectly in sync,
                    // using a duration larger than the panel animation results
                    // in a better-looking animation.
                    duration: Kirigami.Units.veryLongDuration
                    easing.type: Easing.OutCubic
                }
            }

            floating: Plasmoid.location == PlasmaCore.Types.Floating

            removeBorderStrategy: Plasmoid.location === PlasmaCore.Types.Floating
                ? PlasmaCore.AppletPopup.AtScreenEdges
                : PlasmaCore.AppletPopup.AtScreenEdges | PlasmaCore.AppletPopup.AtPanelEdges


            hideOnWindowDeactivate: !Plasmoid.configuration.pin
            visible: systemTrayState.expanded
            appletInterface: root

            backgroundHints: (Plasmoid.containmentDisplayHints & PlasmaCore.Types.ContainmentPrefersOpaqueBackground) ? PlasmaCore.AppletPopup.SolidBackground : PlasmaCore.AppletPopup.StandardBackground

            onVisibleChanged: {
                if (!visible) {
                    expandedSync.restart();
                } else {
                    dialog.requestActivate();
                    if (expandedRepresentation.plasmoidContainer.visible) {
                        expandedRepresentation.plasmoidContainer.forceActiveFocus();
                    } else if (expandedRepresentation.hiddenLayout.visible) {
                        expandedRepresentation.hiddenLayout.forceActiveFocus();
                    }
                }
            }
            mainItem: ExpandedRepresentation {
                id: expandedRepresentation

                Keys.onEscapePressed: event => {
                    systemTrayState.expanded = false
                }

                // Being there forces the items to fully load, and they will be reparented in the stack one by one, this item is *never* visible
                // it's important this item is parented to the popup, otherwise the full representation will be reparented every time the popup opens or closes
                Item {
                    id: preloadedStorage
                    visible: false
                }

                // Draws a line between the applet dialog and the panel
                KSvg.SvgItem {
                    id: separator
                    // Only draw for popups of panel applets, not desktop applets
                    visible: [PlasmaCore.Types.TopEdge, PlasmaCore.Types.LeftEdge, PlasmaCore.Types.RightEdge, PlasmaCore.Types.BottomEdge]
                        .includes(Plasmoid.location) && !dialog.margin
                    anchors {
                        topMargin: -dialog.topPadding
                        leftMargin: -dialog.leftPadding
                        rightMargin: -dialog.rightPadding
                        bottomMargin: -dialog.bottomPadding
                    }
                    z: 999 /* Draw the line on top of the applet */
                    elementId: (Plasmoid.location === PlasmaCore.Types.TopEdge || Plasmoid.location === PlasmaCore.Types.BottomEdge) ? "horizontal-line" : "vertical-line"
                    imagePath: "widgets/line"
                    // QTBUG-120464: Use AnchorChanges instead of bindings as it's officially supported: https://doc.qt.io/qt-6/qtquick-positioning-anchors.html#changing-anchors
                    states: [
                        State {
                            when: Plasmoid.location === PlasmaCore.Types.TopEdge
                            AnchorChanges {
                                target: separator
                                anchors {
                                    top: separator.parent.top
                                    left: separator.parent.left
                                    right: separator.parent.right
                                }
                            }
                            PropertyChanges {
                                separator.height: 1
                            }
                        },
                        State {
                            when: Plasmoid.location === PlasmaCore.Types.LeftEdge
                            AnchorChanges {
                                target: separator
                                anchors {
                                    left: separator.parent.left
                                    top: separator.parent.top
                                    bottom: separator.parent.bottom
                                }
                            }
                            PropertyChanges {
                                separator.width: 1
                            }
                        },
                        State {
                            when: Plasmoid.location === PlasmaCore.Types.RightEdge
                            AnchorChanges {
                                target: separator
                                anchors {
                                    top: separator.parent.top
                                    right: separator.parent.right
                                    bottom: separator.parent.bottom
                                }
                            }
                            PropertyChanges {
                                separator.width: 1
                            }
                        },
                        State {
                            when: Plasmoid.location === PlasmaCore.Types.BottomEdge
                            AnchorChanges {
                                target: separator
                                anchors {
                                    left: separator.parent.left
                                    right: separator.parent.right
                                    bottom: separator.parent.bottom
                                }
                            }
                            PropertyChanges {
                                separator.height: 1
                            }
                        }
                    ]
                }

                LayoutMirroring.enabled: Application.layoutDirection === Qt.RightToLeft
                LayoutMirroring.childrenInherit: true
            }
        }
    }
}
