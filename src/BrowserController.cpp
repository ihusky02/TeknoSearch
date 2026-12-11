#include "BrowserController.h"
#include "SecurityInterceptor.h"

#include <QClipboard>
#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QRegularExpression>
#include <QScreen>
#include <QSqlError>
#include <QSqlQuery>
#include <QStandardPaths>
#include <QUrl>
#include <QUrlQuery>
#include <QtWebEngineCore/QWebEngineCookieStore>
#include <QtWebEngineCore/qtwebenginecoreversion.h>
#include <QtWebEngineQuick/QQuickWebEngineProfile>

BrowserController::BrowserController(SecurityInterceptor *interceptor, const QString &initialUrl, QObject *parent)
    : QObject(parent), m_interceptor(interceptor), m_initialUrl(initialUrl) {
    QString xdg = qEnvironmentVariable("XDG_DATA_HOME");
    if (xdg.isEmpty()) {
        xdg = QDir::homePath() + QStringLiteral("/.local/share");
    }
    m_dataDir = xdg + QStringLiteral("/teknosearch.ihusky02");
    QDir().mkpath(m_dataDir);

    initDatabase();
    loadSettings();
}

BrowserController::~BrowserController() {
    if (m_db.isOpen()) {
        m_db.close();
    }
}

void BrowserController::initDatabase() {
    m_db = QSqlDatabase::addDatabase(QStringLiteral("QSQLITE"), QStringLiteral("teknosearch_db"));
    m_db.setDatabaseName(m_dataDir + QStringLiteral("/browser.db"));
    if (!m_db.open()) {
        qWarning("TeknoSearch: failed to open SQLite DB: %s", qPrintable(m_db.lastError().text()));
        return;
    }

    QSqlQuery q(m_db);
    q.exec(QStringLiteral("PRAGMA journal_mode=WAL;"));
    q.exec(QStringLiteral("PRAGMA busy_timeout=5000;"));
    q.exec(QStringLiteral(
        "CREATE TABLE IF NOT EXISTS kv ("
        "  key TEXT PRIMARY KEY,"
        "  value TEXT NOT NULL"
        ");"
    ));
    q.exec(QStringLiteral(
        "CREATE TABLE IF NOT EXISTS bookmarks ("
        "  id INTEGER PRIMARY KEY AUTOINCREMENT,"
        "  url TEXT UNIQUE NOT NULL,"
        "  title TEXT NOT NULL,"
        "  created_at TEXT NOT NULL"
        ");"
    ));
    q.exec(QStringLiteral(
        "CREATE TABLE IF NOT EXISTS history ("
        "  id INTEGER PRIMARY KEY AUTOINCREMENT,"
        "  url TEXT UNIQUE NOT NULL,"
        "  title TEXT NOT NULL,"
        "  visited_at TEXT NOT NULL,"
        "  visit_count INTEGER NOT NULL DEFAULT 1"
        ");"
    ));
    q.exec(QStringLiteral("CREATE INDEX IF NOT EXISTS idx_history_visited ON history(visited_at DESC);"));
}

QString BrowserController::getKv(const QString &key, const QString &fallback) const {
    if (!m_db.isOpen()) return fallback;
    QSqlQuery q(m_db);
    q.prepare(QStringLiteral("SELECT value FROM kv WHERE key = ?"));
    q.addBindValue(key);
    if (q.exec() && q.next()) {
        return q.value(0).toString();
    }
    return fallback;
}

void BrowserController::setKv(const QString &key, const QString &value) {
    if (!m_db.isOpen()) return;
    QSqlQuery q(m_db);
    q.prepare(QStringLiteral(
        "INSERT INTO kv(key, value) VALUES (?, ?) "
        "ON CONFLICT(key) DO UPDATE SET value = excluded.value"
    ));
    q.addBindValue(key);
    q.addBindValue(value);
    q.exec();
}

