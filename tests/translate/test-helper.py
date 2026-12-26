#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 ccontino84
# SPDX-License-Identifier: LGPL-2.1-or-later
"""The translation helper's protocol, with its stand-in engine
(translate/helper/engine-standin.cpp: "B:" and the text, "B:en:" through
English): prepare, translate direct and through English, missing and damaged
packs, escaping, forget, the network block, idle exit, the end of its input,
refusing to run without the block, and --once.
  test-helper.py HELPER"""

import os
import select
import subprocess
import sys
import tempfile
import time

import fakepack

HELPER = sys.argv[1]
failures = 0


def check(ok, what, got=""):
    global failures
    if not ok:
        failures += 1
        print(f"FAIL {what}" + (f": {got}" if got != "" else ""))


def escape(text):
    return text.replace("\\", "\\\\").replace("\t", "\\t").replace("\n", "\\n")


def unescape(text):
    out = []
    chars = iter(text)
    for c in chars:
        if c == "\\":
            c = next(chars, "\\")
            c = {"t": "\t", "n": "\n"}.get(c, c)
        out.append(c)
    return "".join(out)


class Helper:
    def __init__(self, packs, idle=60):
        self.p = subprocess.Popen([HELPER, packs, str(idle)], stdin=subprocess.PIPE,
                                  stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        self.seq = 0
        self.buffer = b""

    def line(self, timeout=5.0):
        # Its own buffer: select() doesn't see what a file object has read ahead.
        end = time.monotonic() + timeout
        while b"\n" not in self.buffer:
            ready, _, _ = select.select([self.p.stdout], [], [], max(0.0, end - time.monotonic()))
            if not ready:
                return None
            chunk = os.read(self.p.stdout.fileno(), 4096)
            if not chunk:
                return None
            self.buffer += chunk
        text, self.buffer = self.buffer.split(b"\n", 1)
        return [unescape(f) for f in text.decode().split("\t")]

    def request(self, *fields):
        """The replies to a request, up to its "." line (left out)."""
        self.seq += 1
        head = ["1", str(self.seq)]
        self.p.stdin.write(("\t".join(head + [escape(f) for f in fields]) + "\n").encode())
        self.p.stdin.flush()
        replies = []
        while True:
            r = self.line()
            if r is None:
                return replies + [["no end of the replies"]]
            if r[:2] != head:
                continue
            if r[2:] == ["."]:
                return replies
            replies.append(r[2:])

    def wait(self, timeout):
        try:
            return self.p.wait(timeout)
        except subprocess.TimeoutExpired:
            self.p.kill()
            return None


def status(pid, key):
    with open(f"/proc/{pid}/status") as f:
        for line in f:
            if line.startswith(key + ":"):
                return int(line.split()[1])
    return None


def run(args, text="", env=None):
    return subprocess.run([HELPER] + args, input=text, capture_output=True, text=True, timeout=10,
                          env=dict(os.environ, **(env or {})))


with tempfile.TemporaryDirectory() as packs:
    fakepack.make(packs, ["de", "es"])
    fakepack.make(packs, ["fr"], no_marker=["fr"])
    fakepack.make(packs, ["it"], damaged=["it"])
    fakepack.make(packs, ["nl"], bad=["nl"])

    h = Helper(packs)
    check(h.line() == ["0", "0", "ready"], "ready first")
    r = h.request("prepare", "de", "en")
    check(r == [["model", "loading", "de-en"], ["model", "ready", "de-en"], ["ready", "de", "en"]], "prepare direct", r)
    r = h.request("prepare", "de", "en")
    check(r == [["ready", "de", "en"]], "prepare again: nothing to load", r)
    r = h.request("translate", "de", "en", "Hallo")
    check(r == [["ok", "en:Hallo"]], "direct", r)
    r = h.request("translate", "es", "de", "Hola")
    check(r[-1:] == [["ok", "de:en:Hola"]], "pivot through English", r)
    r = h.request("translate", "de", "fr", "x")
    check(r == [["error", "unsupported"]], "a leg without marker", r)
    r = h.request("translate", "it", "en", "x")
    check(r[-1:] == [["error", "damaged", "it-en"]], "marker sizes differ", r)
    r = h.request("translate", "nl", "en", "x")
    check(r[-1:] == [["error", "damaged", "nl-en"]], "engine refuses the file", r)
    r = h.request("translate", "de", "en", "a\tb\nc\\d")
    check(r[-1:] == [["ok", "en:a\tb\nc\\d"]], "escaped text round trip", r)
    r = h.request("forget")
    check(r == [], "forget", r)
    # A filter more than this process has (a CI container has one already).
    filters = status("self", "Seccomp_filters")
    check(status(h.p.pid, "Seccomp") == 2 and status(h.p.pid, "NoNewPrivs") == 1
          and (filters is None or status(h.p.pid, "Seccomp_filters") > filters), "seccomp filter on")
    r = h.request("translate", "de", "en", "x" * 1000)
    check(r[-1:] == [["ok", "en:" + "x" * 1000]], "1000 characters", r[-1:])
    # The end of its input: the keyboard is gone.
    h.p.stdin.close()
    check(h.wait(2) == 0, "stdin closed: exit")

    h = Helper(packs, idle=1)
    h.line()
    r = h.line(3.0)
    check(r == ["0", "0", "bye", "idle"], "idle exit", r)
    check(h.wait(3) == 0, "idle exit code")

    p = run([packs], env={"PARROTFISH_TRANSLATE_FAKE_NO_SANDBOX": "1"})
    check(p.returncode == 2, "no sandbox: exit 2", p.returncode)
    check("ready" not in p.stdout, "no sandbox: not ready", p.stdout)

    p = run(["--once", packs, "de", "en"], "Hallo\nWelt\n")
    check(p.returncode == 0 and p.stdout == "en:Hallo\nen:Welt\n", "once", (p.returncode, p.stdout, p.stderr))
    p = run(["--once", packs, "fr", "en"], "x\n")
    check(p.returncode == 1 and "unsupported" in p.stderr, "once without a pack", (p.returncode, p.stderr))

if failures:
    sys.exit(1)
print("translation helper: all checks passed")
