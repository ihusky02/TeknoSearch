#include "SecurityInterceptor.h"

#include <QHostAddress>
#include <QUrl>

SecurityInterceptor::SecurityInterceptor(QObject *parent)
    : QWebEngineUrlRequestInterceptor(parent) {
    // Curated high-signal ad, tracker, fingerprinting, and crypto-miner domains.
    // Preserves Google Search, Gmail, YouTube, Maps, Drive, and OAuth login cleanly.
    const char *kDomains[] = {
        // Ad networks
        "doubleclick.net",
        "googleadservices.com",
        "googlesyndication.com",
        "adservice.google.com",
        "adservice.google.pl",
        "pagead2.googlesyndication.com",
        "tpc.googlesyndication.com",
        "adnxs.com",
        "adsrvr.org",
        "adform.net",
        "adroll.com",
        "advertising.com",
        "amazon-adsystem.com",
        "criteo.com",
        "criteo.net",
        "pubmatic.com",
        "rubiconproject.com",
        "openx.net",
        "casalemedia.com",
        "indexww.com",
        "taboola.com",
        "outbrain.com",
        "mgid.com",
        "revcontent.com",
        "zedo.com",
        "popads.net",
        "popcash.net",
        "propellerads.com",
        "exoclick.com",
        "juicyads.com",
        "trafficjunky.net",
        "media.net",
        "smartadserver.com",
        "teads.tv",
        "triplelift.com",
        "yieldmo.com",
        "sharethrough.com",
        "33across.com",
        "bidswitch.net",
        "rlcdn.com",
        "tapad.com",
        "bluekai.com",
        "krxd.net",
        "demdex.net",
        "omtrdc.net",
        "everesttech.net",
        "mathtag.com",
        "turn.com",
        "moatads.com",
        "doubleverify.com",
        "adsafeprotected.com",
        "spotxchange.com",
        "innovid.com",
        "flashtalking.com",
        "serving-sys.com",
        "sizmek.com",
        // Polish / European ad & tracking networks
        "hit.gemius.pl",
        "gemius.pl",
        "gde-default.hit.gemius.pl",
        "adocean.pl",
        "adsearch.adkontekst.pl",
        "adkontekst.pl",
        "interia.hit.gemius.pl",
        "csr.onet.pl",
        "events.ocdn.eu",
        "smartcontext.pl",
        "novem.pl",
        "netsales.pl",
        "tradedoubler.com",
        "awin1.com",
        "zanox.com",
        // Analytics, session replay & trackers
        "google-analytics.com",
        "analytics.google.com",
        "ssl.google-analytics.com",
        "googletagmanager.com",
        "stats.g.doubleclick.net",
        "connect.facebook.net",
        "pixel.facebook.com",
        "an.facebook.com",
        "analytics.tiktok.com",
        "ads-api.twitter.com",
        "analytics.twitter.com",
        "static.ads-twitter.com",
        "bat.bing.com",
        "clarity.ms",
        "hotjar.com",
        "hotjar.io",
        "fullstory.com",
        "mouseflow.com",
        "crazyegg.com",
        "luckyorange.com",
        "mixpanel.com",
        "segment.io",
        "segment.com",
        "amplitude.com",
        "heap.io",
        "heapanalytics.com",
        "kissmetrics.com",
        "chartbeat.com",
        "chartbeat.net",
        "scorecardresearch.com",
        "quantserve.com",
        "quantcount.com",
        "newrelic.com",
        "nr-data.net",
        "bugsnag.com",
        "branch.io",
        "app.link",
        "adjust.com",
        "appsflyer.com",
        "kochava.com",
        "onesignal.com",
        "mc.yandex.ru",
        "an.yandex.ru",
        "metrika.yandex.ru",
        "vk.com/rtrg",
        "pixel.wp.com",
        "stats.wp.com",
        "pinterest.com/ct",
        "ct.pinterest.com",
        "snap.licdn.com",
        "px.ads.linkedin.com",
        "tr.snapchat.com",
        "sc-static.net",
        // Crypto-miners & known malvertising
        "coinhive.com",
        "coin-hive.com",
        "authedmine.com",
        "cryptoloot.pro",
        "jsecoin.com",
        "minero.cc",
        "webminepool.com",
    };

    for (const char *d : kDomains) {
        m_blockedDomains.insert(QString::fromLatin1(d));
    }
}

