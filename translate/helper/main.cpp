// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// parrotfish-translate PACKS_DIR [IDLE_SECONDS]: offline translation for the
// keyboard, on the helpers' line protocol (helper-common/protocol.h). It
// quits after an idle minute (IDLE_SECONDS), so that the models don't stay
// in memory. Its input is what the user types: it doesn't run at all if it
// can't be cut off from the network (helper-common/sandbox.cpp), and it
// leaves no core dump.
//
// Requests and their replies:
//   prepare FROM TO           [model ...] ready FROM TO | error REASON [PAIR]
//   translate FROM TO TEXT    [model ...] ok TEXT | error REASON [PAIR]
//   forget                    (nothing)
// A pair that isn't loaded yet gives "model loading PAIR", then "model ready
// PAIR" or "model failed PAIR REASON". REASON: unsupported, missing, damaged,
// memory, failed. PACKS_DIR: packs.h.
//
// parrotfish-translate --once PACKS_DIR FROM TO: translates the lines of its
// input, one translation a line; exit 1, with the reason, if it can't.

#include "engine.h"
#include "protocol.h"
#include "sandbox.h"

#include <cerrno>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <iostream>
#include <string>
#include <vector>

#include <sys/prctl.h>

using namespace translate;

namespace {

const int DefaultIdleSeconds = 60;

bool denyNetwork(std::string &error)
{
#ifdef PARROTFISH_TRANSLATE_STANDIN
    if (std::getenv("PARROTFISH_TRANSLATE_FAKE_NO_SANDBOX")) {
        error = "faked for the tests";
        return false;
    }
#endif
    return helper::denyNetwork(error);
}

// Loads the pairs of the route that aren't, and only keeps those. On failure,
// pair and reason say which and why. With reply, the "model" lines.
bool load(Engine &engine, const std::string &packsDir, const std::vector<std::string> &route,
          const helper::Replier *reply, std::string &pair, std::string &reason)
{
    engine.unloadExcept(route);
    for (const std::string &p : route) {
        if (engine.isLoaded(p))
            continue;
        if (reply)
            reply->send({"model", "loading", p});
        const Pack pack = readPack(packsDir, p);
        reason = pack.reason;
        if (!pack.ok || !engine.load(pack, reason)) {
            pair = p;
            if (reply)
                reply->send({"model", "failed", p, reason});
            return false;
        }
        if (reply)
            reply->send({"model", "ready", p});
    }
    return true;
}

int once(const std::string &packsDir, const std::string &from, const std::string &to)
{
    Engine engine;
    const std::vector<std::string> pairs = route(packsDir, from, to);
    std::string pair, reason = "unsupported";
    if (pairs.empty() || !load(engine, packsDir, pairs, nullptr, pair, reason)) {
        std::fprintf(stderr, "%s %s\n", reason.c_str(), pair.c_str());
        return 1;
    }
    std::string text, out;
    while (std::getline(std::cin, text)) {
        if (!engine.translate(pairs, text, out, reason)) {
            std::fprintf(stderr, "%s\n", reason.c_str());
            return 1;
        }
        std::cout << out << std::endl;
    }
    return 0;
}

} // namespace

int main(int argc, char **argv)
{
    const bool isOnce = argc > 1 && std::strcmp(argv[1], "--once") == 0;
    if (argc < 2 || (isOnce && argc != 5)) {
        std::fprintf(stderr, "usage: %s PACKS_DIR [IDLE_SECONDS]\n       %s --once PACKS_DIR FROM TO\n",
                     argv[0], argv[0]);
        return 2;
    }
    // First, before any thread.
    std::string sandboxError;
    if (!denyNetwork(sandboxError)) {
        std::fprintf(stderr, "cannot run: %s\n", sandboxError.c_str());
        return 2;
    }
    // No core dump of what the user typed. Not needed to run: only noted.
    if (prctl(PR_SET_DUMPABLE, 0, 0, 0, 0) != 0)
        std::fprintf(stderr, "core dumps not turned off: %s\n", std::strerror(errno));
    if (isOnce)
        return once(argv[2], argv[3], argv[4]);

    const std::string packsDir = argv[1];
    const int idleSeconds = argc > 2 && std::atoi(argv[2]) > 0 ? std::atoi(argv[2]) : DefaultIdleSeconds;
    Engine engine;

    const int code = helper::serve([&](const helper::Fields &request, const helper::Replier &reply) {
        const std::string &command = request[0];
        if (command == "forget") {
            engine.forget();
            return true;
        }
        const bool prepare = command == "prepare" && request.size() == 3;
        if (!prepare && !(command == "translate" && request.size() == 4)) {
            reply.send({"error", "failed"});
            return true;
        }
        const std::vector<std::string> pairs = route(packsDir, request[1], request[2]);
        std::string pair, reason, out;
        if (pairs.empty())
            reply.send({"error", "unsupported"});
        else if (!load(engine, packsDir, pairs, &reply, pair, reason))
            reply.send({"error", reason, pair});
        else if (prepare)
            reply.send({"ready", request[1], request[2]});
        else if (engine.translate(pairs, request[3], out, reason))
            reply.send({"ok", out});
        else
            reply.send({"error", reason});
        return true;
    }, idleSeconds);
    // As the voice helper: not through the engine's destructors on the way out.
    std::_Exit(code);
}