void BrowserController::loadSettings() {
    m_adBlockEnabled = getKv(QStringLiteral("adblock_enabled"), QStringLiteral("1")) == QLatin1String("1");
    m_httpsFirstEnabled = getKv(QStringLiteral("https_first"), QStringLiteral("1")) == QLatin1String("1");
    m_blockThirdPartyCookies = getKv(QStringLiteral("block_3p_cookies"), QStringLiteral("1")) == QLatin1String("1");
    m_forceDarkMode = getKv(QStringLiteral("force_dark_mode"), QStringLiteral("0")) == QLatin1String("1");
    m_desktopMode = getKv(QStringLiteral("desktop_mode"), QStringLiteral("0")) == QLatin1String("1");
    m_suggestionsEnabled = getKv(QStringLiteral("suggestions_enabled"), QStringLiteral("1")) == QLatin1String("1");
    m_defaultZoom = getKv(QStringLiteral("default_zoom"), QStringLiteral("1.0")).toDouble();
    if (m_defaultZoom < 0.5 || m_defaultZoom > 2.5) {
        m_defaultZoom = 1.0;
    }

    if (m_interceptor) {
        m_interceptor->setAdBlockEnabled(m_adBlockEnabled);
        m_interceptor->setHttpsFirstEnabled(m_httpsFirstEnabled);
    }
}

void BrowserController::setAdBlockEnabled(bool v) {
    if (m_adBlockEnabled == v) return;
    m_adBlockEnabled = v;
    setKv(QStringLiteral("adblock_enabled"), v ? QStringLiteral("1") : QStringLiteral("0"));
    if (m_interceptor) m_interceptor->setAdBlockEnabled(v);
    emit settingsChanged();
}

void BrowserController::setHttpsFirstEnabled(bool v) {
    if (m_httpsFirstEnabled == v) return;
    m_httpsFirstEnabled = v;
    setKv(QStringLiteral("https_first"), v ? QStringLiteral("1") : QStringLiteral("0"));
    if (m_interceptor) m_interceptor->setHttpsFirstEnabled(v);
    emit settingsChanged();
}

void BrowserController::setBlockThirdPartyCookies(bool v) {
    if (m_blockThirdPartyCookies == v) return;
    m_blockThirdPartyCookies = v;
    setKv(QStringLiteral("block_3p_cookies"), v ? QStringLiteral("1") : QStringLiteral("0"));
    emit settingsChanged();
}

void BrowserController::setForceDarkMode(bool v) {
    if (m_forceDarkMode == v) return;
    m_forceDarkMode = v;
    setKv(QStringLiteral("force_dark_mode"), v ? QStringLiteral("1") : QStringLiteral("0"));
    QFile flagFile(m_dataDir + QStringLiteral("/force_dark.flag"));
    if (flagFile.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        flagFile.write(v ? "1" : "0");
        flagFile.close();
    }
    emit settingsChanged();
}

void BrowserController::setDesktopMode(bool v) {
    if (m_desktopMode == v) return;
    m_desktopMode = v;
    setKv(QStringLiteral("desktop_mode"), v ? QStringLiteral("1") : QStringLiteral("0"));
    emit settingsChanged();
}

void BrowserController::setSuggestionsEnabled(bool v) {
    if (m_suggestionsEnabled == v) return;
    m_suggestionsEnabled = v;
    setKv(QStringLiteral("suggestions_enabled"), v ? QStringLiteral("1") : QStringLiteral("0"));
    emit settingsChanged();
}

void BrowserController::setDefaultZoom(double v) {
    const double clamped = qBound(0.5, v, 2.5);
    if (qFuzzyCompare(m_defaultZoom, clamped)) return;
    m_defaultZoom = clamped;
    setKv(QStringLiteral("default_zoom"), QString::number(clamped, 'f', 2));
    emit settingsChanged();
}

QString BrowserController::mobileUserAgent() const {
    return QStringLiteral(
        "Mozilla/5.0 (Linux; Android 14; Fairphone 5) AppleWebKit/537.36 "
        "(KHTML, like Gecko) Chrome/140.0.7339.225 Mobile Safari/537.36"
    );
}

