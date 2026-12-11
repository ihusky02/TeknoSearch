#pragma once

#include <QMutex>
#include <QObject>
#include <QSet>
#include <QString>
#include <QWebEngineUrlRequestInterceptor>
#include <atomic>

class SecurityInterceptor : public QWebEngineUrlRequestInterceptor {
    Q_OBJECT
    Q_PROPERTY(bool adBlockEnabled READ adBlockEnabled WRITE setAdBlockEnabled NOTIFY settingsChanged)
    Q_PROPERTY(bool httpsFirstEnabled READ httpsFirstEnabled WRITE setHttpsFirstEnabled NOTIFY settingsChanged)
    Q_PROPERTY(int totalBlocked READ totalBlocked NOTIFY blockedCountChanged)

public:
    explicit SecurityInterceptor(QObject *parent = nullptr);

    void interceptRequest(QWebEngineUrlRequestInfo &info) override;

    bool adBlockEnabled() const { return m_adBlockEnabled.load(); }
    void setAdBlockEnabled(bool enabled);

    bool httpsFirstEnabled() const { return m_httpsFirstEnabled.load(); }
    void setHttpsFirstEnabled(bool enabled);

    int totalBlocked() const { return m_totalBlocked.load(); }

    Q_INVOKABLE bool isHostAllowlisted(const QString &host) const;
    Q_INVOKABLE void setHostAllowlisted(const QString &host, bool allowed);
    Q_INVOKABLE void resetTotalBlocked();

signals:
    void settingsChanged();
    void blockedCountChanged();
    void requestBlocked(const QString &blockedHost, const QString &firstPartyHost);

private:
    bool isBlockedHost(const QString &host) const;
    static bool isLocalOrPrivateHost(const QString &host);

    std::atomic<bool> m_adBlockEnabled{true};
    std::atomic<bool> m_httpsFirstEnabled{true};
    std::atomic<int> m_totalBlocked{0};

    mutable QMutex m_mutex;
    QSet<QString> m_blockedDomains;
    QSet<QString> m_allowlistedHosts;
};
