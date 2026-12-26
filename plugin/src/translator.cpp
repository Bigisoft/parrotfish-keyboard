// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later

#include "translator.h"

#include "helperprocess.h"
#include "translatepaths.h"
#include "translatestore.h"

#include <QFileInfo>

#include <utility>

namespace {

int idleSeconds()
{
    const int test = qEnvironmentVariableIntValue("PARROTFISH_TRANSLATE_IDLE");
    return test > 0 ? test : 60;
}

// How long a translate or prepare request may take: a cold model load and
// the whole translation of up to 1000 characters, twice through English.
// The tests make it short (a hang).
int replyTimeoutMs()
{
    const int test = qEnvironmentVariableIntValue("PARROTFISH_TRANSLATE_TIMEOUT");
    return test > 0 ? test : 15000;
}

// "it" of "it-en" or "en-it"; a code may hold a '-' itself (zh-Hant).
QString otherThanEnglish(const QString &pair)
{
    return pair.startsWith(QStringLiteral("en-")) ? pair.mid(3) : pair.left(pair.size() - 3);
}

// Errors that come from the packs on disk: a rescan may have fixed them.
bool packError(const QString &error)
{
    return error == QStringLiteral("unsupported") || error == QStringLiteral("missing")
           || error == QStringLiteral("damaged");
}

// The helper's reasons the keyboard has a text for; any other stops it.
QString knownError(const QString &reason)
{
    static const QStringList known = {QStringLiteral("unsupported"), QStringLiteral("missing"),
                                      QStringLiteral("damaged"), QStringLiteral("memory")};
    return known.contains(reason) ? reason : QStringLiteral("stopped");
}

} // namespace

Translator::Translator(QObject *parent)
    : QObject(parent),
      m_helper(new HelperProcess(TranslatePaths::helper(),
                                 {TranslatePaths::packsDir(), QString::number(idleSeconds())},
                                 QStringLiteral("translate.log"), this))
{
    m_helper->setRestartAfterCrash(false);   // the models are large: loaded again when needed
    m_helper->setReplyTimeout(replyTimeoutMs());
    connect(m_helper, &HelperProcess::started, this, [this] {
        if (!m_wanted.isEmpty())
            sendWanted();   // it loads the models too
        else if (m_prepareWanted)
            sendPrepare();
        m_prepareWanted = false;
    });
    connect(m_helper, &HelperProcess::reply, this, &Translator::handle);
    connect(m_helper, &HelperProcess::failed, this, &Translator::helperFailed);
    connect(m_helper, &HelperProcess::exited, this, &Translator::helperExited);
    refresh();
}

Translator::~Translator() = default;

void Translator::setFrom(const QString &from)
{
    if (from == m_from)
        return;
    m_from = from;
    emit pairChanged();
    drop();
}

void Translator::setTo(const QString &to)
{
    if (to == m_to)
        return;
    m_to = to;
    emit pairChanged();
    drop();
}

void Translator::swap()
{
    if (m_from == m_to)
        return;
    std::swap(m_from, m_to);
    emit pairChanged();
    drop();
}

QString Translator::nativeName(const QString &code) const
{
    return names(code).native;
}

QString Translator::englishName(const QString &code) const
{
    return names(code).english;
}

Translator::Names Translator::names(const QString &code) const
{
    // English is in every pair, so the catalog has no entry for it.
    if (code == QStringLiteral("en"))
        return {QStringLiteral("English"), QStringLiteral("English")};
    if (!m_namesRead) {
        m_namesRead = true;
        for (const TranslateLanguage &language : TranslateStore::catalog(TranslatePaths::catalog()))
            m_names.insert(language.code, {language.native, language.name});
    }
    return m_names.value(code, {code, code});
}

void Translator::refresh()
{
    const QStringList languages = TranslateStore::usableCodes(TranslatePaths::packsDir());
    const bool available = !languages.isEmpty() && QFileInfo(TranslatePaths::helper()).isExecutable();
    const bool changed = available != m_available || languages != m_languages;
    m_available = available;
    m_languages = languages;

    // A new helper for whatever is still waited for.
    if (m_seq != 0 && !m_discard && m_wanted.isEmpty())
        m_wanted = m_sent;
    m_seq = 0;
    m_prepareSeq = 0;
    m_stale = true;
    m_helper->stop();
    m_helper->retry();   // what it couldn't run with may be there now
    if (!m_wanted.isEmpty())
        sendWanted();
    else if (m_state != QStringLiteral("failed") || packError(m_error))
        setStatus(QString());   // a pack update may have fixed it; "stopped" stays until a retry

    if (changed)
        emit availableChanged();
}

void Translator::prepare()
{
    // A translation on its way loads the same models.
    if (m_from.isEmpty() || m_to.isEmpty() || m_seq != 0 || !m_wanted.isEmpty())
        return;
    sendPrepare();
}

