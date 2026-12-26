// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The translation catalog and the installed packs: which languages are
// usable, half and damaged packs, removal (plugin/src/translatestore.cpp).
//   translatestore-test SOURCE_DIR

#include "translatestore.h"

#include <QDir>
#include <QFile>
#include <QTemporaryDir>
#include <cstdio>

namespace {

int failures = 0;

void check(bool ok, const char *what, const QString &got = QString())
{
    if (!ok) {
        ++failures;
        std::printf("FAIL %s%s%s\n", what, got.isEmpty() ? "" : ": ", qPrintable(got));
    }
}

void write(const QString &path, const QByteArray &content)
{
    QFile f(path);
    if (!f.open(QIODevice::WriteOnly))
        check(false, "write", path);
    f.write(content);
}

// One direction as the downloader leaves it (translate/helper/packs.h): three
// 64-byte files and the marker; `damaged`: the marker's sizes don't match.
void direction(const QString &packs, const QString &pair, bool damaged = false, const char *version = "3.0")
{
    const QString dir = packs + QLatin1Char('/') + pair;
    QDir().mkpath(dir);
    QByteArray marker = QByteArray("catalog 1\nmodel ") + version + '\n';
    for (const char *role : {"model", "lex", "vocab"}) {
        write(dir + QLatin1Char('/') + QLatin1String(role) + QStringLiteral(".bin"), QByteArray(64, 'x'));
        marker += QByteArray(role) + ".bin " + role + (damaged ? " 65\n" : " 64\n");
    }
    write(dir + QStringLiteral("/version"), marker);
}

void makePack(const QString &packs, const QString &code, bool damaged = false)
{
    direction(packs, code + QStringLiteral("-en"), damaged);
    direction(packs, QStringLiteral("en-") + code, damaged);
}

InstalledPack installedOf(const QString &packs, const char *code)
{
    for (const InstalledPack &p : TranslateStore::installed(packs))
        if (p.code == QLatin1String(code))
            return p;
    return InstalledPack();
}

bool usable(const QString &packs, const char *code)
{
    return TranslateStore::usableCodes(packs).contains(QLatin1String(code));
}

// The helper's rules for a marker (translate/helper/packs.cpp): anything else
// is a damaged pack.
void markers(const QString &packs)
{
    const QByteArray files = "model.bin model 64\nlex.bin lex 64\nvocab.bin vocab 64\n";
    const struct { const char *what; QByteArray marker; bool good; } cases[] = {
        {"as written", "catalog 1\nmodel 3.0\n" + files, true},
        {"separate vocabularies",
         "catalog 1\nmodel 3.0\nmodel.bin model 64\nlex.bin lex 64\nvocab.bin srcvocab 64\nvocab.bin trgvocab 64\n",
         true},
        {"no catalog line", "model 3.0\n" + files, false},
        {"no model line", "catalog 1\n" + files, false},
        {"an empty line", "catalog 1\nmodel 3.0\n\n" + files, false},
        {"no size", "catalog 1\nmodel 3.0\nmodel.bin model\nlex.bin lex 64\nvocab.bin vocab 64\n", false},
        {"unknown role", "catalog 1\nmodel 3.0\nlex.bin other 64\n" + files, false},
        {"no lex", "catalog 1\nmodel 3.0\nmodel.bin model 64\nvocab.bin vocab 64\n", false},
        {"a missing file", "catalog 1\nmodel 3.0\ngone.bin model 64\n" + files, false},
    };
    makePack(packs, QStringLiteral("pt"));
    for (const auto &c : cases) {
        write(packs + QStringLiteral("/pt-en/version"), c.marker);
        const InstalledPack p = installedOf(packs, "pt");
        check(p.complete && p.broken != c.good && usable(packs, "pt") == c.good, c.what);
    }
}

} // namespace

int main(int argc, char **argv)
{
    if (argc != 2)
        return 2;
    const QString srcDir = QString::fromLocal8Bit(argv[1]);
    QTemporaryDir tmp, other;
    const QString dir = tmp.path();

    check(TranslateStore::usableCodes(dir).isEmpty(), "nothing installed: no en either");
    check(TranslateStore::installed(dir + QStringLiteral("/none")).isEmpty(), "no packs folder");
    makePack(dir, QStringLiteral("de"));
    makePack(dir, QStringLiteral("es"));
    check(TranslateStore::usableCodes(dir) == QStringList({QStringLiteral("de"), QStringLiteral("en"),
                                                           QStringLiteral("es")}),
          "usable plus en", TranslateStore::usableCodes(dir).join(QLatin1Char(' ')));
    check(installedOf(dir, "de").complete && !installedOf(dir, "de").broken, "complete");
    check(installedOf(dir, "de").bytes >= 2 * 3 * 64, "bytes of both directions");
    check(installedOf(dir, "de").version == QStringLiteral("3.0"), "version", installedOf(dir, "de").version);

    direction(dir, QStringLiteral("en-fr"));   // half a pack
    check(!usable(dir, "fr") && installedOf(dir, "fr").code == QStringLiteral("fr")
                  && !installedOf(dir, "fr").complete && !installedOf(dir, "fr").broken,
          "half pack not usable");
    makePack(dir, QStringLiteral("it"), true);
    check(installedOf(dir, "it").broken && !usable(dir, "it"), "broken");

    // The two directions have their own versions.
    direction(dir, QStringLiteral("zh-Hant-en"), false, "3.1");
    direction(dir, QStringLiteral("en-zh-Hant"), false, "3.0");
    check(usable(dir, "zh-Hant"), "a code with a script");
    check(installedOf(dir, "zh-Hant").version == QStringLiteral("3.1/3.0"), "two versions",
          installedOf(dir, "zh-Hant").version);

    markers(other.path());

    const QList<TranslateLanguage> real = TranslateStore::catalog(srcDir + QStringLiteral("/data/translate.json"));
    check(real.size() >= 50, "real catalog parses", QString::number(real.size()));
    for (const TranslateLanguage &l : real) {
        check(!l.code.isEmpty() && !l.name.isEmpty() && !l.native.isEmpty() && !l.version.isEmpty()
                      && l.downloadSize > 0 && l.diskSize > l.downloadSize,
              "a language of the real catalog", l.code);
    }
    const QString bad = dir + QStringLiteral("/bad.json");
    check(TranslateStore::catalog(bad).isEmpty(), "no catalog: empty");
    write(bad, "{\"catalog\": 1, \"languages\": [");
    check(TranslateStore::catalog(bad).isEmpty(), "bad catalog: empty");
    write(bad, "{\"catalog\": 2, \"languages\": []}");
    check(TranslateStore::catalog(bad).isEmpty(), "another format: empty");
    write(bad, "{\"catalog\": 1, \"languages\": [{\"code\": \"../x\", \"name\": \"X\", \"native\": \"X\"}]}");
    check(TranslateStore::catalog(bad).isEmpty(), "a bad language: empty");

    check(TranslateStore::removeLanguage(dir, QStringLiteral("de")) && !QDir(dir + QStringLiteral("/de-en")).exists()
                  && !QDir(dir + QStringLiteral("/en-de")).exists(),
          "remove");
    check(usable(dir, "es"), "the others stay");
    check(!TranslateStore::removeLanguage(dir + QStringLiteral("/es-en"), QStringLiteral("../es"))
                  && !TranslateStore::removeLanguage(dir, QStringLiteral("en")) && usable(dir, "es"),
          "only a language's own folders are removed");

    std::printf("%s\n", failures ? "translatestore: failed" : "translatestore: ok");
    return failures ? 1 : 0;
}
