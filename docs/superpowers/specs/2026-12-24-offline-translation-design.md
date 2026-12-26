<!--
SPDX-FileCopyrightText: 2026 ccontino84
SPDX-License-Identifier: LGPL-2.1-or-later
-->

# Offline translation while typing - design

Status: design and feasibility check, nothing implemented, nothing committed.
Target: the Bigisoft fork of the Parrotfish keyboard (branch bigisoft-test, 1.6.2.1), Jolla Phone 2026, Sailfish OS 5.2, aarch64.
Date: 2026-12-24.

## 1. Summary

- It works. Mozilla's translation engine (Bergamot, from the mozilla/translations repository) was cross-compiled for aarch64 and run on the phone with Mozilla's current English to German model. Model load takes about 0.1 s, a chat-length sentence translates in 40 to 80 ms on one big core, memory stays near 120 MB (about 210 MB when pivoting through English).
- Recommended shape: a separate helper program `parrotfish-translate`, started by the keyboard as a child process and spoken to over its stdin and stdout, exactly like the existing voice and pinyin helpers. Not D-Bus: the keyboard has no D-Bus service, no systemd unit and no socket today, and its README promises "no system services". The helper is cut off from the network by seccomp and exits after an idle minute.
- Language packs are listed in a new settings page and fetched by the existing downloader program from Mozilla's public bucket, pinned by size and SHA-256 in a catalog shipped with the keyboard.
- The largest piece of work is not the engine. It is the strip on the keyboard: no panel today captures typed keys into its own text, so key input has to be redirected cleanly.

## 2. Intent

Let the user write in one language and have the app's field receive another, without leaving the keyboard and without anything typed leaving the phone. The model is Gboard's translate strip, minus the online service.

## 3. Goals

1. Translate what is typed in a strip above the keys; put the translation into the app's field.
2. Fully offline at translation time: no network use, no account, no API key.
3. The user chooses which languages to store: a settings list with sizes, progress, delete.
4. Any installed language to any other installed language (pivot through English when no direct model exists; today no direct non-English model exists at all).
5. The keyboard stays as light and as crash-proof as it is now when translation is not in use, and nearly so when it is.
6. Built and packaged by the fork's GitHub Actions like every other part.

## 4. Non-goals (v1)

- Translating text already in the field, translating received messages, voice translation.
- Detecting the source language automatically.
- Typing the source text with the pinyin (Chinese) handler. Translating into or out of Chinese works as far as the user can type the source with a Latin, Cyrillic or Greek layout; a Chinese source typed in the strip is a later step.
- armv7hl. Like voice and pinyin, the feature is aarch64 only.
- Quality estimation, alternative translations, formality switches, a history of translations.
- Models from anyone but Mozilla.

## 5. Anti-goals (must never happen)

- Anything typed leaving the phone. The helper must be unable to open a network socket; the keyboard plugin must still pass `tests/no-network.py`.
- The keyboard freezing while a model loads or a sentence translates. All engine work is in another process; the keyboard only sends a line and later receives a line.
- The keyboard crashing because the engine crashed, ran out of memory or met a damaged model file.
- A model staying in memory for hours after a single use.
- Translation text being typed into a password field, or a half-finished translation being left in an app's field without the user asking for it.
- A download starting without the user asking, or a file being accepted that the shipped catalog does not list.
- Silent mobile-data use for packs (same policy as today: warn, do not block).

## 6. What was verified

### 6.1 Measured on the phone

Test binary: mozilla/translations `inference/` at commit 69c16b7 (2026-11-18, Bergamot v0.6.0, Marian fork v1.9.56), cross-compiled on the PC with zig 0.13 (clang 18) for aarch64-linux-gnu, ruy as the matrix backend, 8-bit model (`gemm-precision: int8shiftAlphaAll`), beam 1, same engine options Firefox uses. Stripped binary: 7.4 MB, needs only glibc. Models: en-de and es-en, "base-memory" variant, version 3.0, downloaded from Mozilla and verified. Run as the normal user from /tmp, removed afterwards. The phone was busy during the test (load average 14, a remote desktop session was running), so quiet-phone numbers should be the same or better.

| What | One thread, big cores | Notes |
|---|---|---|
| Model load (37 MB on disk) | 97 to 106 ms | file already in the page cache (tmpfs); first read from flash not measured |
| Memory after load | 49 MB resident | |
| "Thanks, see you tomorrow." (25 bytes) | 37 to 39 ms | |
| 68-byte sentence, first request | 176 to 212 ms | includes one-time warm-up |
| same sentence afterwards | 75 to 81 ms | |
| 145-byte sentence | 140 to 153 ms | |
| Typing simulation (retranslate the growing sentence at each word end, 15 requests) | mean 44 to 49 ms, worst 74 to 103 ms | |
| Memory while translating | 119 MB resident, 184 MB peak | |
| Pivot es -> en -> de, two models loaded | load 106 + 109 ms; 72 ms short sentence, 153 ms for 57 bytes; typing mean 99 ms, worst 176 ms | |
| Pivot memory | 211 MB resident, 277 MB peak | |
| Same test on the small cores only | load 343 ms, sentences 160 to 570 ms, typing mean 179 ms | worst case if the scheduler keeps it off the big cores |
| Not pinned at all | same as big cores | the scheduler moved it to a big core by itself |
| 2 and 4 worker threads | no faster for one request, memory 231 MB and 453 MB | so: one worker |

