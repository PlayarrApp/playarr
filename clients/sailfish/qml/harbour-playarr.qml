import QtQuick 2.6
import Sailfish.Silica 1.0
import "components"
import "pages"
import "startRoute.js" as StartRoute
import "components/LayoutDump.js" as LayoutDump

ApplicationWindow {
    id: app
    allowedOrientations: Orientation.Portrait
    _defaultPageOrientations: Orientation.Portrait
    cover: Component {
        CoverBackground {
            Label { renderType: Text.NativeRendering;
                anchors.centerIn: parent
                text: "Playarr"
                font.family: Tokens.family
            }
        }
    }

    Component.onCompleted: Tokens.u = Screen.width / 390

    Rectangle { id: borderProbe; visible: false }   // a Rectangle with no border set: Qt's default pen
    // Parity layout export (docs/parity/LAYOUT.md); only a PLAYARR_STEPS `js:layoutDump()` step calls it.
    function layoutDump() {
        LayoutDump.dump(app.contentItem, Tokens.u, Tokens.weightOfFamily(), function (line) { console.log(line) }, function (item) {
            var a = item.Accessible   // the item's real accessibility name and role
            return { name: a.name, role: a.role }
        }, { width: borderProbe.border.width, color: borderProbe.border.color }, ParityScreen)
    }

    Connections {
        target: pageStack.currentPage
        ignoreUnknownSignals: true
        onParityCaptureLayoutDumpRequested: app.layoutDump()
    }

    function showStart() {
        pageStack.replaceAbove(null, startPage(Api.signedIn, Api.profiles.length))
    }

    function startPage(signedIn, profileCount) {
        var route = StartRoute.initialRoute(signedIn, profileCount)
        return route === "profiles" ? profilesPage : route === "main" ? mainPage : linkPage
    }

    initialPage: startPage(Api.signedIn, Api.profiles.length)
    Component { id: linkPage; LinkPage {} }
    Component { id: profilesPage; ProfilesPage {} }
    Component { id: mainPage; MainPage {} }

    DownloadNotices {}
    KeepRules {}

    Connections {
        target: Api
        // The signed-in profile was removed or its refresh token revoked.
        onSessionChanged: if (!Api.signedIn && pageStack.depth > 0 && pageStack.currentPage.objectName !== "link") app.showStart()
        // The active profile's PIN unlock lease expired (403 pin_required): open the PIN prompt.
        onPinRequired: if (!pageStack.currentPage || pageStack.currentPage.objectName !== "pin") pageStack.push(Qt.resolvedUrl("pages/PinPage.qml"), { profile: profile })
    }
}
