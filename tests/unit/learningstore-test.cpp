// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// LearningStore: the read-only open of the diagnostics; a forget finds the
// row the engine keyed; the settings' changes as text, made again.

#include "learnedkey.h"
#include "learningstore.h"

#include <QFile>
#include <QTemporaryDir>
#include <cstdio>

#include <sqlite3.h>

namespace {

int failures = 0;

void check(bool ok, const char *what, const QString &got = QString())
{
    if (!ok) {
        ++failures;
        std::printf("FAIL %s%s%s\n", what, got.isEmpty() ? "" : ": ", qPrintable(got));
    }
}

// The first column of the first row, as text ("" if none).
QString query(const QString &path, const char *sql)
{
    sqlite3 *db = nullptr;
    QString out;
    if (sqlite3_open_v2(path.toUtf8().constData(), &db, SQLITE_OPEN_READONLY, nullptr) == SQLITE_OK) {
        sqlite3_stmt *st = nullptr;
        if (sqlite3_prepare_v2(db, sql, -1, &st, nullptr) == SQLITE_OK && sqlite3_step(st) == SQLITE_ROW)
            out = QString::fromUtf8(reinterpret_cast<const char *>(sqlite3_column_text(st, 0)));
        sqlite3_finalize(st);
    }
    sqlite3_close(db);
    return out;
}

void exec(const QString &path, const char *sql)
{
    sqlite3 *db = nullptr;
    sqlite3_open(path.toUtf8().constData(), &db);
    check(sqlite3_exec(db, sql, nullptr, nullptr, nullptr) == SQLITE_OK, "exec", QString::fromUtf8(sql));
    sqlite3_close(db);
}

void readOnly(const QString &dir)
{
    const QString missing = dir + QStringLiteral("/missing.db");
    {
        LearningStore store(missing, LearningStore::ReadOnly);
        check(!store.isOpen(), "a missing file isn't opened");
        check(store.summary() == QStringList{QStringLiteral("no learning.db")}, "summary of none");
    }
    check(!QFile::exists(missing), "nor created");

    // An old file (version 1: undos without a language) stays as it is.
    const QString old = dir + QStringLiteral("/old.db");
    exec(old, "CREATE TABLE undos (typed TEXT, count INTEGER); INSERT INTO undos VALUES ('teh', 2);"
              " PRAGMA user_version = 1");
    {
        LearningStore store(old, LearningStore::ReadOnly);
        check(store.isOpen(), "an old file opened");
        store.summary();
    }
    check(query(old, "PRAGMA user_version") == QStringLiteral("1"), "version unchanged",
          query(old, "PRAGMA user_version"));
    check(query(old, "SELECT typed FROM undos") == QStringLiteral("teh"), "old undos kept");
}

// ẞ (U+1E9E) is outside the engine's case mapping: its key keeps it, where
// QString::toLower would make it ß.
void forgetEngineKey(const QString &dir)
{
    const QString path = dir + QStringLiteral("/learning.db");
    const QString word = QString::fromUtf8("ẞARG");
    const QString key = learnedKey(word);
    check(key == QString::fromUtf8("ẞarg"), "the engine's key", key);
    LearningStore store(path);
    const QByteArray sql = "INSERT INTO words VALUES ('de', '" + key.toUtf8()
                           + "', 'x', 3, 1, 0, 3, 0, 0)";
    exec(path, sql.constData());
    store.setUndos(QStringLiteral("de"), key, 2);
    store.forgetWord(word, QStringLiteral("de"));
    check(query(path, "SELECT COUNT(*) FROM words") == QStringLiteral("0"), "word forgotten");
    check(store.undos().isEmpty(), "undos forgotten");
}

void applyChanges(const QString &dir)
{
    const QString path = dir + QStringLiteral("/changes.db");
    LearningStore store(path);
    store.setUndos(QStringLiteral("en"), QStringLiteral("teh"), 2);
    store.setUndos(QStringLiteral("it"), QStringLiteral("teh"), 2);
    store.setUndos(QStringLiteral("it"), QStringLiteral("cmq"), 1);
    store.apply(QStringLiteral("not a change"));
    store.apply(QString());
    check(store.undos().size() == 3, "anything else: nothing");
    check(LearningStore::forgetChange(QStringLiteral("teh"), QStringLiteral("it"))
              != LearningStore::clearChange(QStringLiteral("it")), "changes differ");
    const QString change = LearningStore::forgetChange(QStringLiteral("Teh"), QStringLiteral("it"));
    check(!change.contains(QStringLiteral("teh"), Qt::CaseInsensitive), "the word is not readable in it", change);
    store.apply(change);
    check(store.undos().size() == 2 && store.undos().contains(qMakePair(QStringLiteral("en"), QStringLiteral("teh"))),
          "forget in one language");
    store.apply(LearningStore::clearChange(QStringLiteral("it")));
    check(store.undos().size() == 1, "clear one language");
    store.apply(LearningStore::clearChange(QString()));
    check(store.undos().isEmpty(), "clear all");
}

} // namespace

int main()
{
    QTemporaryDir dir;
    readOnly(dir.path());
    forgetEngineKey(dir.path());
    applyChanges(dir.path());
    if (failures == 0)
        std::printf("ok\n");
    return failures == 0 ? 0 : 1;
}
