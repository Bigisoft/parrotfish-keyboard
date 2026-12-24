#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 ccontino84
# SPDX-License-Identifier: LGPL-2.1-or-later
"""The catalog of translation language packs, data/translate.json: what
parrotfish-download accepts.

  translate-catalog.py build OUT.json   write it from Mozilla's model registry
                                        and Remote Settings (downloads every
                                        file once, about 2.5 GB)
  translate-catalog.py check CATALOG    is it well formed? (offline)
  translate-catalog.py head CATALOG     are all its files still there?

A language is in the catalog when it has a model both to and from English. Per
direction the model is the one Firefox releases for Android: the newest
Remote Settings record for Android if there is one, else the newest general
record, never a Nightly-only one. Its files are those of the registry entry
with the same model.
"""
import argparse
import concurrent.futures
import gzip
import hashlib
import json
import re
import sys
import time
import urllib.error
import urllib.request

REGISTRY = ("https://storage.googleapis.com/moz-fx-translations-data--303e-prod-translations-data"
            "/db/models.json")
REMOTE_SETTINGS = ("https://firefox.settings.services.mozilla.com/v1/buckets/main/collections"
                   "/translations-models-v2/records")
ANDROID = "env.appinfo.OS == 'Android'"
# The catalog's role for each of the registry's file types.
ROLES = {"model": "model", "lexicalShortlist": "lex", "vocab": "vocab", "srcVocab": "srcvocab",
         "trgVocab": "trgvocab"}
ROLE_SETS = [{"model", "lex", "vocab"}, {"model", "lex", "srcvocab", "trgvocab"}]
CODE = re.compile(r"[a-z]{2,3}(-[A-Z][a-z]{3})?")
HEX64 = re.compile(r"[0-9a-f]{64}")

# Files that differ from Remote Settings' and were looked at: path -> SHA-256
# of the unpacked file. Anything else that differs stops the build.
REVIEWED = {
    # en-zh-Hans: the model is Remote Settings' one, the shortlist is the one
    # of the model's own training run (Remote Settings has a longer one). The
    # Translation check workflow translates with it.
    "models/en-zh/llmaat_finetune10M_qe8_f2_ByQcSxGXQRqGi-UTxYE43g/exported/lex.50.50.enzh.s2t.bin.gz":
        "8575d8daa10e2dbff316dcdf8e1ce475357bcc2c92bdc63b736a2d5add22f681",
}