QString BrowserController::desktopUserAgent() const {
    return QStringLiteral(
        "Mozilla/5.0 (X11; Linux aarch64) AppleWebKit/537.36 "
        "(KHTML, like Gecko) Chrome/140.0.7339.225 Safari/537.36"
    );
}

QString BrowserController::downloadsDir() const {
    // Store downloads inside AppArmor-confined app data directory for clean OpenStore compliance
    QString dl = m_dataDir + QStringLiteral("/Downloads");
    QDir().mkpath(dl);
    return dl;
}

QString BrowserController::webStorageDir() const {
    QString dir = m_dataDir + QStringLiteral("/webengine");
    QDir().mkpath(dir);
    return dir;
}

QString BrowserController::webCacheDir() const {
    QString xdgCache = qEnvironmentVariable("XDG_CACHE_HOME");
    if (xdgCache.isEmpty()) {
        xdgCache = QDir::homePath() + QStringLiteral("/.cache");
    }
    QString dir = xdgCache + QStringLiteral("/teknosearch.ihusky02/webengine");
    QDir().mkpath(dir);
    return dir;
}

QString BrowserController::chromiumVersion() const {
    return QStringLiteral("Chromium 140.0.7339.225 (QtWebEngine %1)").arg(QString::fromLatin1(QTWEBENGINECORE_VERSION_STR));
}

QString BrowserController::googleSearchUrl(const QString &query) const {
    QUrl url(QStringLiteral("https://www.google.com/search"));
    QUrlQuery q;
    q.addQueryItem(QStringLiteral("q"), query.trimmed());
    q.addQueryItem(QStringLiteral("hl"), QStringLiteral("pl"));
    url.setQuery(q);
    return url.toString();
}

QString BrowserController::resolveOmniboxInput(const QString &input) const {
    const QString trimmed = input.trimmed();
    if (trimmed.isEmpty()) return QString();

    // Direct supported schemes
    static const QRegularExpression schemeRe(QStringLiteral("^(https?|about|chrome|file|data):"), QRegularExpression::CaseInsensitiveOption);
    if (schemeRe.match(trimmed).hasMatch()) {
        return trimmed;
    }

    // No spaces and looks like host[:port][/path] or IP or localhost
    if (!trimmed.contains(QLatin1Char(' '))) {
        static const QRegularExpression localRe(QStringLiteral("^(localhost|\\d{1,3}(\\.\\d{1,3}){3})(:\\d+)?(/.*)?$"), QRegularExpression::CaseInsensitiveOption);
        if (localRe.match(trimmed).hasMatch()) {
            return QStringLiteral("http://") + trimmed;
        }
        static const QRegularExpression domainRe(QStringLiteral("^[a-zA-Z0-9-]+(\\.[a-zA-Z0-9-]+)+(:\\d+)?(/.*)?$"));
        if (domainRe.match(trimmed).hasMatch()) {
            return QStringLiteral("https://") + trimmed;
        }
    }

    // Default search engine: Google
    return googleSearchUrl(trimmed);
}

QString BrowserController::displayHost(const QString &urlStr) const {
    if (urlStr.isEmpty() || urlStr == QLatin1String("about:blank")) return QString();
    QUrl u(urlStr);
    QString host = u.host();
    if (host.startsWith(QLatin1String("www."))) {
        host = host.mid(4);
    }
    return host.isEmpty() ? urlStr : host;
}

void BrowserController::clearSuggestions() {
    if (m_activeSuggestReply) {
        m_activeSuggestReply->abort();
        m_activeSuggestReply->deleteLater();
        m_activeSuggestReply = nullptr;
    }
    if (!m_suggestions.isEmpty()) {
        m_suggestions.clear();
        emit suggestionsChanged();
    }
}

