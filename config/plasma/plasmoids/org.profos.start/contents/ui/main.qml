/*
    PROF Start — a centered, Windows 11-style start menu for PROF OS.
    Uses the same Kicker backend models as Plasma's Kickoff.
    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick 2.15
import QtQuick.Layouts 1.15
import QtQuick.Window 2.15
import QtQml 2.15
import org.kde.plasma.plasmoid 2.0
import org.kde.plasma.core 2.0 as PlasmaCore
import org.kde.plasma.components 2.0 as PC2
import org.kde.plasma.components 3.0 as PC3
import org.kde.plasma.private.kicker 0.1 as Kicker
import org.kde.kcoreaddons 1.0 as KCoreAddons
import QtQuick.Controls 2.15 as QQC2

Item {
    id: root

    // ---- Palette (PROF design tokens) ----
    readonly property color cText: "#EEF2F7"
    readonly property color cMuted: "#93A0B4"
    readonly property color cAccent: "#38BDF8"
    readonly property color cField: "#1A2030"
    readonly property color cFieldBorder: "#2A3347"
    readonly property color cHover: Qt.rgba(1, 1, 1, 0.07)
    readonly property color cPress: Qt.rgba(1, 1, 1, 0.11)
    readonly property real px: PlasmaCore.Units.devicePixelRatio

    property string searchText: ""
    property bool showAllApps: false

    // ---- Models ----
    readonly property Kicker.RootModel rootModel: Kicker.RootModel {
        autoPopulate: false
        appletInterface: plasmoid
        flat: true
        sorted: true
        showSeparators: false
        showTopLevelItems: false
        showAllApps: true
        showAllAppsCategorized: false
        showRecentApps: false
        showRecentDocs: false
        showRecentContacts: false
        showPowerSession: false
        showFavoritesPlaceholder: false
        Component.onCompleted: {
            favoritesModel.initForClient("org.profos.start.favorites.instance-" + plasmoid.id);
            if (!plasmoid.configuration.favoritesPortedToKAstats) {
                if (favoritesModel.count < 1) {
                    favoritesModel.portOldFavorites(plasmoid.configuration.favorites);
                }
                plasmoid.configuration.favoritesPortedToKAstats = true;
            }
            refresh();
        }
    }

    // The flat "All applications" list is the RootModel row with the most entries.
    property var allAppsModel: null
    function pickAllApps() {
        var best = null;
        var bestCount = -1;
        for (var i = 0; i < rootModel.count; i++) {
            var m = rootModel.modelForRow(i);
            if (m && m.count > bestCount) {
                best = m;
                bestCount = m.count;
            }
        }
        allAppsModel = best;
    }
    Connections {
        target: root.rootModel
        function onRefreshed() { root.pickAllApps(); }
        function onCountChanged() { root.pickAllApps(); }
    }

    readonly property Kicker.RunnerModel runnerModel: Kicker.RunnerModel {
        query: root.searchText
        appletInterface: plasmoid
        mergeResults: true
        favoritesModel: root.rootModel.favoritesModel
    }

    readonly property Kicker.RecentUsageModel recentModel: Kicker.RecentUsageModel {
        favoritesModel: root.rootModel.favoritesModel
    }

    Kicker.SystemModel {
        id: systemModel
        favoritesModel: root.rootModel.systemFavoritesModel
    }

    Kicker.ProcessRunner { id: processRunner }

    KCoreAddons.KUser { id: kuser }

    PlasmaCore.DataSource {
        id: executable
        engine: "executable"
        connectedSources: []
        onNewData: disconnectSource(sourceName)
    }

    function closeMenu() { plasmoid.expanded = false; }

    Plasmoid.preferredRepresentation: Plasmoid.compactRepresentation
    Plasmoid.icon: plasmoid.configuration.icon
    Plasmoid.toolTipMainText: i18n("Start")
    Plasmoid.toolTipSubText: ""

    // ---- Taskbar button ----
    Plasmoid.compactRepresentation: MouseArea {
        id: startButton
        readonly property int side: Math.round(48 * root.px)
        Layout.minimumWidth: side
        Layout.preferredWidth: side
        Layout.maximumWidth: side
        Layout.fillHeight: true
        hoverEnabled: true
        property bool wasExpanded: false
        onPressed: wasExpanded = plasmoid.expanded
        onClicked: plasmoid.expanded = !wasExpanded

        Rectangle {
            anchors.fill: parent
            anchors.margins: Math.round(3 * root.px)
            radius: 6 * root.px
            color: startButton.pressed ? root.cPress : (startButton.containsMouse || plasmoid.expanded ? root.cHover : "transparent")
            border.width: (startButton.containsMouse || plasmoid.expanded) ? 1 : 0
            border.color: Qt.rgba(1, 1, 1, 0.06)
            Behavior on color { ColorAnimation { duration: 120 } }
        }
        Image {
            anchors.centerIn: parent
            width: Math.round(36 * root.px)
            height: width
            source: Qt.resolvedUrl("../images/start-logo.png")
            sourceSize: Qt.size(128, 128)
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
            opacity: startButton.containsMouse || plasmoid.expanded ? 1 : 0.92
            scale: startButton.pressed ? 0.86 : (startButton.containsMouse ? 1.08 : 1)
            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        }
    }

    // ---- Start menu ----
    Plasmoid.fullRepresentation: Item {
        id: menu
        readonly property int menuWidth: Math.round(640 * root.px)
        readonly property int bottomGap: Math.round(12 * root.px)
        readonly property int menuHeight: Math.round(700 * root.px) + bottomGap
        Layout.minimumWidth: menuWidth
        Layout.preferredWidth: menuWidth
        Layout.maximumWidth: menuWidth
        Layout.minimumHeight: menuHeight
        Layout.preferredHeight: menuHeight
        Layout.maximumHeight: menuHeight
        focus: true

        // Keep the native AppletPopup (Meta key, focus and dismissal), but draw our
        // own card so the transparent bottom strip leaves real wallpaper above the bar.
        function configurePopup() {
            if (menu.Window.window && "backgroundHints" in menu.Window.window) {
                menu.Window.window.backgroundHints = PlasmaCore.Dialog.NoBackground;
            }
        }
        Timer {
            id: popupSetup
            interval: 0
            onTriggered: menu.configurePopup()
        }
        Component.onCompleted: popupSetup.start()
        Rectangle {
            anchors.fill: parent
            anchors.bottomMargin: menu.bottomGap
            radius: 12 * root.px
            color: "#151923"
            border.color: "#303746"
            border.width: 1
        }

        Connections {
            target: plasmoid
            function onExpandedChanged() {
                if (plasmoid.expanded) {
                    popupSetup.restart();
                    searchInput.text = "";
                    root.showAllApps = false;
                    root.rootModel.refresh();
                    searchInput.forceActiveFocus();
                }
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.bottomMargin: menu.bottomGap
            spacing: 0

            // Search field
            Rectangle {
                id: searchBox
                Layout.fillWidth: true
                Layout.leftMargin: 26 * root.px
                Layout.rightMargin: 26 * root.px
                Layout.topMargin: 22 * root.px
                Layout.preferredHeight: 40 * root.px
                radius: height / 2
                color: root.cField
                border.width: 1
                border.color: searchInput.activeFocus ? Qt.rgba(0.22, 0.74, 0.97, 0.55) : root.cFieldBorder

                PlasmaCore.IconItem {
                    id: searchIcon
                    anchors.left: parent.left
                    anchors.leftMargin: 14 * root.px
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16 * root.px
                    height: width
                    source: "search"
                }
                TextInput {
                    id: searchInput
                    anchors.left: searchIcon.right
                    anchors.leftMargin: 10 * root.px
                    anchors.right: parent.right
                    anchors.rightMargin: 16 * root.px
                    anchors.verticalCenter: parent.verticalCenter
                    color: root.cText
                    selectionColor: root.cAccent
                    selectedTextColor: "#05070B"
                    font.pixelSize: 14 * root.px
                    clip: true
                    onTextChanged: root.searchText = text
                    Keys.onEscapePressed: {
                        if (text.length > 0) { text = ""; } else { root.closeMenu(); }
                    }
                    Keys.onDownPressed: if (root.searchText.length > 0) { resultsView.forceActiveFocus(); }
                    Keys.onReturnPressed: menu.runFirstResult()
                    Keys.onEnterPressed: menu.runFirstResult()
                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        text: i18n("Search for apps, settings and documents")
                        color: root.cMuted
                        font: searchInput.font
                        visible: searchInput.text.length === 0
                        elide: Text.ElideRight
                    }
                }
            }

            // Content area
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.topMargin: 18 * root.px

                // Home: Pinned + Recommended
                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 34 * root.px
                    anchors.rightMargin: 34 * root.px
                    spacing: 0
                    visible: root.searchText.length === 0 && !root.showAllApps

                    SectionHeader {
                        title: i18n("Pinned")
                        actionText: i18n("All apps")
                        actionIcon: "go-next"
                        onAction: root.showAllApps = true
                    }
                    GridView {
                        id: pinnedGrid
                        Layout.fillWidth: true
                        Layout.topMargin: 6 * root.px
                        Layout.preferredHeight: cellHeight * 3
                        interactive: count > 18
                        clip: true
                        cellWidth: Math.floor(width / 6)
                        cellHeight: 86 * root.px
                        model: root.rootModel.favoritesModel
                        delegate: AppTile {
                            width: pinnedGrid.cellWidth
                            height: pinnedGrid.cellHeight
                            label: model.display
                            iconSource: model.decoration
                            onActivated: {
                                pinnedGrid.model.trigger(index, "", null);
                                root.closeMenu();
                            }
                        }
                    }

                    SectionHeader {
                        Layout.topMargin: 16 * root.px
                        title: i18n("Recommended")
                    }
                    GridView {
                        id: recentGrid
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.topMargin: 6 * root.px
                        clip: true
                        interactive: false
                        cellWidth: Math.floor(width / 2)
                        cellHeight: 58 * root.px
                        model: root.recentModel
                        delegate: ListRow {
                            width: recentGrid.cellWidth - 6 * root.px
                            height: recentGrid.cellHeight - 4 * root.px
                            label: model.display
                            sublabel: model.description || ""
                            iconSource: model.decoration
                            onActivated: {
                                recentGrid.model.trigger(index, "", null);
                                root.closeMenu();
                            }
                        }
                        PC3.Label {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.topMargin: 14 * root.px
                            visible: recentGrid.count === 0
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            color: root.cMuted
                            font.pixelSize: 13 * root.px
                            text: i18n("The more you use PROF OS, the more recent apps and files will show up here.")
                        }
                    }
                }

                // All apps
                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 34 * root.px
                    anchors.rightMargin: 26 * root.px
                    spacing: 0
                    visible: root.searchText.length === 0 && root.showAllApps

                    SectionHeader {
                        Layout.rightMargin: 8 * root.px
                        title: i18n("All apps")
                        actionText: i18n("Back")
                        actionIcon: "go-previous"
                        actionIconFirst: true
                        onAction: root.showAllApps = false
                    }
                    ListView {
                        id: appsList
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.topMargin: 6 * root.px
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: root.allAppsModel
                        section.property: "display"
                        section.criteria: ViewSection.FirstCharacter
                        section.delegate: Item {
                            width: appsList.width
                            height: 34 * root.px
                            PC3.Label {
                                anchors.left: parent.left
                                anchors.leftMargin: 12 * root.px
                                anchors.verticalCenter: parent.verticalCenter
                                text: section.toUpperCase()
                                color: root.cAccent
                                font.pixelSize: 13 * root.px
                                font.weight: Font.DemiBold
                            }
                        }
                        delegate: ListRow {
                            width: appsList.width - 10 * root.px
                            height: 42 * root.px
                            compact: true
                            label: model.display
                            iconSource: model.decoration
                            onActivated: {
                                appsList.model.trigger(index, "", null);
                                root.closeMenu();
                            }
                        }
                        QQC2.ScrollBar.vertical: PC3.ScrollBar {}
                    }
                }

                // Search results
                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 34 * root.px
                    anchors.rightMargin: 26 * root.px
                    spacing: 0
                    visible: root.searchText.length > 0

                    SectionHeader { title: i18n("Best matches") }
                    ListView {
                        id: resultsView
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.topMargin: 6 * root.px
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: root.runnerModel.count ? root.runnerModel.modelForRow(0) : null
                        currentIndex: 0
                        keyNavigationEnabled: true
                        delegate: ListRow {
                            width: resultsView.width - 10 * root.px
                            height: 52 * root.px
                            label: model.display
                            sublabel: model.description || ""
                            iconSource: model.decoration
                            highlighted: ListView.isCurrentItem
                            onActivated: {
                                resultsView.model.trigger(index, "", null);
                                root.closeMenu();
                            }
                        }
                        Keys.onReturnPressed: menu.runResult(currentIndex)
                        Keys.onEnterPressed: menu.runResult(currentIndex)
                        Keys.onEscapePressed: searchInput.forceActiveFocus()
                        Keys.onUpPressed: {
                            if (currentIndex === 0) { searchInput.forceActiveFocus(); } else { decrementCurrentIndex(); }
                        }
                        PC3.Label {
                            anchors.centerIn: parent
                            visible: resultsView.count === 0
                            color: root.cMuted
                            font.pixelSize: 13 * root.px
                            text: i18n("No results for “%1”", root.searchText)
                        }
                    }
                }
            }

            // Footer: user + power
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 62 * root.px
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 1
                    radius: 11 * root.px
                    color: Qt.rgba(0, 0, 0, 0.22)
                    Rectangle {
                        anchors.top: parent.top
                        width: parent.width
                        height: 1
                        color: Qt.rgba(1, 1, 1, 0.07)
                    }
                }
                MouseArea {
                    id: userArea
                    anchors.left: parent.left
                    anchors.leftMargin: 34 * root.px
                    anchors.verticalCenter: parent.verticalCenter
                    width: userRow.implicitWidth + 20 * root.px
                    height: 40 * root.px
                    hoverEnabled: true
                    onClicked: { executable.connectSource("systemsettings kcm_users"); root.closeMenu(); }
                    Rectangle {
                        anchors.fill: parent
                        radius: 6 * root.px
                        color: userArea.containsMouse ? root.cHover : "transparent"
                    }
                    RowLayout {
                        id: userRow
                        anchors.left: parent.left
                        anchors.leftMargin: 10 * root.px
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 12 * root.px
                        Rectangle {
                            Layout.preferredWidth: 30 * root.px
                            Layout.preferredHeight: 30 * root.px
                            radius: width / 2
                            gradient: Gradient {
                                GradientStop { position: 0.0; color: "#38BDF8" }
                                GradientStop { position: 1.0; color: "#6366F1" }
                            }
                            PC3.Label {
                                anchors.centerIn: parent
                                text: (kuser.fullName || kuser.loginName || "P").charAt(0).toUpperCase()
                                color: "#05070B"
                                font.pixelSize: 14 * root.px
                                font.weight: Font.Bold
                            }
                        }
                        PC3.Label {
                            text: kuser.fullName || kuser.loginName
                            color: root.cText
                            font.pixelSize: 13 * root.px
                        }
                    }
                }
                MouseArea {
                    id: powerButton
                    anchors.right: parent.right
                    anchors.rightMargin: 30 * root.px
                    anchors.verticalCenter: parent.verticalCenter
                    width: 40 * root.px
                    height: 40 * root.px
                    hoverEnabled: true
                    onClicked: powerMenu.openRelative()
                    Rectangle {
                        anchors.fill: parent
                        radius: 6 * root.px
                        color: powerButton.pressed ? root.cPress : (powerButton.containsMouse ? root.cHover : "transparent")
                    }
                    PlasmaCore.IconItem {
                        anchors.centerIn: parent
                        width: 18 * root.px
                        height: width
                        source: "system-shutdown"
                    }
                    PC3.ToolTip.text: i18n("Power")
                    PC3.ToolTip.visible: containsMouse
                    PC3.ToolTip.delay: 500
                }
            }
        }

        Instantiator {
            model: systemModel
            delegate: PC2.MenuItem {
                text: model.display
                icon: model.decoration
                onClicked: systemModel.trigger(index, "", null)
            }
            onObjectAdded: powerMenu.addMenuItem(object)
            onObjectRemoved: powerMenu.removeMenuItem(object)
        }
        PC2.Menu {
            id: powerMenu
            visualParent: powerButton
            placement: PlasmaCore.Types.TopPosedRightAlignedPopup
        }

        function runResult(row) {
            if (resultsView.model && resultsView.count > 0) {
                resultsView.model.trigger(Math.max(0, row), "", null);
                root.closeMenu();
            }
        }
        function runFirstResult() { runResult(0); }
    }

    // ---- Reusable pieces ----
    component SectionHeader: RowLayout {
        id: header
        readonly property Item r: plasmoid.rootItem
        property string title: ""
        property string actionText: ""
        property string actionIcon: ""
        property bool actionIconFirst: false
        signal action()
        Layout.fillWidth: true
        Layout.preferredHeight: 32 * r.px
        Layout.leftMargin: 12 * r.px
        PC3.Label {
            text: header.title
            color: r.cText
            font.pixelSize: 14 * r.px
            font.weight: Font.DemiBold
            Layout.fillWidth: true
        }
        MouseArea {
            id: actionArea
            visible: header.actionText.length > 0
            Layout.preferredWidth: actionRow.implicitWidth + 22 * r.px
            Layout.preferredHeight: 28 * r.px
            hoverEnabled: true
            onClicked: header.action()
            Rectangle {
                anchors.fill: parent
                radius: 5 * r.px
                color: actionArea.pressed ? Qt.rgba(1, 1, 1, 0.14) : (actionArea.containsMouse ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(1, 1, 1, 0.06))
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.06)
            }
            RowLayout {
                id: actionRow
                anchors.centerIn: parent
                spacing: 6 * r.px
                layoutDirection: header.actionIconFirst ? Qt.RightToLeft : Qt.LeftToRight
                PC3.Label {
                    text: header.actionText
                    color: r.cText
                    font.pixelSize: 12 * r.px
                }
                PlasmaCore.IconItem {
                    Layout.preferredWidth: 12 * r.px
                    Layout.preferredHeight: 12 * r.px
                    source: header.actionIcon
                }
            }
        }
    }

    component AppTile: MouseArea {
        id: tile
        readonly property Item r: plasmoid.rootItem
        property string label: ""
        property var iconSource
        signal activated()
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton
        onClicked: tile.activated()
        Rectangle {
            anchors.fill: parent
            anchors.margins: 3 * r.px
            radius: 6 * r.px
            color: tile.pressed ? r.cPress : (tile.containsMouse ? r.cHover : "transparent")
            Behavior on color { ColorAnimation { duration: 100 } }
        }
        ColumnLayout {
            anchors.centerIn: parent
            width: parent.width - 12 * r.px
            spacing: 8 * r.px
            PlasmaCore.IconItem {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 32 * r.px
                Layout.preferredHeight: 32 * r.px
                source: tile.iconSource
                scale: tile.pressed ? 0.9 : 1
                Behavior on scale { NumberAnimation { duration: 100 } }
            }
            PC3.Label {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: tile.label
                color: r.cText
                font.pixelSize: 12 * r.px
                elide: Text.ElideRight
                maximumLineCount: 1
            }
        }
    }

    component ListRow: MouseArea {
        id: row
        readonly property Item r: plasmoid.rootItem
        property string label: ""
        property string sublabel: ""
        property var iconSource
        property bool compact: false
        property bool highlighted: false
        signal activated()
        hoverEnabled: true
        onClicked: row.activated()
        Rectangle {
            anchors.fill: parent
            radius: 6 * r.px
            color: row.pressed ? r.cPress : ((row.containsMouse || row.highlighted) ? r.cHover : "transparent")
        }
        Rectangle {
            visible: row.highlighted
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 3 * r.px
            height: parent.height * 0.42
            radius: width / 2
            color: r.cAccent
        }
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12 * r.px
            anchors.rightMargin: 10 * r.px
            spacing: 12 * r.px
            PlasmaCore.IconItem {
                Layout.preferredWidth: (row.compact ? 24 : 30) * r.px
                Layout.preferredHeight: Layout.preferredWidth
                source: row.iconSource
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                PC3.Label {
                    Layout.fillWidth: true
                    text: row.label
                    color: r.cText
                    font.pixelSize: 13 * r.px
                    elide: Text.ElideRight
                }
                PC3.Label {
                    Layout.fillWidth: true
                    visible: row.sublabel.length > 0 && !row.compact
                    text: row.sublabel
                    color: r.cMuted
                    font.pixelSize: 11 * r.px
                    elide: Text.ElideRight
                }
            }
        }
    }

    Component.onCompleted: {
        if (plasmoid.hasOwnProperty("activationTogglesExpanded")) {
            plasmoid.activationTogglesExpanded = true;
        }
        pickAllApps();
    }
}
