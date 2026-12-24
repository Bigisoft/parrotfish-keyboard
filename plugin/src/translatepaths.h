// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
#pragma once

#include <QStandardPaths>
#include <QString>

// Where the translation helper and the catalog are, and where the language
// packs are downloaded to (per user: the download needs no root).
namespace TranslatePaths {

inline QString helper()
{
    const QString test = QString::fromLocal8Bit(qgetenv("PARROTFISH_TRANSLATE_HELPER"));
    return !test.isEmpty() ? test : QStringLiteral(PARROTFISH_TRANSLATE_LIBEXEC_DIR "/parrotfish-translate");
}

inline QString packsDir()
{
    return QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation)
           + QStringLiteral("/parrotfish-keyboard/translate");
}

inline QString catalog()
{
    return (qEnvironmentVariableIsSet("PARROTFISH_DATA_DIR") ? QString::fromLocal8Bit(qgetenv("PARROTFISH_DATA_DIR"))
                                                             : QStringLiteral(PARROTFISH_DATA_DIR))
           + QStringLiteral("/translate.json");
}

} // namespace TranslatePaths
