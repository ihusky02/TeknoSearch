import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtWebEngine

ApplicationWindow {
    id: win
    visible: true
    width: 408
    height: 900
    title: "TeknoSearch"

    // Adaptive scaling & theme (Fairphone 5 OLED: crisp light Chrome or deep dark Incognito)
    property bool isFullscreen: false
    property int currentTabIndex: 0
    property int nextTabId: 1
    property bool omniboxEditing: false
    property bool findBarVisible: false
    property string findStatusText: ""
    property string activeOverlay: "" // "" | "tabs" | "menu" | "bookmarks" | "history" | "downloads" | "settings" | "security"
    property string toastText: ""
    property var bookmarksList: []
    property var historyList: []
    property var hwInfo: ({})

    // Pending security dialogs
    property var pendingPermTab: null
    property url pendingPermOrigin: ""
    property int pendingPermFeature: 0
    property string pendingPermLabel: ""

    property var pendingCertError: null
    property string pendingCertUrl: ""
    property string pendingCertDesc: ""

    readonly property bool isIncognito: currentTabData ? !!currentTabData.incognito : false
    readonly property var currentTabData: (currentTabIndex >= 0 && currentTabIndex < tabsModel.count)
                                          ? tabsModel.get(currentTabIndex) : null
    readonly property var currentWebView: {
        if (currentTabIndex >= 0 && currentTabIndex < tabRepeater.count) {
            var item = tabRepeater.itemAt(currentTabIndex)
            return item ? item.webView : null
        }
        return null
    }
    readonly property string currentUrl: currentTabData ? (currentTabData.url || "") : ""
    readonly property string currentTitle: currentTabData ? (currentTabData.title || "") : ""
    readonly property bool isNewTab: currentUrl === "" || currentUrl === "about:blank"
    readonly property bool isHttps: currentUrl.indexOf("https://") === 0
    readonly property bool isHttpInsecure: currentUrl.indexOf("http://") === 0
    readonly property bool currentBookmarked: (!isNewTab && bookmarksVersion >= 0) ? browserCtrl.isBookmarked(currentUrl) : false
    property int bookmarksVersion: 0

    readonly property color bgChrome: isIncognito ? "#1f1b24" : "#ffffff"
    readonly property color bgSurface: isIncognito ? "#2d2836" : "#f1f3f4"
    readonly property color bgPage: isIncognito ? "#141218" : "#ffffff"
    readonly property color fgPrimary: isIncognito ? "#f1f5f9" : "#202124"
    readonly property color fgSecondary: isIncognito ? "#a1a1aa" : "#5f6368"
    readonly property color accentColor: isIncognito ? "#bb86fc" : "#1a73e8"
    readonly property color borderColor: isIncognito ? "#3f384a" : "#e0e3e7"

    color: bgPage

    ListModel { id: tabsModel }
    ListModel { id: downloadsModel }

    // ------------------------------------------------------------------
    // Profiles (Persistent Normal + RAM-only OffTheRecord Incognito)
    // ------------------------------------------------------------------

    WebEngineProfile {
        id: persistentProfile
        storageName: "teknosearch"
        persistentStoragePath: browserCtrl.webStorageDir
        cachePath: browserCtrl.webCacheDir
        offTheRecord: false
        httpCacheType: WebEngineProfile.DiskHttpCache
        persistentCookiesPolicy: WebEngineProfile.AllowPersistentCookies
        httpUserAgent: browserCtrl.desktopMode ? browserCtrl.desktopUserAgent : browserCtrl.mobileUserAgent
        downloadPath: browserCtrl.downloadsDir

        Component.onCompleted: browserCtrl.attachProfile(persistentProfile)
        onDownloadRequested: function(dl) { win.handleDownload(dl) }
    }

    WebEngineProfile {
        id: incognitoProfile
        offTheRecord: true
        httpCacheType: WebEngineProfile.MemoryHttpCache
        persistentCookiesPolicy: WebEngineProfile.NoPersistentCookies
        httpUserAgent: browserCtrl.desktopMode ? browserCtrl.desktopUserAgent : browserCtrl.mobileUserAgent
        downloadPath: browserCtrl.downloadsDir

        Component.onCompleted: browserCtrl.attachProfile(incognitoProfile)
        onDownloadRequested: function(dl) { win.handleDownload(dl) }
    }

    // ------------------------------------------------------------------
    // Core Browser Actions
    // ------------------------------------------------------------------

    function showToast(msg) {
        toastText = msg || ""
        toastTimer.restart()
    }

    function openNewTab(urlStr, incognito) {
        var tid = nextTabId++
        var u = urlStr ? browserCtrl.resolveOmniboxInput(urlStr) : ""
        tabsModel.append({
            tabId: tid,
            url: u,
            title: u ? browserCtrl.displayHost(u) : (incognito ? "Karta Incognito" : "Nowa karta"),
            incognito: !!incognito,
            loading: false,
            progress: 0,
            canBack: false,
            canForward: false
        })
        currentTabIndex = tabsModel.count - 1
        activeOverlay = ""
        omniboxEditing = false
        browserCtrl.clearSuggestions()
    }

    function closeTab(idx) {
        if (idx < 0 || idx >= tabsModel.count) return
        tabsModel.remove(idx)
        if (tabsModel.count === 0) {
            openNewTab("", false)
            return
        }
        if (currentTabIndex >= tabsModel.count) {
            currentTabIndex = tabsModel.count - 1
        } else if (currentTabIndex > idx) {
            currentTabIndex -= 1
        }
    }

    function navigateCurrent(inputText) {
        var resolved = browserCtrl.resolveOmniboxInput(inputText)
        if (!resolved) return
        omniboxEditing = false
        omniboxInput.focus = false
        browserCtrl.clearSuggestions()
        activeOverlay = ""
        if (currentTabIndex >= 0 && currentTabIndex < tabsModel.count) {
            tabsModel.setProperty(currentTabIndex, "url", resolved)
        }
        if (currentWebView) {
            currentWebView.url = resolved
        }
    }

    function goHome() {
        omniboxEditing = false
        browserCtrl.clearSuggestions()
        if (currentTabIndex >= 0 && currentTabIndex < tabsModel.count) {
            tabsModel.setProperty(currentTabIndex, "url", "")
            tabsModel.setProperty(currentTabIndex, "title", isIncognito ? "Karta Incognito" : "Nowa karta")
        }
        if (currentWebView) {
            currentWebView.url = "about:blank"
        }
    }

    function handleDownload(dl) {
        var fname = browserCtrl.sanitizeDownloadName(dl.downloadFileName || dl.suggestedFileName || "plik")
        dl.downloadDirectory = browserCtrl.downloadsDir
        dl.downloadFileName = fname
        dl.accept()
        downloadsModel.insert(0, {
            fileName: fname,
            received: 0,
            total: Math.max(1, dl.totalBytes),
            done: false,
            path: browserCtrl.downloadsDir + "/" + fname
        })
        var rowRef = 0
        dl.receivedBytesChanged.connect(function() {
            for (var i = 0; i < downloadsModel.count; i++) {
                if (downloadsModel.get(i).fileName === fname) {
                    downloadsModel.setProperty(i, "received", dl.receivedBytes)
                    if (dl.totalBytes > 0) downloadsModel.setProperty(i, "total", dl.totalBytes)
                    break
                }
            }
        })
        dl.isFinishedChanged.connect(function() {
            if (dl.isFinished) {
                for (var i = 0; i < downloadsModel.count; i++) {
                    if (downloadsModel.get(i).fileName === fname) {
                        downloadsModel.setProperty(i, "done", true)
                        break
                    }
                }
                showToast("Pobrano: " + fname)
            }
        })
        showToast("Pobieranie: " + fname)
    }

    function permissionLabel(feature) {
        if (feature === WebEngineView.MediaAudioCapture) return "Mikrofon"
        if (feature === WebEngineView.MediaVideoCapture) return "Kamera"
        if (feature === WebEngineView.MediaAudioVideoCapture) return "Kamera i mikrofon"
        if (feature === WebEngineView.Geolocation) return "Lokalizacja (GPS)"
        if (feature === WebEngineView.Notifications) return "Powiadomienia"
        if (feature === WebEngineView.DesktopVideoCapture) return "Udostępnianie ekranu"
        return "Uprawnienie systemowe"
    }

    function refreshLists() {
        bookmarksList = browserCtrl.listBookmarks("")
        historyList = browserCtrl.listHistory("", 150)
        bookmarksVersion += 1
    }

    Connections {
        target: browserCtrl
        function onBookmarksChanged() { win.refreshLists() }
        function onHistoryChanged() { win.historyList = browserCtrl.listHistory("", 150) }
    }

    Timer {
        id: toastTimer
        interval: 2800
        onTriggered: win.toastText = ""
    }

    Timer {
        id: suggestDebounce
        interval: 180
        onTriggered: {
            if (win.omniboxEditing) {
                browserCtrl.fetchSuggestions(omniboxInput.text, win.isIncognito)
            }
        }
    }

    Component.onCompleted: {
        hwInfo = browserCtrl.deviceHardwareInfo()
        refreshLists()
        if (browserCtrl.initialUrl && browserCtrl.initialUrl.length > 0) {
            openNewTab(browserCtrl.initialUrl, false)
        } else {
            openNewTab("", false)
        }
    }

    // ------------------------------------------------------------------
    // Top Chrome Omnibox Header
    // ------------------------------------------------------------------

    Rectangle {
        id: topBar
        visible: !win.isFullscreen
        anchors { top: parent.top; left: parent.left; right: parent.right }
        height: visible ? 58 : 0
        color: win.bgChrome
        z: 50

        RowLayout {
            anchors { fill: parent; leftMargin: 8; rightMargin: 8; topMargin: 6; bottomMargin: 6 }
            spacing: 6

            // Security Shield / Lock Button
            Rectangle {
                Layout.preferredWidth: 38
                Layout.preferredHeight: 40
                radius: 20
                color: win.bgSurface

                Column {
                    anchors.centerIn: parent
                    spacing: 0
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        font.pixelSize: 15
                        color: {
                            if (win.isIncognito) return "#bb86fc"
                            if (win.isHttpInsecure) return "#ea580c"
                            if (win.isHttps) return "#16a34a"
                            return "#1a73e8"
                        }
                        text: {
                            if (win.isIncognito) return "🕶"
                            if (win.isHttpInsecure) return "⚠"
                            if (win.isHttps) return "🔒"
                            return "🛡"
                        }
                    }
                    Text {
                        visible: secShield.totalBlocked > 0
                        anchors.horizontalCenter: parent.horizontalCenter
                        font.pixelSize: 9
                        font.bold: true
                        color: win.accentColor
                        text: secShield.totalBlocked > 999 ? "999+" : String(secShield.totalBlocked)
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        win.omniboxEditing = false
                        win.activeOverlay = (win.activeOverlay === "security") ? "" : "security"
                    }
                }
            }

            // Smart Omnibox Pill (Address + Google Search)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 42
                radius: 21
                color: win.bgSurface
                border.width: win.omniboxEditing ? 2 : 0
                border.color: win.accentColor

                TextInput {
                    id: omniboxInput
                    anchors {
                        fill: parent
                        leftMargin: 14
                        rightMargin: clearBoxBtn.visible ? 36 : 14
                    }
                    verticalAlignment: TextInput.AlignVCenter
                    color: win.fgPrimary
                    selectionColor: win.accentColor
                    selectedTextColor: "#ffffff"
                    font.pixelSize: 15
                    clip: true
                    inputMethodHints: Qt.ImhUrlCharactersOnly | Qt.ImhNoAutoUppercase
                    text: win.omniboxEditing
                          ? text
                          : (win.isNewTab ? "" : browserCtrl.displayHost(win.currentUrl))

                    onActiveFocusChanged: {
                        if (activeFocus) {
                            win.omniboxEditing = true
                            win.activeOverlay = ""
                            text = win.isNewTab ? "" : win.currentUrl
                            selectAll()
                        } else {
                            win.omniboxEditing = false
                        }
                    }

                    onTextEdited: {
                        if (win.omniboxEditing) {
                            suggestDebounce.restart()
                        }
                    }

                    onAccepted: win.navigateCurrent(text)
                }

                Text {
                    visible: !win.omniboxEditing && win.isNewTab
                    anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                    text: win.isIncognito ? "Szukaj prywatnie w Google..." : "Szukaj w Google lub wpisz adres"
                    color: win.fgSecondary
                    font.pixelSize: 14
                }

                // Clear button when editing
                Rectangle {
                    id: clearBoxBtn
                    visible: win.omniboxEditing && omniboxInput.text.length > 0
                    width: 28; height: 28; radius: 14
                    anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                    color: "transparent"
                    Text {
                        anchors.centerIn: parent
                        text: "✕"
                        font.pixelSize: 14
                        color: win.fgSecondary
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            omniboxInput.text = ""
                            browserCtrl.clearSuggestions()
                        }
                    }
                }
            }

            // Tab Switcher Badge [N]
            Rectangle {
                Layout.preferredWidth: 36
                Layout.preferredHeight: 36
                radius: 8
                color: "transparent"
                border.width: 2
                border.color: win.fgPrimary

                Text {
                    anchors.centerIn: parent
                    text: tabsModel.count > 99 ? ":D" : String(tabsModel.count)
                    font.pixelSize: 13
                    font.bold: true
                    color: win.fgPrimary
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        win.omniboxEditing = false
                        omniboxInput.focus = false
                        win.activeOverlay = (win.activeOverlay === "tabs") ? "" : "tabs"
                    }
                }
            }

            // Overflow Menu (⋮)
            Rectangle {
                Layout.preferredWidth: 34
                Layout.preferredHeight: 40
                radius: 17
                color: win.activeOverlay === "menu" ? win.bgSurface : "transparent"

                Text {
                    anchors.centerIn: parent
                    text: "⋮"
                    font.pixelSize: 22
                    font.bold: true
                    color: win.fgPrimary
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        win.omniboxEditing = false
                        omniboxInput.focus = false
                        win.activeOverlay = (win.activeOverlay === "menu") ? "" : "menu"
                    }
                }
            }
        }

        // Loading progress bar
        Rectangle {
            visible: win.currentTabData && win.currentTabData.loading && win.currentTabData.progress < 100
            anchors { left: parent.left; bottom: parent.bottom }
            height: 3
            width: parent.width * ((win.currentTabData ? win.currentTabData.progress : 0) / 100.0)
            color: win.accentColor
        }

        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: 1
            color: win.borderColor
        }
    }

    // ------------------------------------------------------------------
    // Find-in-Page Bar
    // ------------------------------------------------------------------

    Rectangle {
        id: findBar
        visible: win.findBarVisible && !win.isFullscreen
        anchors { top: topBar.bottom; left: parent.left; right: parent.right }
        height: visible ? 48 : 0
        color: win.bgChrome
        z: 45

        RowLayout {
            anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
            spacing: 6

            TextField {
                id: findInput
                Layout.fillWidth: true
                placeholderText: "Znajdź na stronie..."
                color: win.fgPrimary
                onTextChanged: {
                    if (win.currentWebView) {
                        win.currentWebView.findText(text)
                    }
                }
            }

            Button {
                text: "▲"
                Layout.preferredWidth: 36
                onClicked: if (win.currentWebView) win.currentWebView.findText(findInput.text, WebEngineView.FindBackward)
            }
            Button {
                text: "▼"
                Layout.preferredWidth: 36
                onClicked: if (win.currentWebView) win.currentWebView.findText(findInput.text)
            }
            Button {
                text: "✕"
                Layout.preferredWidth: 36
                onClicked: {
                    win.findBarVisible = false
                    findInput.text = ""
                    if (win.currentWebView) win.currentWebView.findText("")
                }
            }
        }
    }

    // ------------------------------------------------------------------
    // Main WebEngine Multi-Tab Viewport + Chrome New Tab Page
    // ------------------------------------------------------------------

    Item {
        id: viewport
        anchors {
            top: findBar.bottom
            left: parent.left
            right: parent.right
            bottom: bottomBar.top
        }

        Repeater {
            id: tabRepeater
            model: tabsModel

            Item {
                id: tabWrapper
                anchors.fill: parent
                visible: index === win.currentTabIndex
                property alias webView: wv

                WebEngineView {
                    id: wv
                    anchors.fill: parent
                    visible: model.url !== "" && model.url !== "about:blank"
                    profile: model.incognito ? incognitoProfile : persistentProfile
                    url: model.url || "about:blank"
                    zoomFactor: browserCtrl.defaultZoom

                    settings.javascriptCanOpenWindows: false
                    settings.allowRunningInsecureContent: false
                    settings.localContentCanAccessRemoteUrls: false
                    settings.localContentCanAccessFileUrls: false
                    settings.dnsPrefetchEnabled: false
                    settings.hyperlinkAuditingEnabled: false
                    settings.accelerated2dCanvasEnabled: true
                    settings.webGLEnabled: true
                    settings.fullScreenSupportEnabled: true
                    settings.touchIconsEnabled: true
                    settings.focusOnNavigationEnabled: true

                    onUrlChanged: {
                        var u = url.toString()
                        if (u === "about:blank") return
                        if (index >= 0 && index < tabsModel.count) {
                            tabsModel.setProperty(index, "url", u)
                            tabsModel.setProperty(index, "canBack", canGoBack)
                            tabsModel.setProperty(index, "canForward", canGoForward)
                        }
                    }

                    onTitleChanged: {
                        if (index >= 0 && index < tabsModel.count && title && title.length > 0 && url.toString() !== "about:blank") {
                            tabsModel.setProperty(index, "title", title)
                        }
                    }

                    onLoadingChanged: function(info) {
                        if (index >= 0 && index < tabsModel.count) {
                            var isLd = (info.status === WebEngineView.LoadStartedStatus)
                            tabsModel.setProperty(index, "loading", isLd)
                            tabsModel.setProperty(index, "canBack", canGoBack)
                            tabsModel.setProperty(index, "canForward", canGoForward)
                            if (info.status === WebEngineView.LoadSucceededStatus && !model.incognito) {
                                browserCtrl.recordHistory(url.toString(), title)
                            }
                        }
                    }

                    onLoadProgressChanged: {
                        if (index >= 0 && index < tabsModel.count) {
                            tabsModel.setProperty(index, "progress", loadProgress)
                        }
                    }

                    onNavigationRequested: function(request) {
                        var u = request.url.toString()
                        if (u.indexOf("tel:") === 0 || u.indexOf("mailto:") === 0 || u.indexOf("message:") === 0) {
                            request.reject()
                            browserCtrl.openExternalUrl(u)
                        }
                    }

                    onNewWindowRequested: function(request) {
                        var u = request.requestedUrl.toString()
                        if (u && u.length > 0) {
                            win.openNewTab(u, model.incognito)
                        }
                    }

                    onFullScreenRequested: function(request) {
                        request.accept()
                        win.isFullscreen = request.toggleOn
                    }

                    onFeaturePermissionRequested: function(securityOrigin, feature) {
                        win.pendingPermTab = wv
                        win.pendingPermOrigin = securityOrigin
                        win.pendingPermFeature = feature
                        win.pendingPermLabel = win.permissionLabel(feature)
                        permissionDialog.open()
                    }

                    onCertificateError: function(error) {
                        error.defer()
                        win.pendingCertError = error
                        win.pendingCertUrl = error.url.toString()
                        win.pendingCertDesc = error.description || "Nieprawidłowy lub niezaufany certyfikat SSL/TLS."
                        certErrorDialog.open()
                    }
                }

                // Chrome-style New Tab Page (Google Search + Speed Dial + Security Summary)
                Flickable {
                    visible: model.url === "" || model.url === "about:blank"
                    anchors.fill: parent
                    contentHeight: ntpCol.height + 40
                    clip: true

                    Column {
                        id: ntpCol
                        anchors { left: parent.left; right: parent.right; margins: 20 }
                        y: 28
                        spacing: 22

                        // Incognito badge or Google Wordmark
                        Column {
                            width: parent.width
                            spacing: 6

                            Row {
                                visible: !model.incognito
                                anchors.horizontalCenter: parent.horizontalCenter
                                Text { text: "G"; font.pixelSize: 44; font.bold: true; color: "#4285f4" }
                                Text { text: "o"; font.pixelSize: 44; font.bold: true; color: "#ea4335" }
                                Text { text: "o"; font.pixelSize: 44; font.bold: true; color: "#fbbc05" }
                                Text { text: "g"; font.pixelSize: 44; font.bold: true; color: "#4285f4" }
                                Text { text: "l"; font.pixelSize: 44; font.bold: true; color: "#34a853" }
                                Text { text: "e"; font.pixelSize: 44; font.bold: true; color: "#ea4335" }
                            }

                            Column {
                                visible: model.incognito
                                width: parent.width
                                spacing: 6
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: "🕶 Tryb Incognito"
                                    font.pixelSize: 26
                                    font.bold: true
                                    color: "#bb86fc"
                                }
                                Text {
                                    width: parent.width
                                    horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.WordWrap
                                    font.pixelSize: 13
                                    color: win.fgSecondary
                                    text: "Historia, ciasteczka i cache działają wyłącznie w pamięci RAM i znikają po zamknięciu karty."
                                }
                            }
                        }

                        // Rounded Google Search Pill
                        Rectangle {
                            width: parent.width
                            height: 50
                            radius: 25
                            color: win.bgSurface
                            border.width: 1
                            border.color: win.borderColor

                            RowLayout {
                                anchors { fill: parent; leftMargin: 16; rightMargin: 12 }
                                spacing: 10
                                Text { text: "🔍"; font.pixelSize: 18 }
                                TextInput {
                                    id: ntpSearchInput
                                    Layout.fillWidth: true
                                    color: win.fgPrimary
                                    font.pixelSize: 15
                                    verticalAlignment: TextInput.AlignVCenter
                                    onAccepted: {
                                        if (text.trim().length > 0) {
                                            win.navigateCurrent(text)
                                            text = ""
                                        }
                                    }
                                    Text {
                                        visible: parent.text.length === 0
                                        text: "Szukaj w Google lub wpisz adres..."
                                        color: win.fgSecondary
                                        font.pixelSize: 15
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }
                            }
                        }

                        // Speed Dial Shortcuts (Chrome tiles)
                        Grid {
                            width: parent.width
                            columns: 4
                            rowSpacing: 16
                            columnSpacing: 8

                            readonly property real tileW: (width - 24) / 4

                            Repeater {
                                model: [
                                    { label: "Google", url: "https://www.google.com", icon: "G", col: "#1a73e8" },
                                    { label: "YouTube", url: "https://m.youtube.com", icon: "▶", col: "#dc2626" },
                                    { label: "Gmail", url: "https://mail.google.com", icon: "M", col: "#ea4335" },
                                    { label: "Mapy", url: "https://maps.google.com", icon: "📍", col: "#16a34a" },
                                    { label: "Dysk", url: "https://drive.google.com", icon: "D", col: "#0f9d58" },
                                    { label: "Zdjęcia", url: "https://photos.google.com", icon: "P", col: "#f59e0b" },
                                    { label: "Wiadomości", url: "https://news.google.com/?hl=pl&gl=PL", icon: "N", col: "#2563eb" },
                                    { label: "Wikipedia", url: "https://pl.m.wikipedia.org", icon: "W", col: "#475569" }
                                ]
                                delegate: Column {
                                    width: parent.tileW
                                    spacing: 6
                                    Rectangle {
                                        width: 52; height: 52; radius: 26
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        color: modelData.col
                                        Text {
                                            anchors.centerIn: parent
                                            text: modelData.icon
                                            color: "#ffffff"
                                            font.pixelSize: 20
                                            font.bold: true
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            onClicked: win.navigateCurrent(modelData.url)
                                        }
                                    }
                                    Text {
                                        width: parent.width
                                        horizontalAlignment: Text.AlignHCenter
                                        elide: Text.ElideRight
                                        font.pixelSize: 12
                                        color: win.fgPrimary
                                        text: modelData.label
                                    }
                                }
                            }
                        }

                        // Security Shield Live Status Card
                        Rectangle {
                            width: parent.width
                            height: shieldCol.height + 24
                            radius: 14
                            color: win.bgSurface
                            border.width: 1
                            border.color: win.borderColor

                            Column {
                                id: shieldCol
                                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                                spacing: 4
                                Text {
                                    text: "🛡 Tarcza TeknoSearch (Chromium 140)"
                                    font.bold: true
                                    font.pixelSize: 13
                                    color: win.accentColor
                                }
                                Text {
                                    width: parent.width
                                    wrapMode: Text.WordWrap
                                    font.pixelSize: 12
                                    color: win.fgSecondary
                                    text: "Zablokowano " + secShield.totalBlocked + " reklam i trackerów • "
                                          + (browserCtrl.httpsFirstEnabled ? "HTTPS-First aktywne" : "HTTPS-First wył.")
                                          + (browserCtrl.blockThirdPartyCookies ? " • Blokada 3rd-party cookies" : "")
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: win.activeOverlay = "settings"
                            }
                        }

                        // User Bookmarks Quick Strip
                        Column {
                            visible: win.bookmarksList.length > 0
                            width: parent.width
                            spacing: 8

                            Text {
                                text: "Zakładki"
                                font.bold: true
                                font.pixelSize: 14
                                color: win.fgPrimary
                            }

                            Repeater {
                                model: win.bookmarksList.slice(0, 6)
                                delegate: Rectangle {
                                    width: ntpCol.width
                                    height: 46
                                    radius: 10
                                    color: win.bgSurface
                                    RowLayout {
                                        anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                                        Text { text: "★"; color: "#f59e0b"; font.pixelSize: 16 }
                                        Column {
                                            Layout.fillWidth: true
                                            Text {
                                                width: parent.width
                                                elide: Text.ElideRight
                                                text: modelData.title || modelData.url
                                                color: win.fgPrimary
                                                font.pixelSize: 13
                                                font.bold: true
                                            }
                                            Text {
                                                width: parent.width
                                                elide: Text.ElideRight
                                                text: browserCtrl.displayHost(modelData.url)
                                                color: win.fgSecondary
                                                font.pixelSize: 11
                                            }
                                        }
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        onClicked: win.navigateCurrent(modelData.url)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------------
    // Omnibox Google Suggest + History/Bookmarks Dropdown
    // ------------------------------------------------------------------

    Rectangle {
        visible: win.omniboxEditing && browserCtrl.suggestions.length > 0
        anchors {
            top: topBar.bottom
            left: parent.left
            right: parent.right
        }
        height: Math.min(340, suggestList.contentHeight + 8)
        color: win.bgChrome
        border.width: 1
        border.color: win.borderColor
        z: 80

        ListView {
            id: suggestList
            anchors { fill: parent; margins: 4 }
            clip: true
            model: browserCtrl.suggestions

            delegate: Rectangle {
                width: suggestList.width
                height: 48
                color: sugMa.pressed ? win.bgSurface : "transparent"

                RowLayout {
                    anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                    spacing: 10

                    Text {
                        font.pixelSize: 15
                        color: modelData.kind === "bookmark" ? "#f59e0b" : win.fgSecondary
                        text: modelData.kind === "bookmark" ? "★" : (modelData.kind === "history" ? "🕒" : "🔍")
                    }

                    Column {
                        Layout.fillWidth: true
                        Text {
                            width: parent.width
                            elide: Text.ElideRight
                            font.pixelSize: 14
                            color: win.fgPrimary
                            text: modelData.title || modelData.url || ""
                        }
                        Text {
                            visible: modelData.kind !== "search"
                            width: parent.width
                            elide: Text.ElideRight
                            font.pixelSize: 11
                            color: win.fgSecondary
                            text: modelData.url || ""
                        }
                    }
                }

                MouseArea {
                    id: sugMa
                    anchors.fill: parent
                    onClicked: win.navigateCurrent(modelData.url || modelData.title)
                }
            }
        }
    }

    // ------------------------------------------------------------------
    // Bottom Ergonomic Thumb Navigation Bar
    // ------------------------------------------------------------------

    Rectangle {
        id: bottomBar
        visible: !win.isFullscreen
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: visible ? 52 : 0
        color: win.bgChrome
        z: 50

        Rectangle {
            anchors { top: parent.top; left: parent.left; right: parent.right }
            height: 1
            color: win.borderColor
        }

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // Back
            Item {
                Layout.fillWidth: true; Layout.fillHeight: true
                Text {
                    anchors.centerIn: parent
                    text: "←"
                    font.pixelSize: 22
                    color: (win.currentTabData && win.currentTabData.canBack) ? win.fgPrimary : win.borderColor
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: if (win.currentWebView && win.currentWebView.canGoBack) win.currentWebView.goBack()
                }
            }

            // Forward
            Item {
                Layout.fillWidth: true; Layout.fillHeight: true
                Text {
                    anchors.centerIn: parent
                    text: "→"
                    font.pixelSize: 22
                    color: (win.currentTabData && win.currentTabData.canForward) ? win.fgPrimary : win.borderColor
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: if (win.currentWebView && win.currentWebView.canGoForward) win.currentWebView.goForward()
                }
            }

            // Home / New Tab
            Item {
                Layout.fillWidth: true; Layout.fillHeight: true
                Text {
                    anchors.centerIn: parent
                    text: "⌂"
                    font.pixelSize: 23
                    color: win.fgPrimary
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: win.goHome()
                }
            }

            // Bookmark Star
            Item {
                Layout.fillWidth: true; Layout.fillHeight: true
                Text {
                    anchors.centerIn: parent
                    text: win.currentBookmarked ? "★" : "☆"
                    font.pixelSize: 22
                    color: win.currentBookmarked ? "#f59e0b" : (win.isNewTab ? win.borderColor : win.fgPrimary)
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        if (!win.isNewTab) {
                            var added = browserCtrl.toggleBookmark(win.currentUrl, win.currentTitle)
                            win.showToast(added ? "Dodano zakładkę" : "Usunięto zakładkę")
                        }
                    }
                }
            }

            // Reload / Stop
            Item {
                Layout.fillWidth: true; Layout.fillHeight: true
                Text {
                    anchors.centerIn: parent
                    text: (win.currentTabData && win.currentTabData.loading) ? "✕" : "↻"
                    font.pixelSize: 21
                    color: win.isNewTab ? win.borderColor : win.fgPrimary
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        if (!win.currentWebView || win.isNewTab) return
                        if (win.currentTabData && win.currentTabData.loading) win.currentWebView.stop()
                        else win.currentWebView.reload()
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------------
    // OVERLAYS: Menu, Tab Switcher, Security Sheet, Bookmarks, History, Downloads, Settings
    // ------------------------------------------------------------------

    // Dim backdrop for overlays
    Rectangle {
        visible: win.activeOverlay !== ""
        anchors.fill: parent
        color: "#80000000"
        z: 90
        MouseArea {
            anchors.fill: parent
            onClicked: win.activeOverlay = ""
        }
    }

    // 1. Chrome Overflow Menu (⋮)
    Rectangle {
        visible: win.activeOverlay === "menu"
        anchors { top: topBar.bottom; right: parent.right; rightMargin: 8; topMargin: 4 }
        width: Math.min(parent.width - 24, 270)
        height: menuCol.height + 16
        radius: 14
        color: win.bgChrome
        border.width: 1
        border.color: win.borderColor
        z: 100

        Column {
            id: menuCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 }
            spacing: 2

            Repeater {
                model: [
                    { id: "newtab", icon: "+", label: "Nowa karta" },
                    { id: "incognito", icon: "🕶", label: "Nowa karta Incognito" },
                    { id: "bookmarks", icon: "★", label: "Zakładki (" + win.bookmarksList.length + ")" },
                    { id: "history", icon: "🕒", label: "Historia" },
                    { id: "downloads", icon: "⬇", label: "Pobrane (" + downloadsModel.count + ")" },
                    { id: "find", icon: "🔎", label: "Znajdź na stronie" },
                    { id: "desktop", icon: "🖥", label: "Wersja komputerowa: " + (browserCtrl.desktopMode ? "WŁ." : "WYŁ.") },
                    { id: "copy", icon: "📋", label: "Kopiuj adres strony" },
                    { id: "settings", icon: "⚙", label: "Bezpieczeństwo i GPU" }
                ]
                delegate: Rectangle {
                    width: menuCol.width
                    height: 44
                    radius: 8
                    color: mMa.pressed ? win.bgSurface : "transparent"

                    RowLayout {
                        anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                        spacing: 12
                        Text { text: modelData.icon; font.pixelSize: 16; color: win.fgPrimary; Layout.preferredWidth: 22 }
                        Text { text: modelData.label; font.pixelSize: 14; color: win.fgPrimary; Layout.fillWidth: true }
                    }

                    MouseArea {
                        id: mMa
                        anchors.fill: parent
                        onClicked: {
                            var a = modelData.id
                            win.activeOverlay = ""
                            if (a === "newtab") win.openNewTab("", false)
                            else if (a === "incognito") win.openNewTab("", true)
                            else if (a === "bookmarks") { win.refreshLists(); win.activeOverlay = "bookmarks" }
                            else if (a === "history") { win.refreshLists(); win.activeOverlay = "history" }
                            else if (a === "downloads") win.activeOverlay = "downloads"
                            else if (a === "find") { win.findBarVisible = true; findInput.forceActiveFocus() }
                            else if (a === "desktop") {
                                browserCtrl.desktopMode = !browserCtrl.desktopMode
                                if (win.currentWebView && !win.isNewTab) win.currentWebView.reload()
                                win.showToast(browserCtrl.desktopMode ? "Tryb komputerowy WŁ." : "Tryb mobilny WŁ.")
                            }
                            else if (a === "copy") {
                                if (!win.isNewTab) {
                                    browserCtrl.copyToClipboard(win.currentUrl)
                                    win.showToast("Skopiowano adres")
                                }
                            }
                            else if (a === "settings") {
                                win.hwInfo = browserCtrl.deviceHardwareInfo()
                                win.activeOverlay = "settings"
                            }
                        }
                    }
                }
            }
        }
    }

    // 2. Site Security & Privacy Sheet (shield icon)
    Rectangle {
        visible: win.activeOverlay === "security"
        anchors { top: topBar.bottom; left: parent.left; right: parent.right; margins: 12 }
        height: secCol.height + 28
        radius: 16
        color: win.bgChrome
        border.width: 1
        border.color: win.borderColor
        z: 100

        readonly property string siteHost: browserCtrl.displayHost(win.currentUrl)

        Column {
            id: secCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
            spacing: 12

            Text {
                text: win.isHttps ? "🔒 Połączenie szyfrowane (HTTPS)"
                                  : (win.isHttpInsecure ? "⚠ Połączenie nieszyfrowane (HTTP)" : "🛡 Tarcza bezpieczeństwa TeknoSearch")
                font.bold: true
                font.pixelSize: 16
                color: win.isHttps ? "#16a34a" : (win.isHttpInsecure ? "#ea580c" : win.accentColor)
            }

            Text {
                visible: !win.isNewTab
                width: parent.width
                elide: Text.ElideMiddle
                font.pixelSize: 13
                color: win.fgSecondary
                text: win.currentUrl
            }

            Text {
                width: parent.width
                wrapMode: Text.WordWrap
                font.pixelSize: 13
                color: win.fgPrimary
                text: "Zablokowane reklamy i trackery w sesji: " + secShield.totalBlocked
            }

            // Zoom control
            RowLayout {
                width: parent.width
                spacing: 8
                Text { text: "Powiększenie:"; color: win.fgPrimary; font.pixelSize: 14; Layout.fillWidth: true }
                Button { text: "−"; onClicked: browserCtrl.defaultZoom = browserCtrl.defaultZoom - 0.1 }
                Text { text: Math.round(browserCtrl.defaultZoom * 100) + "%"; color: win.fgPrimary; font.bold: true }
                Button { text: "+"; onClicked: browserCtrl.defaultZoom = browserCtrl.defaultZoom + 0.1 }
            }

            RowLayout {
                width: parent.width
                spacing: 8
                Button {
                    visible: !win.isNewTab && parent.parent.parent.siteHost.length > 0
                    Layout.fillWidth: true
                    text: secShield.isHostAllowlisted(parent.parent.parent.siteHost)
                          ? "Włącz tarczę na tej stronie"
                          : "Wstrzymaj tarczę na tej stronie"
                    onClicked: {
                        var h = parent.parent.parent.siteHost
                        var cur = secShield.isHostAllowlisted(h)
                        secShield.setHostAllowlisted(h, !cur)
                        if (win.currentWebView) win.currentWebView.reload()
                        win.activeOverlay = ""
                    }
                }
                Button {
                    text: "Ustawienia"
                    onClicked: { win.hwInfo = browserCtrl.deviceHardwareInfo(); win.activeOverlay = "settings" }
                }
            }
        }
    }

    // 3. Fullscreen Panel for Tabs / Bookmarks / History / Downloads / Settings
    Rectangle {
        visible: win.activeOverlay === "tabs" || win.activeOverlay === "bookmarks" ||
                 win.activeOverlay === "history" || win.activeOverlay === "downloads" ||
                 win.activeOverlay === "settings"
        anchors { fill: parent; margins: 10; topMargin: 16; bottomMargin: 16 }
        radius: 16
        color: win.bgChrome
        border.width: 1
        border.color: win.borderColor
        z: 100

        ColumnLayout {
            anchors { fill: parent; margins: 14 }
            spacing: 10

            // Panel header
            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    font.pixelSize: 18
                    font.bold: true
                    color: win.fgPrimary
                    text: {
                        if (win.activeOverlay === "tabs") return "Karty (" + tabsModel.count + ")"
                        if (win.activeOverlay === "bookmarks") return "Zakładki"
                        if (win.activeOverlay === "history") return "Historia"
                        if (win.activeOverlay === "downloads") return "Pobrane pliki"
                        return "Bezpieczeństwo i silnik GPU"
                    }
                }
                Button {
                    text: "Zamknij"
                    onClicked: win.activeOverlay = ""
                }
            }

            // --- TABS PANEL ---
            ColumnLayout {
                visible: win.activeOverlay === "tabs"
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Button {
                        Layout.fillWidth: true
                        text: "+ Nowa karta"
                        onClicked: win.openNewTab("", false)
                    }
                    Button {
                        Layout.fillWidth: true
                        text: "🕶 Incognito"
                        onClicked: win.openNewTab("", true)
                    }
                }

                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 8
                    model: tabsModel

                    delegate: Rectangle {
                        width: parent ? parent.width : 300
                        height: 62
                        radius: 12
                        color: model.incognito ? "#2d2836" : win.bgSurface
                        border.width: index === win.currentTabIndex ? 2 : 1
                        border.color: index === win.currentTabIndex ? win.accentColor : win.borderColor

                        RowLayout {
                            anchors { fill: parent; leftMargin: 12; rightMargin: 8 }
                            spacing: 8

                            Text {
                                text: model.incognito ? "🕶" : "🌐"
                                font.pixelSize: 18
                            }

                            Column {
                                Layout.fillWidth: true
                                Text {
                                    width: parent.width
                                    elide: Text.ElideRight
                                    font.bold: true
                                    font.pixelSize: 14
                                    color: model.incognito ? "#f1f5f9" : win.fgPrimary
                                    text: model.title || "Nowa karta"
                                }
                                Text {
                                    width: parent.width
                                    elide: Text.ElideRight
                                    font.pixelSize: 11
                                    color: win.fgSecondary
                                    text: model.url || "Google — Strona startowa"
                                }
                            }

                            Button {
                                text: "✕"
                                Layout.preferredWidth: 36
                                onClicked: win.closeTab(index)
                            }
                        }

                        MouseArea {
                            anchors { fill: parent; rightMargin: 44 }
                            onClicked: {
                                win.currentTabIndex = index
                                win.activeOverlay = ""
                            }
                        }
                    }
                }
            }

            // --- BOOKMARKS PANEL ---
            ListView {
                visible: win.activeOverlay === "bookmarks"
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 6
                model: win.bookmarksList

                delegate: Rectangle {
                    width: parent ? parent.width : 300
                    height: 56
                    radius: 10
                    color: win.bgSurface

                    RowLayout {
                        anchors { fill: parent; leftMargin: 12; rightMargin: 8 }
                        Column {
                            Layout.fillWidth: true
                            Text { width: parent.width; elide: Text.ElideRight; font.bold: true; color: win.fgPrimary; text: modelData.title || modelData.url }
                            Text { width: parent.width; elide: Text.ElideRight; font.pixelSize: 11; color: win.fgSecondary; text: modelData.url }
                        }
                        Button {
                            text: "🗑"
                            Layout.preferredWidth: 38
                            onClicked: browserCtrl.removeBookmark(modelData.url)
                        }
                    }
                    MouseArea {
                        anchors { fill: parent; rightMargin: 44 }
                        onClicked: win.navigateCurrent(modelData.url)
                    }
                }
            }

            // --- HISTORY PANEL ---
            ColumnLayout {
                visible: win.activeOverlay === "history"
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 8

                Button {
                    Layout.fillWidth: true
                    text: "Wyczyść całą historię"
                    onClicked: { browserCtrl.clearHistory(); win.showToast("Wyczyszczono historię") }
                }

                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 6
                    model: win.historyList

                    delegate: Rectangle {
                        width: parent ? parent.width : 300
                        height: 54
                        radius: 10
                        color: win.bgSurface

                        RowLayout {
                            anchors { fill: parent; leftMargin: 12; rightMargin: 8 }
                            Column {
                                Layout.fillWidth: true
                                Text { width: parent.width; elide: Text.ElideRight; font.bold: true; color: win.fgPrimary; text: modelData.title || modelData.url }
                                Text { width: parent.width; elide: Text.ElideRight; font.pixelSize: 11; color: win.fgSecondary; text: modelData.url }
                            }
                            Button {
                                text: "✕"
                                Layout.preferredWidth: 34
                                onClicked: browserCtrl.removeHistoryItem(modelData.id)
                            }
                        }
                        MouseArea {
                            anchors { fill: parent; rightMargin: 40 }
                            onClicked: win.navigateCurrent(modelData.url)
                        }
                    }
                }
            }

            // --- DOWNLOADS PANEL ---
            ListView {
                visible: win.activeOverlay === "downloads"
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 8
                model: downloadsModel

                delegate: Rectangle {
                    width: parent ? parent.width : 300
                    height: 62
                    radius: 10
                    color: win.bgSurface

                    Column {
                        anchors { fill: parent; margins: 10 }
                        spacing: 4
                        Text { width: parent.width; elide: Text.ElideRight; font.bold: true; color: win.fgPrimary; text: model.fileName }
                        Text {
                            font.pixelSize: 11
                            color: model.done ? "#16a34a" : win.accentColor
                            text: model.done
                                  ? ("Zapisano w plikach TeknoSearch (Downloads)")
                                  : ("Pobieranie: " + Math.round((model.received / Math.max(1, model.total)) * 100) + "%")
                        }
                    }
                }
            }

            // --- SECURITY & FAIRPHONE 5 GPU SETTINGS PANEL ---
            Flickable {
                visible: win.activeOverlay === "settings"
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentHeight: setCol.height + 24
                clip: true

                Column {
                    id: setCol
                    width: parent.width
                    spacing: 12

                    Text { text: "Ochrona i prywatność"; font.bold: true; font.pixelSize: 15; color: win.accentColor }

                    RowLayout {
                        width: parent.width
                        Text { Layout.fillWidth: true; wrapMode: Text.WordWrap; color: win.fgPrimary; text: "Bloker reklam, trackerów i kryptokoparek" }
                        Switch { checked: browserCtrl.adBlockEnabled; onToggled: browserCtrl.adBlockEnabled = checked }
                    }

                    RowLayout {
                        width: parent.width
                        Text { Layout.fillWidth: true; wrapMode: Text.WordWrap; color: win.fgPrimary; text: "HTTPS-First (automatyczne szyfrowanie HTTP → HTTPS)" }
                        Switch { checked: browserCtrl.httpsFirstEnabled; onToggled: browserCtrl.httpsFirstEnabled = checked }
                    }

                    RowLayout {
                        width: parent.width
                        Text { Layout.fillWidth: true; wrapMode: Text.WordWrap; color: win.fgPrimary; text: "Blokuj ciasteczka firm trzecich (3rd-party cookies)" }
                        Switch { checked: browserCtrl.blockThirdPartyCookies; onToggled: browserCtrl.blockThirdPartyCookies = checked }
                    }

                    RowLayout {
                        width: parent.width
                        Text { Layout.fillWidth: true; wrapMode: Text.WordWrap; color: win.fgPrimary; text: "Podpowiedzi wyszukiwania Google (Omnibox)" }
                        Switch { checked: browserCtrl.suggestionsEnabled; onToggled: browserCtrl.suggestionsEnabled = checked }
                    }

                    RowLayout {
                        width: parent.width
                        Text { Layout.fillWidth: true; wrapMode: Text.WordWrap; color: win.fgPrimary; text: "Wymuszony tryb ciemny stron (OLED — po restarcie)" }
                        Switch { checked: browserCtrl.forceDarkMode; onToggled: browserCtrl.forceDarkMode = checked }
                    }

                    Button {
                        width: parent.width
                        text: "Wyczyść dane przeglądania (cache, cookies, historia)"
                        onClicked: {
                            browserCtrl.clearProfileData(persistentProfile)
                            win.showToast("Wyczyszczono dane przeglądania")
                        }
                    }

                    Rectangle { width: parent.width; height: 1; color: win.borderColor }

                    Text { text: "Silnik TeknoSearch (Chromium 140 & GPU)"; font.bold: true; font.pixelSize: 15; color: win.accentColor }

                    Rectangle {
                        width: parent.width
                        height: hwTxt.implicitHeight + 20
                        radius: 10
                        color: win.bgSurface
                        Text {
                            id: hwTxt
                            anchors { fill: parent; margins: 10 }
                            wrapMode: Text.WordWrap
                            font.pixelSize: 12
                            color: win.fgSecondary
                            text: "Silnik: " + (win.hwInfo.engine || "Chromium 140")
                                  + "\nWyszukiwarka domyślna: Google (PL)"
                                  + "\nEkran fizyczny: " + (win.hwInfo.physical_size || "1224×2700")
                                  + " (DPR " + (win.hwInfo.dpr || "3.0") + ", " + (win.hwInfo.refresh_hz || "90 Hz") + ")"
                                  + "\nGridUnit FP5: " + (win.hwInfo.grid_unit_px || "24") + " px"
                                  + "\nAkceleracja GPU: Adreno Halium 13 EGL/GLES + GPU Raster + Zero-Copy + Site Isolation"
                        }
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------------
    // Explicit Permission Prompt Dialog (Camera / Mic / GPS / Notifications)
    // ------------------------------------------------------------------

    Dialog {
        id: permissionDialog
        title: "Uprawnienie dla strony"
        modal: true
        anchors.centerIn: parent
        width: Math.min(parent.width - 36, 360)

        Column {
            width: parent.width
            spacing: 10
            Text {
                width: parent.width
                wrapMode: Text.WordWrap
                color: win.fgPrimary
                text: "Strona " + win.pendingPermOrigin + " prosi o dostęp do: " + win.pendingPermLabel
            }
        }

        footer: DialogButtonBox {
            Button {
                text: "Zablokuj"
                DialogButtonBox.buttonRole: DialogButtonBox.RejectRole
            }
            Button {
                text: "Zezwól"
                DialogButtonBox.buttonRole: DialogButtonBox.AcceptRole
            }
        }

        onAccepted: {
            if (win.pendingPermTab) {
                win.pendingPermTab.grantFeaturePermission(win.pendingPermOrigin, win.pendingPermFeature, true)
            }
        }
        onRejected: {
            if (win.pendingPermTab) {
                win.pendingPermTab.grantFeaturePermission(win.pendingPermOrigin, win.pendingPermFeature, false)
            }
        }
    }

    // ------------------------------------------------------------------
    // TLS Certificate Error Shield Dialog
    // ------------------------------------------------------------------

    Dialog {
        id: certErrorDialog
        title: "⚠ Ostrzeżenie o certyfikacie SSL/TLS"
        modal: true
        anchors.centerIn: parent
        width: Math.min(parent.width - 36, 360)

        Column {
            width: parent.width
            spacing: 8
            Text {
                width: parent.width
                wrapMode: Text.WordWrap
                font.bold: true
                color: "#dc2626"
                text: "Połączenie z tą stroną nie jest prywatne!"
            }
            Text {
                width: parent.width
                wrapMode: Text.WordWrap
                font.pixelSize: 12
                color: win.fgSecondary
                text: win.pendingCertUrl + "\n\n" + win.pendingCertDesc
            }
        }

        footer: DialogButtonBox {
            Button {
                text: "Wróć do bezpieczeństwa (Zalecane)"
                DialogButtonBox.buttonRole: DialogButtonBox.RejectRole
            }
            Button {
                text: "Kontynuuj mimo ryzyka"
                DialogButtonBox.buttonRole: DialogButtonBox.AcceptRole
            }
        }

        onRejected: {
            if (win.pendingCertError) {
                win.pendingCertError.rejectCertificate()
                win.pendingCertError = null
            }
        }
        onAccepted: {
            if (win.pendingCertError) {
                win.pendingCertError.acceptCertificate()
                win.pendingCertError = null
            }
        }
    }

    // Toast overlay
    Rectangle {
        visible: win.toastText.length > 0
        anchors {
            horizontalCenter: parent.horizontalCenter
            bottom: bottomBar.top
            bottomMargin: 14
        }
        width: Math.min(parent.width - 32, toastLbl.implicitWidth + 28)
        height: toastLbl.implicitHeight + 16
        radius: 10
        color: "#e61f2937"
        z: 200

        Text {
            id: toastLbl
            anchors.centerIn: parent
            color: "#ffffff"
            font.pixelSize: 13
            text: win.toastText
        }
    }
}