void BrowserController::fetchSuggestions(const QString &query, bool incognito) {
    const QString q = query.trimmed();
    if (q.isEmpty()) {
        clearSuggestions();
        return;
    }

    // Instant local matches (Bookmarks + History)
    QVariantList baseList;
    const QVariantList bm = listBookmarks(q);
    for (int i = 0; i < qMin(3, bm.size()); ++i) {
        QVariantMap item = bm.at(i).toMap();
        item[QStringLiteral("kind")] = QStringLiteral("bookmark");
        baseList.append(item);
    }
    if (!incognito) {
        const QVariantList hi = listHistory(q, 3);
        for (const QVariant &v : hi) {
            QVariantMap item = v.toMap();
            item[QStringLiteral("kind")] = QStringLiteral("history");
            baseList.append(item);
        }
    }

    m_suggestions = baseList;
    emit suggestionsChanged();

    // Google Suggest autocomplete (skipped in Incognito or when disabled)
    if (incognito || !m_suggestionsEnabled || q.startsWith(QLatin1String("http://")) || q.startsWith(QLatin1String("https://"))) {
        return;
    }

    if (m_activeSuggestReply) {
        m_activeSuggestReply->abort();
        m_activeSuggestReply->deleteLater();
        m_activeSuggestReply = nullptr;
    }

    QUrl url(QStringLiteral("https://suggestqueries.google.com/complete/search"));
    QUrlQuery uq;
    uq.addQueryItem(QStringLiteral("client"), QStringLiteral("firefox"));
    uq.addQueryItem(QStringLiteral("hl"), QStringLiteral("pl"));
    uq.addQueryItem(QStringLiteral("q"), q);
    url.setQuery(uq);

    QNetworkRequest req(url);
    req.setRawHeader("User-Agent", mobileUserAgent().toUtf8());
    req.setTransferTimeout(3000);

    QNetworkReply *reply = m_nam.get(req);
    m_activeSuggestReply = reply;
    connect(reply, &QNetworkReply::finished, this, [this, reply, baseList]() {
        if (m_activeSuggestReply == reply) {
            m_activeSuggestReply = nullptr;
        }
        const bool ok = (reply->error() == QNetworkReply::NoError);
        const QByteArray payload = ok ? reply->readAll() : QByteArray();
        reply->deleteLater();
        if (!ok || payload.isEmpty()) return;

        const QJsonDocument doc = QJsonDocument::fromJson(payload);
        if (!doc.isArray() || doc.array().size() < 2) return;
        const QJsonArray arr = doc.array().at(1).toArray();

        QVariantList combined = baseList;
        for (int i = 0; i < qMin(6, arr.size()); ++i) {
            const QString term = arr.at(i).toString().trimmed();
            if (term.isEmpty()) continue;
            QVariantMap entry;
            entry[QStringLiteral("kind")] = QStringLiteral("search");
            entry[QStringLiteral("title")] = term;
            entry[QStringLiteral("url")] = googleSearchUrl(term);
            combined.append(entry);
        }
        m_suggestions = combined;
        emit suggestionsChanged();
    });
}

// ------------------------------------------------------------------
// Bookmarks
// ------------------------------------------------------------------

QVariantList BrowserController::listBookmarks(const QString &filter) const {
    QVariantList out;
    if (!m_db.isOpen()) return out;

    QSqlQuery q(m_db);
    if (filter.trimmed().isEmpty()) {
        q.prepare(QStringLiteral("SELECT id, url, title, created_at FROM bookmarks ORDER BY id DESC"));
    } else {
        const QString like = QStringLiteral("%") + filter.trimmed() + QStringLiteral("%");
        q.prepare(QStringLiteral(
            "SELECT id, url, title, created_at FROM bookmarks "
            "WHERE title LIKE ? OR url LIKE ? ORDER BY id DESC"
        ));
        q.addBindValue(like);
        q.addBindValue(like);
    }

    if (q.exec()) {
        while (q.next()) {
            QVariantMap row;
            row[QStringLiteral("id")] = q.value(0).toInt();
            row[QStringLiteral("url")] = q.value(1).toString();
            row[QStringLiteral("title")] = q.value(2).toString();
            row[QStringLiteral("created_at")] = q.value(3).toString();
            out.append(row);
        }
    }
    return out;
}