# code: (English name, the language's own name)
NAMES = {
    "af": ("Afrikaans", "Afrikaans"),
    "ar": ("Arabic", "العربية"),
    "az": ("Azerbaijani", "Azərbaycanca"),
    "be": ("Belarusian", "Беларуская"),
    "bg": ("Bulgarian", "Български"),
    "bn": ("Bengali", "বাংলা"),
    "bs": ("Bosnian", "Bosanski"),
    "ca": ("Catalan", "Català"),
    "cs": ("Czech", "Čeština"),
    "da": ("Danish", "Dansk"),
    "de": ("German", "Deutsch"),
    "el": ("Greek", "Ελληνικά"),
    "es": ("Spanish", "Español"),
    "et": ("Estonian", "Eesti"),
    "eu": ("Basque", "Euskara"),
    "fa": ("Persian", "فارسی"),
    "fi": ("Finnish", "Suomi"),
    "fr": ("French", "Français"),
    "gl": ("Galician", "Galego"),
    "gu": ("Gujarati", "ગુજરાતી"),
    "he": ("Hebrew", "עברית"),
    "hi": ("Hindi", "हिन्दी"),
    "hr": ("Croatian", "Hrvatski"),
    "hu": ("Hungarian", "Magyar"),
    "id": ("Indonesian", "Bahasa Indonesia"),
    "is": ("Icelandic", "Íslenska"),
    "it": ("Italian", "Italiano"),
    "ja": ("Japanese", "日本語"),
    "kn": ("Kannada", "ಕನ್ನಡ"),
    "ko": ("Korean", "한국어"),
    "lt": ("Lithuanian", "Lietuvių"),
    "lv": ("Latvian", "Latviešu"),
    "ml": ("Malayalam", "മലയാളം"),
    "mr": ("Marathi", "मराठी"),
    "ms": ("Malay", "Bahasa Melayu"),
    "nb": ("Norwegian Bokmål", "Norsk bokmål"),
    "nl": ("Dutch", "Nederlands"),
    "nn": ("Norwegian Nynorsk", "Norsk nynorsk"),
    "pl": ("Polish", "Polski"),
    "pt": ("Portuguese", "Português"),
    "ro": ("Romanian", "Română"),
    "ru": ("Russian", "Русский"),
    "sk": ("Slovak", "Slovenčina"),
    "sl": ("Slovenian", "Slovenščina"),
    "sq": ("Albanian", "Shqip"),
    "sr": ("Serbian", "Српски"),
    "sv": ("Swedish", "Svenska"),
    "ta": ("Tamil", "தமிழ்"),
    "te": ("Telugu", "తెలుగు"),
    "th": ("Thai", "ไทย"),
    "tl": ("Tagalog", "Tagalog"),
    "tr": ("Turkish", "Türkçe"),
    "ug": ("Uyghur", "ئۇيغۇرچە"),
    "uk": ("Ukrainian", "Українська"),
    "ur": ("Urdu", "اردو"),
    "vi": ("Vietnamese", "Tiếng Việt"),
    "zh-Hans": ("Chinese (simplified)", "简体中文"),
    "zh-Hant": ("Chinese (traditional)", "繁體中文"),
}


class Failed(Exception):
    pass


def request(url, method="GET"):
    """(body, headers) of url; tries three times unless the server says no."""
    for attempt in (1, 2, 3):
        try:
            req = urllib.request.Request(url, method=method, headers={"User-Agent": "parrotfish-download"})
            with urllib.request.urlopen(req, timeout=120) as response:
                if response.status != 200:
                    raise Failed(f"{response.status} {url}")
                return response.read(), response.headers
        except urllib.error.HTTPError as e:
            if e.code < 500 or attempt == 3:
                raise Failed(f"{e.code} {url}") from e
        except OSError as e:   # also URLError and timeouts
            if attempt == 3:
                raise Failed(f"{e} {url}") from e
        time.sleep(5 * attempt)


def read_json(source):
    if "://" not in source:
        with open(source, encoding="utf-8") as f:
            return json.load(f)
    body, headers = request(source)
    value = json.loads(body)
    following = headers.get("Next-Page")   # Remote Settings, a long list
    if following:
        value["data"] += read_json(following)["data"]
    return value


def version_key(record):
    """"3.0a1" < "3.0" < "3.1"."""
    m = re.fullmatch(r"(\d+)\.(\d+)(?:([ab])(\d+))?", record["version"])
    if not m:
        raise Failed(f"a version this tool can't order: {record['version']}")
    major, minor, pre, number = m.groups()
    return int(major), int(minor), pre or "z", int(number or 0)


def release_record(records):
    """The model record Firefox for Android uses, of one direction's."""
    models = [r for r in records if r["fileType"] == "model"]
    usable = ([r for r in models if r["filter_expression"] == ANDROID]
              or [r for r in models if not r["filter_expression"]])
    return max(usable, key=lambda r: (version_key(r), r["architecture"]), default=None)


def registry_entry(registry, source, target, record):
    """(entry, "") with the record's model, or (None, why not)."""
    same = []
    # The pair's own key first: nb's model is also listed as no's.
    for key in sorted(registry["models"], key=lambda k: (k != f"{source}-{target}", k)):
        same += [e for e in registry["models"][key]
                 if e["files"].get("model", {}).get("uncompressedHash") == record["decompressedHash"]]
    if not same:
        return None, "no registry entry with its model"
    for entry in same:
        if {ROLES.get(t) for t in entry["files"]} in ROLE_SETS:
            return entry, ""
    return None, "its registry entry lacks files"


