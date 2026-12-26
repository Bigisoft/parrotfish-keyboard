// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// parrotfish-download: the program that downloads, started by the settings.
// The only other one that uses the network is the daily update check
// (update/sfupdate-check).
//   parrotfish-download voice MODEL_DIR
//     The speech model, from the sherpa-onnx project's Hugging Face
//     repository at a pinned revision. MODEL_DIR/revision is written last:
//     the model is complete when it exists.
//   parrotfish-download language CODE
//     A dictionary, as the installed languages.json lists it: CODE.pfd.gz
//     and the unpacked dictionary are each checked by SHA-256, then
//     CODE.pfd replaces the old one and its record CODE.pfd.sha256 is
//     written last (Languages, in the plugin, reads both).
//   parrotfish-download chinese DATA_DIR
//     The pinyin data, as the installed chinese.json lists it: each
//     FILE.gz and FILE are checked by SHA-256, then the files replace the
//     old ones and DATA_DIR/version is written last: the data is complete
//     when it exists.
//   parrotfish-download translate CODE PACKS_DIR
//     Both directions of a translation language, as the installed
//     translate.json lists them, into PACKS_DIR/CODE-en and PACKS_DIR/en-CODE:
//     each FILE.gz and FILE are checked by SHA-256, then the files replace
//     the old ones and each direction's marker "version" is written last
//     (translate/helper/packs.h). Needs nothing else of Parrotfish.
// A stopped download continues where it stopped (FILE.part). Writes one
// line each to stdout:
//   progress <bytes> <total> | verifying | done | error space <bytes needed>
//   | error network <text> | error checksum <file> | error write <file>
//   | error unavailable [<file>]   (not listed, or, translate only, gone
//                                   from the server)

#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStorageInfo>
#include <QTimer>
#include <QUrl>

#include <cstdio>
#include <functional>
#include <zlib.h>

namespace {

void say(const QString &line)
{
    std::fputs(line.toUtf8().constData(), stdout);
    std::fputc('\n', stdout);
    std::fflush(stdout);
}

struct Item {
    QString name;
    QUrl url;
    qint64 size;
    QByteArray sha256;   // hex
};

// Fetches `items` into `dir`, checks them, then runs `finish` (its error
// line, or "" when done).
class Download : public QObject
{
public:
    Download(const QString &dir, const QList<Item> &items, qint64 extraSpace, std::function<QString()> finish)
        : m_dir(dir)
        , m_items(items)
        , m_extraSpace(extraSpace)
        , m_finish(finish)
    {
    }

    // A file the server no longer has (404, 410) is reported as unavailable.
    void goneIsUnavailable() { m_goneIsUnavailable = true; }

    void start()
    {
        if (!QDir().mkpath(m_dir)) {
            fail(QStringLiteral("error write ") + m_dir);
            return;
        }
        qint64 needed = m_extraSpace;
        for (const Item &f : m_items)
            needed += f.size - have(f);
        const QStorageInfo storage(m_dir);
        if (storage.isValid() && storage.bytesAvailable() < needed) {
            fail(QStringLiteral("error space %1").arg(needed));
            return;
        }
        next();
    }

private:
    // The bytes of `f` already here, complete or in FILE.part.
    qint64 have(const Item &f) const
    {
        const QFileInfo done(path(f));
        if (done.exists() && done.size() == f.size)
            return f.size;
        const QFileInfo part(path(f) + QStringLiteral(".part"));
        return part.exists() && part.size() <= f.size ? part.size() : 0;
    }

    QString path(const Item &f) const { return m_dir + QLatin1Char('/') + f.name; }

    qint64 doneBytes() const
    {
        qint64 sum = 0;
        for (const Item &f : m_items)
            sum += have(f);
        return sum;
    }

    qint64 total() const
    {
        qint64 sum = 0;
        for (const Item &f : m_items)
            sum += f.size;
        return sum;
    }

    void next()
    {
        for (; m_index < m_items.size(); ++m_index) {
            const Item &f = m_items.at(m_index);
            if (!QFileInfo::exists(path(f)) || QFileInfo(path(f)).size() != f.size) {
                fetch(f);
                return;
            }
        }
        verify();
    }