bool BrowserController::isBookmarked(const QString &url) const {
    if (!m_db.isOpen() || url.trimmed().isEmpty()) return false;
    QSqlQuery q(m_db);
    q.prepare(QStringLiteral("SELECT 1 FROM bookmarks WHERE url = ? LIMIT 1"));
    q.addBindValue(url.trimmed());
    return q.exec() && q.next();
}

bool BrowserController::toggleBookmark(const QString &url, const QString &title) {
    const QString cleanUrl = url.trimmed();
    if (!m_db.isOpen() || cleanUrl.isEmpty() || cleanUrl == QLatin1String("about:blank")) {
        return false;
    }
    if (isBookmarked(cleanUrl)) {
        removeBookmark(cleanUrl);
        return false;
    }
    QSqlQuery q(m_db);
    q.prepare(QStringLiteral(
        "INSERT OR REPLACE INTO bookmarks(url, title, created_at) VALUES (?, ?, ?)"
    ));
    q.addBindValue(cleanUrl);
    q.addBindValue(title.trimmed().isEmpty() ? displayHost(cleanUrl) : title.trimmed());
    q.addBindValue(QDateTime::currentDateTimeUtc().toString(Qt::ISODate));
    q.exec();
    emit bookmarksChanged();
    return true;
}

bool BrowserController::removeBookmark(const QString &url) {
    if (!m_db.isOpen()) return false;
    QSqlQuery q(m_db);
    q.prepare(QStringLiteral("DELETE FROM bookmarks WHERE url = ?"));
    q.addBindValue(url.trimmed());
    const bool ok = q.exec();
    emit bookmarksChanged();
    return ok;
}

// ------------------------------------------------------------------
// History
// ------------------------------------------------------------------

void BrowserController::recordHistory(const QString &url, const QString &title) {
    const QString cleanUrl = url.trimmed();
    if (!m_db.isOpen() || cleanUrl.isEmpty() || cleanUrl.startsWith(QLatin1String("about:"))) {
        return;
    }
    QSqlQuery q(m_db);
    q.prepare(QStringLiteral(
        "INSERT INTO history(url, title, visited_at, visit_count) VALUES (?, ?, ?, 1) "
        "ON CONFLICT(url) DO UPDATE SET "
        "  title = CASE WHEN excluded.title != '' THEN excluded.title ELSE history.title END, "
        "  visited_at = excluded.visited_at, "
        "  visit_count = history.visit_count + 1"
    ));
    q.addBindValue(cleanUrl);
    q.addBindValue(title.trimmed().isEmpty() ? displayHost(cleanUrl) : title.trimmed());
    q.addBindValue(QDateTime::currentDateTimeUtc().toString(Qt::ISODate));
    q.exec();
    emit historyChanged();
}

QVariantList BrowserController::listHistory(const QString &filter, int limit) const {
    QVariantList out;
    if (!m_db.isOpen()) return out;

    QSqlQuery q(m_db);
    if (filter.trimmed().isEmpty()) {
        q.prepare(QStringLiteral(
            "SELECT id, url, title, visited_at, visit_count FROM history "
            "ORDER BY visited_at DESC LIMIT ?"
        ));
        q.addBindValue(limit);
    } else {
        const QString like = QStringLiteral("%") + filter.trimmed() + QStringLiteral("%");
        q.prepare(QStringLiteral(
            "SELECT id, url, title, visited_at, visit_count FROM history "
            "WHERE title LIKE ? OR url LIKE ? ORDER BY visited_at DESC LIMIT ?"
        ));
        q.addBindValue(like);
        q.addBindValue(like);
        q.addBindValue(limit);
    }

    if (q.exec()) {
        while (q.next()) {
            QVariantMap row;
            row[QStringLiteral("id")] = q.value(0).toInt();
            row[QStringLiteral("url")] = q.value(1).toString();
            row[QStringLiteral("title")] = q.value(2).toString();
            row[QStringLiteral("visited_at")] = q.value(3).toString();
            row[QStringLiteral("visit_count")] = q.value(4).toInt();
            out.append(row);
        }
    }
    return out;
}