def select(registry, records):
    """{code: {(from, to): (model record, registry entry)}} of the languages
    with both directions; prints the others."""
    by_direction = {}
    for r in records:
        by_direction.setdefault((r["sourceLanguage"], r["targetLanguage"]), []).append(r)
    codes = sorted({c for d in by_direction for c in d} - {"en"})
    chosen = {}
    for code in codes:
        pairs, why = {}, []
        for source, target in ((code, "en"), ("en", code)):
            record = release_record(by_direction.get((source, target), []))
            if record is None:
                why.append(f"{source}-{target}: no general or Android model")
                continue
            entry, problem = registry_entry(registry, source, target, record)
            if entry is None:
                why.append(f"{source}-{target} {record['version']}: {problem}")
                continue
            pairs[(source, target)] = (record, entry)
        if len(pairs) == 2:
            chosen[code] = pairs
        else:
            print(f"skipped {code}: {'; '.join(why)}")
    unnamed = [c for c in chosen if c not in NAMES]
    if unnamed:
        raise Failed(f"add the names of {', '.join(unnamed)} to NAMES")
    return chosen


def pinned_file(base, records, record, kind, listed):
    """The catalog's entry for one file: downloaded, unpacked and hashed."""
    path = listed["path"]
    name = path.rsplit("/", 1)[-1]
    if not name.endswith(".gz"):
        raise Failed(f"not a gzip file: {path}")
    name = name[:-len(".gz")]
    packed, _ = request(f"{base}/{path}")
    data = gzip.decompress(packed)
    digest = hashlib.sha256(data).hexdigest()
    if ROLES[kind] == "model" and digest != record["decompressedHash"]:
        raise Failed(f"{path} is not the registry's model")
    # Remote Settings' file of the same release and role: not of the same
    # name, which differs for some (hbsen in the registry, bsen there). Every
    # role of every released model has one.
    same = ("sourceLanguage", "targetLanguage", "version", "filter_expression")
    listed_there = [r for r in records
                    if r["fileType"] == ROLES[kind] and all(r[k] == record[k] for k in same)]
    if not listed_there:
        raise Failed(f"{name}: Remote Settings lists no {ROLES[kind]} to check {path} against")
    for r in listed_there:
        if (r["decompressedHash"], r["decompressedSize"]) != (digest, len(data)):
            if REVIEWED.get(path) != digest:
                raise Failed(f"{name}: the file at {path} is not the one Remote Settings lists")
            print(f"{name}: differs from Remote Settings, as reviewed")
    return {"name": name, "path": path, "role": ROLES[kind], "size": len(data), "sha256": digest,
            "gzSize": len(packed), "gzSha256": hashlib.sha256(packed).hexdigest()}


def build(args):
    registry = read_json(args.registry)
    records = read_json(args.remote_settings)["data"]
    base = (args.base or registry["baseUrl"]).rstrip("/")
    languages = []
    for code, pairs in select(registry, records).items():
        out = {"code": code, "name": NAMES[code][0], "native": NAMES[code][1], "pairs": []}
        for (source, target), (record, entry) in pairs.items():
            files = [pinned_file(base, records, record, kind, entry["files"][kind])
                     for kind in ROLES if kind in entry["files"]]
            out["pairs"].append({"from": source, "to": target, "architecture": record["architecture"],
                                 "version": record["version"], "files": files})
            size = sum(f["gzSize"] for f in files)
            print(f"{source}-{target}: {record['architecture']} {record['version']}, {size / 1e6:.1f} MB", flush=True)
        languages.append(out)
    catalog = {"base": registry["baseUrl"].rstrip("/"), "catalog": 1, "languages": languages}
    with open(args.out, "w", encoding="utf-8", newline="\n") as f:
        json.dump(catalog, f, ensure_ascii=False, indent=1)
        f.write("\n")
    print(f"{len(languages)} languages")


