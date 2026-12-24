// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
#pragma once

#include "downloadjob.h"
#include "translatestore.h"

#include <QObject>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

// Translation language packs for the settings (QML singleton TranslatePacks),
// downloaded one at a time through DownloadJob. After a pack is added,
// removed or replaced it tells the keyboard (translate-changed).
class TranslatePacks : public QObject
{
    Q_OBJECT
    // The helper is installed (aarch64 builds) and there is a catalog.
    Q_PROPERTY(bool available READ available NOTIFY changed)
    // Every language of the catalog, sorted by its own name: {code, name,
    // native, downloadSize, diskSize, installed, update, broken, bytes}.
    Q_PROPERTY(QVariantList languages READ languages NOTIFY changed)
    // As LanguageDownloads::jobs.
    Q_PROPERTY(QVariantMap jobs READ jobs NOTIFY changed)
    Q_PROPERTY(int installedCount READ installedCount NOTIFY changed)
    // On disk, the broken ones included.
    Q_PROPERTY(qint64 installedBytes READ installedBytes NOTIFY changed)

public:
    explicit TranslatePacks(QObject *parent = nullptr);
    ~TranslatePacks() override;

    bool available() const;
    QVariantList languages() const;
    QVariantMap jobs() const;
    int installedCount() const;
    qint64 installedBytes() const;

    Q_INVOKABLE void download(const QString &code);
    // Stops or unqueues it; a failed one is forgotten.
    Q_INVOKABLE void cancel(const QString &code);
    Q_INVOKABLE void remove(const QString &code);
    // Reads the packs folder again.
    Q_INVOKABLE void refresh();

signals:
    void changed();

private:
    void next();
    void done(bool ok);
    void scan();

    QList<TranslateLanguage> m_catalog;
    QVariantList m_languages;
    DownloadJob m_job;
    QString m_current;
    QStringList m_queue;
    QVariantMap m_failed;   // code: error
};