Translations were correct German ("Ich werde in zehn Minuten dort sein, kannst du mich am Eingang erwarten?").

### 6.2 Verified on the PC and the web

- Engine licence: MPL-2.0 (bergamot code), Marian MIT, sentencepiece and ruy Apache-2.0, ssplit-cpp Apache-2.0, simd_utils and cpuinfo BSD-2-Clause, pcre2 BSD.
- Engine status: browsermt/bergamot-translator (the original) had its last commit in May 2024. Mozilla now keeps its own copy of the engine and of Marian inside mozilla/translations under `inference/`; that copy is active and is what Firefox ships (as WebAssembly, on desktop and Android). Its Marian fork has a native ARM path (ruy plus simd_utils, switched on automatically for ARM targets).
- Native ARM is not something Mozilla builds itself. Two small defects showed up and are easy to patch: the translator sources do not receive Marian's ARM compile definitions (build fails until they are added to that target), and the bundled PCRE2 sub-build is awkward (use the system libpcre2-8, which the phone has). A third (a variable-length-array warning treated as an error) is specific to clang 18.
- Prior art on Sailfish: Speech Note (harbour-dsnote) ships Bergamot translation with the Firefox models on Sailfish aarch64, built with the Sailfish SDK from browsermt/bergamot-translator plus an 840-line patch, and serves the models from its own Hugging Face mirror marked MPL. So the engine is known to build with the Sailfish toolchain. On Android, the F-Droid app "Offline Translator" (dev.davidv.translator) does the same with arm64 builds.
- Models, where and how:
  - Mozilla states in the mozilla/translations README: "The trained models are hosted in a public Google Cloud Storage bucket ... The model files are distributed under the MPL 2.0 license." The old mozilla/firefox-translations-models repository was archived on 2025-12-15.
  - Registry: `https://storage.googleapis.com/moz-fx-translations-data--303e-prod-translations-data/db/models.json` (regenerated daily). Per pair: architecture, release status, quality metrics, file paths such as `models/en-de/<training run>/exported/model.ende.intgemm.alphas.bin.gz`, and for the model file its uncompressed size and SHA-256. Files are gzip, served with Range support.
  - Firefox's own channel: Remote Settings, `https://firefox.settings.services.mozilla.com/v1/buckets/main/collections/translations-models-v2/records` (zstd files on `https://firefox-settings-attachments.cdn.mozilla.net/<location>`; each record has compressed and uncompressed size and SHA-256, version, architecture and a filter such as "Android only"). The older collection `translations-models` holds uncompressed files.
  - Both channels carry the same bytes: for en-de the three files from the bucket decompress to exactly the hashes Remote Settings lists; 126 of 133 Remote Settings model hashes appear in the bucket registry.
- Languages today (Remote Settings v2): 58 languages besides English, every one in both directions with English, no direct pair between two non-English languages. af ar az be bg bn bs ca cs da de el es et eu fa fi fr gl gu he hi hr hu id is it ja kn ko lt lv ml mr ms nb nl pl pt ro ru sk sl sq sr sv ta te th tl tr ug uk ur vi zh-Hans zh-Hant (nn -> en exists only for Nightly).
- Sizes per language (both directions together): "tiny" models 28 to 30 MB to download and about 44 MB on disk; "base-memory" models 47 to 51 MB to download and 72 to 74 MB on disk; Japanese, Korean and Chinese about 71 MB and 101 to 106 MB. Everything together: about 2.5 GB to download.
- Use by third parties: no Mozilla text was found that forbids or explicitly permits other programs downloading from either place. The bucket is documented as public, the files are MPL-2.0, and other open-source apps download or mirror them. Remote Settings is Firefox's own delivery service and its terms do not speak of other clients. The bucket is therefore the better-founded source.

### 6.3 Inferred, not tested

- Building the engine inside the Sailfish SDK container used by `release.yml` (coderus/sailfishos-platform-sdk-aarch64:5.1.0.11, `mb2`). Docker on the PC runs Windows containers, and switching it is a lasting change, so this was not run. Speech Note proves the principle; the repo's own pinyin helper already compiles a sizeable C++ dependency (libime, kenlm) the same way. Expect 15 to 30 extra minutes in the aarch64 release job unless the engine build is cached.
- Speed when compiled for the plain armv8-a baseline (the test used `-mcpu=cortex_a76`). ruy picks its dot-product kernels at run time, so the hot path should be the same.
- First load from flash instead of tmpfs: 37 MB, expected well under half a second.
- Whether Mozilla keeps old training-run folders in the bucket forever (see 12.3).

## 7. Constraints

