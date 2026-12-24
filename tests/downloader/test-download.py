#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 ccontino84
# SPDX-License-Identifier: LGPL-2.1-or-later
"""parrotfish-download language CODE, chinese DIR and translate CODE DIR
against a local HTTP server: the download, its checks, resuming, and that a
failed download leaves the installed data as it was.

usage: test-download.py PARROTFISH_DOWNLOAD
"""
import gzip
import hashlib
import http.server
import json
import os
import subprocess
import sys
import tempfile
import threading

PROGRAM = sys.argv[1]
failures = 0


def check(ok, what, got=""):
    global failures
    if not ok:
        failures += 1
        print(f"FAIL {what}" + (f": {got}" if got else ""))


class Server(http.server.BaseHTTPRequestHandler):
    files = {}         # path: bytes
    ranges = True      # answers Range with 206
    cut = set()        # paths: the connection drops half way
    gone = set()       # paths: 410
    requests = []

    def do_GET(self):
        Server.requests.append((self.path, self.headers.get("Range")))
        if self.path in Server.gone:
            self.send_error(410)
            return
        body = Server.files.get(self.path)
        if body is None:
            self.send_error(404)
            return
        start = 0
        rng = self.headers.get("Range")
        if rng and Server.ranges:
            start = int(rng.split("=")[1].rstrip("-"))
            self.send_response(206)
            self.send_header("Content-Range", f"bytes {start}-{len(body) - 1}/{len(body)}")
        else:
            self.send_response(200)
        self.send_header("Content-Length", str(len(body) - start))
        self.end_headers()
        if self.path in Server.cut:
            self.wfile.write(body[start:start + (len(body) - start) // 2])
            self.close_connection = True
            return
        self.wfile.write(body[start:])

    def log_message(self, *args):
        pass


server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Server)
threading.Thread(target=server.serve_forever, daemon=True).start()
base = f"http://127.0.0.1:{server.server_port}"

tmp = tempfile.mkdtemp()
data = os.path.join(tmp, "data")
home = os.path.join(tmp, "home")
dicts = os.path.join(home, ".local/share/parrotfish-keyboard/dictionaries")
os.makedirs(data)
env = dict(os.environ, PARROTFISH_DATA_DIR=data, HOME=home)


def sha(b):
    return hashlib.sha256(b).hexdigest()


def publish(code, content, path=None, gz_hash=None, pfd_hash=None, size=None):
    """Serves CODE's dictionary and lists it in languages.json."""
    gz = gzip.compress(content, mtime=0)
    path = path or f"/languages-1/{code}.pfd.gz"
    Server.files[path] = gz
    catalog = {}
    if os.path.exists(os.path.join(data, "languages.json")):
        catalog = json.load(open(os.path.join(data, "languages.json")))
    catalog[code] = {"name": code, "download": {
        "url": base + path, "size": size or len(gz), "sha256": gz_hash or sha(gz),
        "pfdSize": len(content), "pfdSha256": pfd_hash or sha(content)}}
    json.dump(catalog, open(os.path.join(data, "languages.json"), "w"))
    return gz


def run(code):
    p = subprocess.run([PROGRAM, "language", code], env=env, capture_output=True, text=True, timeout=60)
    return p.returncode, p.stdout.strip().splitlines()


def installed(code):
    pfd = os.path.join(dicts, code + ".pfd")
    if not os.path.exists(pfd) or not os.path.exists(pfd + ".sha256"):
        return None
    return open(pfd, "rb").read(), open(pfd + ".sha256").read().strip()


first = b"the first dictionary " * 5000
second = b"the second dictionary " * 6000

# A download.
publish("xx", first)
code, out = run("xx")
check(code == 0 and out[-1] == "done", "download", " | ".join(out))
check(installed("xx") == (first, sha(first)), "the dictionary and its record")
check(sorted(os.listdir(dicts)) == ["xx.pfd", "xx.pfd.sha256"], "nothing else left", str(os.listdir(dicts)))
check(any(line.startswith("progress ") for line in out), "progress lines")

# An update replaces it.
publish("xx", second)
code, out = run("xx")
check(code == 0 and installed("xx") == (second, sha(second)), "update", " | ".join(out))

# A damaged download, or a dictionary not as listed: the old one stays.
publish("xx", first, gz_hash="0" * 64)
code, out = run("xx")
check(code == 1 and out[-1] == "error checksum xx.pfd.gz", "wrong .gz hash", " | ".join(out))
check(installed("xx") == (second, sha(second)), "old one kept after a damaged download")
publish("xx", first, pfd_hash="1" * 64)
code, out = run("xx")
check(code == 1 and out[-1] == "error checksum xx.pfd", "wrong dictionary hash", " | ".join(out))
check(installed("xx") == (second, sha(second)), "old one kept after a wrong dictionary")
check(sorted(os.listdir(dicts)) == ["xx.pfd", "xx.pfd.sha256"], "failed files removed", str(os.listdir(dicts)))

# Resumed from a partial file: only the rest is asked for.
gz = publish("yy", first)
with open(os.path.join(dicts, "yy.pfd.gz.part"), "wb") as f:
    f.write(gz[:100])
Server.requests.clear()
code, out = run("yy")
check(code == 0 and installed("yy") == (first, sha(first)), "resumed", " | ".join(out))
check(Server.requests == [("/languages-1/yy.pfd.gz", "bytes=100-")], "asked for the rest", str(Server.requests))

# A server that ignores Range: starts over.
Server.ranges = False
gz = publish("zz", first)
with open(os.path.join(dicts, "zz.pfd.gz.part"), "wb") as f:
    f.write(gz[:100])
code, out = run("zz")
check(code == 0 and installed("zz") == (first, sha(first)), "no partial answer: starts over", " | ".join(out))
Server.ranges = True

# Not found, too short, not listed.
publish("nf", first, path="/elsewhere/nf.pfd.gz")
del Server.files["/elsewhere/nf.pfd.gz"]
code, out = run("nf")
check(code == 1 and out[-1].startswith("error network"), "not found", " | ".join(out))
gz = publish("sh", first)
publish("sh", first, size=len(gz) + 10, gz_hash=sha(gz))
code, out = run("sh")
check(code == 1 and out[-1] == "error network incomplete sh.pfd.gz", "too short", " | ".join(out))
code, out = run("qq")
check(code == 1 and out == ["error unavailable"], "not in languages.json", " | ".join(out))

# The Chinese data: several files, all checked before any replaces the
# old ones; DIR/version last.
cdir = os.path.join(dicts, "zh-Hans")


def publish_chinese(tag, files, bad=None):
    pins = []
    for name, content in files.items():
        gz = gzip.compress(content, mtime=0)
        Server.files[f"/{tag}/{name}.gz"] = gz
        pins.append({"name": name, "size": len(content), "gzSize": len(gz), "gzSha256": sha(gz),
                     "sha256": "2" * 64 if name == bad else sha(content)})
    json.dump({"base": base, "tag": tag, "files": pins}, open(os.path.join(data, "chinese.json"), "w"))


def run_chinese():
    p = subprocess.run([PROGRAM, "chinese", cdir], env=env, capture_output=True, text=True, timeout=60)
    return p.returncode, p.stdout.strip().splitlines()


def chinese():
    if not os.path.exists(os.path.join(cdir, "version")):
        return None
    return {n: open(os.path.join(cdir, n), "rb").read() for n in sorted(os.listdir(cdir)) if n != "version"}


one = {"a.dict": b"first a " * 4000, "b.lm": b"first b " * 9000}
two = {"a.dict": b"second a " * 4000, "b.lm": b"second b " * 9000}
publish_chinese("chinese-1", one)
code, out = run_chinese()
check(code == 0 and out[-1] == "done", "Chinese download", " | ".join(out))
check(chinese() == one, "Chinese files", str(os.listdir(cdir)))
check(open(os.path.join(cdir, "version")).read().strip() == "chinese-1", "version written")
publish_chinese("chinese-2", two, bad="b.lm")
code, out = run_chinese()
check(code == 1 and out[-1] == "error checksum b.lm", "a wrong file", " | ".join(out))
check(chinese() == one, "the old data kept whole", str(os.listdir(cdir)))
publish_chinese("chinese-2", two)
code, out = run_chinese()
check(code == 0 and chinese() == two, "Chinese update", " | ".join(out))
os.remove(os.path.join(data, "chinese.json"))
code, out = run_chinese()
check(code == 1 and out == ["error unavailable"], "no chinese.json", " | ".join(out))

# The translation packs: both directions of a language in DIR/CODE-en and
# DIR/en-CODE, all checked before any replaces an old one; each direction's
# marker "version" last.
pairs = ("xx-en", "en-xx")


def pack_files(version):
    """{pair: {name: (role, content)}}; random, so the gzip is as large."""
    return {pair: {f"model.{letters}.intgemm.alphas.bin": ("model", os.urandom(300000) + version.encode()),
                   f"lex.50.50.{letters}.s2t.bin": ("lex", f"lex {letters} {version} ".encode() * 3000),
                   f"vocab.{letters}.spm": ("vocab", f"vocab {letters} {version} ".encode() * 2000)}
            for pair, letters in (("xx-en", "xxen"), ("en-xx", "enxx"))}


def publish_translate(version, packs_files, change=None):
    """Serves the files and lists them in translate.json; change(catalog) may
    spoil it. Returns {"pair/name": server path}."""
    paths, listed = {}, []
    for pair, files in packs_files.items():
        entries = []
        for name, (role, content) in files.items():
            gz = gzip.compress(content, mtime=0)
            path = f"models/{pair}/{version}/{name}.gz"
            Server.files["/" + path] = gz
            paths[f"{pair}/{name}"] = "/" + path
            entries.append({"name": name, "path": path, "role": role, "size": len(content), "sha256": sha(content),
                            "gzSize": len(gz), "gzSha256": sha(gz)})
        source, target = pair.split("-")
        listed.append({"from": source, "to": target, "architecture": "tiny", "version": version, "files": entries})
    catalog = {"base": base, "catalog": 1,
               "languages": [{"code": "xx", "name": "X", "native": "X", "pairs": listed}]}
    if change:
        change(catalog)
    json.dump(catalog, open(os.path.join(data, "translate.json"), "w"))
    return paths


def run_translate(code, packs):
    p = subprocess.run([PROGRAM, "translate", code, packs], env=env, capture_output=True, text=True, timeout=60)
    return p.returncode, p.stdout.strip().splitlines()


def read(path):
    if not os.path.exists(path):
        return None
    with open(path, "rb") as f:
        return f.read()


def pack(packs, pair):
    """{name: content} of a pair's directory, the marker included."""
    directory = os.path.join(packs, pair)
    if not os.path.isdir(directory):
        return {}
    return {n: read(os.path.join(directory, n)) for n in os.listdir(directory)}


def expected_pack(version, files):
    marker = f"catalog 1\nmodel {version}\n" + "".join(
        f"{name} {role} {len(content)}\n" for name, (role, content) in files.items())
    return {**{name: content for name, (role, content) in files.items()}, "version": marker.encode()}


def markers(packs):
    return [pair for pair in pairs if os.path.exists(os.path.join(packs, pair, "version"))]


def leftovers(packs, *endings):
    return [f"{pair}/{n}" for pair in pairs for n in pack(packs, pair) if n.endswith(endings)]


# A download.
packs = os.path.join(tmp, "packs")
one = pack_files("1.0")
publish_translate("1.0", one)
code, out = run_translate("xx", packs)
check(code == 0 and out[-1:] == ["done"], "translate xx", " | ".join(out))
check(any(line.startswith("progress ") for line in out) and "verifying" in out, "translate progress", " | ".join(out))
for pair in pairs:
    got = pack(packs, pair)
    check(got == expected_pack("1.0", one[pair]), f"{pair}: files and marker, nothing else", str(sorted(got)))
    if pair in markers(packs):
        times = {n: os.stat(os.path.join(packs, pair, n)).st_mtime_ns for n in got}
        check(times["version"] >= max(times.values()), f"{pair}: marker written last", str(times))

# An update replaces both directions.
two = pack_files("2.0")
publish_translate("2.0", two)
code, out = run_translate("xx", packs)
check(code == 0 and all(pack(packs, p) == expected_pack("2.0", two[p]) for p in pairs), "translate update",
      " | ".join(out))

# A file not as listed once unpacked, in the second direction: the old pack
# stays whole, in both.
three = pack_files("3.0")


def wrong_content(catalog):
    catalog["languages"][0]["pairs"][1]["files"][1]["sha256"] = "3" * 64


publish_translate("3.0", three, wrong_content)
code, out = run_translate("xx", packs)
check(code == 1 and out[-1:] == ["error checksum en-xx/lex.50.50.enxx.s2t.bin"], "wrong unpacked translation file",
      " | ".join(out))
check(all({n: c for n, c in pack(packs, p).items() if not n.endswith(".gz")} == expected_pack("2.0", two[p])
          for p in pairs), "old pack kept whole, no .part", str([sorted(pack(packs, p)) for p in pairs]))

# A damaged download: no marker, the bad file removed, the good ones kept
# and not fetched again.
packs = os.path.join(tmp, "packs-damaged")
paths = publish_translate("1.0", one)
bad = "en-xx/lex.50.50.enxx.s2t.bin"
good = Server.files[paths[bad]]
Server.files[paths[bad]] = good[:-1] + bytes([good[-1] ^ 1])
code, out = run_translate("xx", packs)
check(code == 1 and out[-1:] == [f"error checksum {bad}.gz"], "damaged translation file", " | ".join(out))
check(markers(packs) == [], "no marker after a damaged download", str(markers(packs)))
check(read(os.path.join(packs, bad + ".gz")) is None and leftovers(packs, ".part") == [], "damaged file removed",
      str(leftovers(packs, ".gz", ".part")))
Server.files[paths[bad]] = good
Server.requests.clear()
code, out = run_translate("xx", packs)
check(code == 0 and Server.requests == [(paths[bad], None)], "only the damaged file again",
      f"{Server.requests} {' | '.join(out)}")

# The connection drops half way: the second run asks for the rest.
packs = os.path.join(tmp, "packs-resume")
paths = publish_translate("1.0", one)
first_file = "xx-en/model.xxen.intgemm.alphas.bin"
Server.cut = {paths[first_file]}
code, out = run_translate("xx", packs)
check(code == 1 and out[-1:] and out[-1].startswith("error network"), "dropped connection", " | ".join(out))
part = read(os.path.join(packs, first_file + ".gz.part")) or b""
check(len(part) > 0 and markers(packs) == [], "half a file kept, no marker", str(len(part)))
Server.cut = set()
Server.requests.clear()
code, out = run_translate("xx", packs)
check(code == 0 and out[-1:] == ["done"], "translation resumed", " | ".join(out))
check(Server.requests[:1] == [(paths[first_file], f"bytes={len(part)}-")], "asked for the rest of the translation",
      str(Server.requests[:1]))
check(all(pack(packs, p) == expected_pack("1.0", one[p]) for p in pairs), "resumed pack")

# Not enough room: nothing is fetched.
packs = os.path.join(tmp, "packs-space")


def huge(catalog):
    catalog["languages"][0]["pairs"][0]["files"][0]["size"] = 10 ** 15


publish_translate("1.0", one, huge)
Server.requests.clear()
code, out = run_translate("xx", packs)
check(code == 1 and out[-1:] and out[-1].startswith("error space ") and int(out[-1].split()[2]) > 10 ** 15,
      "no room", " | ".join(out))
check(Server.requests == [] and markers(packs) == [], "nothing fetched without room", str(Server.requests))

# A file gone from the server: unavailable, and its part is of no use.
for status, what in ((404, "not found"), (410, "gone")):
    packs = os.path.join(tmp, f"packs-{status}")
    paths = publish_translate(str(status), one)
    missing = "en-xx/model.enxx.intgemm.alphas.bin"
    if status == 404:
        del Server.files[paths[missing]]
    else:
        Server.gone = {paths[missing]}
    os.makedirs(os.path.join(packs, "en-xx"))
    with open(os.path.join(packs, missing + ".gz.part"), "wb") as f:
        f.write(b"abc")
    code, out = run_translate("xx", packs)
    check(code == 1 and out[-1:] == [f"error unavailable {missing}.gz"], f"translation file {what}", " | ".join(out))
    check(markers(packs) == [] and leftovers(packs, ".part") == [], f"{what}: no marker, no part",
          str(leftovers(packs, ".part")))
    Server.gone = set()

# Not in the catalog, and catalogs that aren't accepted: nothing is written.
packs = os.path.join(tmp, "packs-refused")
publish_translate("1.0", one)
code, out = run_translate("zz", packs)
check(code == 1 and out == ["error unavailable"], "language not in translate.json", " | ".join(out))


def first_entry(key, value):
    return lambda catalog: catalog["languages"][0]["pairs"][0]["files"][0].__setitem__(key, value)


refused = {
    "a name with a slash": first_entry("name", "../evil"),
    "the marker's name": first_entry("name", "version"),
    "a name with a space": first_entry("name", "a b"),
    "an unknown role": first_entry("role", "other"),
    "no unpacked size": first_entry("size", 0),
    "a short hash": first_entry("sha256", "0"),
    "no path": first_entry("path", ""),
    "one direction only": lambda catalog: catalog["languages"][0]["pairs"].pop(),
    "another language's pair": lambda catalog: catalog["languages"][0]["pairs"][0].__setitem__("from", "../yy"),
    "another catalog format": lambda catalog: catalog.__setitem__("catalog", 2),
}
for what, change in refused.items():
    publish_translate("1.0", one, change)
    code, out = run_translate("xx", packs)
    check(code == 1 and out == ["error unavailable"], f"refused: {what}", " | ".join(out))
os.remove(os.path.join(data, "translate.json"))
code, out = run_translate("xx", packs)
check(code == 1 and out == ["error unavailable"], "no translate.json", " | ".join(out))
check(not os.path.exists(packs), "nothing written for a refused language")
p = subprocess.run([PROGRAM, "translate", "xx"], env=env, capture_output=True, text=True, timeout=60)
check(p.returncode == 2, "translate without a directory is a usage error", str(p.returncode))

server.shutdown()
print(f"{failures} failures" if failures else "all passed")
sys.exit(1 if failures else 0)
