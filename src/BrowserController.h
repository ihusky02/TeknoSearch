#pragma once

#include <QNetworkAccessManager>
#include <QObject>
#include <QPointer>
#include <QSqlDatabase>
#include <QString>
#include <QVariantList>
#include <QVariantMap>

class QNetworkReply;
class SecurityInterceptor;

class BrowserController : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool adBlockEnabled READ adBlockEnabled WRITE setAdBlockEnabled NOTIFY settingsChanged)
    Q_PROPERTY(bool httpsFirstEnabled READ httpsFirstEnabled WRITE setHttpsFirstEnabled NOTIFY settingsChanged)
    Q_PROPERTY(bool blockThirdPartyCookies READ blockThirdPartyCookies WRITE setBlockThirdPartyCookies NOTIFY settingsChanged)
    Q_PROPERTY(bool forceDarkMode READ forceDarkMode WRITE setForceDarkMode NOTIFY settingsChanged)
    Q_PROPERTY(bool desktopMode READ desktopMode WRITE setDesktopMode NOTIFY settingsChanged)
    Q_PROPERTY(bool suggestionsEnabled READ suggestionsEnabled WRITE setSuggestionsEnabled NOTIFY settingsChanged)
    Q_PROPERTY(double defaultZoom READ defaultZoom WRITE setDefaultZoom NOTIFY settingsChanged)
    Q_PROPERTY(QString mobileUserAgent READ mobileUserAgent CONSTANT)
    Q_PROPERTY(QString desktopUserAgent READ desktopUserAgent CONSTANT)
    Q_PROPERTY(QString downloadsDir READ downloadsDir CONSTANT)
    Q_PROPERTY(QString webStorageDir READ webStorageDir CONSTANT)
    Q_PROPERTY(QString webCacheDir READ webCacheDir CONSTANT)
    Q_PROPERTY(QString chromiumVersion READ chromiumVersion CONSTANT)
    Q_PROPERTY(QString initialUrl READ initialUrl CONSTANT)
    Q_PROPERTY(QVariantList suggestions READ suggestions NOTIFY suggestionsChanged)

public:
    explicit BrowserController(SecurityInterceptor *interceptor, const QString &initialUrl, QObject *parent = nullptr);
    ~BrowserController() override;

    bool adBlockEnabled() const { return m_adBlockEnabled; }
    void setAdBlockEnabled(bool v);

    bool httpsFirstEnabled() const { return m_httpsFirstEnabled; }
    void setHttpsFirstEnabled(bool v);

    bool blockThirdPartyCookies() const { return m_blockThirdPartyCookies; }
    void setBlockThirdPartyCookies(bool v);

    bool forceDarkMode() const { return m_forceDarkMode; }
    void setForceDarkMode(bool v);

    bool desktopMode() const { return m_desktopMode; }
    void setDesktopMode(bool v);

    bool suggestionsEnabled() const { return m_suggestionsEnabled; }
    void setSuggestionsEnabled(bool v);

    double defaultZoom() const { return m_defaultZoom; }
    void setDefaultZoom(double v);

    QString mobileUserAgent() const;
    QString desktopUserAgent() const;
    QString downloadsDir() const;
    QString webStorageDir() const;
    QString webCacheDir() const;
    QString chromiumVersion() const;
    QString initialUrl() const { return m_initialUrl; }
    QVariantList suggestions() const { return m_suggestions; }

    // Omnibox & Google Search
    Q_INVOKABLE QString resolveOmniboxInput(const QString &input) const;
    Q_INVOKABLE QString googleSearchUrl(const QString &query) const;
    Q_INVOKABLE QString displayHost(const QString &urlStr) const;
    Q_INVOKABLE void fetchSuggestions(const QString &query, bool incognito);
    Q_INVOKABLE void clearSuggestions();

    // Bookmarks
    Q_INVOKABLE QVariantList listBookmarks(const QString &filter = QString()) const;
    Q_INVOKABLE bool isBookmarked(const QString &url) const;
    Q_INVOKABLE bool toggleBookmark(const QString &url, const QString &title);
    Q_INVOKABLE bool removeBookmark(const QString &url);

    // History
    Q_INVOKABLE void recordHistory(const QString &url, const QString &title);
    Q_INVOKABLE QVariantList listHistory(const QString &filter = QString(), int limit = 150) const;
    Q_INVOKABLE void removeHistoryItem(int id);
    Q_INVOKABLE void clearHistory();

    // Utilities & Diagnostics
    Q_INVOKABLE void attachProfile(QObject *profileObj);
    Q_INVOKABLE void clearProfileData(QObject *profileObj);
    Q_INVOKABLE void copyToClipboard(const QString &text) const;
    Q_INVOKABLE bool openExternalUrl(const QString &url) const;
    Q_INVOKABLE QString sanitizeDownloadName(const QString &suggested) const;
    Q_INVOKABLE QVariantMap deviceHardwareInfo() const;

signals:
    void settingsChanged();
    void bookmarksChanged();
    void historyChanged();
    void suggestionsChanged();

private:
    void initDatabase();
    void loadSettings();
    QString getKv(const QString &key, const QString &fallback) const;
    void setKv(const QString &key, const QString &value);

    SecurityInterceptor *m_interceptor = nullptr;
    QString m_initialUrl;
    QString m_dataDir;
    QSqlDatabase m_db;
    QNetworkAccessManager m_nam;
    QPointer<QNetworkReply> m_activeSuggestReply;

    bool m_adBlockEnabled = true;
    bool m_httpsFirstEnabled = true;
    bool m_blockThirdPartyCookies = true;
    bool m_forceDarkMode = false;
    bool m_desktopMode = false;
    bool m_suggestionsEnabled = true;
    double m_defaultZoom = 1.0;

    QVariantList m_suggestions;
};
