// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// A stand-in engine for the PC tests and the emulator: the "translation" of
// TEXT through {A-B} is "B:TEXT", through {A-en, en-B} "B:en:TEXT". For the
// tests, a TEXT holding "!crash" aborts, "!hang" takes 10 s, "!long" 3 s
// (a long text on the phone) and "!slow" 300 ms (anywhere: the strip sends
// its whole text), and a pack whose model file starts with "bad" is damaged.

#include "engine.h"

#include <chrono>
#include <cstdlib>
#include <fstream>
#include <set>
#include <thread>

namespace translate {

struct Engine::Impl {
    std::set<std::string> loaded;
};

Engine::Engine() : m(std::make_unique<Impl>()) {}

Engine::~Engine() = default;

bool Engine::load(const Pack &pack, std::string &reason)
{
    std::ifstream model(pack.files.model, std::ios::binary);
    char start[3] = {};
    model.read(start, sizeof(start));
    if (!model || std::string(start, sizeof(start)) == "bad") {
        reason = "damaged";
        return false;
    }
    m->loaded.insert(pack.pair);
    return true;
}

void Engine::unloadExcept(const std::vector<std::string> &keep)
{
    std::set<std::string> kept;
    for (const std::string &pair : keep)
        if (m->loaded.count(pair))
            kept.insert(pair);
    m->loaded = std::move(kept);
}

bool Engine::isLoaded(const std::string &pair) const
{
    return m->loaded.count(pair) != 0;
}

bool Engine::translate(const std::vector<std::string> &route, const std::string &text, std::string &out,
                       std::string &)
{
    if (text.find("!crash") != std::string::npos)
        std::abort();
    if (text.find("!hang") != std::string::npos)
        std::this_thread::sleep_for(std::chrono::seconds(10));
    else if (text.find("!long") != std::string::npos)
        std::this_thread::sleep_for(std::chrono::seconds(3));
    else if (text.find("!slow") != std::string::npos)
        std::this_thread::sleep_for(std::chrono::milliseconds(300));
    out = text;
    for (const std::string &pair : route)
        out = pair.substr(pair.find('-') + 1) + ':' + out;
    return true;
}

void Engine::forget() {}

} // namespace translate