    void fetch(const Item &f)
    {
        m_file.reset(new QFile(path(f) + QStringLiteral(".part")));
        if (!m_file->open(QIODevice::ReadWrite)) {
            fail(QStringLiteral("error write ") + m_file->fileName());
            return;
        }
        if (m_file->size() > f.size)
            m_file->resize(0);
        m_file->seek(m_file->size());
        QNetworkRequest request(f.url);
        request.setAttribute(QNetworkRequest::FollowRedirectsAttribute, true);
        request.setRawHeader("User-Agent", "parrotfish-download");
        if (m_file->size() > 0)
            request.setRawHeader("Range", "bytes=" + QByteArray::number(m_file->size()) + '-');
        m_reply = m_network.get(request);
        connect(m_reply, &QNetworkReply::readyRead, this, [this] { write(); });
        connect(m_reply, &QNetworkReply::finished, this, [this] { finished(); });
    }

    void write()
    {
        if (!m_started) {
            m_started = true;
            // Without a partial answer (206) the file starts over.
            const int status = m_reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
            if (status != 206 && m_file->size() > 0) {
                m_file->resize(0);
                m_file->seek(0);
            }
        }
        if (m_file->write(m_reply->readAll()) < 0) {
            m_reply->abort();
            fail(QStringLiteral("error write ") + m_file->fileName());
            return;
        }
        if (!m_progress.isValid() || m_progress.elapsed() > 250) {
            m_progress.start();
            say(QStringLiteral("progress %1 %2").arg(doneBytes()).arg(total()));
        }
    }

    void finished()
    {
        if (!m_failed && m_reply->error() == QNetworkReply::NoError)
            write();
        QNetworkReply *reply = m_reply;
        m_reply = nullptr;
        reply->deleteLater();
        m_started = false;
        if (m_failed)
            return;
        const Item &f = m_items.at(m_index);
        if (reply->error() != QNetworkReply::NoError) {
            const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
            if (m_goneIsUnavailable && (status == 404 || status == 410)) {
                m_file->remove();   // of no use any more
                fail(QStringLiteral("error unavailable ") + f.name);
            } else {
                fail(QStringLiteral("error network ") + reply->errorString());
            }
            return;
        }
        m_file->flush();
        if (m_file->size() != f.size) {
            m_file->close();
            fail(QStringLiteral("error network incomplete ") + f.name);
            return;
        }
        m_file->close();
        QFile::remove(path(f));
        if (!m_file->rename(path(f))) {
            fail(QStringLiteral("error write ") + path(f));
            return;
        }
        say(QStringLiteral("progress %1 %2").arg(doneBytes()).arg(total()));
        ++m_index;
        next();
    }

    void verify()
    {
        say(QStringLiteral("verifying"));
        for (const Item &f : m_items) {
            QFile file(path(f));
            QCryptographicHash hash(QCryptographicHash::Sha256);
            if (!file.open(QIODevice::ReadOnly) || !hash.addData(&file) || hash.result().toHex() != f.sha256) {
                file.close();
                QFile::remove(path(f));   // fetched again next time
                fail(QStringLiteral("error checksum ") + f.name);
                return;
            }
        }
        const QString error = m_finish();
        if (!error.isEmpty()) {
            fail(error);
            return;
        }
        say(QStringLiteral("done"));
        QCoreApplication::exit(0);
    }

    void fail(const QString &line)
    {
        m_failed = true;
        say(line);
        QCoreApplication::exit(1);
    }

