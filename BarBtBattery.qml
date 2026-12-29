import QtQuick
import qs.sdk
import "BtHelpers.js" as Bt

BarFace {
    id: root

    readonly property var mainObj: plugin ? plugin.main : null
    readonly property var themeObj: plugin ? plugin.theme : null
    readonly property int lowThresh: plugin ? Number(plugin.setting("lowThreshold", 20)) : 20
    readonly property bool showName: plugin ? !!plugin.setting("showDeviceName", false) : false
    readonly property int maxBarDevs: plugin ? Math.max(1, Math.min(6, Math.round(Number(plugin.setting("maxBarDevices", 3))) || 3)) : 3
    readonly property bool hideEmpty: plugin ? !!plugin.setting("hideWhenEmpty", false) : false

    readonly property bool isDetailed: root.variant === "detailed"
    readonly property bool isButton: plugin ? String(plugin.setting("barStyle", "text")) === "button" : false

    padding: root.isButton ? root.s(root.isCompact ? 4 : 5) : root.s(root.isCompact ? 6 : 8)

    readonly property real availCross: root.isVertical
        ? (root.width > 0 ? root.width : root.barHeight)
        : (root.height > 0 ? root.height : root.barHeight)
    readonly property real pillHeight: Math.max(root.s(20), Math.min(root.s(root.isCompact ? 28 : 30), root.availCross))
    readonly property real pillRadius: root.themeObj ? Math.min(root.pillHeight / 2, root.themeObj.borderRadius) : root.s(8)

    readonly property bool btOn: root.isPreview ? true : (mainObj ? mainObj.bluetoothOn : true)
    readonly property bool isLoading: root.isPreview ? false : (mainObj ? mainObj.loading : false)
    readonly property string errMsg: root.isPreview ? "" : (mainObj ? mainObj.errorText : "")

    readonly property var allDevices: root.isPreview
        ? [
            { id: "preview-1", name: "AirPods Pro", icon: "󰋎", battery: 82, charging: false, transport: "bluetooth" },
            { id: "preview-2", name: "G Pro X Superlight", icon: "󰍽", battery: 45, charging: false, transport: "radio" }
        ]
        : (mainObj ? mainObj.devices : [])

    readonly property var batDevices: root.isPreview
        ? root.allDevices
        : (mainObj ? mainObj.batteryDevices : [])

    readonly property var primaryDev: root.isPreview
        ? root.allDevices[0]
        : (mainObj ? mainObj.primaryDevice : null)

    readonly property var barDevices: {
        var src = root.batDevices.length > 0 ? root.batDevices : (root.primaryDev ? [root.primaryDev] : []);
        if (src.length === 0) return [];
        if (root.isVertical || root.maxBarDevs <= 1) {
            return root.primaryDev ? [root.primaryDev] : [src[0]];
        }
        var ordered = src.slice();
        if (root.primaryDev) {
            for (var i = 0; i < ordered.length; i++) {
                if (ordered[i].id === root.primaryDev.id && i > 0) {
                    var picked = ordered.splice(i, 1)[0];
                    ordered.unshift(picked);
                    break;
                }
            }
        }
        return ordered.slice(0, root.maxBarDevs);
    }

    readonly property int extraCount: {
        var total = root.batDevices.length;
        var shown = root.barDevices.length;
        return total > shown ? (total - shown) : 0;
    }

    function transportLabel(tr) {
        if (!plugin) return tr === "radio" ? "2.4 GHz" : (tr === "hid" ? "USB / HID" : "Bluetooth");
        if (tr === "radio") return plugin.t("tr_radio", "2.4 GHz");
        if (tr === "hid") return plugin.t("tr_hid", "USB / HID");
        return plugin.t("tr_bt", "Bluetooth");
    }

    function pillBaseColor(pct, charging) {
        var t = root.themeObj;
        if (!t) return "#cba6f7";
        var p = Number(pct);
        if (isNaN(p) || p < 0) {
            return root.isCompact ? Qt.lighter(t.surface1, 1.12) : t.surface1;
        }
        var low = Math.max(5, Math.min(50, root.lowThresh));
        var accent;
        if (charging) accent = t.green;
        else if (p <= Math.max(5, Math.floor(low * 0.55))) accent = t.red;
        else if (p <= low) accent = t.peach;
        else accent = t.mauve;
        return root.isCompact ? Qt.lighter(accent, 1.08) : accent;
    }

    function pillFgColor(pct) {
        var t = root.themeObj;
        if (!t) return "#1e1e2e";
        var p = Number(pct);
        if (isNaN(p) || p < 0) {
            return root.isCompact ? t.text : t.subtext0;
        }
        return t.base;
    }

    property bool isFaceVisible: root.isPreview || !root.hideEmpty || root.allDevices.length > 0

    tooltip: {
        if (!plugin) return "";
        if (root.errMsg !== "") return root.errMsg;
        if (root.isLoading && root.allDevices.length === 0) return plugin.t("tt_loading", "Checking wireless devices…");
        if (root.allDevices.length === 0) return plugin.t("tt_no_devices", "No wireless devices connected\nMiddle click to refresh");

        var lines = [];
        for (var i = 0; i < root.allDevices.length; i++) {
            var d = root.allDevices[i];
            var tr = root.transportLabel(d.transport);
            var pctStr = d.battery >= 0
                ? (d.battery + "%" + (d.charging ? " · " + plugin.t("status_charging", "Charging") : ""))
                : plugin.t("status_no_battery", "No battery info");
            lines.push(d.icon + " " + d.name + " (" + tr + ") — " + pctStr);
        }
        lines.push("");
        lines.push(plugin.t("tt_hint", "Click for details · Scroll to switch · Middle click to refresh"));
        return lines.join("\n");
    }

    onClicked: root.togglePopup("bt-battery")
    onMiddleClicked: if (!root.isPreview && root.mainObj) root.mainObj.refresh()
    onScrolled: function (delta) {
        if (!root.isPreview && root.mainObj) root.mainObj.cycleDevice(delta > 0 ? -1 : 1);
    }

    // Single wrapper so BarFace's contentArea (childrenRect) always tracks only the active mode
    Item {
        id: faceContent
        width: root.isButton
            ? (root.barDevices.length === 0 ? emptyPill.implicitWidth : buttonDevicesGrid.implicitWidth)
            : (root.barDevices.length === 0 ? emptyGrid.implicitWidth : devicesGrid.implicitWidth)
        height: root.isButton
            ? (root.barDevices.length === 0 ? emptyPill.implicitHeight : buttonDevicesGrid.implicitHeight)
            : (root.barDevices.length === 0 ? emptyGrid.implicitHeight : devicesGrid.implicitHeight)

        // =====================================================================
        // TEXT MODES (compact / detailed)
        // =====================================================================

        // --- State: Empty / Error (Text) ---
        Grid {
            id: emptyGrid
            visible: !root.isButton && root.barDevices.length === 0
            anchors.centerIn: parent
            columns: root.isVertical ? 1 : 2
            spacing: root.s(root.isCompact ? 4 : 5)
            horizontalItemAlignment: Grid.AlignHCenter
            verticalItemAlignment: Grid.AlignVCenter

            PluginIcon {
                text: root.errMsg !== "" ? "󰂲" : (root.btOn ? "󰐻" : "󰂲")
                font.pixelSize: root.s(root.isCompact ? 13.5 : 14)
                color: root.errMsg !== ""
                    ? (root.themeObj ? root.themeObj.red : "#f38ba8")
                    : (root.themeObj ? root.themeObj.subtext0 : "#a6adc8")
            }

            PluginText {
                visible: !root.isVertical
                text: root.errMsg !== "" ? "!" : (root.isLoading ? "…" : "—")
                font.pixelSize: root.s(root.isCompact ? 11 : 12)
                color: root.errMsg !== ""
                    ? (root.themeObj ? root.themeObj.red : "#f38ba8")
                    : (root.themeObj ? root.themeObj.subtext0 : "#a6adc8")
            }
        }

        // --- State: Connected Wireless Device(s) (Text) ---
        Grid {
            id: devicesGrid
            visible: !root.isButton && root.barDevices.length > 0
            anchors.centerIn: parent
            readonly property bool showExtra: root.extraCount > 0

            columns: root.isVertical ? 1 : (root.barDevices.length + (devicesGrid.showExtra ? 1 : 0))
            spacing: root.s(root.isVertical ? 4 : (root.isCompact ? 6 : 8))
            horizontalItemAlignment: Grid.AlignHCenter
            verticalItemAlignment: Grid.AlignVCenter

            Repeater {
                model: root.isButton ? [] : root.barDevices
                Grid {
                    required property var modelData
                    readonly property color levelCol: Bt.batteryColor(root.themeObj, modelData.battery, modelData.charging, root.lowThresh)
                    readonly property bool showBatGlyph: root.isDetailed && !root.isVertical && modelData.battery >= 0
                    readonly property bool showDevLabel: (root.showName || root.isDetailed) && !root.isVertical

                    columns: root.isVertical ? 1 : (1 + (showDevLabel ? 1 : 0) + (showBatGlyph ? 1 : 0) + 1)
                    spacing: root.s(root.isVertical ? 2 : (root.isCompact ? 3.5 : 4))
                    horizontalItemAlignment: Grid.AlignHCenter
                    verticalItemAlignment: Grid.AlignVCenter

                    PluginIcon {
                        text: modelData.icon || "󰐻"
                        font.pixelSize: root.s(root.isCompact ? 13.5 : 14)
                        color: levelCol
                    }

                    PluginText {
                        visible: parent.showDevLabel
                        text: Bt.shortName(modelData.name, root.barDevices.length > 1 ? 10 : 16)
                        textFormat: Text.PlainText
                        font.pixelSize: root.s(root.isCompact ? 11 : 12)
                        font.weight: Font.Medium
                        color: root.themeObj ? root.themeObj.subtext1 : "#bac2de"
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }

                    PluginIcon {
                        visible: parent.showBatGlyph
                        text: Bt.batteryGlyph(modelData.battery, modelData.charging)
                        font.pixelSize: root.s(root.isCompact ? 12.5 : 13)
                        color: levelCol
                    }

                    PluginText {
                        text: modelData.battery >= 0
                            ? (modelData.battery + "%" + (modelData.charging && !parent.showBatGlyph ? "󱐋" : ""))
                            : "—"
                        font.pixelSize: root.s(root.isVertical ? 11 : (root.isCompact ? 11.5 : 12.5))
                        font.bold: true
                        color: levelCol
                    }
                }
            }

            PluginText {
                visible: devicesGrid.showExtra
                text: "+" + root.extraCount
                font.pixelSize: root.s(10.5)
                font.bold: true
                color: root.themeObj ? root.themeObj.subtext0 : "#a6adc8"
            }
        }

        // =====================================================================
        // BUTTON / PILL MODE (matches Serpantinum native bar pills)
        // =====================================================================

        // --- State: Empty / Error (Button Pill) ---
        Rectangle {
            id: emptyPill
            visible: root.isButton && root.barDevices.length === 0
            anchors.centerIn: parent
            readonly property color baseFill: root.themeObj
                ? (root.isCompact ? Qt.lighter(root.themeObj.surface1, 1.12) : root.themeObj.surface1)
                : "#45475a"
            readonly property real padX: root.s(root.isCompact ? 10 : 12)

            implicitWidth: root.isVertical ? root.pillHeight : (emptyPillGrid.implicitWidth + padX * 2)
            implicitHeight: root.isVertical ? Math.max(root.pillHeight, emptyPillGrid.implicitHeight + root.s(8)) : root.pillHeight
            width: implicitWidth
            height: implicitHeight
            radius: root.pillRadius
            color: emptyHover.hovered ? Qt.darker(baseFill, 1.12) : baseFill
            scale: emptyHover.hovered ? 1.015 : 1.0

            Behavior on color { ColorAnimation { duration: 150 } }
            Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutQuint } }

            HoverHandler {
                id: emptyHover
                enabled: !root.isPreview
            }

            Grid {
                id: emptyPillGrid
                anchors.centerIn: parent
                columns: root.isVertical ? 1 : 2
                spacing: root.s(5)
                horizontalItemAlignment: Grid.AlignHCenter
                verticalItemAlignment: Grid.AlignVCenter

                PluginIcon {
                    text: root.errMsg !== "" ? "󰂲" : (root.btOn ? "󰐻" : "󰂲")
                    font.pixelSize: root.s(root.isCompact ? 14 : 15)
                    color: root.errMsg !== ""
                        ? (root.themeObj ? root.themeObj.red : "#f38ba8")
                        : (root.themeObj ? (root.isCompact ? root.themeObj.text : root.themeObj.subtext0) : "#a6adc8")
                }

                PluginText {
                    visible: !root.isVertical
                    text: root.errMsg !== "" ? "!" : (root.isLoading ? "…" : "—")
                    font.pixelSize: root.s(root.isCompact ? 11 : 12)
                    font.bold: true
                    color: root.errMsg !== ""
                        ? (root.themeObj ? root.themeObj.red : "#f38ba8")
                        : (root.themeObj ? (root.isCompact ? root.themeObj.text : root.themeObj.subtext0) : "#a6adc8")
                }
            }
        }

        // --- State: Connected Wireless Device(s) (Button Pill) ---
        Grid {
            id: buttonDevicesGrid
            visible: root.isButton && root.barDevices.length > 0
            anchors.centerIn: parent
            readonly property bool showSeparateExtraPill: root.barDevices.length > 1 && root.extraCount > 0 && !root.isVertical

            columns: root.isVertical ? 1 : (root.barDevices.length + (buttonDevicesGrid.showSeparateExtraPill ? 1 : 0))
            spacing: root.s(root.isVertical ? 4 : (root.isCompact ? 4 : 6))
            horizontalItemAlignment: Grid.AlignHCenter
            verticalItemAlignment: Grid.AlignVCenter

            Repeater {
                model: root.isButton ? root.barDevices : []

                Rectangle {
                    id: devPill
                    required property var modelData
                    required property int index

                    readonly property color baseFill: root.pillBaseColor(modelData.battery, modelData.charging)
                    readonly property color fgCol: root.pillFgColor(modelData.battery)
                    readonly property bool showDevLabel: (root.showName || root.isDetailed) && !root.isVertical
                    readonly property bool showBatGlyph: root.isDetailed && !root.isVertical && modelData.battery >= 0
                    readonly property bool showInlineExtra: root.barDevices.length === 1 && root.extraCount > 0 && index === 0 && !root.isVertical
                    readonly property real padX: root.s(root.isCompact ? 10 : 12)

                    implicitWidth: root.isVertical ? root.pillHeight : (pillInner.implicitWidth + padX * 2)
                    implicitHeight: root.isVertical ? Math.max(root.pillHeight, pillInner.implicitHeight + root.s(10)) : root.pillHeight
                    width: implicitWidth
                    height: implicitHeight
                    radius: root.pillRadius
                    color: pillHover.hovered ? Qt.darker(baseFill, 1.12) : baseFill
                    scale: pillHover.hovered ? 1.015 : 1.0

                    Behavior on color { ColorAnimation { duration: 150 } }
                    Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutQuint } }

                    HoverHandler {
                        id: pillHover
                        enabled: !root.isPreview
                    }

                    Grid {
                        id: pillInner
                        anchors.centerIn: parent
                        columns: root.isVertical ? 1 : (1 + (devPill.showDevLabel ? 1 : 0) + (devPill.showBatGlyph ? 1 : 0) + 1 + (devPill.showInlineExtra ? 1 : 0))
                        spacing: root.s(root.isVertical ? 2 : (root.isCompact ? 6 : 8))
                        horizontalItemAlignment: Grid.AlignHCenter
                        verticalItemAlignment: Grid.AlignVCenter

                        PluginIcon {
                            text: devPill.modelData.icon || "󰐻"
                            font.pixelSize: root.s(root.isCompact ? 14 : 15)
                            color: devPill.fgCol
                        }

                        PluginText {
                            visible: devPill.showDevLabel
                            text: Bt.shortName(devPill.modelData.name, root.barDevices.length > 1 ? 10 : 16)
                            textFormat: Text.PlainText
                            font.pixelSize: root.s(root.isCompact ? 11 : 12)
                            font.bold: true
                            color: devPill.fgCol
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }

                        PluginIcon {
                            visible: devPill.showBatGlyph
                            text: Bt.batteryGlyph(devPill.modelData.battery, devPill.modelData.charging)
                            font.pixelSize: root.s(root.isCompact ? 13 : 14)
                            color: devPill.fgCol
                        }

                        PluginText {
                            text: devPill.modelData.battery >= 0
                                ? (devPill.modelData.battery + "%" + (devPill.modelData.charging && !devPill.showBatGlyph ? "󱐋" : ""))
                                : "—"
                            font.pixelSize: root.s(root.isVertical ? 10 : (root.isCompact ? 11 : 12))
                            font.bold: true
                            color: devPill.fgCol
                        }

                        PluginText {
                            visible: devPill.showInlineExtra
                            text: "+" + root.extraCount
                            font.pixelSize: root.s(10)
                            font.bold: true
                            opacity: 0.72
                            color: devPill.fgCol
                        }
                    }
                }
            }

            Rectangle {
                id: extraPill
                visible: buttonDevicesGrid.showSeparateExtraPill
                readonly property color baseFill: root.themeObj
                    ? (root.isCompact ? Qt.lighter(root.themeObj.surface1, 1.12) : root.themeObj.surface1)
                    : "#45475a"
                implicitWidth: extraPillText.implicitWidth + root.s(14)
                implicitHeight: root.pillHeight
                width: implicitWidth
                height: implicitHeight
                radius: root.pillRadius
                color: extraHover.hovered ? Qt.darker(baseFill, 1.12) : baseFill

                Behavior on color { ColorAnimation { duration: 150 } }

                HoverHandler {
                    id: extraHover
                    enabled: !root.isPreview
                }

                PluginText {
                    id: extraPillText
                    anchors.centerIn: parent
                    text: "+" + root.extraCount
                    font.pixelSize: root.s(10.5)
                    font.bold: true
                    color: root.themeObj ? root.themeObj.text : "#cdd6f4"
                }
            }
        }
    }
}