- QML on Qt 5.6 (`tools/qt56-scan.sh` bans modern JavaScript); the keyboard is a plugin inside maliit-server and also loads in the Settings app.
- `tests/no-network.py`: the plugin may not reference any Qt network class, QLocalSocket included, and QML under handler/, layouts/, plugin/ may not contain an http URL. So talking to a helper means QProcess pipes.
- README promises that a new feature must keep: "Nothing leaves the phone", "The keyboard itself never connects to the internet", downloads only from the settings and only files "this version lists, checked by SHA-256", "No root, no extra permissions ... no system services", "No system file is changed".
- Not a Harbour app; installed as an RPM from the fork's GitHub releases. Chum builds are offline and already leave voice and pinyin out; translation follows them.
- Memory: the phone has 12 GB, but other Sailfish devices have 4 to 6 GB. One worker thread, one or two models, idle exit.
- Storage: packs live in the user's home, 44 to 106 MB per language.
- Android app fields (App Support): no cursor keys, surrounding text arrives late and only before the cursor, some apps ignore a replacing commit or an empty commit, Backspace is dropped in some cases. Live rewriting of text in such a field is the riskiest operation the keyboard can attempt.
- Height: panels today replace the key rows. A strip above visible keys is new; only the tool row adds height in a comparable way, and landscape height is capped by `KeySettings.keyHeight()`.
- Licences: the project is LGPL-2.1-or-later and REUSE-compliant; Apache-2.0 code linked into the voice helper already made that one binary LGPL-3.0-or-later.

## 8. Approaches considered

### 8.1 Where the engine runs

| Option | For | Against |
|---|---|---|
| A. Child helper over stdin/stdout (recommended) | Identical to voice and pinyin: `HelperProcess` gives lazy start, 2 s reply timeout, restart back-off, crash isolation, logs; `helper::serve` gives idle exit; `helper::denyNetwork` gives the seccomp cut-off; a stand-in helper pattern exists for tests. No new mechanism, no new promise broken. | The helper belongs to the keyboard process, so another app cannot use it (not wanted anyway). |
| B. D-Bus service with a systemd user unit or D-Bus activation (the original proposal) | Could serve other apps; lifetime independent of maliit. | New moving parts the project deliberately avoids (service files, bus name, activation), contradicts "no system services", the plugin would need D-Bus code and tests, any app on the session bus could send text to it. sfpulse needs D-Bus because several programs talk to it; here only the keyboard does. |
| C. Engine inside the plugin (in maliit-server) | No process boundary, lowest latency. | A crash, an out-of-memory kill or a hang takes the keyboard with it; 7 MB more code and 120 to 280 MB in the keyboard process; cannot be sandboxed from the network separately; cannot be freed by exiting. Rejected. |
| D. WebAssembly build as Firefox uses, run in a JS engine | Mozilla's exact artifact. | No suitable runtime in Qt 5.6 QML; slower; rejected. |
| E. A different engine (CTranslate2 + OPUS models, slimt) | slimt is a smaller reimplementation. | Not the user's decision; slimt is a one-person project and unproven on the v3 models. Rejected, noted as a fallback if the Marian build proves unmaintainable. |

Recommendation: A. It confirms the "separate helper" idea and changes only the transport, from D-Bus to the pipe protocol the keyboard already has.

### 8.2 Which engine source

- Mozilla's `inference/` directory, pinned to one commit, with a small patch file kept in the repo (recommended). It is the code that matches the current models and it has the ARM path.
- browsermt/bergamot-translator plus Speech Note's patch: proven on Sailfish, but unmaintained upstream and a much larger patch.

### 8.3 Where packs come from

| Option | For | Against |
|---|---|---|
| 1. Mozilla's bucket, catalog pinned in the package (recommended) | Documented as public and MPL; gzip, which the downloader already handles (same shape as `data/chinese.json`: name, size, sha256, gzSize, gzSha256); paths are per training run and look immutable; keeps the README promise word for word. | A new or improved Mozilla model reaches users only with a keyboard update; if Mozilla removes an old folder the pack cannot be downloaded until the catalog is refreshed. Lexical shortlist and vocabulary have no hash in Mozilla's registry, so the catalog tool computes them (and cross-checks with Remote Settings). |
| 2. Remote Settings, catalog pinned | Hashes for every file come from Mozilla. | zstd (a new dependency for the downloader); attachment names are random and tied to records that Mozilla replaces; it is Firefox's private delivery channel. |
| 3. Either source, catalog fetched live | Always current. | Breaks "accepts only the files this version lists"; trust rests on TLS alone unless Remote Settings signatures are verified, which is a project of its own. |
| 4. Mirror on the fork's GitHub releases | Fully under our control, never disappears, same pattern as dictionaries. | 2.5 GB to host and keep in step; we become a redistributor (allowed under MPL-2.0, with notices); not what was asked. |

Recommendation: 1, with the catalog format allowing a second URL per file so that option 4 can be added later as a fallback without a format change.

## 9. Design

### 9.1 Parts

```
Settings app                              maliit-server (keyboard plugin)
  ParrotfishTranslate.qml                   TranslateStrip.qml, TranslateBarButton.qml
  TranslatePacks (C++ singleton)            Translator (C++ singleton)
        |  QProcess                               |  QProcess, stdin/stdout lines
        v                                         v
  parrotfish-download translate CODE        parrotfish-translate PACKS_DIR [IDLE]
        |  https (Mozilla bucket)                 |  seccomp: no network
        v                                         v
  ~/.local/share/parrotfish-keyboard/translate/<src>-<tgt>/   (read only by the helper)
```

New directory `translate/` in the repo (helper, fetch-deps.sh, build-deps.sh, patch, licences), mirroring `cjk/`. New CMake option `PARROTFISH_TRANSLATE` (ON only for aarch64 release builds, like voice and pinyin) and `PARROTFISH_TRANSLATE_UI` (so that checks.yml and the emulator build the QML with a stand-in helper).

### 9.2 The helper `parrotfish-translate`