void SecurityInterceptor::setAdBlockEnabled(bool enabled) {
    if (m_adBlockEnabled.exchange(enabled) != enabled) {
        emit settingsChanged();
    }
}

void SecurityInterceptor::setHttpsFirstEnabled(bool enabled) {
    if (m_httpsFirstEnabled.exchange(enabled) != enabled) {
        emit settingsChanged();
    }
}

bool SecurityInterceptor::isHostAllowlisted(const QString &host) const {
    QMutexLocker locker(&m_mutex);
    return m_allowlistedHosts.contains(host.trimmed().toLower());
}

void SecurityInterceptor::setHostAllowlisted(const QString &host, bool allowed) {
    const QString h = host.trimmed().toLower();
    if (h.isEmpty()) return;
    {
        QMutexLocker locker(&m_mutex);
        if (allowed) {
            m_allowlistedHosts.insert(h);
        } else {
            m_allowlistedHosts.remove(h);
        }
    }
    emit settingsChanged();
}

void SecurityInterceptor::resetTotalBlocked() {
    m_totalBlocked.store(0);
    emit blockedCountChanged();
}

bool SecurityInterceptor::isLocalOrPrivateHost(const QString &host) {
    if (host.isEmpty() || host == QLatin1String("localhost") || host.endsWith(QLatin1String(".local"))) {
        return true;
    }
    QHostAddress addr;
    if (addr.setAddress(host)) {
        if (addr.isLoopback() || addr.isLinkLocal()) return true;
        if (addr.protocol() == QAbstractSocket::IPv4Protocol) {
            const quint32 ip = addr.toIPv4Address();
            // 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16
            if ((ip & 0xFF000000u) == 0x0A000000u) return true;
            if ((ip & 0xFFF00000u) == 0xAC100000u) return true;
            if ((ip & 0xFFFF0000u) == 0xC0A80000u) return true;
        }
    }
    return false;
}

bool SecurityInterceptor::isBlockedHost(const QString &host) const {
    if (host.isEmpty()) return false;
    QString current = host.toLower();
    while (!current.isEmpty()) {
        if (m_blockedDomains.contains(current)) {
            return true;
        }
        const int dot = current.indexOf(QLatin1Char('.'));
        if (dot < 0) break;
        current = current.mid(dot + 1);
    }
    return false;
}

void SecurityInterceptor::interceptRequest(QWebEngineUrlRequestInfo &info) {
    // Always inject privacy headers (Do Not Track + Global Privacy Control)
    info.setHttpHeader("DNT", "1");
    info.setHttpHeader("Sec-GPC", "1");

    const QUrl url = info.requestUrl();
    const QString scheme = url.scheme().toLower();
    const QString host = url.host().toLower();
    const QString firstParty = info.firstPartyUrl().host().toLower();

    // 1. Block known trackers/ads/crypto-miners on subresources (and ad popups)
    if (m_adBlockEnabled.load() && (scheme == QLatin1String("http") || scheme == QLatin1String("https"))) {
        bool allowlisted = false;
        {
            QMutexLocker locker(&m_mutex);
            allowlisted = !firstParty.isEmpty() && m_allowlistedHosts.contains(firstParty);
        }
        if (!allowlisted && isBlockedHost(host)) {
            // Never block the user's explicit top-level navigation to a domain unless it's a subresource
            if (info.resourceType() != QWebEngineUrlRequestInfo::ResourceTypeMainFrame ||
                info.navigationType() == QWebEngineUrlRequestInfo::NavigationTypeOther) {
                info.block(true);
                m_totalBlocked.fetch_add(1);
                emit blockedCountChanged();
                emit requestBlocked(host, firstParty);
                return;
            }
        }
    }

    // 2. HTTPS-First automatic upgrade for insecure public HTTP main-frame navigations
    if (m_httpsFirstEnabled.load() &&
        scheme == QLatin1String("http") &&
        info.resourceType() == QWebEngineUrlRequestInfo::ResourceTypeMainFrame &&
        !isLocalOrPrivateHost(host)) {
        QUrl upgraded = url;
        upgraded.setScheme(QStringLiteral("https"));
        info.redirect(upgraded);
    }
}
