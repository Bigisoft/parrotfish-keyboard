// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later

#include "translatestore.h"

#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSet>
#include <algorithm>

namespace {

const QString English = QStringLiteral("en");

// As the downloader accepts them: a code never leaves the packs folder.
bool languageCode(const QString &code)
{
    static const QRegularExpression form(QStringLiteral("\\A[a-z]{2,3}(-[A-Z][a-z]{3})?\\z"));
    return code != English && form.match(code).hasMatch();
}

QString bothVersions(const QString &toEnglish, const QString &fromEnglish)
{
    return toEnglish == fromEnglish ? toEnglish : toEnglish + QLatin1Char('/') + fromEnglish;
}

// The marker in `dir`, read as the helper reads it (translate/helper/packs.cpp):
// false if it, one of its lines or a listed file is wrong, or a role is left
// without a file.
bool readMarker(const QString &dir, QString *version)
{
    QFile marker(dir + QStringLiteral("/version"));
    if (!marker.open(QIODevice::ReadOnly))
        return false;
    QList<QByteArray> lines = marker.readAll().split('\n');
    if (lines.last().isEmpty())
        lines.removeLast();
    if (lines.size() < 2 || !lines.at(0).startsWith("catalog ") || !lines.at(1).startsWith("model "))
        return false;
    *version = QString::fromUtf8(lines.at(1).mid(6));
    bool model = false, lex = false, source = false, target = false;
    for (int i = 2; i < lines.size(); ++i) {
        const QList<QByteArray> fields = lines.at(i).simplified().split(' ');
        if (fields.size() < 3)
            return false;
        bool number = false;
        const qint64 size = fields.at(2).toLongLong(&number);
        const QFileInfo file(dir + QLatin1Char('/') + QString::fromUtf8(fields.at(0)));
        if (!number || !file.isFile() || file.size() != size)
            return false;
        const QByteArray role = fields.at(1);
        if (role == "model")
            model = true;
        else if (role == "lex")
            lex = true;
        else if (role == "vocab")
            source = target = true;
        else if (role == "srcvocab")
            source = true;
        else if (role == "trgvocab")
            target = true;
        else
            return false;
    }
    return model && lex && source && target;
}

qint64 bytesIn(const QString &dir)
{
    qint64 sum = 0;
    QDirIterator it(dir, QDir::Files);
    while (it.hasNext()) {
        it.next();
        sum += it.fileInfo().size();
    }
    return sum;
}

// One catalog entry; false if anything the settings or the keyboard need is
// missing or wrong.
bool readLanguage(const QJsonObject &o, TranslateLanguage *l)
{
    l->code = o.value(QStringLiteral("code")).toString();
    l->name = o.value(QStringLiteral("name")).toString();
    l->native = o.value(QStringLiteral("native")).toString();
    const QJsonArray pairs = o.value(QStringLiteral("pairs")).toArray();
    if (!languageCode(l->code) || l->name.isEmpty() || l->native.isEmpty() || pairs.size() != 2)
        return false;
    QString toEnglish, fromEnglish;
    for (const QJsonValue &p : pairs) {
        const QJsonObject pair = p.toObject();
        const QString from = pair.value(QStringLiteral("from")).toString();
        const QString to = pair.value(QStringLiteral("to")).toString();
        const QString version = pair.value(QStringLiteral("version")).toString();
        const QJsonArray files = pair.value(QStringLiteral("files")).toArray();
        if (version.isEmpty() || files.isEmpty())
            return false;
        if (from == l->code && to == English)
            toEnglish = version;
        else if (from == English && to == l->code)
            fromEnglish = version;
        else
            return false;
        for (const QJsonValue &v : files) {
            const QJsonObject file = v.toObject();
            const qint64 size = static_cast<qint64>(file.value(QStringLiteral("size")).toDouble());
            const qint64 gzSize = static_cast<qint64>(file.value(QStringLiteral("gzSize")).toDouble());
            if (size <= 0 || gzSize <= 0)
                return false;
            l->diskSize += size;
            l->downloadSize += gzSize;
        }
    }
    l->version = bothVersions(toEnglish, fromEnglish);
    return !toEnglish.isEmpty() && !fromEnglish.isEmpty();
}

} // namespace

QList<TranslateLanguage> TranslateStore::catalog(const QString &catalogPath)
{
    QFile file(catalogPath);
    if (!file.open(QIODevice::ReadOnly))
        return {};
    const QJsonObject root = QJsonDocument::fromJson(file.readAll()).object();
    if (root.value(QStringLiteral("catalog")).toInt() != 1)
        return {};
    QList<TranslateLanguage> out;
    for (const QJsonValue &v : root.value(QStringLiteral("languages")).toArray()) {
        TranslateLanguage language;
        if (!readLanguage(v.toObject(), &language))
            return {};
        out << language;
    }
    return out;
}

QList<InstalledPack> TranslateStore::installed(const QString &packsDir)
{
    QSet<QString> codes;
    for (const QString &pair : QDir(packsDir).entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        if (pair.endsWith(QStringLiteral("-en")) && languageCode(pair.left(pair.size() - 3)))
            codes.insert(pair.left(pair.size() - 3));
        else if (pair.startsWith(QStringLiteral("en-")) && languageCode(pair.mid(3)))
            codes.insert(pair.mid(3));
    }
    QStringList sorted = codes.values();
    sorted.sort();

    QList<InstalledPack> out;
    for (const QString &code : sorted) {
        InstalledPack pack;
        pack.code = code;
        pack.complete = true;
        QString versions[2];
        const QString dirs[2] = {packsDir + QLatin1Char('/') + code + QStringLiteral("-en"),
                                 packsDir + QStringLiteral("/en-") + code};
        for (int i = 0; i < 2; ++i) {
            pack.bytes += bytesIn(dirs[i]);
            if (!QFileInfo::exists(dirs[i] + QStringLiteral("/version")))
                pack.complete = false;
            else if (!readMarker(dirs[i], &versions[i]))
                pack.broken = true;
        }
        if (pack.complete)
            pack.version = bothVersions(versions[0], versions[1]);
        out << pack;
    }
    return out;
}

QStringList TranslateStore::usableCodes(const QString &packsDir)
{
    QStringList out;
    for (const InstalledPack &pack : installed(packsDir))
        if (pack.complete && !pack.broken)
            out << pack.code;
    if (!out.isEmpty()) {
        out << English;
        out.sort();
    }
    return out;
}

bool TranslateStore::removeLanguage(const QString &packsDir, const QString &code)
{
    if (!languageCode(code))
        return false;
    const QString dirs[2] = {packsDir + QLatin1Char('/') + code + QStringLiteral("-en"),
                             packsDir + QStringLiteral("/en-") + code};
    // Both incomplete before any file goes.
    for (const QString &dir : dirs)
        QFile::remove(dir + QStringLiteral("/version"));
    bool ok = true;
    for (const QString &dir : dirs)
        ok = QDir(dir).removeRecursively() && ok;
    return ok;
}
