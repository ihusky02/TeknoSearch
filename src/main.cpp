#include "BrowserController.h"
#include "SecurityInterceptor.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QUrl>
#include <QtWebEngineQuick/QtWebEngineQuick>

namespace {

bool readStoredForceDarkFlag() {
    QString xdg = qEnvironmentVariable("XDG_DATA_HOME");
    if (xdg.isEmpty()) {
        xdg = QDir::homePath() + QStringLiteral("/.local/share");
    }
    QFile f(xdg + QStringLiteral("/teknosearch.ihusky02/force_dark.flag"));
    if (!f.open(QIODevice::ReadOnly)) return false;
    return f.readAll().trimmed() == "1";
}

void configureFairphone5GpuAndSecurity() {
    // Fairphone 5 (Qualcomm QCM6490 / Adreno 643L / Halium 13 / 1224x2700 OLED 90Hz)
    // Hardware-accelerated EGL/GLES + Chromium 140 security hardening flags.
    QStringList flags;
    const QString existing = qEnvironmentVariable("QTWEBENGINE_CHROMIUM_FLAGS");
    if (!existing.isEmpty()) {
        flags << existing;
    }

    // GPU & OLED 90Hz smoothness tuned for Adreno / Halium 13 libhybris EGL
    flags << QStringLiteral("--enable-gpu-rasterization");
    flags << QStringLiteral("--ignore-gpu-blocklist");
    flags << QStringLiteral("--enable-zero-copy");
    flags << QStringLiteral("--enable-smooth-scrolling");
    flags << QStringLiteral("--enable-accelerated-video-decode");
    flags << QStringLiteral("--num-raster-threads=4");

    // Security & privacy hardening (Site Isolation, no background phone-home, no hyperlink pings)
    flags << QStringLiteral("--site-per-process");
    flags << QStringLiteral("--enable-features=SitePerProcess,BlockInsecurePrivateNetworkRequests,StrictOriginIsolation");
    flags << QStringLiteral("--disable-background-networking");
    flags << QStringLiteral("--disable-breakpad");
    flags << QStringLiteral("--no-pings");
    flags << QStringLiteral("--disable-domain-reliability");
    flags << QStringLiteral("--disable-component-update");

    if (readStoredForceDarkFlag()) {
        flags << QStringLiteral("--blink-settings=forceDarkModeEnabled=true");
    }

    qputenv("QTWEBENGINE_CHROMIUM_FLAGS", flags.join(QLatin1Char(' ')).toUtf8());

    // Respect Fairphone 5 HiDPI scaling (480 dpi / GridUnit=24) cleanly under Qt6 Wayland/Mir
    if (qEnvironmentVariableIsEmpty("QT_AUTO_SCREEN_SCALE_FACTOR")) {
        qputenv("QT_AUTO_SCREEN_SCALE_FACTOR", "1");
    }
    if (qEnvironmentVariableIsEmpty("QT_ENABLE_HIGHDPI_SCALING")) {
        qputenv("QT_ENABLE_HIGHDPI_SCALING", "1");
    }
    // Use GLES/OpenGL backend matching Halium 13 libhybris Adreno driver
    if (qEnvironmentVariableIsEmpty("QSG_RHI_BACKEND")) {
        qputenv("QSG_RHI_BACKEND", "opengl");
    }
}

}  // namespace

int main(int argc, char *argv[]) {
    configureFairphone5GpuAndSecurity();

    // Must be called BEFORE constructing QGuiApplication!
    QtWebEngineQuick::initialize();

    QGuiApplication app(argc, argv);
    // Keep organizationName empty so Qt uses ~/.local/share/teknosearch.ihusky02
    // and ~/.cache/teknosearch.ihusky02 (exact Ubuntu Touch AppArmor sandbox paths).
    QCoreApplication::setApplicationName(QStringLiteral("teknosearch.ihusky02"));
    QCoreApplication::setApplicationVersion(QStringLiteral("1.0.0"));
    QQuickStyle::setStyle(QStringLiteral("Basic"));

    // Parse optional URL passed by lomiri-url-dispatcher (%U)
    QString initialUrl;
    const QStringList args = QCoreApplication::arguments();
    for (int i = 1; i < args.size(); ++i) {
        const QString &a = args.at(i);
        if (a.startsWith(QLatin1String("http://"), Qt::CaseInsensitive) ||
            a.startsWith(QLatin1String("https://"), Qt::CaseInsensitive)) {
            initialUrl = a;
            break;
        }
    }

    SecurityInterceptor interceptor;
    BrowserController controller(&interceptor, initialUrl);

    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty(QStringLiteral("browserCtrl"), &controller);
    engine.rootContext()->setContextProperty(QStringLiteral("secShield"), &interceptor);

    const QString appDir = QCoreApplication::applicationDirPath();
    QString qmlPath = appDir + QStringLiteral("/../qml/Main.qml");
    if (!QFileInfo::exists(qmlPath)) {
        qmlPath = appDir + QStringLiteral("/qml/Main.qml");
    }

    engine.load(QUrl::fromLocalFile(qmlPath));
    if (engine.rootObjects().isEmpty()) {
        return 1;
    }

    return app.exec();
}