- Plain C++17, no Qt. Links `parrotfish-helper-common` (protocol, sandbox) and the static engine. Installed to `/usr/libexec/parrotfish-keyboard-translate/` (its own directory because its licence differs, as voice does).
- Start: `parrotfish-translate PACKS_DIR [IDLE_SECONDS]`. First action: `helper::denyNetwork()`. Unlike the existing helpers, which only log when the sandbox cannot be set up, this one refuses to run (exit code 2, "cannot run"): text the user types is its input, so the guarantee is not optional.
- One engine service with one worker thread, cache of a few hundred sentences (so a long text retyped word by word only recomputes the sentence being edited), `workspace` sized down from Firefox's 128 MB if measurements allow.
- Models are opened on first use of a pair and kept until exit. Before opening, the pack's `version` marker must exist (it is written last by the downloader), and file sizes must match the marker; a pack that fails this is reported, not opened.
- Idle: no request for IDLE_SECONDS (default 60, counted with CLOCK_BOOTTIME as the other helpers do) and the process exits, which returns all memory. Starting again costs about 0.1 s per model, so there is no reason to hold models longer. It also exits on stdin EOF (keyboard gone).
- Scheduling: no pinning needed (measured); normal priority.

Protocol (the existing one: one tab-separated, escaped line per message; request `SESSION SEQ COMMAND ARGS`, reply lines ending with `.`):

| Request | Reply |
|---|---|
| `prepare FROM TO` | `ok` at once; later a notice `model loading FROM TO`, then `model ready FROM TO` or `model failed FROM TO REASON` (missing, damaged, memory) |
| `translate FROM TO TEXT` | `ok TEXT` or `error REASON`. A newer translate request replaces any that has not started; the plugin ignores replies whose SEQ is not the latest. |
| `forget` | drops the sentence cache (called when the strip closes, so typed text does not linger) |
| `quit` | `bye` |

FROM and TO are pack language codes. The helper decides the route: direct model if `FROM-TO` exists, otherwise `FROM-en` then `en-TO` through the engine's own pivot call (measured above). If either leg is missing: `error unsupported`.

The plugin's default 2 s reply timeout does not suit this: a request covers a cold model load plus the whole translation of up to 1000 characters (twice through English), so the translator gives its requests 15 s (ruling 25; the slowest measured short request was 0.37 s). For safety the strip caps the source text (for example 1000 characters, the same cap the keyboard uses for field context) and the helper translates only on request, never in the background.

### 9.3 Plugin side

`plugin/src/translator.{h,cpp}`, singleton `Translator` registered in `plugin.cpp`:

- Properties: `available` (helper installed and at least one pack), `languages` (installed codes plus `en` once any pack exists), `from`, `to` (stored in dconf `/apps/parrotfish-keyboard/translate-from` and `-to`), `state` (`""`, `loading`, `working`, `failed`), `error`, `source`, `result`.
- Methods: `prepare()`, `translate(text)`, `swap()`, `clear()`.
- Watches dconf `/apps/parrotfish-keyboard/translate-changed`, which the settings side bumps after a pack is installed or removed (same trick as `dictionaries-changed`), then rescans the packs directory and stops the helper so it does not hold a deleted file.
- Uses `HelperProcess` with log name `translate.log`; no restart loop after a crash (as voice: started again on next use); after every `started()` resends nothing but the pending request.
- No network symbols, so `tests/no-network.py` keeps passing unchanged.

### 9.4 Packs: catalog, download, storage

Catalog `data/translate.json`, shipped in the package, produced by a new script `tools/translate-catalog.py` that reads Mozilla's registry and Remote Settings, picks one model per direction, downloads each file once, and writes sizes and hashes. Run by hand or by a manual workflow (like `languages.yml`), its output reviewed and committed.

```
{ "base": "https://storage.googleapis.com/moz-fx-translations-data--303e-prod-translations-data",
  "catalog": 1,
  "languages": [
    { "code": "de", "name": "German", "native": "Deutsch",
      "pairs": [
        { "from": "de", "to": "en", "architecture": "base-memory", "version": "3.0",
          "files": [ { "name": "model.deen.intgemm.alphas.bin", "path": "models/de-en/<run>/exported/model.deen.intgemm.alphas.bin.gz",
                       "role": "model", "size": 31561787, "sha256": "...", "gzSize": 22900000, "gzSha256": "..." },
                     { "role": "lex", ... }, { "role": "vocab", ... } ] },
        { "from": "en", "to": "de", ... } ] } ] }
```

Notes on the catalog:
- Model choice per direction: the one Firefox releases for Android where a separate Android record exists, otherwise the general release record (today "base-memory" for 75 directions, "tiny" for 43). Nightly-only records are left out.
- Japanese, Korean and Chinese pairs have separate source and target vocabularies (roles `srcvocab`, `trgvocab`); the helper's config builder handles both shapes.
- A pack is a language: both directions with English. English itself needs no pack.

Downloader: new mode `parrotfish-download translate CODE PACKS_DIR` in `downloader/main.cpp`, reusing what is there: free-space check before starting (needs the uncompressed size plus the compressed size), HTTP Range resume into `.part`, gunzip, SHA-256 of both the compressed and the uncompressed file, progress lines, the completion marker `version` written last, error words `space`, `network`, `checksum`, `write`, `unavailable`. On a checksum failure the partial files are deleted. It accepts only what the shipped catalog lists.

