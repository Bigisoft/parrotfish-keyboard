// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later

#include "packs.h"

#include <sys/stat.h>

#include <fstream>
#include <sstream>

namespace translate {
namespace {

std::string markerPath(const std::string &packsDir, const std::string &pair)
{
    return packsDir + '/' + pair + "/version";
}

bool hasMarker(const std::string &packsDir, const std::string &pair)
{
    struct stat s;
    return stat(markerPath(packsDir, pair).c_str(), &s) == 0;
}

// The files of the marker's lines, after its two headers; false if a line or
// its file is wrong, or a role is left without a file.
bool readFiles(std::istream &marker, PackFiles &files)
{
    std::string line;
    if (!std::getline(marker, line) || line.rfind("catalog ", 0) != 0
            || !std::getline(marker, line) || line.rfind("model ", 0) != 0)
        return false;
    while (std::getline(marker, line)) {
        std::istringstream fields(line);
        std::string name, role;
        long long size = -1;
        if (!(fields >> name >> role >> size))
            return false;
        const std::string path = files.dir + '/' + name;
        struct stat s;
        if (stat(path.c_str(), &s) != 0 || !S_ISREG(s.st_mode) || s.st_size != size)
            return false;
        if (role == "model")
            files.model = path;
        else if (role == "lex")
            files.lex = path;
        else if (role == "vocab")
            files.srcVocab = files.trgVocab = path;
        else if (role == "srcvocab")
            files.srcVocab = path;
        else if (role == "trgvocab")
            files.trgVocab = path;
        else
            return false;
    }
    return !files.model.empty() && !files.lex.empty() && !files.srcVocab.empty() && !files.trgVocab.empty();
}

} // namespace

Pack readPack(const std::string &packsDir, const std::string &pair)
{
    Pack pack;
    pack.pair = pair;
    pack.files.dir = packsDir + '/' + pair;
    std::ifstream marker(markerPath(packsDir, pair));
    if (!marker)
        pack.reason = "missing";
    else if (!readFiles(marker, pack.files))
        pack.reason = "damaged";
    else
        pack.ok = true;
    return pack;
}

std::vector<std::string> route(const std::string &packsDir, const std::string &from, const std::string &to)
{
    const std::string direct = from + '-' + to;
    if (hasMarker(packsDir, direct))
        return {direct};
    // With English on one side, the direct pair was the only way.
    if (from == "en" || to == "en")
        return {};
    const std::string in = from + "-en";
    const std::string out = "en-" + to;
    if (hasMarker(packsDir, in) && hasMarker(packsDir, out))
        return {in, out};
    return {};
}

} // namespace translate
