#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 ccontino84
# SPDX-License-Identifier: LGPL-2.1-or-later
"""Made-up translation packs for the tests: for each CODE the pairs CODE-en
and en-CODE, three 64-byte files each and the marker the helper reads
(translate/helper/packs.h). --damaged CODE: the marker's sizes don't match;
--no-marker CODE: no marker; --bad CODE: a model file the stand-in engine
refuses.
  fakepack.py PACKS_DIR CODE... [--damaged CODE] [--no-marker CODE]
              [--bad CODE] [--version V]"""

import argparse
import os


def make(packs, codes, damaged=(), no_marker=(), bad=(), version="3.0"):
    for code in codes:
        for source, target in ((code, "en"), ("en", code)):
            pair = f"{source}-{target}"
            letters = source + target
            directory = os.path.join(packs, pair)
            os.makedirs(directory, exist_ok=True)
            marker = ["catalog 1", f"model {version}"]
            for name, role in ((f"model.{letters}.intgemm.alphas.bin", "model"),
                               (f"lex.50.50.{letters}.s2t.bin", "lex"),
                               (f"vocab.{letters}.spm", "vocab")):
                content = b"x" * 64
                if role == "model" and code in bad:
                    content = b"bad" + b"x" * 61
                with open(os.path.join(directory, name), "wb") as f:
                    f.write(content)
                marker.append(f"{name} {role} {65 if code in damaged else 64}")
            if code not in no_marker:
                with open(os.path.join(directory, "version"), "w", newline="\n") as f:
                    f.write("\n".join(marker) + "\n")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Made-up translation packs")
    parser.add_argument("packs")
    parser.add_argument("codes", nargs="+")
    parser.add_argument("--damaged", action="append", default=[])
    parser.add_argument("--no-marker", action="append", default=[])
    parser.add_argument("--bad", action="append", default=[])
    parser.add_argument("--version", default="3.0")
    args = parser.parse_args()
    make(args.packs, args.codes, args.damaged, args.no_marker, args.bad, args.version)