def require(ok, what):
    if not ok:
        raise Failed(what)


def size(value):
    return type(value) is int and value > 0


def check_file(f, where):
    name, path = f["name"], f["path"]
    require(re.fullmatch(r"[A-Za-z0-9_-][A-Za-z0-9._-]*", name) and name != "version", f"{where}: bad name {name!r}")
    require(re.fullmatch(r"[A-Za-z0-9._/-]+", path) and not path.startswith("/") and ".." not in path
            and path.endswith(f"/{name}.gz"), f"{where}: bad path {path!r}")
    require(size(f["size"]) and size(f["gzSize"]), f"{where} {name}: bad size")
    require(HEX64.fullmatch(f["sha256"]) and HEX64.fullmatch(f["gzSha256"]), f"{where} {name}: bad hash")
    require("mirror" not in f or f["mirror"].startswith("https://"), f"{where} {name}: mirror is not https")


def check_catalog(c):
    require(c["catalog"] == 1, "catalog is not 1")
    require(c["base"].startswith("https://") and not c["base"].endswith("/"), "base is not an https URL")
    codes = [l["code"] for l in c["languages"]]
    require(codes and codes == sorted(set(codes)), "languages are not sorted by code, each once")
    for language in c["languages"]:
        code = language["code"]
        require(CODE.fullmatch(code) and code != "en", f"bad code {code!r}")
        require(language["name"] and language["native"], f"{code}: no name")
        directions = sorted((p["from"], p["to"]) for p in language["pairs"])
        require(directions == sorted([(code, "en"), ("en", code)]), f"{code}: not one pair each way with English")
        for pair in language["pairs"]:
            where = f"{pair['from']}-{pair['to']}"
            require(pair["architecture"] and pair["version"], f"{where}: no architecture or version")
            roles = sorted(f["role"] for f in pair["files"])
            require(roles in [sorted(s) for s in ROLE_SETS], f"{where}: roles {roles}")
            names = [f["name"] for f in pair["files"]]
            require(len(names) == len(set(names)), f"{where}: two files with one name")
            for f in pair["files"]:
                check_file(f, where)


def load_catalog(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def check(args):
    try:
        check_catalog(load_catalog(args.catalog))
    except (KeyError, TypeError, AttributeError, ValueError) as e:
        raise Failed(f"not the catalog's shape: {type(e).__name__} {e}") from e


def head(args):
    c = load_catalog(args.catalog)
    urls = [f"{c['base']}/{f['path']}" for l in c["languages"] for p in l["pairs"] for f in p["files"]]

    def missing(url):
        try:
            request(url, "HEAD")
            return None
        except Failed as e:
            return str(e)

    with concurrent.futures.ThreadPoolExecutor(8) as pool:
        gone = [m for m in pool.map(missing, urls) if m]
    print(f"{len(urls) - len(gone)} of {len(urls)} files there")
    require(not gone, "files the catalog pins are gone:\n" + "\n".join(gone))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    b = commands.add_parser("build")
    b.add_argument("out")
    b.add_argument("--registry", default=REGISTRY, help="URL or file")
    b.add_argument("--remote-settings", default=REMOTE_SETTINGS, help="URL or file")
    b.add_argument("--base", help="download the files from here instead of the registry's baseUrl "
                                  "(the catalog keeps the registry's)")
    b.set_defaults(run=build)
    for name, function in (("check", check), ("head", head)):
        p = commands.add_parser(name)
        p.add_argument("catalog")
        p.set_defaults(run=function)
    args = parser.parse_args()
    try:
        args.run(args)
    except (Failed, OSError) as e:
        print(f"translate-catalog: {e}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
