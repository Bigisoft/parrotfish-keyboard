// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later

#pragma once

#include "ucs4.h"

#include "parrotfish/learned.h"

// A word as learning.db and the engine key it (Learned::key), which leaves
// alone what QString::toLower maps (ẞ, İ, polytonic Greek).
inline QString learnedKey(const QString &word)
{
    return fromU32(parrotfish::Learned::key(toU32(word)));
}
