.pragma library
// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
//
// Which handler serves the field (the layout's `handler`), from `f`:
// own (the layout's, or none), plain (the layout's plainHandler, or
// none), paste (Jolla's paste handler); everyField: the own one serves
// every field;
// freeText: the field's content type is free text; hidden: a password;
// prediction: the field allows it.
function choose(f) {
    if (!f.own)
        return f.paste
    if (f.everyField)
        return f.own
    if (!f.freeText || f.hidden)
        return f.paste
    if (f.prediction)
        return f.own
    return f.plain ? f.plain : f.paste
}