    QString m_dir;
    QList<Item> m_items;
    qint64 m_extraSpace;
    std::function<QString()> m_finish;
    QNetworkAccessManager m_network;
    QScopedPointer<QFile> m_file;
    QNetworkReply *m_reply = nullptr;
    QElapsedTimer m_progress;
    int m_index = 0;
    bool m_started = false;
    bool m_failed = false;
    bool m_goneIsUnavailable = false;
};

// The speech model.

const char *const Repository = "https://huggingface.co/csukuangfj/sherpa-onnx-nemo-parakeet-tdt-0.6b-ultra-int8";
const char *const Revision = "402e1190ce85b9793118ee223db21fb0d12f52db";

struct ModelFile {
    const char *name;
    qint64 size;
    const char *sha256;
};

const ModelFile ModelFiles[] = {
    {"tokens.txt", 93939, "d58544679ea4bc6ac563d1f545eb7d474bd6cfa467f0a6e2c1dc1c7d37e3c35d"},
    {"joiner.int8.onnx", 6355277, "8a71aaccfdba3d451775507a889afd2257d2e754463fd81095a8c8f290f924c2"},
    {"decoder.int8.onnx", 11845274, "1fab98fe6c12aded87d2da66272cc9e148d0a0044ce3850a12fe56302ec4a922"},
    {"encoder.int8.onnx", 652282345, "b43072e1b721f18a3df03fcfeb763ff7c4debdf29843598a3aba2f703e2780a3"},
};

Download *voice(const QString &dir)
{
    QFile::remove(dir + QStringLiteral("/revision"));
    QList<Item> items;
    for (const ModelFile &f : ModelFiles)
        items << Item{QLatin1String(f.name),
                      QUrl(QStringLiteral("%1/resolve/%2/%3")
                               .arg(QLatin1String(Repository), QLatin1String(Revision), QLatin1String(f.name))),
                      f.size, QByteArray(f.sha256)};
    return new Download(dir, items, 50 * 1024 * 1024, [dir] {
        QFile revision(dir + QStringLiteral("/revision"));
        if (!revision.open(QIODevice::WriteOnly) || revision.write(QByteArray(Revision) + '\n') < 0)
            return QStringLiteral("error write ") + revision.fileName();
        return QString();
    });
}

// A dictionary.

QString dataDir()
{
    return qEnvironmentVariableIsSet("PARROTFISH_DATA_DIR") ? QString::fromLocal8Bit(qgetenv("PARROTFISH_DATA_DIR"))
                                                             : QStringLiteral(PARROTFISH_DATA_DIR);
}

// Unpacks the gzip file `from` into `to`; the SHA-256 of what was written
// (hex), or "" if it failed.
QByteArray gunzip(const QString &from, const QString &to)
{
    QFile in(from), out(to);
    if (!in.open(QIODevice::ReadOnly) || !out.open(QIODevice::WriteOnly | QIODevice::Truncate))
        return QByteArray();
    z_stream z = {};
    if (inflateInit2(&z, 16 + MAX_WBITS) != Z_OK)   // 16: the gzip wrapper
        return QByteArray();
    QCryptographicHash hash(QCryptographicHash::Sha256);
    QByteArray buffer(1 << 16, Qt::Uninitialized);
    int status = Z_OK;
    while (status != Z_STREAM_END) {
        QByteArray chunk = in.read(1 << 16);
        if (chunk.isEmpty())
            break;
        z.next_in = reinterpret_cast<Bytef *>(chunk.data());
        z.avail_in = static_cast<uInt>(chunk.size());
        while (z.avail_in > 0 && status != Z_STREAM_END) {
            z.next_out = reinterpret_cast<Bytef *>(buffer.data());
            z.avail_out = static_cast<uInt>(buffer.size());
            status = inflate(&z, Z_NO_FLUSH);
            if (status != Z_OK && status != Z_STREAM_END) {
                inflateEnd(&z);
                return QByteArray();
            }
            const int n = buffer.size() - static_cast<int>(z.avail_out);
            hash.addData(buffer.constData(), n);
            if (out.write(buffer.constData(), n) != n) {
                inflateEnd(&z);
                return QByteArray();
            }
        }
    }
    inflateEnd(&z);
    return status == Z_STREAM_END && out.flush() ? hash.result().toHex() : QByteArray();
}

// Unpacks gz into part and removes gz. An error line ("" when part holds
// the expected content); part is removed on an error.
QString unpackChecked(const QString &gz, const QString &part, const QByteArray &sha256, const QString &name)
{
    const QByteArray got = gunzip(gz, part);
    QFile::remove(gz);
    if (got == sha256)
        return QString();
    QFile::remove(part);
    return got.isEmpty() ? QStringLiteral("error write ") + part : QStringLiteral("error checksum ") + name;
}

Download *language(const QString &code)
{
    QFile catalog(dataDir() + QStringLiteral("/languages.json"));
    if (!catalog.open(QIODevice::ReadOnly))
        return nullptr;
    const QJsonObject d = QJsonDocument::fromJson(catalog.readAll())
                                  .object().value(code).toObject().value(QStringLiteral("download")).toObject();
    const QUrl url(d.value(QStringLiteral("url")).toString());
    const qint64 size = static_cast<qint64>(d.value(QStringLiteral("size")).toDouble());
    const qint64 pfdSize = static_cast<qint64>(d.value(QStringLiteral("pfdSize")).toDouble());
    const QByteArray sha256 = d.value(QStringLiteral("sha256")).toString().toLatin1();
    const QByteArray pfdSha256 = d.value(QStringLiteral("pfdSha256")).toString().toLatin1();
    if (!url.isValid() || size <= 0 || sha256.size() != 64 || pfdSha256.size() != 64)
        return nullptr;
    // As Languages::downloadDir() in the plugin.
    const QString dir = QDir::homePath() + QStringLiteral("/.local/share/parrotfish-keyboard/dictionaries");
    const QString gz = dir + QLatin1Char('/') + code + QStringLiteral(".pfd.gz");
    const QString pfd = dir + QLatin1Char('/') + code + QStringLiteral(".pfd");
    return new Download(dir, {Item{code + QStringLiteral(".pfd.gz"), url, size, sha256}}, pfdSize + 5 * 1024 * 1024,
                        [gz, pfd, pfdSha256] {
        // The old dictionary stays in use until the new one is checked.
        const QString part = pfd + QStringLiteral(".part");
        const QString error = unpackChecked(gz, part, pfdSha256, QFileInfo(pfd).fileName());
        if (!error.isEmpty())
            return error;
        // No record while the file is replaced: never a record of another file.
        QFile::remove(pfd + QStringLiteral(".sha256"));
        QFile::remove(pfd);
        QFile record(pfd + QStringLiteral(".sha256"));
        if (!QFile::rename(part, pfd) || !record.open(QIODevice::WriteOnly) || record.write(pfdSha256 + '\n') < 0)
            return QStringLiteral("error write ") + pfd;
        return QString();
    });
}

// The Chinese pinyin data.

Download *chinese(const QString &dir)
{
    QFile catalog(dataDir() + QStringLiteral("/chinese.json"));
    if (!catalog.open(QIODevice::ReadOnly))
        return nullptr;
    const QJsonObject pins = QJsonDocument::fromJson(catalog.readAll()).object();
    const QString tag = pins.value(QStringLiteral("tag")).toString();
    if (tag.isEmpty())
        return nullptr;
    const QString base = pins.value(QStringLiteral("base")).toString() + QLatin1Char('/') + tag + QLatin1Char('/');
    QList<Item> items;
    QList<QPair<QString, QByteArray>> unpacked;   // name, SHA-256
    qint64 unpackedSize = 0;
    for (const QJsonValue &v : pins.value(QStringLiteral("files")).toArray()) {
        const QJsonObject f = v.toObject();
        const QString name = f.value(QStringLiteral("name")).toString();
        const QByteArray sha256 = f.value(QStringLiteral("sha256")).toString().toLatin1();
        const QByteArray gzSha256 = f.value(QStringLiteral("gzSha256")).toString().toLatin1();
        const qint64 gzSize = static_cast<qint64>(f.value(QStringLiteral("gzSize")).toDouble());
        if (name.isEmpty() || name.contains(QLatin1Char('/')) || gzSize <= 0
                || sha256.size() != 64 || gzSha256.size() != 64)
            return nullptr;
        items << Item{name + QStringLiteral(".gz"), QUrl(base + name + QStringLiteral(".gz")), gzSize, gzSha256};
        unpacked << qMakePair(name, sha256);
        unpackedSize += static_cast<qint64>(f.value(QStringLiteral("size")).toDouble());
    }
    if (items.isEmpty())
        return nullptr;
    return new Download(dir, items, unpackedSize + 5 * 1024 * 1024, [dir, unpacked, tag] {
        // All unpacked and checked before any replaces the old data.
        for (const auto &f : unpacked) {
            const QString path = dir + QLatin1Char('/') + f.first;
            const QString error = unpackChecked(path + QStringLiteral(".gz"), path + QStringLiteral(".part"), f.second,
                                                f.first);
            if (!error.isEmpty()) {
                for (const auto &other : unpacked)
                    QFile::remove(dir + QLatin1Char('/') + other.first + QStringLiteral(".part"));
                return error;
            }
        }
        QFile version(dir + QStringLiteral("/version"));
        version.remove();   // incomplete from here until written again
        for (const auto &f : unpacked) {
            const QString path = dir + QLatin1Char('/') + f.first;
            QFile::remove(path);
            if (!QFile::rename(path + QStringLiteral(".part"), path))
                return QStringLiteral("error write ") + path;
        }
        if (!version.open(QIODevice::WriteOnly) || version.write(tag.toUtf8() + '\n') < 0)
            return QStringLiteral("error write ") + version.fileName();
        return QString();
    });
}

// The translation language packs.

struct Pack {
    QString pair;   // "de-en"
    QString dir;
    QByteArray marker;
    QList<QPair<QString, QByteArray>> files;   // name, SHA-256
};

// All files of both directions unpacked and checked, then each direction
// replaced and its marker written. An error line, or "".
QString installPacks(const QList<Pack> &packs)
{
    for (const Pack &pack : packs) {
        for (const auto &f : pack.files) {
            const QString path = pack.dir + QLatin1Char('/') + f.first;
            const QString error = unpackChecked(path + QStringLiteral(".gz"), path + QStringLiteral(".part"), f.second,
                                                pack.pair + QLatin1Char('/') + f.first);
            if (!error.isEmpty())
                return error;
        }
    }
    for (const Pack &pack : packs) {
        const QString marker = pack.dir + QStringLiteral("/version");
        QFile::remove(marker);   // incomplete from here until written again
        for (const auto &f : pack.files) {
            const QString path = pack.dir + QLatin1Char('/') + f.first;
            QFile::remove(path);
            if (!QFile::rename(path + QStringLiteral(".part"), path))
                return QStringLiteral("error write ") + path;
        }
        QSaveFile version(marker);   // whole or not at all
        if (!version.open(QIODevice::WriteOnly) || version.write(pack.marker) < 0 || !version.commit())
            return QStringLiteral("error write ") + marker;
    }
    return QString();
}

// nullptr unless the catalog lists both directions of `code` with English,
// with names that stay inside their directory.
Download *translate(const QString &code, const QString &packsDir)
{
    QFile file(dataDir() + QStringLiteral("/translate.json"));
    if (!file.open(QIODevice::ReadOnly))
        return nullptr;
    const QJsonObject catalog = QJsonDocument::fromJson(file.readAll()).object();
    const QString base = catalog.value(QStringLiteral("base")).toString();
    const int format = catalog.value(QStringLiteral("catalog")).toInt();
    const QRegularExpression codeForm(QStringLiteral("\\A[a-z]{2,3}(-[A-Z][a-z]{3})?\\z"));
    const QRegularExpression nameForm(QStringLiteral("\\A[A-Za-z0-9_-][A-Za-z0-9._-]*\\z"));
    if (format != 1 || base.isEmpty() || code == QLatin1String("en") || !codeForm.match(code).hasMatch())
        return nullptr;
    QJsonArray pairs;
    for (const QJsonValue &v : catalog.value(QStringLiteral("languages")).toArray()) {
        if (v.toObject().value(QStringLiteral("code")).toString() == code)
            pairs = v.toObject().value(QStringLiteral("pairs")).toArray();
    }
    QStringList wanted{code + QStringLiteral("-en"), QStringLiteral("en-") + code};
    if (pairs.size() != wanted.size())
        return nullptr;
    const QStringList roles{QStringLiteral("model"), QStringLiteral("lex"), QStringLiteral("vocab"),
                            QStringLiteral("srcvocab"), QStringLiteral("trgvocab")};
    QList<Item> items;
    QList<Pack> packs;
    qint64 unpackedSize = 0;
    for (const QJsonValue &p : pairs) {
        const QJsonObject pair = p.toObject();
        Pack pack;
        pack.pair = pair.value(QStringLiteral("from")).toString() + QLatin1Char('-')
                + pair.value(QStringLiteral("to")).toString();
        const QString version = pair.value(QStringLiteral("version")).toString();
        const QJsonArray files = pair.value(QStringLiteral("files")).toArray();
        if (!wanted.removeOne(pack.pair) || version.isEmpty() || version.contains(QLatin1Char('\n'))
                || files.isEmpty())
            return nullptr;
        pack.dir = packsDir + QLatin1Char('/') + pack.pair;
        pack.marker = "catalog " + QByteArray::number(format) + "\nmodel " + version.toUtf8() + '\n';
        for (const QJsonValue &v : files) {
            const QJsonObject f = v.toObject();
            const QString name = f.value(QStringLiteral("name")).toString();
            const QString role = f.value(QStringLiteral("role")).toString();
            const QString path = f.value(QStringLiteral("path")).toString();
            const QByteArray sha256 = f.value(QStringLiteral("sha256")).toString().toLatin1();
            const QByteArray gzSha256 = f.value(QStringLiteral("gzSha256")).toString().toLatin1();
            const qint64 size = static_cast<qint64>(f.value(QStringLiteral("size")).toDouble());
            const qint64 gzSize = static_cast<qint64>(f.value(QStringLiteral("gzSize")).toDouble());
            if (!nameForm.match(name).hasMatch() || name == QLatin1String("version") || !roles.contains(role)
                    || path.isEmpty() || size <= 0 || gzSize <= 0 || sha256.size() != 64 || gzSha256.size() != 64)
                return nullptr;
            items << Item{pack.pair + QLatin1Char('/') + name + QStringLiteral(".gz"),
                          QUrl(base + QLatin1Char('/') + path), gzSize, gzSha256};
            pack.files << qMakePair(name, sha256);
            pack.marker += name.toUtf8() + ' ' + role.toUtf8() + ' ' + QByteArray::number(size) + '\n';
            unpackedSize += size;
        }
        packs << pack;
    }
    for (const Pack &pack : packs)
        QDir().mkpath(pack.dir);   // if it can't, the download says so
    Download *download = new Download(packsDir, items, unpackedSize + 5 * 1024 * 1024, [packs] {
        const QString error = installPacks(packs);
        for (const Pack &pack : packs) {   // none left after success
            for (const auto &f : pack.files)
                QFile::remove(pack.dir + QLatin1Char('/') + f.first + QStringLiteral(".part"));
        }
        return error;
    });
    download->goneIsUnavailable();
    return download;
}

} // namespace

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    const QString mode = QString::fromLocal8Bit(argc > 1 ? argv[1] : "");
    const bool one = mode == QLatin1String("voice") || mode == QLatin1String("language")
            || mode == QLatin1String("chinese");
    if (!(one && argc == 3) && !(mode == QLatin1String("translate") && argc == 4)) {
        std::fprintf(stderr, "usage: %s voice MODEL_DIR | language CODE | chinese DATA_DIR"
                             " | translate CODE PACKS_DIR\n", argv[0]);
        return 2;
    }
    const QString arg = QString::fromLocal8Bit(argv[2]);
    QScopedPointer<Download> download(mode == QLatin1String("voice")      ? voice(arg)
                                      : mode == QLatin1String("language") ? language(arg)
                                      : mode == QLatin1String("chinese")
                                          ? chinese(arg)
                                          : translate(arg, QString::fromLocal8Bit(argv[3])));
    if (!download) {
        say(QStringLiteral("error unavailable"));
        return 1;
    }
    QTimer::singleShot(0, download.data(), [&download] { download->start(); });
    return app.exec();
}
