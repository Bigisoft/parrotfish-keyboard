#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 ccontino84
# SPDX-License-Identifier: LGPL-2.1-or-later
"""tools/translate-catalog.py against a trimmed copy of Mozilla's registry and
Remote Settings records (tests/tools/translate) and a local HTTP server with
made-up files: what build picks and pins, what check refuses, and that head
reports a moved file.

usage: test-translate-catalog.py SOURCE_DIR
"""
import copy
import gzip
import hashlib
import http.server
import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import threading

SOURCE = sys.argv[1]
TOOL = os.path.join(SOURCE, "tools", "translate-catalog.py")
FIXTURES = os.path.join(SOURCE, "tests", "tools", "translate")
failures = 0


def check(ok, what, got=""):
    global failures
    if not ok:
        failures += 1
        print(f"FAIL {what}" + (f": {got}" if got else ""))


def sha(b):
    return hashlib.sha256(b).hexdigest()


class Server(http.server.BaseHTTPRequestHandler):
    files = {}   # path: bytes

    def do_GET(self, body=True):
        data = Server.files.get(self.path)
        if data is None:
            self.send_error(404)
            return
        self.send_response(200)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        if body:
            self.wfile.write(data)

    def do_HEAD(self):
        self.do_GET(body=False)

    def log_message(self, *args):
        pass


server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Server)
threading.Thread(target=server.serve_forever, daemon=True).start()
base = f"http://127.0.0.1:{server.server_port}"
tmp = tempfile.mkdtemp()


def load(name):
    with open(os.path.join(FIXTURES, name), encoding="utf-8") as f:
        return json.load(f)


def save(name, value):
    path = os.path.join(tmp, name)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(value, f)
    return path


def run(*args):
    return subprocess.run([sys.executable, "-I", TOOL, *args], capture_output=True, encoding="utf-8",
                          errors="replace", timeout=60, env=dict(os.environ, PYTHONIOENCODING="utf-8"))


def made_up(registry, records):
    """Serves a small file at every path of the registry and puts its hash
    and size where the real file's were, in the registry and in the records
    of the same model."""
    records = copy.deepcopy(records)
    registry = copy.deepcopy(registry)
    for entries in registry["models"].values():
        for entry in entries:
            contents = {}
            for f in entry["files"].values():
                content = f["path"].encode()
                Server.files["/" + f["path"]] = gzip.compress(content, mtime=0)
                contents[f["path"].rsplit("/", 1)[1][:-len(".gz")]] = content
            model = entry["files"]["model"]
            real = model["uncompressedHash"]
            content = model["path"].encode()
            model["uncompressedHash"], model["uncompressedSize"] = sha(content), len(content)
            for m in records["data"]:
                if m["fileType"] != "model" or m.get("matched") or m["decompressedHash"] != real:
                    continue
                key = ("sourceLanguage", "targetLanguage", "version", "filter_expression")
                for r in records["data"]:
                    if all(r[k] == m[k] for k in key) and r["name"] in contents:
                        r["decompressedHash"] = sha(contents[r["name"]])
                        r["decompressedSize"] = len(contents[r["name"]])
                        r["matched"] = True
    return registry, records


real_registry, real_records = load("registry.json"), load("remote-settings.json")
registry, records = made_up(real_registry, real_records)
reg, rs = save("registry.json", registry), save("remote-settings.json", records)
catalog = os.path.join(tmp, "translate.json")


def build(out, reg, rs):
    return run("build", out, "--registry", reg, "--remote-settings", rs, "--base", base)


def lang(c, code):
    return next((l for l in c["languages"] if l["code"] == code), {"pairs": []})


def pair(language, source, target):
    return next((p for p in language["pairs"] if (p["from"], p["to"]) == (source, target)),
                {"files": [], "version": None, "architecture": None})


def files(c):
    return [f for l in c["languages"] for p in l["pairs"] for f in p["files"]]


def roles(p):
    return sorted(f["role"] for f in p["files"])


