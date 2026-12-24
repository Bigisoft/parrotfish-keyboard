// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// parrotfish-translate: offline translation for the keyboard, on the
// helpers' line protocol (helper-common/protocol.h). A skeleton that
// refuses every request.

#include "protocol.h"

int main()
{
    return helper::serve([](const helper::Fields &, const helper::Replier &reply) {
        reply.send({"error", "failed"});
        return true;
    }, 60);
}