Storage: `~/.local/share/parrotfish-keyboard/translate/<from>-<to>/` holding the three or four files and `version` (catalog version, model version, file sizes). Removing a language deletes both directories and bumps `translate-changed`.

Plugin side for the settings: `plugin/src/translatepacks.{h,cpp}`, modelled on `LanguageDownloads` (a queue, one download at a time, `jobs` map code -> state, error, received, total; `download`, `cancel`, `remove`). As today, a download lives as long as the Settings app is open; a partial file is kept and resumed.

Updates: when a newer keyboard ships a catalog with a newer model for an installed language, the page shows it under "Updates" (as dictionaries do); nothing is fetched by itself.

### 9.5 Settings, as the user meets it

Entry in the keyboard's settings section: a row "Translation" with the count of installed languages, opening `settings/ParrotfishTranslate.qml`.

```
  Translation
  ---------------------------------------------
  Translate while you type, on the phone.
  Nothing you type is sent anywhere.

  Installed                           146 MB
    German                 74 MB          [on]
    Spanish                74 MB          [on]
        (long press: Delete)

  Download
    Afrikaans              50 MB           (v)
    Arabic                 49 MB           (v)
    Bulgarian   12 of 48 MB  ======-----   (x)
    Catalan                49 MB           (v)
    ...
    Chinese (simplified)   72 MB           (v)

  English is included with any language.
  Models by Mozilla (Firefox Translations), MPL 2.0.
```

- Sorted by name in the UI language; the size shown is the download size before and the disk size after.
- Tap starts the download; on mobile data the first tap warns and the second starts it (the existing `ParrotfishMobileData` rule).
- A running row shows received and total and a stop icon; "Checking..." while hashing.
- Errors appear in the row: "No connection. Tap to continue", "Not enough space (needs 130 MB)", "The file did not match and was removed", "No longer available: update the keyboard".
- Delete through the context menu with the usual remorse timer.
- A search field at the top if 58 rows prove tedious (cheap to add; SearchField exists in Silica).

### 9.6 The keyboard, as the user meets it

A translate button joins the bar buttons (emoji, clipboard, edit) and the tool row list (`tools.js` ids gains `translate`). Without any pack the button shows the bar hint "Download a language in the settings: Translation" and does nothing else. In password fields the button is disabled.

Portrait, strip open (keys stay visible, the strip adds two rows above the bar):

```
+--------------------------------------------------+
| English v    <->    German v                  X  |   languages, swap, close
| I will be there in ten min|                 [OK] |   what you type
| Ich werde in zehn Minuten dort sein          ... |   translation (see below)
+--------------------------------------------------+
| there   the   then                     [bar]     |   word suggestions for the source
| q  w  e  r  t  y  u  i  o  p                     |
| ...                                              |
```

Landscape (height is scarce): one row, language codes instead of names, the translation shown in place of the word suggestions.

```
| EN <-> DE | I will be there in ten min|   -> Ich werde in zehn Min...  [OK] X |
```

Behaviour:
- Opening the strip commits the word being typed into the app (as the edit panel does with `cursorSlideBegin`), then typing goes to the strip's text. Suggestions, autocorrect, swipe typing, delete gestures and paste act on the strip's text.
- From and To open a small list of installed languages (plus English). Swap exchanges them. The last choice is remembered.
- Translation runs when a word ends (space, punctuation) at once, and otherwise after a pause of about 350 ms. With 40 to 150 ms per request this feels immediate; the pause exists to save battery, not because the engine is slow.
- While the first model loads (about 0.1 to 0.3 s) the translation line shows a busy indicator.
- OK (and the Enter key while the strip has text) puts the translation into the field and empties the strip, which stays open for the next message. Enter with an empty strip goes to the app, so "Enter, Enter" translates and sends.
- X closes the strip. Text still in it: the translation is inserted if "live" mode had already shown it in the field, otherwise it is dropped after the standard remorse hint (open question 3).
- Leaving the field, hiding the keyboard or switching apps closes the strip and tells the helper to forget its cache.

Where the translation appears while typing, in two steps:
- Step 1 (ships first): always in the strip's own translation line, inserted into the field once on OK. One plain commit is the operation every field handles well, Android apps and terminals included.
- Step 2 (after device testing): in native Sailfish fields the translation is also shown live in the field itself as preedit (underlined, replaced as a whole on each update, committed on OK), which is how Gboard feels. Preedit replacement is what the keyboard already does for every word, so it is a safe primitive there. Android app fields and terminals keep step 1 behaviour, because replacing text in those is where App Support misbehaves.

### 9.7 Redirecting keys into the strip

This is the new mechanism. The main handler reaches the field through `FieldWriter` and reads it through `fieldtext.js`, both of which take the Maliit object (`MInputMethodQuick`: 69 references in the main handler, 17 in the plain one). Proposed seam:

- A QML object `StripField` in `plugin/qml` that offers the subset of that interface the handlers use (`surroundingText`, `cursorPosition`, `anchorPosition`, `sendPreedit`, `sendCommit(text, start, length)`, `sendKey` for Backspace and Return, `hiddenText: false`, `contentType`), backed by a string and a cursor.
- The handlers use a property `field` that is `StripField` while the strip is open and `MInputMethodQuick` otherwise. `FieldWriter`, `DeleteDrag`, `BackspaceDrag`, `SpaceCursor` receive the same property.
- A `TranslateSession` object (like `EditSession`) owns entering and leaving: commit pending preedit, switch the target, reset one-shot state, and switch back.
- The pinyin handler does not take part in v1: with it active the translate button is disabled.
- The plain handler (no-prediction fields) takes part with the same property; password fields are excluded earlier.

