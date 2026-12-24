// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later

#include "translator.h"

Translator::Translator(QObject *parent) : QObject(parent), m_helper(nullptr) {}

Translator::~Translator() = default;

void Translator::setFrom(const QString &) {}
void Translator::setTo(const QString &) {}
void Translator::refresh() {}
void Translator::prepare() {}
void Translator::translate(const QString &) {}
void Translator::swap() {}
void Translator::clear() {}
