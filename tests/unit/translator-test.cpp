// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// Translator with the translation helper's stand-in ("B:TEXT" direct,
// "B:en:TEXT" through English): direct and pivot routes, only the newest
// text after the one on its way, dropped text, a long translation, a helper
// that dies, hangs or can't run, damaged and missing packs, a rescan (it
// drops a pack's error), the idle exit, the languages' names from the
// catalog.
//   translator-test STANDIN DATA_DIR

#include "helperprocess.h"
#include "translator.h"

#include <QCoreApplication>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QTemporaryDir>

#include <cstdio>
#include <functional>

namespace {

int failures = 0;

void check(bool ok, const char *what, const QString &got = QString())
{
    if (!ok) {
        ++failures;
        std::printf("FAIL %s%s%s\n", what, got.isEmpty() ? "" : ": ", qPrintable(got));
    }
}

bool waitFor(const std::function<bool()> &condition, int ms = 8000)
{
    QElapsedTimer t;
    t.start();
    while (!condition() && t.elapsed() < ms)
        QCoreApplication::processEvents(QEventLoop::AllEvents, 20);
    return condition();
}

void settle(int ms)
{
    waitFor([] { return false; }, ms);
}

void write(const QString &path, const QByteArray &content)
{
    QFile file(path);
    file.open(QIODevice::WriteOnly);
    file.write(content);
}

QString packs;

// Both directions of a language, as tests/translate/fakepack.py makes them.
void makePack(const QString &code, bool damaged = false, bool bad = false)
{
    const QStringList pairs = {code + QStringLiteral("-en"), QStringLiteral("en-") + code};
    for (const QString &pair : pairs) {
        const QString dir = packs + QLatin1Char('/') + pair;
        QDir().mkpath(dir);
        QByteArray marker = "catalog 1\nmodel 3.0\n";
        const char *files[][2] = {{"model.bin", "model"}, {"lex.bin", "lex"}, {"vocab.spm", "vocab"}};
        for (const auto &f : files) {
            QByteArray content(64, 'x');
            if (bad && QByteArray(f[1]) == "model")
                content.replace(0, 3, "bad");
            write(dir + QLatin1Char('/') + QString::fromLatin1(f[0]), content);
            marker += QByteArray(f[0]) + ' ' + f[1] + (damaged ? " 65\n" : " 64\n");
        }
        write(dir + QStringLiteral("/version"), marker);
    }
}

void removePack(const QString &code)
{
    QDir(packs + QLatin1Char('/') + code + QStringLiteral("-en")).removeRecursively();
    QDir(packs + QStringLiteral("/en-") + code).removeRecursively();
}

struct Recorded
{
    QStringList results;
    QStringList states;
    int exits = 0;

