import QtQuick
import QtQuick.Layouts
import qs.sdk
import qs.reusables
import "BtHelpers.js" as Bt

Widget {
    id: root

    property bool showTitle: true
    property int maxDevices: 4

    minWidth: 200
    minHeight: 120
    maxWidth: 640
    maxHeight: 500
    minAspect: 0.65
    maxAspect: 3.5

    readonly property var mainObj: plugin ? plugin.main : null
    readonly property var themeObj: plugin ? plugin.theme : null
    readonly property int lowThresh: plugin ? Number(plugin.setting("lowThreshold", 20)) : 20
    readonly property string errMsg: root.previewMode ? "" : (mainObj ? mainObj.errorText : "")

    readonly property real pad: Math.max(12, Math.round(Math.min(root.width, root.height) * 0.075))
    readonly property real headerHeight: root.showTitle ? Math.max(20, Math.round(Math.min(26, root.height * 0.14))) : 0
    readonly property real rowGap: Math.max(6, Math.round(Math.min(10, root.height * 0.04)))
    readonly property real minRowHeight: Math.max(28, Math.round(Math.min(34, root.height * 0.175)))
    readonly property real availableListHeight: Math.max(0, root.height - root.pad * 2 - (root.showTitle ? (root.headerHeight + root.rowGap) : 0))
    readonly property int fittingCount: Math.max(1, Math.floor((root.availableListHeight + root.rowGap) / (root.minRowHeight + root.rowGap)))

    readonly property var listDevices: {
        var userMax = Math.max(1, Math.min(6, Number(root.maxDevices) || 4));
        var lim = Math.min(userMax, root.fittingCount);
        if (root.previewMode) {
            return [
                { id: "p1", name: "AirPods Pro", icon: "󰋎", battery: 82, charging: false, transport: "bluetooth" },
                { id: "p2", name: "G Pro X Superlight", icon: "󰍽", battery: 45, charging: false, transport: "radio" },
                { id: "p3", name: "Keychron K3", icon: "󰌌", battery: 18, charging: false, transport: "radio" }
            ].slice(0, lim);
        }
        var src = mainObj ? mainObj.devices : [];
        return src.slice(0, lim);
    }

    Rectangle {
        id: bgContainer
        readonly property Item glassBackdropItem: widgetBlur
        anchors.fill: parent
        radius: root.themeObj ? root.themeObj.borderRadius : 12
        color: {
            if (!root.themeObj) return "#1e1e2e";
            var alpha = root.themeObj.elementOpacity !== undefined ? root.themeObj.elementOpacity : 1.0;
            return Qt.rgba(root.themeObj.surface0.r, root.themeObj.surface0.g, root.themeObj.surface0.b, alpha);
        }
        clip: true

        WallpaperBlur {
            id: widgetBlur
            z: -1
            anchors.fill: parent
            radius: parent.radius
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: root.pad
            spacing: root.rowGap

            RowLayout {
                visible: root.showTitle
                Layout.fillWidth: true
                Layout.preferredHeight: root.headerHeight
                spacing: 6

                PluginIcon {
                    text: root.errMsg !== "" ? "󰀦" : "󰐻"
                    font.pixelSize: Math.max(12, Math.min(18, Math.round(root.headerHeight * 0.72)))
                    color: root.errMsg !== ""
                        ? (root.themeObj ? root.themeObj.red : "#f38ba8")
                        : (root.themeObj ? root.themeObj.blue : "#89b4fa")
                }

                PluginText {
                    Layout.fillWidth: true
                    text: plugin ? plugin.t("popup_title", "Batteries") : "Batteries"
                    font.pixelSize: Math.max(11, Math.min(15, Math.round(root.headerHeight * 0.62)))
                    font.bold: true
                    elide: Text.ElideRight
                }
            }

            // Empty or Error state
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.listDevices.length === 0

                ColumnLayout {
                    anchors.centerIn: parent
                    width: parent.width
                    spacing: 4

                    PluginIcon {
                        visible: root.errMsg !== ""
                        Layout.alignment: Qt.AlignHCenter
                        text: "󰀦"
                        font.pixelSize: Math.max(16, Math.min(24, Math.round(root.height * 0.14)))
                        color: root.themeObj ? root.themeObj.red : "#f38ba8"
                    }

                    PluginText {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        text: root.errMsg !== ""
                            ? root.errMsg
                            : (plugin ? plugin.t("status_none_connected", "No connected devices") : "No connected devices")
                        font.pixelSize: Math.max(10, Math.min(13, Math.round(root.height * 0.08)))
                        color: root.errMsg !== ""
                            ? (root.themeObj ? root.themeObj.red : "#f38ba8")
                            : (root.themeObj ? root.themeObj.subtext0 : "#a6adc8")
                    }
                }
            }

            // Strictly clipped device rows capped to what cleanly fits
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.listDevices.length > 0
                clip: true

                Column {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    spacing: root.rowGap

                    Repeater {
                        model: root.listDevices

                        Item {
                            required property var modelData
                            readonly property color levelCol: Bt.batteryColor(root.themeObj, modelData.battery, modelData.charging, root.lowThresh)
                            width: parent.width
                            height: root.minRowHeight

                            PluginIcon {
                                id: wIcon
                                anchors.left: parent.left
                                anchors.top: parent.top
                                text: modelData.icon || "󰐻"
                                font.pixelSize: Math.max(12, Math.min(16, Math.round(root.minRowHeight * 0.48)))
                                color: levelCol
                            }

                            PluginText {
                                id: wPct
                                anchors.right: parent.right
                                anchors.verticalCenter: wIcon.verticalCenter
                                text: modelData.battery >= 0 ? (modelData.battery + "%") : "—"
                                font.pixelSize: Math.max(11, Math.min(14, Math.round(root.minRowHeight * 0.42)))
                                font.bold: true
                                color: levelCol
                            }

                            PluginText {
                                anchors.left: wIcon.right
                                anchors.leftMargin: 6
                                anchors.right: wPct.left
                                anchors.rightMargin: 6
                                anchors.verticalCenter: wIcon.verticalCenter
                                text: modelData.name
                                textFormat: Text.PlainText
                                font.pixelSize: Math.max(11, Math.min(14, Math.round(root.minRowHeight * 0.42)))
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                            }

                            Rectangle {
                                visible: modelData.battery >= 0
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 2
                                height: Math.max(4, Math.min(6, Math.round(root.minRowHeight * 0.17)))
                                radius: height / 2
                                color: root.themeObj ? root.themeObj.surface1 : "#45475a"

                                Rectangle {
                                    width: Math.max(height, parent.width * Math.max(0, Math.min(1, modelData.battery / 100.0)))
                                    height: parent.height
                                    radius: height / 2
                                    color: levelCol
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
