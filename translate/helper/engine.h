// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// The translation engine, as the helper uses it. Each back end defines it
// (engine-standin.cpp, for the PC tests and the emulator).
#pragma once

#include "packs.h"

#include <memory>
#include <string>
#include <vector>

namespace translate {

class Engine
{
public:
    Engine();
    ~Engine();
    // reason: "damaged" or "memory".
    bool load(const Pack &pack, std::string &reason);
    void unloadExcept(const std::vector<std::string> &keep);
    bool isLoaded(const std::string &pair) const;
    // route: one pair, or two through English; all loaded before.
    bool translate(const std::vector<std::string> &route, const std::string &text, std::string &out,
                   std::string &reason);
    void forget();   // drops the sentence cache

private:
    struct Impl;
    std::unique_ptr<Impl> m;
};

} // namespace translate
