// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The language packs: <packs>/<from>-<to>/ holds one direction's files and
// its marker "version", written last:
//   catalog 1
//   model 3.0
//   NAME ROLE SIZE      (one per file; ROLE: model, lex, vocab, or
//                        srcvocab and trgvocab for the CJK pairs)
#pragma once

#include <string>
#include <vector>

namespace translate {

// Absolute paths; srcVocab == trgVocab for a shared vocabulary.
struct PackFiles {
    std::string dir, model, lex, srcVocab, trgVocab;
};

struct Pack {
    std::string pair;     // "de-en"
    bool ok = false;
    std::string reason;   // "missing" (no marker) or "damaged"
    PackFiles files;
};

// The marker, and every file it lists with its size.
Pack readPack(const std::string &packsDir, const std::string &pair);

// The pairs to run, in order: {"de-en"} direct, {"es-en", "en-de"} through
// English; empty if a leg has no marker.
std::vector<std::string> route(const std::string &packsDir, const std::string &from, const std::string &to);

} // namespace translate
