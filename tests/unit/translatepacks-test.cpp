// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// TranslatePacks (plugin/src/translatepacks.cpp) with a made-up catalog and a
// stand-in for parrotfish-download: the queue, the languages' states, removal
// and telling the keyboard.

#include "dconfwrite.h"   // first (GLib before Qt)

#include "translatepacks.h"

#include <QCoreApplication>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QTemporaryDir>
#include <cstdio>
#include <functional>

namespace {

int failures = 0;
QStringList warnings;

void check(bool ok, const char *what, const QString &got = QString())
{
    if (!ok) {
        ++failures;
        std::printf("FAIL %s%s%s\n", what, got.isEmpty() ? "" : ": ", qPrintable(got));
    }
}

void messages(QtMsgType, const QMessageLogContext &, const QString &message)
{
    warnings << message;
}

void write(const QString &path, const QByteArray &content)
{
    QFile f(path);
    if (!f.open(QIODevice::WriteOnly))
        check(false, "write", path);
    f.write(content);
}

bool waitFor(const std::function<bool()> &done)
{
    QElapsedTimer timer;
    timer.start();
    while (!done() && timer.elapsed() < 10000)
        QCoreApplication::processEvents(QEventLoop::AllEvents, 50);
    return done();
}

QByteArray language(const char *code, const char *native)
{
    QByteArray pairs;
    for (const QByteArray &pair : {QByteArray(code) + " en", QByteArray("en ") + code}) {
        const QList<QByteArray> ends = pair.split(' ');
        pairs += QByteArray(pairs.isEmpty() ? "" : ",") + "{\"from\": \"" + ends.at(0) + "\", \"to\": \""
                 + ends.at(1) + "\", \"version\": \"2.0\", \"files\": [{\"size\": 100, \"gzSize\": 40}]}";
    }
    return QByteArray("{\"code\": \"") + code + "\", \"name\": \"Name " + code + "\", \"native\": \"" + native
           + "\", \"pairs\": [" + pairs + "]}";
}

// translate CODE PACKS_DIR: xx is downloaded (model 2.0), zz stays
// running, anything else fails.
const char *const Downloader = R"(#!/bin/sh
echo "$@" >> "$0.log"
case $2 in
xx)
    echo progress 10 80
    for pair in xx-en en-xx; do
        mkdir -p "$3/$pair"
        for f in model lex vocab; do printf 1234567890 > "$3/$pair/$f.bin"; done
        printf 'catalog 1\nmodel 2.0\nmodel.bin model 10\nlex.bin lex 10\nvocab.bin vocab 10\n' > "$3/$pair/version"
    done
    echo done
    ;;
zz)
    echo progress 1 80
    exec sleep 30
    ;;
*)
    echo error unavailable f
    exit 1
    ;;
esac
)";

QVariantMap entry(const TranslatePacks &packs, const char *code)
{
    for (const QVariant &v : packs.languages())
        if (v.toMap().value(QStringLiteral("code")).toString() == QLatin1String(code))
            return v.toMap();
    return {};
}

QString flags(const TranslatePacks &packs, const char *code)
{
    const QVariantMap e = entry(packs, code);
    QStringList out;
    for (const char *key : {"installed", "update", "broken"})
        if (e.value(QLatin1String(key)).toBool())
            out << QLatin1String(key);
    return out.join(QLatin1Char(' '));
}

QString state(const TranslatePacks &packs, const char *code)
{
    return packs.jobs().value(QLatin1String(code)).toMap().value(QStringLiteral("state")).toString();
}

// The run is over and failed: a running one reports its progress too.
bool failed(const TranslatePacks &packs, const char *code)
{
    return state(packs, code) == QStringLiteral("failed")
           && !packs.jobs().value(QLatin1String(code)).toMap().contains(QStringLiteral("received"));
}

bool toldKeyboard()
{
    DConfClient *client = dconf_client_new();
    GVariant *v = dconf_client_read(client, "/apps/parrotfish-keyboard/translate-changed");
    if (v)
        g_variant_unref(v);
    g_object_unref(client);
    // Without a session bus the write fails, and says so.
    return v || !warnings.filter(QStringLiteral("translate-changed")).isEmpty();
}

} // namespace

