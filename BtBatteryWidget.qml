import QtQuick
import QtQuick.Layouts
import qs.sdk
import "BtHelpers.js" as Bt

Widget {
    id: root

    property bool showTitle: true
    property int maxDevices: 4

    minWidth: 180
    minHeight: 100
    maxWidth: 640
    maxHeight: 500
    minAspect: 0.65
    maxAspect: 3.5

    readonly property var mainObj: plugin ? plugin.main : null
    readonly property var themeObj: plugin ? plugin.theme : null
    readonly property int lowThresh: plugin ? Number(plugin.setting("lowThreshold", 20)) : 20

    readonly property var listDevices: {
        var lim = Math.max(1, Math.min(6, Number(root.maxDevices) || 4));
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

    PluginCard {
        anchors.fill: parent

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Math.max(10, Math.min(root.width, root.height) * 0.085)
            spacing: Math.max(6, root.height * 0.045)

            RowLayout {
                visible: root.showTitle
                Layout.fillWidth: true
                spacing: 6

                PluginIcon {
                    text: "󰐻"
                    font.pixelSize: Math.max(12, Math.min(18, root.height * 0.115))
                    color: root.themeObj ? root.themeObj.blue : "#89b4fa"
                }

                PluginText {
                    Layout.fillWidth: true
                    text: plugin ? plugin.t("popup_title", "Wireless Devices Battery") : "Wireless Devices Battery"
                    font.pixelSize: Math.max(11, Math.min(16, root.height * 0.095))
                    font.bold: true
                    elide: Text.ElideRight
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.listDevices.length === 0

                PluginText {
                    anchors.centerIn: parent
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: plugin ? plugin.t("status_none_connected", "No connected devices") : "No connected devices"
                    font.pixelSize: Math.max(10, Math.min(14, root.height * 0.085))
                    color: root.themeObj ? root.themeObj.subtext0 : "#a6adc8"
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.listDevices.length > 0
                spacing: Math.max(5, root.height * 0.04)

                Repeater {
                    model: root.listDevices

                    ColumnLayout {
                        required property var modelData
                        readonly property color levelCol: Bt.batteryColor(root.themeObj, modelData.battery, modelData.charging, root.lowThresh)
                        Layout.fillWidth: true
                        spacing: 3

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            PluginIcon {
                                text: modelData.icon || "󰐻"
                                font.pixelSize: Math.max(11, Math.min(16, root.height * 0.10))
                                color: levelCol
                            }

                            PluginText {
                                Layout.fillWidth: true
                                text: modelData.name
                                font.pixelSize: Math.max(10, Math.min(14, root.height * 0.082))
                                font.weight: Font.Medium
                                elide: Text.ElideRight
                            }

                            PluginText {
                                text: modelData.battery >= 0 ? (modelData.battery + "%") : "—"
                                font.pixelSize: Math.max(10, Math.min(14, root.height * 0.082))
                                font.bold: true
                                color: levelCol
                            }
                        }

                        Rectangle {
                            visible: modelData.battery >= 0
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.max(4, Math.min(7, root.height * 0.038))
                            radius: height / 2
                            color: root.themeObj ? Qt.rgba(root.themeObj.text.r, root.themeObj.text.g, root.themeObj.text.b, 0.14) : "#24ffffff"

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
