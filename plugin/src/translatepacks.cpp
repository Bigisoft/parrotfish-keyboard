// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later

#include "dconfwrite.h"

#include "translatepacks.h"

#include "translatepaths.h"

#include <QFileInfo>
#include <QHash>
#include <algorithm>

TranslatePacks::TranslatePacks(QObject *parent)
    : QObject(parent)
    , m_catalog(TranslateStore::catalog(TranslatePaths::catalog()))
{
    std::sort(m_catalog.begin(), m_catalog.end(), [](const TranslateLanguage &a, const TranslateLanguage &b) {
        return QString::localeAwareCompare(a.native, b.native) < 0;
    });
    connect(&m_job, &DownloadJob::changed, this, &TranslatePacks::changed);
    connect(&m_job, &DownloadJob::finished, this, &TranslatePacks::done);
    scan();
}

TranslatePacks::~TranslatePacks()
{
    // m_job says "changed" as it is destroyed, after the members jobs() reads.
    m_job.disconnect(this);
}

bool TranslatePacks::available() const
{
    return !m_catalog.isEmpty() && QFileInfo(TranslatePaths::helper()).isExecutable();
}

QVariantList TranslatePacks::languages() const
{
    return m_languages;
}

QVariantMap TranslatePacks::jobs() const
{
    QVariantMap out;
    for (auto it = m_failed.constBegin(); it != m_failed.constEnd(); ++it)
        out.insert(it.key(), QVariantMap{{QStringLiteral("state"), QStringLiteral("failed")},
                                         {QStringLiteral("error"), it.value()}});
    for (const QString &code : m_queue)
        out.insert(code, QVariantMap{{QStringLiteral("state"), QStringLiteral("queued")}});
    if (!m_current.isEmpty())
        out.insert(m_current, QVariantMap{{QStringLiteral("state"), m_job.state()},
                                          {QStringLiteral("received"), m_job.received()},
                                          {QStringLiteral("total"), m_job.total()}});
    return out;
}

int TranslatePacks::installedCount() const
{
    int count = 0;
    for (const QVariant &v : m_languages)
        count += v.toMap().value(QStringLiteral("installed")).toBool() ? 1 : 0;
    return count;
}

qint64 TranslatePacks::installedBytes() const
{
    qint64 sum = 0;
    for (const QVariant &v : m_languages) {
        const QVariantMap l = v.toMap();
        if (l.value(QStringLiteral("installed")).toBool() || l.value(QStringLiteral("broken")).toBool())
            sum += l.value(QStringLiteral("bytes")).toLongLong();
    }
    return sum;
}

void TranslatePacks::download(const QString &code)
{
    if (code == m_current || m_queue.contains(code))
        return;
    m_failed.remove(code);
    m_queue << code;
    if (m_current.isEmpty())
        next();
    else
        emit changed();
}

void TranslatePacks::cancel(const QString &code)
{
    m_failed.remove(code);
    m_queue.removeAll(code);
    if (code == m_current) {
        m_job.cancel();
        m_current.clear();
        // Stopped while installing, the old pack may be gone.
        const QVariantList before = m_languages;
        scan();
        if (m_languages != before)
            tellKeyboardTranslateChanged();
        next();
    }
    emit changed();
}

void TranslatePacks::remove(const QString &code)
{
    cancel(code);
    TranslateStore::removeLanguage(TranslatePaths::packsDir(), code);
    scan();
    tellKeyboardTranslateChanged();
    emit changed();
}

void TranslatePacks::refresh()
{
    scan();
    emit changed();
}

void TranslatePacks::next()
{
    if (m_queue.isEmpty()) {
        emit changed();
        return;
    }
    m_current = m_queue.takeFirst();
    m_job.start({QStringLiteral("translate"), m_current, TranslatePaths::packsDir()});
}

void TranslatePacks::done(bool ok)
{
    const QString code = m_current;
    m_current.clear();
    if (!ok)
        m_failed.insert(code, m_job.error());
    const QVariantList before = m_languages;
    scan();
    // A failed one changes nothing, unless it failed while installing. A
    // finished one is told even if it looks the same: the files are new.
    if (ok || m_languages != before)
        tellKeyboardTranslateChanged();
    next();
}

void TranslatePacks::scan()
{
    QHash<QString, InstalledPack> packs;
    for (const InstalledPack &pack : TranslateStore::installed(TranslatePaths::packsDir()))
        packs.insert(pack.code, pack);
    m_languages.clear();
    for (const TranslateLanguage &l : m_catalog) {
        const InstalledPack pack = packs.value(l.code);
        const bool installed = pack.complete && !pack.broken;
        m_languages << QVariantMap{{QStringLiteral("code"), l.code},
                                   {QStringLiteral("name"), l.name},
                                   {QStringLiteral("native"), l.native},
                                   {QStringLiteral("downloadSize"), l.downloadSize},
                                   {QStringLiteral("diskSize"), l.diskSize},
                                   {QStringLiteral("installed"), installed},
                                   {QStringLiteral("update"), installed && pack.version != l.version},
                                   {QStringLiteral("broken"), pack.broken},
                                   {QStringLiteral("bytes"), pack.bytes}};
    }
}