void Translator::translate(const QString &text)
{
    if (text.isEmpty()) {
        drop();
        return;
    }
    if (text == m_source && !m_result.isEmpty() && !m_stale) {
        m_wanted.clear();
        m_discard = m_seq != 0;
        setStatus(QString());
        return;
    }
    if (m_seq != 0 && !m_discard && text == m_sent) {
        m_wanted.clear();
        return;
    }
    m_wanted = text;
    sendWanted();
}

void Translator::clear()
{
    drop();
    if (m_helper->isReady())
        m_helper->request({QStringLiteral("forget")});
}

// Sends the newest text, unless one is on its way.
void Translator::sendWanted()
{
    if (m_seq != 0 || m_wanted.isEmpty())
        return;
    const quint32 seq = m_helper->request({QStringLiteral("translate"), m_from, m_to, m_wanted});
    if (seq != 0) {
        m_seq = seq;
        m_sent = m_wanted;
        m_wanted.clear();
        m_discard = false;
    } else if (m_helper->hasFailed()) {
        helperFailed(m_failReason);
        return;
    }
    // Sent, or sent once the helper is ready.
    if (m_state != QStringLiteral("loading"))
        setStatus(QStringLiteral("working"));
}

void Translator::sendPrepare()
{
    m_prepareSeq = m_helper->request({QStringLiteral("prepare"), m_from, m_to});
    m_prepareWanted = m_prepareSeq == 0 && !m_helper->hasFailed();
}

void Translator::handle(quint32 seq, const QStringList &fields)
{
    const bool translation = seq == m_seq;
    if (!translation && seq != m_prepareSeq)
        return;
    const bool dropped = translation && m_discard;
    const QString word = fields.value(0);

    if (word == QStringLiteral("model")) {
        if (dropped)
            return;
        if (fields.value(1) == QStringLiteral("loading"))
            setStatus(QStringLiteral("loading"));
        else if (fields.value(1) == QStringLiteral("ready") && translation)
            setStatus(QStringLiteral("working"));
        return;
    }
    const bool ok = word == QStringLiteral("ok");
    if (!ok && word != QStringLiteral("error") && word != QStringLiteral("ready"))
        return;

    if (!translation) {
        m_prepareSeq = 0;
        if (m_seq != 0 || !m_wanted.isEmpty())
            return;   // the translation's own reply says how it went
        if (word == QStringLiteral("error"))
            setStatus(QStringLiteral("failed"), knownError(fields.value(1)), otherThanEnglish(fields.value(2)));
        else
            setStatus(QString());
        return;
    }

    m_seq = 0;
    if (ok && !dropped) {
        m_source = m_sent;
        m_result = fields.value(1);
        m_stale = false;
    }
    // The next text first: a handler of resultChanged may give another.
    if (!m_wanted.isEmpty())
        sendWanted();
    else if (ok || dropped)
        setStatus(QString());
    else
        setStatus(QStringLiteral("failed"), knownError(fields.value(1)), otherThanEnglish(fields.value(2)));
    if (ok && !dropped)
        emit resultChanged();
}

// Given up; requests return 0 until HelperProcess tries again.
void Translator::helperFailed(const QString &reason)
{
    m_failReason = reason;
    m_seq = 0;
    m_prepareSeq = 0;
    m_prepareWanted = false;
    m_wanted.clear();
    setStatus(QStringLiteral("failed"), reason == QStringLiteral("cannot run") ? reason : QStringLiteral("stopped"));
}

void Translator::helperExited()
{
    // Quitting when the request came: it goes out once it runs again.
    if (m_helper->restartPending()) {
        if (m_seq != 0 && !m_discard && m_wanted.isEmpty())
            m_wanted = m_sent;
        m_seq = 0;
        m_prepareSeq = 0;
        return;
    }
    const bool waiting = (m_seq != 0 && !m_discard) || !m_wanted.isEmpty() || m_prepareSeq != 0 || m_prepareWanted;
    m_seq = 0;
    m_prepareSeq = 0;
    m_prepareWanted = false;
    m_wanted.clear();
    if (waiting)
        setStatus(QStringLiteral("failed"), QStringLiteral("stopped"));
}

// The text, its translation and the error are gone; the reply on its way
// will be dropped.
void Translator::drop()
{
    m_wanted.clear();
    m_discard = m_seq != 0;
    m_prepareSeq = 0;
    m_prepareWanted = false;
    const bool hadResult = !m_source.isEmpty() || !m_result.isEmpty();
    m_source.clear();
    m_result.clear();
    setStatus(QString());
    if (hadResult)
        emit resultChanged();
}

void Translator::setStatus(const QString &state, const QString &error, const QString &language)
{
    if (m_state == state && m_error == error && m_errorLanguage == language)
        return;
    m_state = state;
    m_error = error;
    m_errorLanguage = language;
    emit stateChanged();
}
