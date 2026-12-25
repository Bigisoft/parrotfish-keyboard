// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
#pragma once

#include <QHash>
#include <QObject>
#include <QString>
#include <QStringList>

class HelperProcess;

// Offline translation through the helper process (parrotfish-translate, on
// HelperProcess): QML singleton Translator. At most one translation is on
// its way; of the texts given meanwhile only the newest is sent after it.
// The helper quits by itself when idle; after a crash it starts again with
// the next request. A request may take 15 s (a cold model and a long text)
// before the helper counts as hung. Nothing typed is ever logged.
class Translator : public QObject
{
    Q_OBJECT
    // The helper is installed and a language pack with it (refresh() checks again).
    Q_PROPERTY(bool available READ available NOTIFY availableChanged)
    // The installed languages and English, as codes; empty without a pack.
    Q_PROPERTY(QStringList languages READ languages NOTIFY availableChanged)
    Q_PROPERTY(QString from READ from WRITE setFrom NOTIFY pairChanged)
    Q_PROPERTY(QString to READ to WRITE setTo NOTIFY pairChanged)
    // "", "loading" (a model), "working" or "failed".
    Q_PROPERTY(QString state READ state NOTIFY stateChanged)
    // "", "unsupported", "missing", "damaged", "memory", "stopped" or "cannot run".
    Q_PROPERTY(QString error READ error NOTIFY stateChanged)
    // The non-English language of the pair that failed to load.
    Q_PROPERTY(QString errorLanguage READ errorLanguage NOTIFY stateChanged)
    // The text that result translates.
    Q_PROPERTY(QString source READ source NOTIFY resultChanged)
    Q_PROPERTY(QString result READ result NOTIFY resultChanged)

public:
    explicit Translator(QObject *parent = nullptr);
    ~Translator() override;

    bool available() const { return m_available; }
    QStringList languages() const { return m_languages; }
    QString from() const { return m_from; }
    QString to() const { return m_to; }
    void setFrom(const QString &from);
    void setTo(const QString &to);
    QString state() const { return m_state; }
    QString error() const { return m_error; }
    QString errorLanguage() const { return m_errorLanguage; }
    QString source() const { return m_source; }
    QString result() const { return m_result; }

    // Looks for packs again, and stops the helper: it may hold a deleted file.
    // An error of the packs (missing, damaged, unsupported) is dropped.
    Q_INVOKABLE void refresh();
    // Loads the pair's models ahead of typing.
    Q_INVOKABLE void prepare();
    // Translates text; "" drops the result.
    Q_INVOKABLE void translate(const QString &text);
    Q_INVOKABLE void swap();
    // The language's own name and its English one, from the catalog
    // ("English" for en), else the code.
    Q_INVOKABLE QString nativeName(const QString &code) const;
    Q_INVOKABLE QString englishName(const QString &code) const;
    // Drops the text and its translation, the helper's too.
    Q_INVOKABLE void clear();

signals:
    void availableChanged();
    void pairChanged();
    void stateChanged();
    void resultChanged();

private:
    void sendWanted();
    void sendPrepare();
    void handle(quint32 seq, const QStringList &fields);
    void helperFailed(const QString &reason);
    void helperExited();
    void drop();
    void setStatus(const QString &state, const QString &error = QString(), const QString &language = QString());

    struct Names { QString native, english; };
    Names names(const QString &code) const;

    HelperProcess *m_helper;
    mutable QHash<QString, Names> m_names;   // by code
    mutable bool m_namesRead = false;        // the catalog is read once
    bool m_available = false;
    QStringList m_languages;
    QString m_from;
    QString m_to;
    QString m_state;
    QString m_error;
    QString m_errorLanguage;
    QString m_source;
    QString m_result;
    QString m_wanted;            // the newest text, not sent yet
    QString m_sent;              // the text on its way
    QString m_failReason;        // why the helper was given up
    quint32 m_seq = 0;           // the translate request on its way
    quint32 m_prepareSeq = 0;
    bool m_prepareWanted = false;   // once the helper is ready
    bool m_discard = false;      // the reply on its way is for dropped text
    bool m_stale = false;        // the packs changed since result
};