def build_and_check():
    out = build(catalog, reg, rs)
    check(out.returncode == 0, "build", out.stdout + out.stderr)
    if out.returncode != 0:
        return
    check("az" in out.stdout and "nn" in out.stdout, "what was skipped is printed", out.stdout)
    with open(catalog, encoding="utf-8") as f:
        c = json.load(f)
    check(c["catalog"] == 1, "catalog number")
    check(c["base"] == registry["baseUrl"], "--base is only where the files come from", c["base"])
    check([l["code"] for l in c["languages"]] == ["de", "ja"], "nightly-only and incomplete languages left out",
          [l["code"] for l in c["languages"]])
    de, ja = lang(c, "de"), lang(c, "ja")
    check((de.get("name"), de.get("native")) == ("German", "Deutsch"), "names")
    check({(p["from"], p["to"]) for p in de["pairs"]} == {("de", "en"), ("en", "de")}, "both directions")
    check(roles(pair(de, "en", "de")) == ["lex", "model", "vocab"], "shared vocabulary", roles(pair(de, "en", "de")))
    check(roles(pair(ja, "en", "ja")) == ["lex", "model", "srcvocab", "trgvocab"], "two vocabularies",
          roles(pair(ja, "en", "ja")))
    check(roles(pair(ja, "ja", "en")) == ["lex", "model", "vocab"], "ja-en's shared vocabulary",
          roles(pair(ja, "ja", "en")))
    p = pair(ja, "ja", "en")
    check((p["version"], p["architecture"]) == ("3.1", "base-memory"), "the Android model",
          (p["version"], p["architecture"]))
    check(all("cjk_retrain_base-memory" in f["path"] for f in p["files"]), "the Android model's files")
    check(all(len(f["sha256"]) == 64 and len(f["gzSha256"]) == 64 for f in files(c)), "hashes")
    check(all(f["path"].endswith(f["name"] + ".gz") and "://" not in f["path"] for f in files(c)), "paths")
    ok = True
    for f in files(c):
        gz = Server.files["/" + f["path"]]
        data = gzip.decompress(gz)
        ok = ok and (f["gzSize"], f["gzSha256"], f["size"], f["sha256"]) == (len(gz), sha(gz), len(data), sha(data))
    check(ok, "sizes and hashes are the files'")

    out = run("check", catalog)
    check(out.returncode == 0, "own output passes check", out.stderr)

    def refused(change, what):
        bad = copy.deepcopy(c)
        change(bad)
        out = run("check", save("tampered.json", bad))
        check(out.returncode != 0 and "Traceback" not in out.stderr, f"{what} refused", out.stderr)

    first = lambda x: x["languages"][0]["pairs"][0]["files"]
    refused(lambda x: x.update(base=x["base"].replace("https://", "http://")), "http base")
    refused(lambda x: first(x).remove(next(f for f in first(x) if f["role"] == "lex")), "missing role")
    refused(lambda x: first(x)[0].update(sha256="ab" * 31), "short hash")
    refused(lambda x: first(x)[0].update(name="a/" + first(x)[0]["name"]), "name with /")
    refused(lambda x: first(x)[0].update(name="version"), "the marker's name")
    refused(lambda x: first(x)[0].update(size=0), "size 0")
    refused(lambda x: x["languages"][0]["pairs"].pop(), "one direction")
    refused(lambda x: x["languages"].reverse(), "unsorted languages")
    refused(lambda x: x["languages"][0].update(code="../de"), "code that is no language")

    def at_server(x):
        x = copy.deepcopy(x)
        x["base"] = base
        return save("head.json", x)

    out = run("head", at_server(c))
    check(out.returncode == 0, "head", out.stderr)
    moved = copy.deepcopy(c)
    first(moved)[0]["path"] = "models/moved/" + first(moved)[0]["name"] + ".gz"
    out = run("head", at_server(moved))
    check(out.returncode != 0 and "404" in out.stderr and "models/moved/" in out.stderr, "moved file fails loudly",
          out.stderr)


def left_out(change, what):
    r = copy.deepcopy(registry)
    change(r)
    out_path = os.path.join(tmp, "partial.json")
    out = build(out_path, save("partial-registry.json", r), rs)
    codes = []
    if out.returncode == 0:
        with open(out_path, encoding="utf-8") as f:
            codes = [l["code"] for l in json.load(f)["languages"]]
    check(codes == ["ja"], what, out.stdout + out.stderr)


build_and_check()

left_out(lambda r: [e["files"].pop("lexicalShortlist") for e in r["models"]["de-en"]],
         "a language whose files are missing is left out")

# A file that is not the one Remote Settings names stops the build.
bad = copy.deepcopy(records)
for r in bad["data"]:
    if r["name"] == "lex.50.50.ende.s2t.bin":
        r["decompressedHash"] = "0" * 64
out = build(os.path.join(tmp, "mismatch.json"), reg, save("bad-records.json", bad))
check(out.returncode != 0 and "lex.50.50.ende.s2t.bin" in out.stderr, "Remote Settings cross-check", out.stderr)

# A difference that was looked at passes, for that very file only.
spec = importlib.util.spec_from_file_location("catalog_tool", TOOL)
tool = importlib.util.module_from_spec(spec)
spec.loader.exec_module(tool)
listed = registry["models"]["en-de"][0]["files"]["lexicalShortlist"]
record = next(r for r in bad["data"] if r["name"] == "model.ende.intgemm.alphas.bin")
for digest, passes in ((sha(listed["path"].encode()), True), ("1" * 64, False)):
    tool.REVIEWED = {listed["path"]: digest}
    try:
        got = tool.pinned_file(base, bad["data"], record, "lexicalShortlist", listed)["sha256"] == digest
    except tool.Failed:
        got = False
    check(got == passes, "a reviewed file" if passes else "another file at a reviewed path")

print(f"{failures} failures")
sys.exit(1 if failures else 0)
