/*
    SPDX-FileCopyrightText: 2016 Marco Martin <mart@kde.org>
    SPDX-FileCopyrightText: 2020 Konrad Materka <materka@gmail.com>
    SPDX-FileCopyrightText: 2020 Nate Graham <nate@kde.org>

    SPDX-License-Identifier: LGPL-2.0-or-later
*/

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid

PlasmaCore.ToolTipArea {
    id: abstractItem

    required property int index
    required property var model
    required property int status
    required property int effectiveStatus

    required property string itemId
    /*required*/ property alias text: label.text

    // subclasses need to bind these tooltip properties
    required mainText
    required subText
    required textFormat

    readonly property alias iconContainer: iconContainer
    readonly property bool inHiddenLayout: effectiveStatus === PlasmaCore.Types.PassiveStatus
    readonly property bool inVisibleLayout: effectiveStatus === PlasmaCore.Types.ActiveStatus
    readonly property string runtimeKey: root.dragState.runtimeKeyForModel(model)
    readonly property bool isBeingDragged: inVisibleLayout && root.dragState.active && root.dragState.draggedRuntimeKey === runtimeKey

    property bool effectivePressed: false
    property bool customPrimaryClick: false

    // Keep these in sync with HiddenItems.qml
    readonly property int margins: Kirigami.Units.smallSpacing
    readonly property int maxTextLines: 2

    // input agnostic way to trigger the main action
    signal activated(var pos)

    // proxy signals for MouseArea
    signal clicked(var mouse)
    signal pressed(var mouse)
    signal wheel(var wheel)
    signal contextMenu(var mouse)
    signal primaryPressPrepared(var mouse)
    signal primaryClicked(var mouse)

    Connections {
        target: root.dragState
        function onActiveChanged() {
            if (root.dragState.active) {
                abstractItem.hideImmediately();
            }
        }
    }

    onContainsMouseChanged: {
        if (root.dragState.active) {
            abstractItem.hideImmediately();
        }
    }

    PulseAnimation {
        targetItem: iconContainer
        running: (abstractItem.status === PlasmaCore.Types.NeedsAttentionStatus
                || abstractItem.status === PlasmaCore.Types.RequiresAttentionStatus)
            && Kirigami.Units.longDuration > 0
    }

    MouseArea {
        id: mouseArea
        propagateComposedEvents: true
        // This needs to be above applets when it's in the grid hidden area
        // so that it can receive hover events while the mouse is over an applet,
        // but below them on regular systray, so collapsing works
        z: abstractItem.inHiddenLayout ? 1 : 0
        anchors.fill: abstractItem
        hoverEnabled: true
        drag.filterChildren: true
        // Necessary to make the whole delegate area forward all mouse events
        acceptedButtons: Qt.AllButtons
        // Using onPositionChanged instead of onEntered because changing the
        // index in a scrollable view also changes the view position.
        // onEntered will change the index while the items are scrolling,
        // making it harder to scroll.
        onPositionChanged: if (abstractItem.inHiddenLayout) {
            root.hiddenLayout.currentIndex = abstractItem.index
        }
        onClicked: mouse => { abstractItem.clicked(mouse) }
        onPressed: mouse => {
            if (abstractItem.inHiddenLayout) {
                root.hiddenLayout.currentIndex = abstractItem.index
            }
            abstractItem.hideImmediately()
            abstractItem.pressed(mouse)
        }
        onPressAndHold: mouse => {
            if (mouse.button === Qt.LeftButton) {
                abstractItem.contextMenu(mouse)
            }
        }
        onWheel: wheel => {
            abstractItem.wheel(wheel);
            //Don't accept the event in order to make the scrolling by mouse wheel working
            //for the parent scrollview this icon is in.
            wheel.accepted = false;
        }
    }

    MouseArea {
        id: dragMouseArea
        enabled: abstractItem.inVisibleLayout
        visible: enabled
        z: 2
        anchors.fill: abstractItem
        acceptedButtons: Qt.LeftButton
        hoverEnabled: false
        preventStealing: true

        property point pressPos: Qt.point(0, 0)
        property bool pressActive: false
        property bool dragTriggered: false

        onPressed: mouse => {
            pressPos = Qt.point(mouse.x, mouse.y);
            pressActive = true;
            dragTriggered = false;
            abstractItem.effectivePressed = true;
            abstractItem.hideImmediately();
            abstractItem.primaryPressPrepared(mouse);
        }

        onPositionChanged: mouse => {
            if (!pressActive || dragTriggered) {
                return;
            }
            const dx = mouse.x - pressPos.x;
            const dy = mouse.y - pressPos.y;
            const threshold = Plasmoid.startDragDistance();
            if ((dx * dx + dy * dy) >= (threshold * threshold)) {
                dragTriggered = true;
                pressActive = false;
                abstractItem.effectivePressed = false;
                abstractItem.hideImmediately();
                const hotSpot = iconContainer.mapFromItem(dragMouseArea, pressPos.x, pressPos.y);
                root.dragState.beginDrag(abstractItem, iconContainer, hotSpot, abstractItem.runtimeKey, abstractItem.itemId);
            }
        }

        onReleased: mouse => {
            const wasActive = pressActive;
            const wasDrag = dragTriggered;
            pressActive = false;
            dragTriggered = false;
            abstractItem.effectivePressed = false;
            if (wasActive && !wasDrag && mouse.x >= 0 && mouse.y >= 0 && mouse.x <= width && mouse.y <= height) {
                if (abstractItem.customPrimaryClick) {
                    abstractItem.primaryClicked(mouse);
                } else {
                    abstractItem.clicked(mouse);
                }
            }
        }

        onCanceled: {
            pressActive = false;
            dragTriggered = false;
            abstractItem.effectivePressed = false;
        }

        onPressAndHold: mouse => {
            if (pressActive && !dragTriggered) {
                pressActive = false;
                abstractItem.effectivePressed = false;
                abstractItem.contextMenu(mouse);
            }
        }

        Component.onDestruction: {
            pressActive = false;
            dragTriggered = false;
        }
    }

    RowLayout {
        anchors.fill: abstractItem
        anchors.margins: abstractItem.inHiddenLayout ? abstractItem.margins : 0

        spacing: Kirigami.Units.smallSpacing

        FocusScope {
            id: iconContainer

            opacity: abstractItem.isBeingDragged ? 0.0 : 1.0
            readonly property bool pressed: abstractItem.effectivePressed || mouseArea.containsPress

            onPressedChanged: {
                if (pressed) {
                    growAnimation.stop();
                    shrinkAnimation.start();
                } else if (!shrinkAnimation.running) {
                    growAnimation.start();
                }
            }

            activeFocusOnTab: !abstractItem.inHiddenLayout
            focus: true // Required in HiddenItemsView so keyboard events can be forwarded to this item
            Accessible.name: abstractItem.text
            Accessible.description: abstractItem.subText
            Accessible.role: Accessible.Button
            Accessible.onPressAction: abstractItem.activated(Plasmoid.popupPosition(iconContainer, iconContainer.width/2, iconContainer.height/2));

            NumberAnimation {
                id: shrinkAnimation
                target: iconContainer
                property: "scale"
                to: 0.9
                duration: Kirigami.Units.veryShortDuration
                easing.type: Easing.OutQuart
                onFinished: {
                    if (!iconContainer.pressed) {
                        growAnimation.start();
                    }
                }
            }

            NumberAnimation {
                id: growAnimation
                target: iconContainer
                property: "scale"
                to: 1
                duration: Kirigami.Units.longDuration - shrinkAnimation.duration
                easing.type: Easing.OutCubic
            }

            Keys.onPressed: event => {
                switch (event.key) {
                    case Qt.Key_Space:
                    case Qt.Key_Enter:
                    case Qt.Key_Return:
                    case Qt.Key_Select:
                        abstractItem.activated(Qt.point(width/2, height/2));
                        break;
                    case Qt.Key_Menu:
                        abstractItem.contextMenu(null);
                        event.accepted = true;
                        break;
                }
            }

            property alias container: abstractItem
            property alias inVisibleLayout: abstractItem.inVisibleLayout
            readonly property int size: abstractItem.inVisibleLayout ? root.itemSize : Kirigami.Units.iconSizes.medium

            Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
            implicitWidth: root.vertical && abstractItem.inVisibleLayout ? abstractItem.width : size
            implicitHeight: !root.vertical && abstractItem.inVisibleLayout ? abstractItem.height : size
        }
        PlasmaComponents3.Label {
            id: label

            Layout.fillWidth: true
            maximumLineCount: abstractItem.maxTextLines

            visible: abstractItem.inHiddenLayout

            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            textFormat: Text.PlainText
            wrapMode: Text.Wrap

            opacity: visible ? 1 : 0
            Behavior on opacity {
                NumberAnimation {
                    duration: Kirigami.Units.longDuration
                    easing.type: Easing.InOutQuad
                }
            }
        }
    }
}