void BrowserController::removeHistoryItem(int id) {
    if (!m_db.isOpen()) return;
    QSqlQuery q(m_db);
    q.prepare(QStringLiteral("DELETE FROM history WHERE id = ?"));
    q.addBindValue(id);
    q.exec();
    emit historyChanged();
}

void BrowserController::clearHistory() {
    if (!m_db.isOpen()) return;
    QSqlQuery q(m_db);
    q.exec(QStringLiteral("DELETE FROM history"));
    emit historyChanged();
}

// ------------------------------------------------------------------
// Utilities & Hardware Info
// ------------------------------------------------------------------

void BrowserController::attachProfile(QObject *profileObj) {
    auto *profile = qobject_cast<QQuickWebEngineProfile *>(profileObj);
    if (!profile) return;

    if (m_interceptor) {
        profile->setUrlRequestInterceptor(m_interceptor);
    }

    // Strict third-party cookie filter (controlled dynamically by m_blockThirdPartyCookies)
    if (QWebEngineCookieStore *store = profile->cookieStore()) {
        store->setCookieFilter([this](const QWebEngineCookieStore::FilterRequest &req) {
            if (m_blockThirdPartyCookies && req.thirdParty) {
                return false;
            }
            return true;
        });
    }
}

void BrowserController::clearProfileData(QObject *profileObj) {
    auto *profile = qobject_cast<QQuickWebEngineProfile *>(profileObj);
    if (profile) {
        profile->clearHttpCache();
        if (QWebEngineCookieStore *store = profile->cookieStore()) {
            store->deleteAllCookies();
        }
    }
    clearHistory();
}

void BrowserController::copyToClipboard(const QString &text) const {
    if (QClipboard *cb = QGuiApplication::clipboard()) {
        cb->setText(text);
    }
}

bool BrowserController::openExternalUrl(const QString &url) const {
    return QDesktopServices::openUrl(QUrl(url));
}

QString BrowserController::sanitizeDownloadName(const QString &suggested) const {
    QString base = QFileInfo(suggested).fileName().trimmed();
    if (base.isEmpty()) {
        base = QStringLiteral("pobrany_plik_%1").arg(QDateTime::currentSecsSinceEpoch());
    }
    base.replace(QRegularExpression(QStringLiteral("[/\\\\:*?\"<>|]")), QStringLiteral("_"));
    return base;
}

QVariantMap BrowserController::deviceHardwareInfo() const {
    QVariantMap m;
    m[QStringLiteral("engine")] = chromiumVersion();
    m[QStringLiteral("chromium_flags")] = qEnvironmentVariable("QTWEBENGINE_CHROMIUM_FLAGS");
    m[QStringLiteral("grid_unit_px")] = qEnvironmentVariable("GRID_UNIT_PX", QStringLiteral("24"));
    if (QScreen *scr = QGuiApplication::primaryScreen()) {
        const QSize sz = scr->size();
        const qreal dpr = scr->devicePixelRatio();
        m[QStringLiteral("logical_size")] = QStringLiteral("%1×%2").arg(sz.width()).arg(sz.height());
        m[QStringLiteral("physical_size")] = QStringLiteral("%1×%2").arg(int(sz.width() * dpr)).arg(int(sz.height() * dpr));
        m[QStringLiteral("dpr")] = QString::number(dpr, 'f', 2);
        m[QStringLiteral("refresh_hz")] = QString::number(scr->refreshRate(), 'f', 0) + QStringLiteral(" Hz");
    }
    return m;
}