Because the fork merges upstream regularly, the seam is kept as a rename of one identifier plus a few lines in each file, not a rewrite, and it is covered by QML tests so a bad merge shows at once.

Height: the strip is an extra first child of the layout column, like the tool row, and its height is passed into `KeySettings.keyHeight()` so the landscape cap accounts for it.

### 9.8 Pivoting

All through English, done inside the helper with the engine's pivot call so the plugin never sees the intermediate text. Costs measured: roughly twice the time and memory of a direct pair. Quality drops somewhat with two hops; the settings page says so in one line ("Between two languages other than English, the translation goes through English"). If Mozilla publishes direct pairs later, the catalog lists them and the helper prefers them without any UI change.

### 9.9 Memory and idle

| State | Memory (measured) |
|---|---|
| Strip never opened | none (helper not started) |
| One direct pair in use | about 120 MB, peak 184 MB |
| Pivot pair in use | about 210 MB, peak 277 MB |
| 60 s after the last request | none (helper exited) |

One pair at a time: changing From or To asks for the new pair and the helper drops models that are no longer part of the route.

## 10. Error cases

| Case | What happens |
|---|---|
| No network or network lost during a download | Row shows "No connection. Tap to continue"; the partial file is kept and resumed with a Range request. |
| Low storage | Checked before the download and before unpacking; "Not enough space (needs N MB)"; nothing partial is left behind from the unpack. |
| Checksum mismatch (compressed or unpacked) | Files deleted, "The file did not match and was removed"; never installed. |
| File gone from Mozilla's server (404) | "No longer available: update the keyboard". With a mirror configured later, the mirror is tried first. |
| Pack damaged later (file truncated, deleted by hand) | Helper refuses to open it (`model failed ... damaged`); strip shows "German needs to be downloaded again"; the settings page marks the language as broken with a repair action. |
| Pair not possible (a leg missing) | Cannot be selected: pickers list only installed languages. If a pack disappears while selected, the strip shows the same repair text. |
| Helper missing (armv7hl, Chum build) | Translate button and settings row are not shown at all. |
| Sandbox cannot be set up | Helper exits with "cannot run"; strip shows "Translation cannot start on this device"; logged. |
| Helper crashes or is killed for memory | Keyboard unaffected; strip shows "Translation stopped. Tap to try again"; what was typed in the strip is kept in the keyboard. |
| Helper slow (over 15 s, ruling 25) | `HelperProcess` kills it; same message. |
| Very long text | Strip stops accepting at the cap and says so. |
| Android app field | Step 1 behaviour only: one commit on OK. If the app drops it (rare), the strip keeps the text so the user can press OK again or copy it. |
| Terminal field | Same; the committed text is sent as plain text. |
| Password or hidden field | Translate unavailable. |
| Field loses focus, keyboard hides, screen locks | Strip closes, nothing is inserted, helper told to forget. |
| Download still running when Settings is closed | It stops (today's behaviour for every download) and resumes on the next tap. |

## 11. Privacy

- Translation: text goes from the keyboard to the helper over a pipe and back. The helper has no network by seccomp and refuses to run without that. Nothing is written to disk: no history, no learning from strip text unless the user's normal word learning is on (it applies to typing in the strip as to any typing; open question 6), and the helper's log holds only events, never text.
- Downloads: started only by the user in the settings. Mozilla's server (Google Cloud Storage) sees the phone's IP address and which language files were fetched, like any download. No identifier is sent; the user agent is generic.
- No telemetry, no account, no key.
- README wording to add: translation runs "in a process that can't use the network", and the pack download joins the list of the only network accesses.

## 12. Licences and attribution

### 12.1 Code

| Component | Licence | How used |
|---|---|---|
| Bergamot translator (mozilla/translations `inference/src`) | MPL-2.0 | compiled into the helper; our patch to its files is MPL-2.0 too and is published in the repo |
| Marian (Mozilla's fork) | MIT | static |
| sentencepiece, ruy, ssplit-cpp | Apache-2.0 | static |
| simd_utils, cpuinfo, pathie-cpp | BSD-2-Clause | static |
| Small libraries inside Marian (spdlog, yaml-cpp, CLI11, zlib, cnpy, half_float, phf, sse2neon and others) | MIT, BSD, zlib | static; exact list to be taken from the final link |
| PCRE2 | BSD-3-Clause | system library, dynamic |

- As with the voice helper, linking Apache-2.0 code means this one binary is offered as LGPL-3.0-or-later (our own helper code stays dual-usable under the project's licence). MPL-2.0 code may be combined with LGPL code under its "secondary licence" clause; its files stay MPL-2.0. This reading should be double-checked once before release.
- To do: rows in `THIRD-PARTY.md`, notices in `translate/licenses/`, SPDX annotations in `REUSE.toml`, the spec `License:` tag gains `MPL-2.0` (and the other new identifiers), release sources attached as for the other helpers. ssplit-cpp's sentence-prefix data files are LGPL-2.1 and are loaded only if shipped; ship them with their notice or leave them out.

### 12.2 Models

MPL-2.0, by Mozilla. The keyboard does not contain or redistribute them: the user downloads them from Mozilla. Attribution in the settings page and in THIRD-PARTY.md. The name "Firefox" is used only descriptively ("Firefox Translations models by Mozilla"), with no logo and no suggestion of endorsement.

### 12.3 Risk attached to the source

Mozilla gives no stability promise for the bucket layout. Mitigations: pinned catalog with clear "update the keyboard" error; a catalog check in CI on a schedule (a script that sends HEAD requests for every listed file and fails loudly), so a moved file is noticed by us before users; an optional mirror field in the catalog.

## 13. Build and packaging

- `translate/fetch-deps.sh`: downloads the pinned source archives (mozilla/translations at one commit, and the submodules Marian needs: sentencepiece, ruy, cpuinfo, simd_utils, ssplit-cpp) with SHA-256 pins, before the container starts, as `voice/fetch-deps.sh` and `cjk/fetch-deps.sh` do. Marian's CMake runs `git submodule update` by itself; the patch turns that off.
- `translate/build-deps.sh BUILD_DIR`: configures with `-DUSE_MKL=OFF -DUSE_THREADS=ON -DCOMPILE_TESTS=OFF -DSSPLIT_USE_INTERNAL_PCRE2=OFF`, armv8-a baseline, builds the static libraries; copies licence texts. Runs inside the RPM build like `cjk/build-deps.sh`.
- Spec: `%global translate 1` on aarch64 when not Chum; `BuildRequires: pkgconfig(libpcre2-8)`; files under `%{_libexecdir}/%{name}-translate/`; licence tag extended. No scriptlet changes, no service files.
- `release.yml`: add the fetch step; add `actions/cache` for the built engine keyed on the pinned commit, the patch and the SDK release, so only the first build pays the 15 to 30 minutes.
- `checks.yml` (Ubuntu, x86): builds with `PARROTFISH_TRANSLATE_UI=ON` and the stand-in helper, so ordinary checks do not compile the engine.
- Fallback if the SDK build fights back: cross-compile the helper in a plain Ubuntu job with zig (done on the PC for this study, about 7 minutes on 12 threads, the result needs only glibc 2.28 or newer) and package the binary as the voice helper's prebuilt libraries are. Less tidy, but known to work today.

## 14. Testing

In GitHub Actions (no device):
- `translate-helper` protocol test against the stand-in helper: prepare, translate, replace-older-request, forget, idle exit, damaged pack, unsupported pair.
- `helper-sandbox`: the translate helper is added to the existing test; plus a test that it refuses to run when the sandbox cannot be applied.
- `translator` (plugin class) with the stand-in: state changes, stale replies dropped, restart after crash, rescan on `translate-changed`.
- `downloader`: the new mode against the local test server: resume, checksum failure, low space, 404, marker written last.
- `translate-pinned`: catalog schema, every file has both hashes, no http URL other than the base, like `dictionaries-pinned`.
- `no-network`: unchanged and still green; QML scan confirms no URL crept into the keyboard.
- QML tests: strip opens and closes, keys land in the strip and not in the field stub, suggestions and backspace act on the strip, OK commits exactly once, Enter rules, password field disables the button, pinyin handler disables it, landscape height stays under the cap, tool row entry. Settings page test with stub singletons (rows, progress text, error texts, mobile-data double tap).
- `spec` and `reuse lint` cover the packaging and licence additions.
- Optional scheduled job (not on every push, because it downloads 37 MB from Mozilla): build the real engine on x86 and translate three sentences with one real pack; and the catalog HEAD check from 12.3.

Only on the device:
- Latency and memory on a quiet phone; first load from flash; idle exit really frees memory; behaviour under memory pressure.
- Native fields (Messages, Notes, Browser, Email) and Android apps (a chat app, a browser, a terminal): insertion, Enter rules, focus changes, rotation.
- Step 2 live preedit in native fields.
- Download on Wi-Fi and mobile data, interrupt and resume, low storage.
- Battery impact of a few minutes of translated typing.
- At least one tiny model and one CJK pair for output sanity.

## 15. Effort and order

Rough working days for one developer who knows the codebase (agent sessions compress this, device testing does not):

| Step | Days |
|---|---|
| 1. Engine build in the SDK, patch, helper with protocol, sandbox, idle; packaging and licences | 4 to 5 |
| 2. Catalog tool, catalog, downloader mode, tests | 2 to 3 |
| 3. Settings page and `TranslatePacks` | 2 |
| 4. `Translator` class, strip UI, key redirection seam, bar button and tool row entry, QML tests | 5 to 7 |
| 5. Device testing and tuning, Android fields, landscape | 2 to 3 |
| 6. Step 2: live preedit in native fields | 2 |
| Total | 17 to 22 |

Suggested order: 1 first and alone (it is the only step that can fail for reasons outside the repo), released as a test build with a command-line check; then 2 and 3 (packs can be installed and inspected); then 4 and 5; 6 last.

## 16. Risks

| Risk | Likelihood | Effect | Answer |
|---|---|---|---|
| Engine will not build cleanly with the Sailfish SDK compiler | low to medium | delays step 1 | Speech Note does it; zig cross-build fallback already works |
| Key redirection breaks typing somewhere subtle (autocorrect, take-back, swipe) | medium | visible bugs | small seam, QML tests, ship behind the button so normal typing is untouched when the strip is closed |
| Upstream merges conflict with the seam | medium, recurring | merge effort | keep the change to one identifier per call site; consider offering the seam upstream |
| Mozilla moves or removes files | medium over years | downloads fail until a catalog update | scheduled check, clear error, optional mirror |
| Mozilla changes the model format so newer models need a newer engine | medium over years | new models unusable until the engine is updated | catalog pins model versions that the pinned engine was tested with |
| Translation quality of "tiny" models or of pivoted pairs disappoints | medium | user trust | say it in the UI; where a "base" model exists, offer it as a choice later |
| App Support fields mishandle the commit | low for a single commit | text not inserted | strip keeps the text; step 2 is native-only |
| Strip makes the keyboard too tall | medium in landscape | usability | one-row landscape form; counted in the height cap |
| Memory on smaller devices with a pivot pair (277 MB peak) | low on this phone | helper killed | isolated process, clear message, lower `workspace` |
| Licence reading (MPL + Apache + LGPL in one binary) wrong in a detail | low | release blocker | check once before the first release; same construction as the voice helper |
| The feature strains the project's "only about typing" line and may never go upstream | certain to be debated | fork carries it alone | it is optional, invisible until a pack is installed, and adds nothing to the keyboard process |

## 17. Decisions (2026-12-24)

The user chose the recommended answers. Decided by the user (decisions 1 and 2 were replaced the same day, see 17.1):

1. (replaced by 17.1) Insert on OK first, live preedit in the field for native apps as a second step.
2. (replaced by 17.1) Closing the strip with text in it drops the text.
3. "From" follows the active keyboard layout's language when that language is installed.
4. The translate button appears in the bar once the first pack is installed (before that, the feature is reached from the settings page).
5. Words typed in the strip do not feed word learning.

Calls made on the user's behalf (the recommended options, open to change):

6. Transport: a child-process helper over pipes, like voice and pinyin, no D-Bus and no system service.
7. Pack source: Mozilla's public bucket, with a catalog pinned in each keyboard version.
8. A pack is one language with both directions to and from English.
9. Models: the ones Firefox for Android ships.
10. The helper exits after 60 s idle.
11. Chinese source typing with the pinyin handler: later.
12. Fork-only for now; the redirection seam is kept small so it can be offered upstream later.

### 17.1 Change of 2026-12-24: live like Gboard from the start

The user replaced decision 1 (and with it the "drop" part of decision 2) the same day. These rules override decisions 1 and 2 and everything earlier in this spec that disagrees (9.6 "Where the translation appears", 9.6 "X closes the strip", the Android rows of section 10).

1. (replaces decision 1) The translation appears in the app's field live while the user types in the strip, in every app, from the first usable build. There are no longer two steps.
   - Native Sailfish fields (the field reports its text and a selection anchor, not an Android field): the translation is shown as preedit, replaced as a whole on each update.
   - Android app fields, terminals and any other field where preedit is unreliable: the translation is committed as plain text; on each update the keyboard deletes exactly the previously inserted translation (only the part after what the old and new translation have in common) with Backspace and commits the new text. The keyboard tracks what it inserted. If the field's text or cursor changes under it (the user taps elsewhere, the app rewrites the text), it stops replacing and keeps what is there.
   - OK, or Enter while the strip has text, finalises: the field ends with the translation of exactly the text now in the strip (waiting for it if it is still running), the preedit is committed or the tracking simply stops, and the strip is cleared for the next sentence. Enter with an empty strip goes to the app, so "Enter, Enter" still translates and sends.
2. (replaces decision 2) Closing the strip keeps what is already in the field (a native preedit is committed, plain text stays) and drops only the strip's untranslated text.
3. Password and hidden fields and the pinyin handler stay excluded. Decisions 3, 4 and 5 are unchanged.

## 18. Sources

- Engine and models: https://github.com/mozilla/translations (README: public bucket, MPL 2.0 models; `inference/` engine), https://github.com/browsermt/bergamot-translator, https://github.com/mozilla/firefox-translations-models (archived 2025-12-15)
- Registry and files: https://storage.googleapis.com/moz-fx-translations-data--303e-prod-translations-data/db/models.json , https://mozilla.github.io/translations/model-registry/
- Remote Settings: https://firefox.settings.services.mozilla.com/v1/buckets/main/collections/translations-models-v2/records , https://firefox-source-docs.mozilla.org/services/settings/index.html , https://bugzilla.mozilla.org/show_bug.cgi?id=1982594 (zstd v2 collections)
- Firefox docs: https://firefox-source-docs.mozilla.org/toolkit/components/translations/resources/01_overview.html , https://firefox-source-docs.mozilla.org/toolkit/components/translations/resources/03_bergamot.html
- ARM backend background: https://github.com/jerinphilip/MozIntGemm , https://github.com/google/ruy
- Prior art: https://github.com/mkiol/dsnote (Speech Note; `cmake/bergamot.cmake`, `patches/bergamot.patch`), https://forum.sailfishos.org/t/offline-language-translator-with-speech-note-4-0/16467 , https://f-droid.org/packages/dev.davidv.translator/
- Sailfish toolchain: https://forum.sailfishos.org/t/sailfish-community-news-2nd-october-2025-gcc-13/24949
- Feasibility files (PC only, may be cleaned up): D:\Temp\claude\s\988087447702\scratchpad\translate-feas (sources, build, bench.cpp, metadata snapshots)
