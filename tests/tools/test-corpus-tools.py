#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 ccontino84
# SPDX-License-Identifier: LGPL-2.1-or-later
#
# tools/data/corpus-ngrams.py and corpus-forms.py on small made-up
# archives: test-corpus-tools.py SOURCE_DIR
import gzip
import importlib.util
import io
import os
import pathlib
import subprocess
import sys
import tarfile
import tempfile
import unittest

SOURCE = pathlib.Path(sys.argv.pop(1))
TOOLS = SOURCE / "tools" / "data"
ROOT = """<teiCorpus><teiHeader><profileDesc><langUsage>
<language ident="nb" xml:lang="nb">Norsk bokmål</language>
<language ident="nb" xml:lang="en">Norwegian bokmål</language>
<language ident="nn" xml:lang="nb">Norsk nynorsk</language>
</langUsage></profileDesc></teiHeader></teiCorpus>"""
META = "Text_ID\tID\tTitle\tLang\n"


def archive(path, files):
    with tarfile.open(path, "w:gz") as tar:
        for name, text in files.items():
            data = text.encode("utf-8")
            info = tarfile.TarInfo(name)
            info.size = len(data)
            tar.addfile(info, io.BytesIO(data))


def words(path):
    with open(path, encoding="utf-8") as fh:
        return {l.split("\t")[0]: int(l.split("\t")[1]) for l in fh}


def pairs(path):
    with open(path, encoding="utf-8") as fh:
        return {l.split("\t")[0] for l in list(fh)[1:]}


class CorpusNgrams(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = pathlib.Path(self.tmp.name)

    def tearDown(self):
        self.tmp.cleanup()

    def ngrams(self, *args):
        subprocess.run([sys.executable, "-I", str(TOOLS / "corpus-ngrams.py"), str(self.dir / "out"), *map(str, args)],
                       check=True, capture_output=True)
        return self.dir / "out"

    def test_speech_lang(self):
        a = self.dir / "ParlaMint-NO.tgz"
        archive(a, {"ParlaMint-NO.TEI/ParlaMint-NO.xml": ROOT,
                    "ParlaMint-NO.txt/2020/d-meta.tsv": META + "d\td.u1\tt\tNorsk bokmål\nd\td.u2\tt\tNorsk nynorsk\n",
                    "ParlaMint-NO.txt/2020/d.txt": "d.u1\tVi kan ikke vente.\nd.u2\tEg kan ikkje vente.\n"})
        out = self.ngrams(a, "--speech-lang", "nb")
        self.assertEqual(set(words(out / "words.tsv")), {"vi", "kan", "ikke", "vente"})
        self.assertEqual(words(out / "other-words.tsv"), {"eg": 1, "kan": 1, "ikkje": 1, "vente": 1})

    def test_comma_below(self):
        a = self.dir / "ron_news_1M.tar.gz"
        archive(a, {"ron_news_1M/ron_news_1M-sentences.txt": "1\tŞi ţara şi oraşul.\n2\tAici e casa.\n"})
        test = self.dir / "test.txt"
        test.write_text("Aici e casa.\n", encoding="utf-8")
        out = self.ngrams(a, "--comma-below", "--exclude", test)
        self.assertEqual(set(words(out / "words.tsv")), {"și", "țara", "orașul"})
        # A test sentence written with the cedilla is left out too.
        test.write_text("Şi ţara şi oraşul.\n", encoding="utf-8")
        out = self.ngrams(a, "--comma-below", "--exclude", test)
        self.assertEqual(set(words(out / "words.tsv")), {"aici", "e", "casa"})

    def test_greek_question_mark(self):
        a = self.dir / "ell_news_1M.tar.gz"
        archive(a, {"ell_news_1M/ell_news_1M-sentences.txt": "1\tΤι κάνεις; Καλά είμαι.\n2\tΤι κάνεις; Καλά είμαι!\n"})
        self.assertNotIn("κάνεις καλά", pairs(self.ngrams(a) / "pairs.tsv"))

    def test_pairs_in_parts(self):
        spec = importlib.util.spec_from_file_location("ngrams", TOOLS / "corpus-ngrams.py")
        ngrams = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(ngrams)
        text = [["a", "b", "c", "a", "b"], ["b", "c", "a"], ["c", None, "a", "b"]] * 3
        out = {}
        for limit in (1, 100):
            ngrams.PART_PAIRS = limit
            d = self.dir / str(limit)
            counts = ngrams.count(iter(text), d / "parts")
            if limit == 1:
                self.assertGreater(len(counts[4]), 1)
            ngrams.write(d, *counts)
            out[limit] = (d / "pairs.tsv").read_bytes()
        self.assertEqual(out[1], out[100])
        self.assertIn(b"a b\t9\t9\n", out[1])


class CorpusForms(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = pathlib.Path(self.tmp.name)
        with gzip.open(self.dir / "list.gz", "wt", encoding="utf-8") as fh:
            fh.write("dictionary=main:xx\n")
            for w, f in (("râu", 150), ("casa", 200), ("mare", 120), ("ikke", 180)):
                fh.write(f" word={w},f={f},flags=,originalFreq={f}\n")
        (self.dir / "rules").mkdir()
        (self.dir / "rules" / "xx.rules").write_text(
            "respell (?<=[a-zăâîșț])î(?=[a-zăâîșț]) â lower list\n", encoding="utf-8")
        counts = {"casa": 9000, "mare": 3000, "râu": 5000, "ikke": 8000, "rîu": 400, "înger": 300,
                  "ikkje": 300, "byane": 200, "vegen": 250}
        with open(self.dir / "words.tsv", "w", encoding="utf-8") as fh:
            for w, c in counts.items():
                fh.write(f"{w}\t{c}\t{c}\t0\t\n")

    def tearDown(self):
        self.tmp.cleanup()

    def forms(self, *args):
        out = self.dir / "xx.forms"
        subprocess.run([sys.executable, "-I", str(TOOLS / "corpus-forms.py"), str(self.dir / "words.tsv"),
                        str(self.dir / "list.gz"), str(self.dir / "rules"), "xx", str(out), *map(str, args)],
                       check=True, capture_output=True)
        return {l.split("\t")[0] for l in out.read_text(encoding="utf-8").splitlines() if not l.startswith("#")}

    def test_old_spelling(self):
        found = self.forms()
        self.assertNotIn("rîu", found)
        self.assertIn("înger", found)

    def test_other_text(self):
        (self.dir / "other.tsv").write_text("ikkje\t5000\nikke\t20\nvegen\t30\nbyane\t2000\ncasa\t10\n", encoding="utf-8")
        found = self.forms("--other-text", self.dir / "other.tsv")
        self.assertEqual(found & {"ikkje", "byane", "vegen"}, {"vegen"})


if __name__ == "__main__":
    unittest.main()