int main(int argc, char **argv)
{
    QTemporaryDir tmp;
    const QString home = tmp.path() + QStringLiteral("/home");
    const QString data = tmp.path() + QStringLiteral("/data");
    const QString script = tmp.path() + QStringLiteral("/download.sh");
    QDir().mkpath(home);
    QDir().mkpath(data);
    qputenv("HOME", home.toLocal8Bit());
    qputenv("XDG_CONFIG_HOME", (home + QStringLiteral("/.config")).toLocal8Bit());
    qunsetenv("XDG_DATA_HOME");
    qputenv("PARROTFISH_DATA_DIR", data.toLocal8Bit());
    qputenv("PARROTFISH_DOWNLOAD", script.toLocal8Bit());
    qputenv("PARROTFISH_TRANSLATE_HELPER", script.toLocal8Bit());
    QCoreApplication app(argc, argv);
    qInstallMessageHandler(messages);

    write(script, Downloader);
    QFile::setPermissions(script, QFile::ReadOwner | QFile::WriteOwner | QFile::ExeOwner);
    write(data + QStringLiteral("/translate.json"),
          "{\"catalog\": 1, \"languages\": [" + language("xx", "Zed") + "," + language("yy", "Ypsilon") + ","
                  + language("zz", "Aaa") + "]}");

    {
        qputenv("PARROTFISH_TRANSLATE_HELPER", "/nonexistent");
        check(!TranslatePacks().available(), "no helper: not available");
        qputenv("PARROTFISH_TRANSLATE_HELPER", script.toLocal8Bit());
    }

    TranslatePacks packs;
    check(packs.available(), "available");
    check(packs.languages().size() == 3, "every language of the catalog");
    check(packs.languages().value(0).toMap().value(QStringLiteral("code")).toString() == QStringLiteral("zz"),
          "sorted by the language's own name");
    const QVariantMap xx = entry(packs, "xx");
    check(xx.value(QStringLiteral("name")).toString() == QStringLiteral("Name xx")
                  && xx.value(QStringLiteral("native")).toString() == QStringLiteral("Zed")
                  && xx.value(QStringLiteral("downloadSize")).toLongLong() == 80
                  && xx.value(QStringLiteral("diskSize")).toLongLong() == 200
                  && xx.value(QStringLiteral("bytes")).toLongLong() == 0,
          "what the catalog says");
    check(flags(packs, "xx").isEmpty() && packs.installedCount() == 0 && packs.installedBytes() == 0,
          "nothing installed");

    QStringList states;
    QObject::connect(&packs, &TranslatePacks::changed, [&] {
        const QString s = state(packs, "xx");
        if (states.isEmpty() || states.last() != s)
            states << s;
    });
    packs.download(QStringLiteral("xx"));
    packs.download(QStringLiteral("xx"));
    packs.download(QStringLiteral("yy"));
    check(state(packs, "xx") == QStringLiteral("downloading") && state(packs, "yy") == QStringLiteral("queued"),
          "one at a time");
    check(waitFor([&] { return failed(packs, "yy"); }), "both runs end");
    check(states.contains(QStringLiteral("downloading")) && !packs.jobs().contains(QStringLiteral("xx")),
          "downloading, then gone", states.join(QLatin1Char(',')));
    check(flags(packs, "xx") == QStringLiteral("installed"), "installed", flags(packs, "xx"));
    check(packs.installedCount() == 1 && packs.installedBytes() > 60
                  && packs.installedBytes() == entry(packs, "xx").value(QStringLiteral("bytes")).toLongLong(),
          "count and size");
    check(toldKeyboard(), "the keyboard is told");
    check(packs.jobs().value(QStringLiteral("yy")).toMap()
                  == QVariantMap({{QStringLiteral("state"), QStringLiteral("failed")},
                                  {QStringLiteral("error"), QStringLiteral("unavailable f")}}),
          "the downloader's error");
    QFile log(script + QStringLiteral(".log"));
    log.open(QIODevice::ReadOnly);
    const QString arguments = QString::fromLocal8Bit(log.readAll());
    const QString packsDir = home + QStringLiteral("/.local/share/parrotfish-keyboard/translate");
    check(arguments == QStringLiteral("translate xx %1\ntranslate yy %1\n").arg(packsDir), "arguments", arguments);

    // Cancel stops the running one and starts the next.
    packs.download(QStringLiteral("zz"));
    packs.download(QStringLiteral("yy"));
    packs.cancel(QStringLiteral("zz"));
    check(!packs.jobs().contains(QStringLiteral("zz")), "cancelled");
    check(waitFor([&] { return failed(packs, "yy"); }), "the next one runs");
    packs.cancel(QStringLiteral("yy"));
    check(packs.jobs().isEmpty(), "a failed one is forgotten");

    // Another model in the catalog, a file cut short.
    write(packsDir + QStringLiteral("/xx-en/version"),
          "catalog 1\nmodel 1.0\nmodel.bin model 10\nlex.bin lex 10\nvocab.bin vocab 10\n");
    packs.refresh();
    check(flags(packs, "xx") == QStringLiteral("installed update"), "update", flags(packs, "xx"));
    write(packsDir + QStringLiteral("/xx-en/lex.bin"), "123");
    packs.refresh();
    check(flags(packs, "xx") == QStringLiteral("broken") && packs.installedCount() == 0, "broken", flags(packs, "xx"));

    warnings.clear();
    packs.remove(QStringLiteral("xx"));
    check(flags(packs, "xx").isEmpty() && !QDir(packsDir + QStringLiteral("/xx-en")).exists()
                  && packs.installedBytes() == 0,
          "removed");
    check(toldKeyboard(), "the keyboard is told of the removal");

    std::printf("%s\n", failures ? "translatepacks: failed" : "translatepacks: ok");
    return failures ? 1 : 0;
}
