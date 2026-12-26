// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
#pragma once

#include <QList>
#include <QString>
#include <QStringList>

// The translation catalog and the installed language packs, for the keyboard
// and the settings. A language is both directions with English, in
// <packs>/<code>-en and <packs>/en-<code> (translate/helper/packs.h).
// A version is the model version of both directions, "3.0", or
// "<code-en>/<en-code>" where they differ.

struct TranslateLanguage {
    QString code, name, native;
    qint64 downloadSize = 0, diskSize = 0;
    QString version;
};

struct InstalledPack {
    QString code;
    bool complete = false;   // both markers
    bool broken = false;     // a marker whose files don't match it
    QString version;
    qint64 bytes = 0;
};

namespace TranslateStore {

// Empty on any parse error.
QList<TranslateLanguage> catalog(const QString &catalogPath);

// The languages with at least one pair folder, sorted by code.
QList<InstalledPack> installed(const QString &packsDir);

// Complete and not broken, plus "en" if there is any; sorted.
QStringList usableCodes(const QString &packsDir);

// Deletes both directions, the markers first. False for anything that is no
// language's code, or if something could not be deleted.
bool removeLanguage(const QString &packsDir, const QString &code);

} // namespace TranslateStore