    explicit Recorded(Translator *t)
    {
        QObject::connect(t, &Translator::resultChanged, [this, t] { results << t->result(); });
        QObject::connect(t, &Translator::stateChanged, [this, t] { states << t->state(); });
        if (HelperProcess *helper = t->findChild<HelperProcess *>())
            QObject::connect(helper, &HelperProcess::exited, [this] { ++exits; });
    }
};

// Translates and waits for that text's result.
bool translated(Translator &t, const QString &text, const QString &result, int ms = 8000)
{
    t.translate(text);
    return waitFor([&] { return t.source() == text && t.result() == result && t.state().isEmpty(); }, ms);
}

QString status(const Translator &t)
{
    return t.state() + QLatin1Char('/') + t.error() + QLatin1Char('/') + t.errorLanguage() + QLatin1Char('/')
           + t.source() + QLatin1Char('/') + t.result();
}

bool failedWith(Translator &t, const char *error, int ms = 8000)
{
    return waitFor([&] { return t.state() == QStringLiteral("failed") && t.error() == QLatin1String(error); }, ms);
}

QString script(const QString &path, const QString &content)
{
    write(path, content.toUtf8());
    QFile::setPermissions(path, QFileDevice::ReadOwner | QFileDevice::WriteOwner | QFileDevice::ExeOwner);
    return path;
}

} // namespace

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    QTemporaryDir home;
    qputenv("HOME", home.path().toUtf8());
    qputenv("XDG_DATA_HOME", home.path().toUtf8());
    qputenv("XDG_CACHE_HOME", home.path().toUtf8());
    qputenv("PARROTFISH_TRANSLATE_HELPER", argv[1]);
    qputenv("PARROTFISH_TRANSLATE_IDLE", "2");
    qputenv("PARROTFISH_DATA_DIR", argv[2]);
    packs = home.path() + QStringLiteral("/parrotfish-keyboard/translate");

    {
        // Available once a pack is there.
        Translator t;
        check(!t.available() && t.languages().isEmpty(), "no pack", t.languages().join(QLatin1Char(',')));
        makePack(QStringLiteral("de"));
        t.refresh();
        check(t.available() && t.languages() == QStringList({QStringLiteral("de"), QStringLiteral("en")}),
              "a pack", t.languages().join(QLatin1Char(',')));
    }
    {
        // A language's own name, from the catalog; else its code.
        Translator t;
        check(t.nativeName(QStringLiteral("de")) == QStringLiteral("Deutsch"), "name of de",
              t.nativeName(QStringLiteral("de")));
        check(t.nativeName(QStringLiteral("nl")) == QStringLiteral("Nederlands"), "name of nl",
              t.nativeName(QStringLiteral("nl")));
        check(t.nativeName(QStringLiteral("en")) == QStringLiteral("English"), "name of en",
              t.nativeName(QStringLiteral("en")));
        check(t.nativeName(QStringLiteral("xx")) == QStringLiteral("xx"), "no name: the code",
              t.nativeName(QStringLiteral("xx")));
        check(t.englishName(QStringLiteral("de")) == QStringLiteral("German"), "English name of de",
              t.englishName(QStringLiteral("de")));
        check(t.englishName(QStringLiteral("en")) == QStringLiteral("English"), "English name of en",
              t.englishName(QStringLiteral("en")));
        check(t.englishName(QStringLiteral("xx")) == QStringLiteral("xx"), "no English name: the code",
              t.englishName(QStringLiteral("xx")));
    }
    {
        // Direct, and through English; loading seen; swap.
        Translator t;
        Recorded r(&t);
        t.setFrom(QStringLiteral("de"));
        t.setTo(QStringLiteral("en"));
        t.prepare();
        check(waitFor([&] { return r.states.contains(QStringLiteral("loading")) && t.state().isEmpty(); }),
              "prepare loads", r.states.join(QLatin1Char(',')));
        check(translated(t, QStringLiteral("Hallo"), QStringLiteral("en:Hallo")), "direct", status(t));
        makePack(QStringLiteral("es"));
        t.refresh();
        t.setFrom(QStringLiteral("es"));
        t.setTo(QStringLiteral("de"));
        check(t.source().isEmpty() && t.result().isEmpty(), "a new pair drops the result", status(t));
        check(translated(t, QStringLiteral("Hola"), QStringLiteral("de:en:Hola")), "pivot", status(t));
        t.swap();
        check(t.from() == QStringLiteral("de") && t.to() == QStringLiteral("es"), "swapped",
              t.from() + QLatin1Char(' ') + t.to());
        check(t.source().isEmpty() && t.result().isEmpty(), "swap drops the result", status(t));
        check(translated(t, QStringLiteral("a\tb\nc"), QStringLiteral("es:en:a\tb\nc")), "tabs and lines",
              status(t));
    }
    {
        // Only the newest text after the one on its way. The requests are
        // recorded on the way to the helper.
        const QString log = home.path() + QStringLiteral("/requests");
        qputenv("PARROTFISH_TRANSLATE_HELPER",
                script(home.path() + QStringLiteral("/tee.sh"),
                       QStringLiteral("#!/bin/sh\ntee -a '%1' | '%2' \"$@\"\n").arg(log, QString::fromLocal8Bit(argv[1])))
                    .toUtf8());
        Translator t;
        Recorded r(&t);
        t.setFrom(QStringLiteral("de"));
        t.setTo(QStringLiteral("en"));
        check(translated(t, QStringLiteral("warm"), QStringLiteral("en:warm")), "warm", status(t));
        r.results.clear();
        t.translate(QStringLiteral("!slowa"));
        t.translate(QStringLiteral("ab"));
        t.translate(QStringLiteral("abc"));
        check(t.state() == QStringLiteral("working"), "working", t.state());
        check(waitFor([&] { return t.result() == QStringLiteral("en:abc"); }), "latest", status(t));
        check(r.results == QStringList({QStringLiteral("en:!slowa"), QStringLiteral("en:abc")}), "no stale text",
              r.results.join(QLatin1Char(',')));
        QFile requests(log);
        requests.open(QIODevice::ReadOnly);
        check(requests.readAll().count("\ttranslate\t") == 3, "two requests after the warm one");

        // The same text again: nothing asked.
        t.translate(QStringLiteral("abc"));
        check(t.state().isEmpty(), "same text", t.state());

        // Emptied while a text is on its way: its reply is not shown.
        t.translate(QStringLiteral("!slowb"));
        t.translate(QString());
        check(t.source().isEmpty() && t.result().isEmpty() && t.state().isEmpty(), "emptied", status(t));
        settle(800);
        check(t.source().isEmpty() && t.result().isEmpty() && t.state().isEmpty(), "stays empty", status(t));
        // The same for clear(), and a text given right after it.
        t.translate(QStringLiteral("!slowc"));
        t.clear();
        check(t.state().isEmpty() && t.result().isEmpty(), "cleared", status(t));
        r.results.clear();
        check(translated(t, QStringLiteral("d"), QStringLiteral("en:d")), "after clear", status(t));
        check(r.results == QStringList(QStringLiteral("en:d")), "nothing of the cleared text",
              r.results.join(QLatin1Char(',')));
    }
    qputenv("PARROTFISH_TRANSLATE_HELPER", argv[1]);
    {
        // A helper that dies keeps the last result; the next text works.
        Translator t;
        t.setFrom(QStringLiteral("de"));
        t.setTo(QStringLiteral("en"));
        check(translated(t, QStringLiteral("Hallo"), QStringLiteral("en:Hallo")), "before the crash", status(t));
        t.translate(QStringLiteral("!crash"));
        check(failedWith(t, "stopped"), "crash", status(t));
        check(t.source() == QStringLiteral("Hallo") && t.result() == QStringLiteral("en:Hallo"), "kept", status(t));
        check(translated(t, QStringLiteral("Welt"), QStringLiteral("en:Welt")), "after the crash", status(t));
        check(t.error().isEmpty(), "no error", t.error());
    }
    {
        // A translation that takes longer than 2 s (a cold model, a long, a
        // pivot or a CJK text on the phone) is waited for, busy meanwhile.
        Translator t;
        t.setFrom(QStringLiteral("de"));
        t.setTo(QStringLiteral("en"));
        check(translated(t, QStringLiteral("Hallo"), QStringLiteral("en:Hallo")), "before the long one", status(t));
        t.translate(QStringLiteral("!long"));
        settle(2600);
        check(t.state() == QStringLiteral("working"), "busy during a long translation", status(t));
        check(waitFor([&] { return t.result() == QStringLiteral("en:!long"); }, 4000), "a long translation",
              status(t));
        check(t.state().isEmpty(), "no failure after a long translation", status(t));
    }
    // The reply limit, short for the hang (15 s on the phone).
    qputenv("PARROTFISH_TRANSLATE_TIMEOUT", "2000");
    {
        // A helper that hangs is ended after the limit.
        Translator t;
        t.setFrom(QStringLiteral("de"));
        t.setTo(QStringLiteral("en"));
        check(translated(t, QStringLiteral("Hallo"), QStringLiteral("en:Hallo")), "before the hang", status(t));
        t.translate(QStringLiteral("!hang"));
        check(failedWith(t, "stopped", 3000), "hang", status(t));
        check(t.result() == QStringLiteral("en:Hallo"), "kept after the hang", status(t));
    }
    qunsetenv("PARROTFISH_TRANSLATE_TIMEOUT");
    {
        // Damaged, refused and missing packs.
        makePack(QStringLiteral("it"), true);
        makePack(QStringLiteral("nl"), false, true);
        Translator t;
        check(!t.languages().contains(QStringLiteral("it")), "damaged: not offered",
              t.languages().join(QLatin1Char(',')));
        t.setTo(QStringLiteral("en"));
        t.setFrom(QStringLiteral("it"));
        t.translate(QStringLiteral("x"));
        check(failedWith(t, "damaged") && t.errorLanguage() == QStringLiteral("it"), "damaged", status(t));
        // Repaired by a pack update: a rescan drops the stale error.
        makePack(QStringLiteral("it"));
        t.refresh();
        check(t.state().isEmpty() && t.error().isEmpty(), "a rescan drops a damaged pack's error", status(t));
        t.translate(QStringLiteral("x"));
        check(waitFor([&] { return t.result() == QStringLiteral("en:x"); }), "repaired", status(t));
        t.setFrom(QStringLiteral("nl"));
        check(t.state().isEmpty() && t.error().isEmpty(), "a new pair drops the error", status(t));
        t.translate(QStringLiteral("x"));
        check(failedWith(t, "damaged") && t.errorLanguage() == QStringLiteral("nl"), "bad model", status(t));
        t.setFrom(QStringLiteral("fr"));
        t.translate(QStringLiteral("x"));
        check(failedWith(t, "unsupported") && t.errorLanguage().isEmpty(), "unsupported", status(t));
        t.refresh();
        check(t.state().isEmpty() && t.error().isEmpty(), "a rescan drops an unsupported pair's error", status(t));
    }
    {
        // A rescan stops the helper, and a removed pack is gone.
        Translator t;
        Recorded r(&t);
        t.setFrom(QStringLiteral("de"));
        t.setTo(QStringLiteral("en"));
        check(translated(t, QStringLiteral("Hallo"), QStringLiteral("en:Hallo")), "before the rescan", status(t));
        // A text on its way at a rescan is translated by the next helper.
        t.translate(QStringLiteral("!slowr"));
        t.refresh();
        check(waitFor([&] { return t.result() == QStringLiteral("en:!slowr"); }), "sent again", status(t));
        const int exits = r.exits;
        check(exits == 1, "the rescan stopped it", QString::number(exits));
        removePack(QStringLiteral("de"));
        t.refresh();
        check(waitFor([&] { return r.exits == exits + 1; }, 1500), "stopped again", QString::number(r.exits));
        check(!t.languages().contains(QStringLiteral("de")), "de gone", t.languages().join(QLatin1Char(',')));
        t.translate(QStringLiteral("!slowr"));
        check(failedWith(t, "unsupported"), "the same text is asked again", status(t));
        makePack(QStringLiteral("de"));
    }
    {
        // Unused, the helper quits; the next text starts it again.
        Translator t;
        Recorded r(&t);
        t.setFrom(QStringLiteral("de"));
        t.setTo(QStringLiteral("en"));
        check(translated(t, QStringLiteral("Hallo"), QStringLiteral("en:Hallo")), "idle: before", status(t));
        check(waitFor([&] { return r.exits == 1; }, 6000), "quits when idle");
        check(t.state().isEmpty() && t.result() == QStringLiteral("en:Hallo"), "idle is no failure", status(t));
        check(translated(t, QStringLiteral("Welt"), QStringLiteral("en:Welt")), "idle: after", status(t));
    }
    {
        // A helper that can't run here.
        qputenv("PARROTFISH_TRANSLATE_HELPER",
                script(home.path() + QStringLiteral("/norun.sh"), QStringLiteral("#!/bin/sh\nexit 2\n")).toUtf8());
        Translator t;
        t.setFrom(QStringLiteral("de"));
        t.setTo(QStringLiteral("en"));
        t.translate(QStringLiteral("x"));
        check(failedWith(t, "cannot run"), "cannot run", status(t));
        t.translate(QStringLiteral("xy"));
        check(t.state() == QStringLiteral("failed") && t.error() == QStringLiteral("cannot run"),
              "still cannot run", status(t));
    }

    if (failures)
        return 1;
    std::printf("translator: all checks passed\n");
    return 0;
}
