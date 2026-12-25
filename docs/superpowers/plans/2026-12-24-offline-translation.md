<!--
SPDX-FileCopyrightText: 2026 ccontino84
SPDX-License-Identifier: LGPL-2.1-or-later
-->

# Offline Translation While Typing Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let the user type in one language in a strip above the keys and insert an offline translation (Mozilla's Bergamot engine and models) into the app's field, with nothing typed ever leaving the phone.

**Architecture:** A new helper program `parrotfish-translate` (plain C++17, Bergamot linked statically, seccomp cut off from the network, idle exit) is started by the keyboard plugin over the existing stdin/stdout line protocol (`HelperProcess`, `helper::serve`). Language packs are fetched by `parrotfish-download` from Mozilla's public bucket, pinned by a catalog shipped in the package, and managed on a new settings page. In the keyboard, a `TranslateSession` in the layout redirects the handlers' text operations from `MInputMethodQuick` to a `StripField` through one new `field` property, and the translation appears live in the app's field while the user types (preedit in native fields, plain text replaced with Backspace in Android fields and terminals), finalised on OK (spec section 17.1).

**Tech Stack:** C++17 (no Qt in the helper; Qt 5.6 in the plugin and downloader), QML on Qt 5.6, mozilla/translations `inference/` (Bergamot v0.6.0, Marian fork with ruy), CMake, RPM spec built in the Sailfish SDK Docker image, GitHub Actions, Python 3 test scripts.

**Spec:** `docs/superpowers/specs/2026-12-24-offline-translation-design.md` (decisions in its section 17, as changed by 17.1, override anything earlier in it).

## Global Constraints

- Base: branch `translate`, upstream Parrotfish 1.6.2. The fork's tool row, edit panel, clipboard panel and `KeySettings.keyHeight` do not exist here; they are touched only in Task 14, on a merge into `bigisoft-test`.
- QML must pass `tools/qt56-scan.sh` (Qt 5.6: no `let`/`const`, arrow functions, template literals, `Array.prototype.includes`, and so on). Connections use the `onFoo:` syntax.
- `tests/no-network.py` must stay unchanged and green: no Qt network class (QLocalSocket included) in the plugin, no `http://` or `https://` and no `XMLHttpRequest` in QML or JS under `handler/`, `layouts/`, `plugin/`.
- The helper calls `helper::denyNetwork()` before anything else and exits with code 2 if it fails (`HelperProcess` then reports "cannot run").
- Helper idle exit: 60 s without a request (CLOCK_BOOTTIME, `helper::serve`), and on stdin EOF. One worker thread. No CPU pinning.
- Engine options (from the measured bench): `beam-size: 1`, `normalize: 1.0`, `word-penalty: 0`, `max-length-break: 128`, `mini-batch-words: 1024`, `workspace: 128`, `max-length-factor: 2.0`, `skip-cost: true`, `cpu-threads: 0`, `quiet: true`, `quiet-translation: true`, `gemm-precision: int8shiftAlphaAll`, `alignment: soft`; service `numWorkers = 1`, `cacheSize = 256`.
- Engine source: mozilla/translations at `69c16b73f5e907466799d79e14b8df2241479c41`, `inference/` only, with submodules sentencepiece `ae41b7740d7006596bb9257e83340b2620db9d00`, ruy `2d950b3bfa7ebfbe7a97ecb44b1cc4da5ac1d6f0` (its cpuinfo `5916273f79a21551890fd3d56fc5375a78d1598d`), simd_utils `d0793d86aea9036a5bc77b9ca7791dff024168ca`, ssplit-cpp `a311f9865ade34db1e8e080e6cc146f55dafb067`, intgemm `f7401513da71758dacce52fed1c7855549abee59` (x86 smoke build only). Every archive pinned by SHA-256 in `translate/fetch-deps.sh`.
- Engine CMake flags: `-DUSE_MKL=OFF -DUSE_THREADS=ON -DCOMPILE_TESTS=OFF -DSSPLIT_USE_INTERNAL_PCRE2=OFF -DSSPLIT_COMPILE_LIBRARY_ONLY=ON -DUSE_STATIC_LIBS=ON`, `-DBUILD_ARCH=armv8-a` on aarch64; system `libpcre2-8`.
- Feature is aarch64 only and left out of Chum builds (`%global translate`), like voice and pinyin.
- Paths: helper `/usr/libexec/parrotfish-keyboard-translate/parrotfish-translate`; packs `~/.local/share/parrotfish-keyboard/translate/<from>-<to>/`; catalog `/usr/share/parrotfish-keyboard/translate.json`.
- dconf keys: `/apps/parrotfish-keyboard/translate-from`, `/apps/parrotfish-keyboard/translate-to`, `/apps/parrotfish-keyboard/translate-changed`.
- Strip: source text capped at 1000 characters; translate at once when a word ends (space or punctuation), otherwise after 350 ms without typing.
- Decisions from spec section 17 and 17.1: the translation is live in the app's field from the first build, in every app (native fields: preedit; Android fields, terminals and fields where preedit is unreliable: plain text, the previous translation deleted with Backspace and the new one committed, replacement stopped if the field changes under it); OK or Enter with strip text finalises and clears the strip, Enter with an empty strip goes to the app; closing the strip keeps what is in the field and drops only the untranslated strip text; "From" follows the active layout's typing language when that language is installed; the bar button appears only once the first pack is installed; words typed in the strip are not learned.
- Never typed into a password or hidden field. No download without a tap. Mobile data: warn on the first tap, start on the second.
- Test environment overrides (same pattern as voice): `PARROTFISH_TRANSLATE_HELPER` (helper path), `PARROTFISH_TRANSLATE_IDLE` (idle seconds), `PARROTFISH_DATA_DIR` (catalog), `HOME` (packs).
- Licences: REUSE-compliant; the helper binary is offered as LGPL-3.0-or-later (Apache-2.0 linked in, as the voice helper); Bergamot files stay MPL-2.0.
- Commits: Angular convention `<type>(<scope>): <summary>` (at most 100 chars, imperative, lowercase, no period), body mandatory except `docs`, no `Co-Authored-By` or AI attribution line. No em or en dashes anywhere.
- Tests run only in GitHub Actions (Checks workflow on every push); there is no local Qt or Sailfish SDK. "Run" in a step means: push the branch, then `gh run watch --exit-status "$(gh run list -b translate -w Checks -L 1 --json databaseId -q '.[0].databaseId')"` and read the ctest output. Several test commits of one task may share one red run.

**Where checks run** (each task marks its own):
- [GHA] runs in the Checks workflow (Ubuntu, x86, stand-in helper).
- [GHA-manual] runs in a workflow started by hand or on a schedule (real engine, real Mozilla files, or the aarch64 SDK build).
- [DEVICE] only on the Jolla phone, by the user or with them; never by an agent.

## Review Focus

1. OK (or Enter) pressed while the translation is still running or belongs to an older text: the field ends holding exactly the translation of the text now in the strip, finalised once; if that translation fails, nothing is finalised, the last live translation stays in the field (still tracked, so a retry replaces it) and the strip keeps its text. Tests in Task 10 (`test_translateOkWaitsForCurrentText`, `test_translateFailureFinalisesNothing`) and Task 11 (`test_livePlainOkWaits`).
2. The helper crashes, is killed for memory or hangs while the user types: the keyboard keeps working, the strip keeps its text, shows "Translation stopped. Tap to try again", and nothing more reaches the app (a live translation already shown stays as it is). Test in Task 8 (`crashKeepsSource`, `hangTimesOut`).
3. The field loses focus, the keyboard hides or the app changes with the strip open and a live translation shown: the keyboard sends nothing more to any field (the app keeps or drops its preedit as it does for a normal word; plain text already there stays), the strip text is dropped, the helper is told to forget, learning resumes. Tests in Task 10 (`test_translateFocusLossSendsNothing`) and Task 11 (`test_livePlainFocusLoss`).
4. A pack is deleted or replaced in the settings while the keyboard has it selected or the helper has it open: the keyboard rescans, stops the helper, the pickers no longer offer it, and the strip shows the repair text instead of failing silently. Test in Task 8 (`rescanStopsHelper`).
5. Text with tabs, newlines or 1000+ characters (a paste, a long message): the protocol escapes it, the strip stops at the cap and says so, the reply is never split or mismatched. Tests in Task 1 (`escaped text round trip`) and Task 9 (`test_capStopsInput`).
6. Android live replacement: each update deletes exactly the previously inserted text that differs (never a character the user or the app put there) and stops for good, keeping the field as it is, when the field's text or cursor no longer matches what the keyboard inserted (late reports from App Support tolerated as `FieldWriter.dropIfMoved` does). Tests in Task 11 (`test_livePlainReplacesOnlyItsText`, `test_livePlainStopsWhenMoved`, `test_livePlainLateReportKeepsTracking`).

## Rulings on the spec

Where the spec is unclear or contradicts itself, this plan rules as follows (decisions in spec section 17 always win):

1. The spec's header names `bigisoft-test`, but the work branch is upstream 1.6.2. The plan uses upstream's structures (the emoji bar button, `ParrotfishKeyboard.qml`, no tool row) and leaves the tool row, edit and clipboard panels and `KeySettings.keyHeight` to Task 14 on a merge branch.
2. `helper::serve` handles one request at a time and `HelperProcess` times out pending replies after 2 s. So `prepare` does not answer `ok` at once: the `model loading/ready/failed` lines come as replies to the request that caused the load, before its `.`; the 2 s watchdog covers the load (measured worst 0.34 s per model on the small cores).
3. "A newer translate request replaces any that has not started" is done in `Translator` (one in flight, the newest text queued), not in the helper; stale sequence numbers are still ignored.
4. Strip position: spec 9.7 (first child of the layout, like the tool row) wins over the mock in 9.6; in upstream that puts the strip between Jolla's bar and the keys.
5. Landscape: the mock (translation inside the one-row strip) wins over the sentence saying it replaces the suggestions; suggestions stay.
6. X with text (spec 17.1 rule 2): what is already in the field stays (native: the preedit is committed; plain: tracking stops) and the untranslated strip text is dropped.
7. Decision 4 (no button until a pack is installed) wins over 9.6's bar hint for the no-pack case.
8. `from`, `to` and `translate-changed` are dconf values read by `ConfigurationValue` in `TranslateSession` and passed to `Translator`, rather than dconf code in the C++ class (spec 9.3), as the plugin's other QML-facing settings are.
9. Language names: the catalog has the English name and the autonym only; the page and pickers show the autonym, with the English name as secondary text, sorted by autonym.
10. The downloader already uses `error unavailable` for "not in the catalog"; HTTP 404 or 410 in translate mode uses the same word with the file name, and the page shows "No longer available: update the keyboard" for both.
11. The spec's "test build with a command-line check" (section 15) becomes the helper's `--once` mode.
12. `checks.yml` needs no new flag: the stand-in builds whenever tests are on, as voice's does; `PARROTFISH_TRANSLATE_UI` only installs it (emulator).
13. The strip's controls and pickers live in `layouts/parrotfish/translate/` rather than `plugin/qml` (spec 9.1), because they must hear touches from Jolla's touch area as `VoicePanel` does.
14. The optional search field on the settings page is left out (YAGNI) until 58 rows prove tedious on the device.
15. Engine compiled for the plain armv8-a baseline; Task 13 confirms the speed on the phone.
16. Live mode choice (spec 17.1): preedit when, at the moment the session opens, `MInputMethodQuick.surroundingTextValid && MInputMethodQuick.anchorPosition >= 0 && !FieldText.android(MInputMethodQuick)`; plain replacement otherwise (Android fields, terminals, fields that report no text).
17. Focus loss, keyboard hidden, app changed: the session ends without sending anything to the field (Maliit announces the change before the new field's text, so anything sent then may land in the new field); this matches what the handler does with its own preedit today. Only X sends something (it commits a native preedit).
18. Tracking lost in a plain field (the field changed under the keyboard) or the app resets the input method under a native preedit: treated as an implicit OK on what the field holds now: nothing more is sent, the strip is cleared, `Translator.clear()`. This avoids a second copy of the translation appearing at the new cursor.
19. Strip text emptied by the user while a live translation is shown: the live translation is removed (empty preedit, or its plain text deleted with Backspace while still tracked).
20. Plain replacement deletes only the part after the common prefix of the old and new translation (one Backspace per code point, through `FieldWriter.backspace()` so terminals get the deleting commit they need) and commits the rest; same visible result as deleting the whole old translation, with far fewer key events on long text.
21. The leading space (`" "` when the text before the cursor is non-empty, does not end in whitespace and the translation does not start with punctuation) is decided once when a live insertion starts and is part of the tracked text.
22. Spec change 17.1 restructures Phase C: Task 10 builds the session, key routing and live preedit for native fields (plain fields get a single commit on OK in that task only); Task 11 adds the live Backspace replacement for Android fields and terminals; the strip UI moves to Task 12 and the device round to Task 13; the former live-preedit Task 13 is merged into Task 10. Task 14 is unchanged.

---

## File Structure

New:
- `translate/CMakeLists.txt`: helper targets (real, stand-in), options wiring.
- `translate/helper/main.cpp`: argument parsing, sandbox, `--once` mode, request dispatch on `helper::serve`.
- `translate/helper/packs.{h,cpp}`: pack marker (`version` file) reading, size check, route choice (direct or through English).
- `translate/helper/engine.h`: the engine interface both back ends implement.
- `translate/helper/engine-bergamot.cpp`: Bergamot back end (config builder, `AsyncService`, pivot).
- `translate/helper/engine-standin.cpp`: deterministic stand-in for PC tests and the emulator.
- `translate/fetch-deps.sh`, `translate/build-deps.sh`, `translate/patches/translations-arm.patch`, `translate/licenses/*`.
- `ci/build-translate-engine.sh`: engine build in the SDK image (or with zig) into `translate/prebuilt/`.
- `.github/workflows/translate-engine.yml`: reusable engine build with cache (SDK route, zig fallback).
- `.github/workflows/translate-scheduled.yml`: weekly catalog HEAD check and x86 real-engine smoke test.
- `.github/workflows/translate-catalog.yml`: manual catalog regeneration, output as artifact.
- `tools/translate-catalog.py`: `build`, `check`, `head` subcommands.
- `data/translate.json`: the pinned catalog.
- `plugin/src/translatepaths.h`: helper path, packs dir, catalog path.
- `plugin/src/translatestore.{h,cpp}`: catalog parsing and installed-pack scan (shared by keyboard and settings).
- `plugin/src/translator.{h,cpp}`: `Translator` singleton (keyboard side).
- `plugin/src/translatepacks.{h,cpp}`: `TranslatePacks` singleton (settings side).
- `plugin/qml/StripField.qml`: the strip's text model with the `MInputMethodQuick` subset.
- `plugin/qml/TranslateSession.qml`: entering, leaving, debounce, accept.
- `plugin/qml/LiveOutput.qml`: the live translation in the app's field (preedit in native fields, plain text replaced with Backspace in Android fields and terminals).
- `plugin/qml/TranslateBarButton.qml`: the bar button.
- `layouts/parrotfish/translate/TranslateStrip.qml`: the strip (portrait two rows plus language row, landscape one row), touches from Jolla's touch area as `VoicePanel`.
- `layouts/parrotfish/translate/LanguageGrid.qml`: the From/To picker shown in place of the key rows.
- `settings/ParrotfishTranslate.qml`, `settings/TranslatePackItem.qml`.
- Tests: `tests/translate/test-helper.py`, `tests/translate/fakepack.py`, `tests/unit/translatestore-test.cpp`, `tests/unit/translator-test.cpp`, `tests/unit/translatepacks-test.cpp`, `tests/tools/test-translate-catalog.py` with fixtures in `tests/tools/translate/`, `tests/qml/tst_stripfield.qml`.

Modified:
- `CMakeLists.txt`, `plugin/CMakeLists.txt`, `plugin/qmldir`, `plugin/src/plugin.cpp`, `downloader/main.cpp`, `handler/ParrotfishHandler.qml`, `handler/ParrotfishPlainHandler.qml`, `plugin/qml/FieldWriter.qml`, `plugin/qml/DeleteDrag.qml`, `plugin/qml/keysettings.js`, `layouts/parrotfish/ParrotfishKeyboard.qml`, `layouts/parrotfish/BackspaceDrag.qml`, `layouts/parrotfish/SpaceCursor.qml`, `settings/ParrotfishSettings.qml`, `rpm/parrotfish-keyboard.spec`, `ci/build-rpm.sh`, `.github/workflows/release.yml`, `tests/CMakeLists.txt`, `tests/downloader/test-download.py`, `tests/qml/run.sh`, `tests/qml/run-layout.sh`, `tests/qml/tst_handler.qml`, `tests/qml/tst_layout.qml`, `tests/qml/stubs/com/meego/maliitquick/MInputMethodQuick.qml` (only if a missing member shows up), `tests/settings/run.sh`, `tests/settings/tst_settings.qml`, `README.md`, `THIRD-PARTY.md`, `REUSE.toml`, `CHANGELOG.md`, `DEVELOPMENT.md`.

---

## Phase A: Engine and helper (spec step 1)

### Task 1: Helper core with the stand-in engine [GHA]

The protocol, pack checks, routing, idle exit and sandbox refusal, all testable on the PC because only the engine back end differs.

**Files:**
- Create: `translate/CMakeLists.txt`, `translate/helper/main.cpp`, `translate/helper/packs.h`, `translate/helper/packs.cpp`, `translate/helper/engine.h`, `translate/helper/engine-standin.cpp`
- Create: `tests/translate/test-helper.py`, `tests/translate/fakepack.py`
- Modify: `CMakeLists.txt` (options and `add_subdirectory(translate)`), `tests/CMakeLists.txt`

**Interfaces:**
- Produces (pack marker, written by the downloader in Task 5, read here and by Task 6): the file `<packs>/<from>-<to>/version`, plain text, written last:
  ```
  catalog 1
  model 3.0
  model.deen.intgemm.alphas.bin model 31561787
  lex.50.50.deen.s2t.bin lex 3210000
  vocab.deen.spm vocab 800000
  ```
  Line 1 `catalog <n>`, line 2 `model <version>`, then one `NAME ROLE SIZE` line per file; ROLE is `model`, `lex`, `vocab`, or `srcvocab` and `trgvocab` (CJK pairs).
- Produces (`packs.h`, namespace `translate`):
  ```cpp
  struct PackFiles { std::string dir, model, lex, srcVocab, trgVocab; };   // absolute paths; srcVocab == trgVocab for shared vocab
  struct Pack { std::string pair; bool ok = false; std::string reason; PackFiles files; };   // reason "missing" | "damaged"
  Pack readPack(const std::string &packsDir, const std::string &pair);    // pair "de-en"
  // Pairs to run, in order: {"de-en"} direct, {"es-en","en-de"} pivot; empty if a leg has no marker.
  std::vector<std::string> route(const std::string &packsDir, const std::string &from, const std::string &to);
  ```
- Produces (`engine.h`):
  ```cpp
  class Engine {
  public:
      Engine(); ~Engine();
      bool load(const Pack &pack, std::string &reason);   // reason "damaged" | "memory"
      void unloadExcept(const std::vector<std::string> &keep);
      bool isLoaded(const std::string &pair) const;
      // route.size() is 1 or 2 (pivot); every pair loaded before.
      bool translate(const std::vector<std::string> &route, const std::string &text, std::string &out, std::string &reason);
      void forget();   // drops the sentence cache
  };
  ```
- Produces (protocol, `helper-common/protocol.h` framing). Requests and their replies, each reply line under the request's SESSION and SEQ, then the `.` line:
  | Request | Replies |
  |---|---|
  | `prepare FROM TO` | for each pair not loaded yet: `model loading PAIR`, then `model ready PAIR` or `model failed PAIR REASON`; finally `ready FROM TO` or `error REASON PAIR` |
  | `translate FROM TO TEXT` | the same `model ...` lines if a pair had to be loaded, then `ok TEXT` or `error REASON [PAIR]` |
  | `forget` | nothing but `.` |
  | `quit` | (handled by `helper::serve`) `bye` |
  REASON is one of `unsupported`, `missing`, `damaged`, `memory`, `failed`. Requests are handled one at a time (no replacement inside the helper; Task 8 does that in the plugin).
- Produces (command line): `parrotfish-translate PACKS_DIR [IDLE_SECONDS]` (default 60) and `parrotfish-translate --once PACKS_DIR FROM TO` (reads lines on stdin, prints one translation per line, exits 0, or 1 with the reason on stderr; same sandbox).
- Produces (CMake): options `PARROTFISH_TRANSLATE` (real engine, needs `PARROTFISH_TRANSLATE_PREFIX`) and `PARROTFISH_TRANSLATE_UI` (install the stand-in as `parrotfish-translate`); target `parrotfish-translate-standin` whenever `PARROTFISH_TESTS` and `PARROTFISH_PLUGIN` are on (as `parrotfish-voice-standin`).
- Stand-in behaviour (`engine-standin.cpp`, compile definition `PARROTFISH_TRANSLATE_STANDIN`): output for route `{A-B}` is `B:` + TEXT; for `{A-en, en-B}` it is `B:en:` + TEXT. Test hooks only in the stand-in: TEXT starting with `!crash` calls `std::abort()`, `!hang` sleeps 10 s, `!slow` sleeps 300 ms first; a pack whose model file starts with the bytes `bad` fails with `damaged`; env `PARROTFISH_TRANSLATE_FAKE_NO_SANDBOX=1` makes the sandbox step fail.

- [ ] **Step 1: Write `tests/translate/fakepack.py`**

`fakepack.py PACKS_DIR CODE... [--damaged CODE] [--no-marker CODE] [--bad CODE] [--version V]` creates for each CODE the pairs `CODE-en` and `en-CODE` with three files (`model.<p>.intgemm.alphas.bin`, `lex.50.50.<p>.s2t.bin`, `vocab.<p>.spm`, 64 bytes each, `<p>` = pair letters) and the marker above; `--damaged` writes a wrong size into the marker, `--no-marker` leaves the marker out, `--bad` makes the model file start with `bad`. Importable (`make(packs, codes, damaged=(), no_marker=(), bad=())`) and runnable.

- [ ] **Step 2: Write the failing protocol test `tests/translate/test-helper.py`**

Same `Helper` class and `check()` style as `tests/voice/test-helper.py` (start with `[HELPER, packs, str(idle)]`, `line()` with select). Cases, each a `check`:

```python
# packs: de, es installed; fr without marker; it damaged; nl bad model file
h = Helper(packs)
check(h.line() == ["0", "0", "ready"], "ready first")
check(h.request("prepare", "de", "en") == [["model", "loading", "de-en"], ["model", "ready", "de-en"], ["ready", "de", "en"]], "prepare direct")
check(h.request("prepare", "de", "en") == [["ready", "de", "en"]], "prepare again: nothing to load")
check(h.request("translate", "de", "en", "Hallo") == [["ok", "en:Hallo"]], "direct")
check(h.request("translate", "es", "de", "Hola")[-1] == ["ok", "de:en:Hola"], "pivot through English")
check(h.request("translate", "de", "fr", "x") == [["error", "unsupported"]], "a leg without marker")
check(h.request("translate", "it", "en", "x")[-1] == ["error", "damaged", "it-en"], "marker sizes differ")
check(h.request("translate", "nl", "en", "x")[-1] == ["error", "damaged", "nl-en"], "engine refuses the file")
check(h.request("translate", "de", "en", "a\tb\nc\\d") == [["ok", "en:a\tb\nc\\d"]], "escaped text round trip")
check(h.request("forget") == [], "forget")
check(seccomp_mode(h.p.pid) == 2 and no_new_privs(h.p.pid) == 1, "seccomp filter on")   # from /proc/PID/status
check(h.request("translate", "de", "en", "x" * 1000)[-1][0] == "ok", "1000 characters")
# idle: Helper(packs, idle=1) says ["0","0","bye","idle"] within 3 s and exits 0
# stdin closed: exits 0 within 2 s
# PARROTFISH_TRANSLATE_FAKE_NO_SANDBOX=1: exit code 2, no "ready" line
# --once: echo -e "Hallo\nWelt" | HELPER --once packs de en  ->  "en:Hallo\nen:Welt\n", exit 0
# --once with fr: exit 1, stderr contains "unsupported"
```

Register in `tests/CMakeLists.txt`:
```cmake
if(TARGET parrotfish-translate-standin)
    add_test(NAME translate-helper COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_SOURCE_DIR}/translate/test-helper.py
                                           $<TARGET_FILE:parrotfish-translate-standin>)
endif()
```

- [ ] **Step 3: Add the skeleton target and run the test to verify it fails [GHA]**

Create `translate/CMakeLists.txt` with the `parrotfish-translate-standin` target (see Step 4) and a `main.cpp` that calls `helper::serve` with a handler answering `error failed` to every request, plus the root `add_subdirectory`. Then:
```bash
git add tests/translate/test-helper.py tests/translate/fakepack.py tests/CMakeLists.txt translate/CMakeLists.txt translate/helper/main.cpp CMakeLists.txt
git commit -m "test(translate): cover the translation helper's protocol, routes and sandbox" -m "Describe what the helper must answer before it does: prepare, translate direct and through English, missing and damaged packs, escaping, forget, idle exit and the refusal to run without the network cut off. A skeleton helper that refuses everything lets the test run and fail."
git push origin translate
```
Expected: ctest `translate-helper` fails (`FAIL prepare direct` and the following checks); every other test passes.

- [ ] **Step 4: Implement `packs.cpp`, `engine-standin.cpp`, `main.cpp` and `translate/CMakeLists.txt`**

- `readPack`: marker missing -> `missing`; any listed file missing or of another size -> `damaged`; roles mapped into `PackFiles` (`vocab` fills both vocab fields).
- `route`: direct if `<packs>/FROM-TO/version` exists, else `FROM-en` and `en-TO` if both markers exist (FROM or TO equal to `en` gives a one-leg route), else empty.
- `main.cpp`: first `helper::denyNetwork`; on failure write `cannot run: <reason>` to stderr and `return 2`. `prepare`/`translate`: compute the route (`error unsupported` if empty), `engine.unloadExcept(route)`, load each missing pair with the `model` lines, then translate. Use `helper::serve(handler, idleSeconds)`. End with `std::_Exit(code)` as the voice helper does.
- CMake: `add_executable(parrotfish-translate-standin helper/main.cpp helper/packs.cpp helper/engine-standin.cpp)` linked to `parrotfish-helper-common Threads::Threads`, `-Wall -Wextra`; when `PARROTFISH_TRANSLATE_UI` and not `PARROTFISH_TRANSLATE`, the same sources as `parrotfish-translate`, installed to `${CMAKE_INSTALL_LIBEXECDIR}/parrotfish-keyboard-translate`. Root `CMakeLists.txt`: `add_subdirectory(translate)` under `PARROTFISH_TRANSLATE OR (PARROTFISH_PLUGIN AND (PARROTFISH_TRANSLATE_UI OR PARROTFISH_TESTS))` (the real helper must build without the plugin for the smoke and zig jobs; it needs only `helper-common`), with a `FATAL_ERROR` if `PARROTFISH_TRANSLATE` is on and `${PARROTFISH_TRANSLATE_PREFIX}/engine.cmake` is missing.

- [ ] **Step 5: Run the test to verify it passes [GHA]**

Push; expected: ctest `translate-helper` passes, all other tests unchanged.

- [ ] **Step 6: Commit**

```bash
git add translate/CMakeLists.txt translate/helper
git commit -m "feat(translate): add the translation helper with a stand-in engine" -m "Add parrotfish-translate, which the keyboard will start like the voice and pinyin helpers: it checks each pack against its marker, picks a direct pair or a route through English, loads models on first use and quits after an idle minute. Unlike the other helpers it refuses to run when the network cannot be cut off, since typed text is its input. The stand-in engine lets the PC tests cover all of this without Bergamot."
```

### Task 2: Bergamot back end and engine build scripts [GHA-manual]

**Files:**
- Create: `translate/fetch-deps.sh`, `translate/build-deps.sh`, `translate/patches/translations-arm.patch`, `translate/helper/engine-bergamot.cpp`, `.github/workflows/translate-scheduled.yml` (job `engine-smoke` only in this task)
- Modify: `translate/CMakeLists.txt`, `.gitignore` (`translate/deps/`, `translate/prebuilt/`)

**Interfaces:**
- Consumes: `engine.h`, `packs.h` (Task 1).
- Produces: `translate/fetch-deps.sh` -> `translate/deps/src/translations/inference/...` with submodules unpacked in place and the patch applied. `translate/build-deps.sh BUILD_DIR` (env `JOBS`, `ENGINE_ARCH` = `armv8-a` default or `x86-64` for the smoke job) -> `BUILD_DIR/prefix/{lib/*.a, include/..., engine.cmake}` and `BUILD_DIR/licenses/*`. `engine.cmake` defines the IMPORTED INTERFACE target `bergamot::engine` with the static libraries in final link order, include directories and the compile definitions the translator sources need (on aarch64: `ARM FMA SSE USE_RUY_SGEMM=1 USE_PTHREADS COMPILE_CPU=1 USE_SENTENCEPIECE`), linking `pcre2-8` from the system.
- Produces (CMake): with `PARROTFISH_TRANSLATE=ON`, target `parrotfish-translate` from `main.cpp packs.cpp engine-bergamot.cpp` linking `bergamot::engine`, stripped (`-s`), installed to `${CMAKE_INSTALL_LIBEXECDIR}/parrotfish-keyboard-translate`.

- [ ] **Step 1: Write the smoke job (the test) in `.github/workflows/translate-scheduled.yml`**

`on: schedule (weekly, Monday 05:00 UTC)` and `workflow_dispatch`. Job `engine-smoke` on `ubuntu-24.04`: install `cmake ninja-build g++ libpcre2-dev python3 curl`, run `translate/fetch-deps.sh`, `ENGINE_ARCH=x86-64 translate/build-deps.sh build-translate`, configure the repo with `-DPARROTFISH_PLUGIN=OFF -DPARROTFISH_TESTS=OFF -DPARROTFISH_TRANSLATE=ON -DPARROTFISH_TRANSLATE_PREFIX=$PWD/build-translate/prefix` (the helper must build without the plugin: guard Task 1's `add_subdirectory` accordingly), build `parrotfish-translate`, download the en-de pack listed in `data/translate.json` (until Task 4 lands: the three en-de files pinned inline in the job by URL and SHA-256 from the feasibility study's `meta/gcs-models.json`), write its marker, then:
```bash
printf 'Thanks, see you tomorrow.\nI will be there in ten minutes.\nWhere is the station?\n' \
  | build/translate/parrotfish-translate --once packs en de > out.txt
test "$(wc -l < out.txt)" = 3 && grep -q 'Danke' out.txt && grep -q 'Minuten' out.txt
```

- [ ] **Step 2: Run it to verify it fails [GHA-manual]**

`gh workflow run translate-scheduled.yml --ref translate`, then watch. Expected: fails at `translate/fetch-deps.sh: No such file`.

- [ ] **Step 3: Write `fetch-deps.sh`, the patch and `build-deps.sh`**

- `fetch-deps.sh`: same `fetch() # url sha256` as `cjk/fetch-deps.sh`, GitHub archive tarballs (`https://github.com/<owner>/<repo>/archive/<sha>.tar.gz`) for each pin in Global Constraints; unpack submodules into their paths under `inference/` (and ruy's cpuinfo under ruy); then `patch -p1 < translate/patches/translations-arm.patch`.
- The patch (MPL-2.0 for Bergamot files, MIT for Marian files; SPDX in `REUSE.toml` in Task 3): (a) give `bergamot-translator-source` Marian's ARM compile definitions on ARM targets (`ARM FMA SSE USE_RUY_SGEMM=1 USE_PTHREADS COMPILE_CPU=1 USE_SENTENCEPIECE`, options `-flax-vector-conversions -fno-strict-aliasing`), (b) stop Marian's CMake running `git submodule update`, (c) `#pragma clang diagnostic ignored "-Wvla-cxx-extension"` at the top of `marian-fork/src/3rd_party/ExceptionWithCallStack.cpp` (harmless under GCC). No `-march=cortex_a76`.
- `build-deps.sh`: configure `inference/` with the flags in Global Constraints, build target `bergamot-translator-source`, copy every `.a` from the build tree to `prefix/lib`, headers (`inference/src`, `marian-fork/src`, `marian-fork/src/3rd_party`, the generated `common/` headers, ssplit and sentencepiece includes) to `prefix/include`, and generate `engine.cmake` from the link line of `translator-cli` (`ninja -t commands translator-cli`). Licence texts of Bergamot, Marian, sentencepiece, ruy, cpuinfo, simd_utils, ssplit-cpp and Marian's bundled libraries to `BUILD_DIR/licenses`. Leave ssplit's LGPL prefix data files out (not shipped, not loaded).

- [ ] **Step 4: Implement `engine-bergamot.cpp`**

One `marian::bergamot::AsyncService` (`numWorkers = 1`, `cacheSize = 256`); `load` builds the YAML config from `PackFiles` (models, vocabs: `srcVocab` then `trgVocab`, shortlist: `lex` and `false`, plus the Global Constraints options) and calls `createCompatibleModel(parseOptionsFromString(...))`, catching `std::bad_alloc` -> `memory` and any other exception -> `damaged`; `translate` uses `service.translate` or `service.pivot` with a promise as the feasibility `bench.cpp` does, `ResponseOptions` defaults; `forget` calls `service.clear()` (or rebuilds the cache if the pinned API has no clear: check `translator/service.h`).

- [ ] **Step 5: Run the smoke job to verify it passes [GHA-manual]**

Expected: green, `out.txt` has three German lines.

- [ ] **Step 6: Commit**

```bash
git add translate/fetch-deps.sh translate/build-deps.sh translate/patches translate/helper/engine-bergamot.cpp translate/CMakeLists.txt .github/workflows/translate-scheduled.yml .gitignore
git commit -m "feat(translate): build the helper against mozilla's bergamot engine" -m "Fetch mozilla/translations' inference engine at a pinned commit with its submodules, patch the three defects found in the feasibility build (ARM definitions missing on the translator target, Marian's own submodule update, a clang-only warning), and build it into static libraries the helper links. A weekly job builds it on x86 and translates three sentences with a real pack, so a broken pin or a moved model is noticed before a release."
```

### Task 3: aarch64 engine in the release, packaging and licences [GHA-manual] [DEVICE]

**Files:**
- Create: `ci/build-translate-engine.sh`, `.github/workflows/translate-engine.yml`, `translate/licenses/` (LGPL-3.0, GPL-3.0 copies as `voice/licenses/`, plus the engine's notices), `translate/zig-aarch64.cmake`
- Modify: `rpm/parrotfish-keyboard.spec`, `ci/build-rpm.sh`, `.github/workflows/release.yml`, `THIRD-PARTY.md`, `REUSE.toml`, `DEVELOPMENT.md`

**Interfaces:**
- Consumes: `translate/fetch-deps.sh`, `translate/build-deps.sh` (Task 2).
- Produces: `ci/build-translate-engine.sh sdk|zig [SFOS_RELEASE]` -> `translate/prebuilt/prefix/` (sdk) or `translate/prebuilt/bin/parrotfish-translate` (zig). Spec option `-DPARROTFISH_TRANSLATE_PREBUILT_HELPER=<path>`: install that binary instead of building one.
- Produces (workflow): `translate-engine.yml` with `on: workflow_call` (input `method`, default `sdk`) and `workflow_dispatch`, output artifact `translate-engine-aarch64` holding `translate/prebuilt/`.

- [ ] **Step 1: Write the failing check: the release build must contain the helper**

In `release.yml`'s `release` job "Check the packages" step add:
```bash
rpm -qlp rpms/parrotfish-keyboard-[0-9]*.aarch64.rpm | grep -qx /usr/libexec/parrotfish-keyboard-translate/parrotfish-translate
! rpm -qlp rpms/parrotfish-keyboard-[0-9]*.armv7hl.rpm | grep -q parrotfish-keyboard-translate
```
Also add a `workflow_dispatch` input `dry_run` (boolean, default `false`). With `dry_run` true: the `version` job skips its gates (test version, existing tag, changelog entry, fast-forward to main) and the `release` job runs the package checks but not the sources step's upload or `gh release create`. So this task can be verified on `translate` without drafting a release. Do not run the real release.

- [ ] **Step 2: Run it to verify it fails [GHA-manual]**

`gh workflow run release.yml --ref translate -f dry_run=true`. Expected: the run reaches "Check the packages" and the new `grep -qx` fails (no helper in the aarch64 package).

- [ ] **Step 3: Implement the SDK route**

`ci/build-translate-engine.sh sdk`: run `translate/fetch-deps.sh` on the host, then in `coderus/sailfishos-platform-sdk-aarch64:$release` (as `ci/build-rpm.sh` does: copy sources into the container's home) run `sb2 -t SailfishOS-$release-aarch64 -m sdk-install -R zypper -n in cmake pcre2-devel` and `sb2 -t SailfishOS-$release-aarch64 -m sdk-build sh -c 'JOBS=$(nproc) translate/build-deps.sh build-translate'`, copy `build-translate/prefix` and `build-translate/licenses` to `/out/prebuilt/`. `translate-engine.yml`: `actions/cache@v4` on `translate/prebuilt` with key `translate-engine-${{ inputs.method }}-${{ env.SFOS_RELEASE }}-${{ hashFiles('translate/fetch-deps.sh', 'translate/build-deps.sh', 'translate/patches/**', 'translate/zig-aarch64.cmake') }}`; on a miss run the script; upload the artifact. `release.yml`: new job `engine` (`uses: ./.github/workflows/translate-engine.yml`), the `build` job `needs` it and, for `aarch64` only, downloads `translate-engine-aarch64` into `translate/prebuilt` before `ci/build-rpm.sh`.

Spec: `%global translate` 1 on aarch64 when not Chum (same block as `voice`); `%global translateui` as `voiceui` (also 1 on `%{ix86}` non-Chum); `BuildRequires: pkgconfig(libpcre2-8)` under `%if %{translate}`; cmake gains `-DPARROTFISH_TRANSLATE=%{translate} -DPARROTFISH_TRANSLATE_UI=%{translateui} -DPARROTFISH_TRANSLATE_PREFIX=$PWD/translate/prebuilt/prefix` and, when `translate/prebuilt/bin/parrotfish-translate` exists, `-DPARROTFISH_TRANSLATE_PREBUILT_HELPER=$PWD/translate/prebuilt/bin/parrotfish-translate`; `%files`: `%{_libexecdir}/%{name}-translate` under `%if %{translateui}`, `%license translate/licenses/* translate/prebuilt/licenses/*` under `%if %{translate}`; `License:` gains `MPL-2.0` (and any identifier the final link adds that the tag lacks; no identifier twice, follow the `cjklicense` pattern). `ci/build-rpm.sh`: on aarch64, fail early with a clear message if `translate/prebuilt` is missing.

Release sources: in the `release` job's sources step also run `translate/fetch-deps.sh` and copy `translate/deps/downloads/*` and `translate/patches/*.patch` into `sources/` (MPL-2.0 and LGPL source offer).

`THIRD-PARTY.md`: rows for each component in spec 12.1 (Bergamot MPL-2.0, Marian MIT, sentencepiece, ruy, ssplit-cpp Apache-2.0, simd_utils, cpuinfo BSD-2-Clause, PCRE2 BSD-3-Clause dynamic, Marian's small bundled libraries as found in the final link) and the models row ("Firefox Translations models by Mozilla, downloaded by the user from the settings, not shipped, MPL-2.0"), plus a paragraph like the voice helper's on LGPL-3.0-or-later. `REUSE.toml`: annotation for `translate/patches/*.patch` (MPL-2.0 AND MIT) and `translate/licenses/*`. `DEVELOPMENT.md`: how the engine is built, cached and how to force the zig route.

- [ ] **Step 4: Implement the zig fallback**

`ci/build-translate-engine.sh zig` on plain Ubuntu: install zig 0.13 (pinned tarball and SHA-256), build PCRE2 10.x (pinned) statically for `aarch64-linux-gnu.2.28`, run `build-deps.sh` with `translate/zig-aarch64.cmake` (toolchain as the feasibility `aarch64-zig.cmake`, relative paths), then build `parrotfish-translate` itself with the same toolchain (`-DPARROTFISH_PLUGIN=OFF -DPARROTFISH_TESTS=OFF -DPARROTFISH_TRANSLATE=ON`), strip, copy to `translate/prebuilt/bin/`. Selected with `method: zig`.

- [ ] **Step 5: Run to verify it passes [GHA-manual]**

`gh workflow run release.yml --ref translate -f dry_run=true`. Expected: `engine` job builds (first run 15 to 30 min), a second run hits the cache, package checks pass, `pipx run reuse lint` passes in Checks. If the SDK route fails after reasonable effort, switch the default `method` to `zig`, record why in `DEVELOPMENT.md`, and still pass the checks.

- [ ] **Step 6: Device check [DEVICE]** (the user, from the dry-run artifact `rpm-aarch64`)

Install the RPM, copy an en-de pack (fetched on the PC from the catalog URLs, marker written by `fakepack.py`-like script or by Task 5's downloader once it exists) to `~/.local/share/parrotfish-keyboard/translate/`, then `echo "I will be there in ten minutes." | /usr/libexec/parrotfish-keyboard-translate/parrotfish-translate --once ~/.local/share/parrotfish-keyboard/translate en de` prints German; `grep Seccomp /proc/<pid>/status` while it runs in serve mode shows `2`. This is the spec's "test build with a command-line check".

- [ ] **Step 7: Commit**

```bash
git add ci/build-translate-engine.sh .github/workflows/translate-engine.yml .github/workflows/release.yml translate/licenses translate/zig-aarch64.cmake rpm/parrotfish-keyboard.spec ci/build-rpm.sh THIRD-PARTY.md REUSE.toml DEVELOPMENT.md
git commit -m "build(translate): build the engine for aarch64 and package the helper" -m "Build the Bergamot engine in the Sailfish SDK image in its own cached job, so only the first release after a pin change pays the long build, with a zig cross-build as the fallback the feasibility study proved. The aarch64 package now ships parrotfish-translate with its licence notices and the release attaches the engine's sources; armv7hl and Chum builds leave it out as they do voice."
```

## Phase B: Packs and settings (spec steps 2 and 3)

### Task 4: Catalog tool, the pinned catalog and its checks [GHA] [GHA-manual]

**Files:**
- Create: `tools/translate-catalog.py`, `data/translate.json`, `tests/tools/test-translate-catalog.py`, `tests/tools/translate/registry.json`, `tests/tools/translate/remote-settings.json`, `.github/workflows/translate-catalog.yml`
- Modify: `tests/CMakeLists.txt`, `CMakeLists.txt` (install `data/translate.json` when `PARROTFISH_TRANSLATE OR PARROTFISH_TRANSLATE_UI`), `.github/workflows/translate-scheduled.yml` (job `catalog-head`; switch `engine-smoke` to read the en-de pack from the catalog), `REUSE.toml` (`data/translate.json`: generated from Mozilla's registry, the project's licence)

**Interfaces:**
- Produces: `data/translate.json` exactly in the spec 9.4 shape: top-level `base`, `catalog: 1`, `languages: [{code, name, native, pairs: [{from, to, architecture, version, files: [{name, path, role, size, sha256, gzSize, gzSha256}]}]}]`, optional per-file `mirror` (absent today). Sorted by `code`. Exactly two pairs per language (`CODE-en`, `en-CODE`).
- Produces: `tools/translate-catalog.py build OUT.json [--registry URL_OR_FILE] [--remote-settings URL_OR_FILE] [--base URL]`, `check CATALOG.json`, `head CATALOG.json`.

- [ ] **Step 1: Write the failing test `tests/tools/test-translate-catalog.py`**

Fixtures: a trimmed registry (`models.json` shape: `baseUrl`, `models` with en-de, de-en, en-ja, ja-en, a nightly-only pair, and a pair whose files are missing) and a trimmed Remote Settings v2 list (records with `sourceLanguage`, `targetLanguage`, `version`, `architecture`, `fileType`, `filter_expression`, `attachment.hash/size`, `decompressedHash/decompressedSize`), both from `translate-feas/meta/` cut to these pairs. A local HTTP server serves tiny gzip files at the fixture paths.

```python
out = run("build", catalog, "--registry", reg, "--remote-settings", rs, "--base", base)
check(out.returncode == 0)
c = json.load(open(catalog))
check([l["code"] for l in c["languages"]] == ["de", "ja"], "nightly-only and incomplete languages left out")
de = lang(c, "de")
check({(p["from"], p["to"]) for p in de["pairs"]} == {("de", "en"), ("en", "de")})
check(sorted(f["role"] for f in pair(de, "en", "de")["files"]) == ["lex", "model", "vocab"])
check(sorted(f["role"] for f in pair(lang(c, "ja"), "ja", "en")["files"]) == ["lex", "model", "srcvocab", "trgvocab"])
check(all(len(f["sha256"]) == 64 and len(f["gzSha256"]) == 64 for f in files(c)))
check(all(f["path"].endswith(f["name"] + ".gz") and "://" not in f["path"] for f in files(c)))
check(run("check", catalog).returncode == 0, "own output passes check")
check(run("check", tampered(catalog, "http://")).returncode != 0, "http base refused")
check(run("check", tampered(catalog, drop_role="lex")).returncode != 0, "missing role refused")
check(run("check", tampered(catalog, bad_hash=True)).returncode != 0, "short hash refused")
check(run("check", tampered(catalog, slash_name=True)).returncode != 0, "name with / refused")
check(run("head", catalog_pointing_at(server)).returncode == 0)
check(run("head", catalog_with_404).returncode != 0 and "404" in stderr, "moved file fails loudly")
```
Register `translate-catalog-tool` (this test) and `translate-pinned` (`tools/translate-catalog.py check ${PROJECT_SOURCE_DIR}/data/translate.json`) in `tests/CMakeLists.txt`.

- [ ] **Step 2: Run to verify it fails [GHA]** Expected: both tests fail (no tool, no catalog).

- [ ] **Step 3: Implement `tools/translate-catalog.py`**

`build`: choose per direction the Remote Settings record Firefox for Android uses (`filter_expression` naming Android if one exists for that direction, else the general record; never Nightly-only; highest `version`); find the registry entry whose model file's uncompressed SHA-256 equals the record's `decompressedHash`; skip a direction without a match and a language without both directions (print what was skipped); for each file of the chosen registry entry, download the `.gz` once, compute `gzSize`, `gzSha256`, decompress, compute `size`, `sha256`, and cross-check against Remote Settings' `decompressedHash` where it has the file (fail on mismatch). `name`/`native` from a small table in the script for the 58 codes (English name and autonym). `check`: the schema rules in the test (offline). `head`: HEAD each `base + "/" + path`, fail listing every non-200.

- [ ] **Step 4: Generate the real catalog [GHA-manual]**

`translate-catalog.yml`: `workflow_dispatch`, runs `python3 -I tools/translate-catalog.py build data/translate.json` against the live registry and Remote Settings, uploads `data/translate.json` as artifact `catalog`. Run it, download the artifact, review (about 58 languages, sizes as spec 6.2: tiny 28 to 30 MB download, base-memory 47 to 51 MB, CJK about 71 MB), commit it. Add job `catalog-head` to `translate-scheduled.yml` (`tools/translate-catalog.py head data/translate.json`).

- [ ] **Step 5: Run to verify it passes [GHA]** Expected: `translate-catalog-tool` and `translate-pinned` pass; `gh workflow run translate-scheduled.yml --ref translate` passes both jobs [GHA-manual].

- [ ] **Step 6: Commit** (two commits: tool and test first, then the generated catalog)

```bash
git add tools/translate-catalog.py tests/tools/test-translate-catalog.py tests/tools/translate tests/CMakeLists.txt .github/workflows/translate-catalog.yml .github/workflows/translate-scheduled.yml REUSE.toml CMakeLists.txt
git commit -m "feat(translate): add the language pack catalog tool" -m "Pick per direction the model Firefox for Android ships, find its files in Mozilla's public bucket and pin each by size and SHA-256 before and after unpacking, cross-checked with Remote Settings. A check keeps the shipped catalog well formed and a weekly HEAD check warns us when Mozilla moves a file, before users meet it."
git add data/translate.json
git commit -m "feat(translate): pin the language packs mozilla publishes today" -m "Ship the generated catalog so that the downloader accepts exactly these files. Every language comes with both directions to and from English; English itself needs no pack."
```

### Task 5: Downloader mode `translate` [GHA]

**Files:**
- Modify: `downloader/main.cpp`, `tests/downloader/test-download.py`

**Interfaces:**
- Consumes: catalog shape (Task 4), marker format (Task 1).
- Produces: `parrotfish-download translate CODE PACKS_DIR` (argc 4; other modes unchanged). Reads `dataDir() + "/translate.json"`. Output lines as today; new: HTTP 404 or 410 in this mode gives `error unavailable <file>`. Writes `PACKS_DIR/CODE-en/` and `PACKS_DIR/en-CODE/` with the unpacked files and each pair's `version` marker last.

- [ ] **Step 1: Write the failing tests in `tests/downloader/test-download.py`**

A `translate.json` in the test's data dir for code `xx` (two pairs, three small gzip files each served by the local server).

```python
code, out = download("translate", "xx", packs)
check(code == 0 and out[-1] == "done", "translate xx")
check(open(f"{packs}/xx-en/version").read().splitlines()[:2] == ["catalog 1", "model 1.0"], "marker")
check(all(os.path.getsize(f"{packs}/xx-en/{n}") == s for n, s in sizes("xx-en")), "unpacked sizes")
check(not glob.glob(f"{packs}/*/*.gz") and not glob.glob(f"{packs}/*/*.part"), "no leftovers")
check(mtime(f"{packs}/xx-en/version") >= max_mtime_of_other_files("xx-en"), "marker written last")
# resume: server stops after half of the first file -> "error network ..."; second run sends Range, ends "done"
# checksum: a served file differs -> "error checksum <name>", no marker in either pair, .gz and .part removed
# unpacked checksum: gz right, content wrong -> "error checksum <name>", old pack (if any) still intact with its marker
# space: PARROTFISH_TEST_FREE_BYTES not available? -> use a catalog with size 10**15 -> "error space <n>"
# 404: one file missing on the server -> "error unavailable <name>"
# not in catalog: translate zz -> ["error unavailable"]
# a name with "/" in the catalog -> ["error unavailable"]
# old mode usage still works: language and chinese tests unchanged
```

- [ ] **Step 2: Run to verify it fails [GHA]** Expected: `downloader` test fails on the translate cases (usage error, exit 2).

- [ ] **Step 3: Implement `Download *translate(const QString &code, const QString &packsDir)` in `downloader/main.cpp`**

Item names `CODE-en/<name>.gz` and `en-CODE/<name>.gz` (create both subdirectories first; `Download` already joins `m_dir/name`); `extraSpace` = sum of unpacked sizes + 5 MB. Add a `bool m_goneIsUnavailable` to `Download` (set only here) that turns HTTP 404/410 into `error unavailable <file>`. Finish callback: unpack and check all files of both pairs into `.part` first (on any error remove all `.part` and return it), then per pair remove the old `version`, rename the `.part` files, write the marker. Update the usage text and the header comment.

- [ ] **Step 4: Run to verify it passes [GHA]**

- [ ] **Step 5: Commit**

```bash
git add downloader/main.cpp tests/downloader/test-download.py
git commit -m "feat(downloader): download translation language packs" -m "Add the translate mode: both directions of a language are fetched from the pinned catalog, resumed after an interruption, checked by SHA-256 before and after unpacking, and each direction's marker is written last so the helper never opens half a pack. A file gone from Mozilla's server now says unavailable, which the settings turn into a request to update the keyboard."
```

### Task 6: `TranslateStore` and `TranslatePacks` (C++) [GHA]

**Files:**
- Create: `plugin/src/translatepaths.h`, `plugin/src/translatestore.h`, `plugin/src/translatestore.cpp`, `plugin/src/translatepacks.h`, `plugin/src/translatepacks.cpp`, `tests/unit/translatestore-test.cpp`, `tests/unit/translatepacks-test.cpp`
- Modify: `plugin/CMakeLists.txt` (sources; `PARROTFISH_TRANSLATE_LIBEXEC_DIR` define next to `PARROTFISH_VOICE_LIBEXEC_DIR`), `plugin/src/plugin.cpp`, `plugin/src/dconfwrite.h` (key and `tellKeyboardTranslateChanged()`), `plugin/src/downloadjob.cpp` (`PARROTFISH_DOWNLOAD` override), `tests/CMakeLists.txt`

**Interfaces:**
- Produces (`translatepaths.h`, namespace `TranslatePaths`): `QString helper()` (env `PARROTFISH_TRANSLATE_HELPER` or `PARROTFISH_TRANSLATE_LIBEXEC_DIR "/parrotfish-translate"`), `QString packsDir()` (`GenericDataLocation + "/parrotfish-keyboard/translate"`), `QString catalog()` (`PARROTFISH_DATA_DIR` env or define, `+ "/translate.json"`).
- Produces (`translatestore.h`):
  ```cpp
  struct TranslateLanguage { QString code, name, native; qint64 downloadSize = 0, diskSize = 0; QString version; };
  struct InstalledPack { QString code; bool complete = false; bool broken = false; QString version; qint64 bytes = 0; };
  namespace TranslateStore {
  QList<TranslateLanguage> catalog(const QString &catalogPath);     // empty on any parse error
  // Languages with at least one pair dir; complete: both markers; broken: a marker whose sizes differ.
  QList<InstalledPack> installed(const QString &packsDir);
  QStringList usableCodes(const QString &packsDir);                  // complete, not broken; plus "en" if any; sorted
  bool removeLanguage(const QString &packsDir, const QString &code); // markers first, then files and dirs
  }
  ```
- Produces (`TranslatePacks`, QML singleton `TranslatePacks`, settings only):
  - `Q_PROPERTY(bool available READ available NOTIFY changed)`: helper executable and catalog non-empty.
  - `Q_PROPERTY(QVariantList languages READ languages NOTIFY changed)`: one map per catalog language `{code, name, native, downloadSize, diskSize, installed, update, broken, bytes}`; `update` when installed `version` differs from the catalog's.
  - `Q_PROPERTY(QVariantMap jobs READ jobs NOTIFY changed)`: as `LanguageDownloads::jobs`.
  - `Q_PROPERTY(int installedCount ...)`, `Q_PROPERTY(qint64 installedBytes ...)`.
  - `Q_INVOKABLE void download(const QString &code); void cancel(const QString &code); void remove(const QString &code); void refresh();`
  - After a finished download or a removal: `refresh()`, then `tellKeyboardTranslateChanged()` (writes `/apps/parrotfish-keyboard/translate-changed` with the time in ms), then `changed()`.

- [ ] **Step 1: Write the failing tests**

`translatestore-test.cpp` (style of `languages-test.cpp`, temp dirs, files written by a local `makePack(dir, code, damaged)`):
```cpp
check(TranslateStore::usableCodes(empty).isEmpty(), "nothing installed: no en either");
makePack(dir, "de"); makePack(dir, "es");
check(TranslateStore::usableCodes(dir) == QStringList({"de", "en", "es"}), "usable plus en");
makeHalfPack(dir, "fr");   // en-fr only
check(!TranslateStore::usableCodes(dir).contains("fr") && !installedOf(dir, "fr").complete, "half pack not usable");
makePack(dir, "it", /*damaged*/ true);
check(installedOf(dir, "it").broken && !TranslateStore::usableCodes(dir).contains("it"), "broken");
check(TranslateStore::catalog(srcDir + "/data/translate.json").size() >= 50, "real catalog parses");
check(TranslateStore::catalog(garbage).isEmpty(), "bad catalog: empty");
check(TranslateStore::removeLanguage(dir, "de") && !QDir(dir + "/de-en").exists() && !QDir(dir + "/en-de").exists(), "remove");
```
`translatepacks-test.cpp`: with `PARROTFISH_DATA_DIR` pointing at a test catalog (code `xx`) and `PARROTFISH_DOWNLOAD` pointing at a fake downloader script that prints `progress`/`done` and writes the pack (add that env override to `DownloadJob::program()`, which today returns the fixed `PARROTFISH_LIBEXEC_DIR` path), check `download("xx")` moves `jobs["xx"].state` through `downloading` to absent, `languages` marks `xx` installed, `installedCount == 1`, a failing fake prints `error unavailable f` and `jobs["xx"]` is `{state: "failed", error: "unavailable f"}`, `remove("xx")` clears it, and the dconf write is attempted (skip the dconf assertion if no session bus; `tests/settings` covers the real key). If `DownloadJob::program()` has no override, add `PARROTFISH_DOWNLOAD` env support there.

- [ ] **Step 2: Run to verify it fails [GHA]**

- [ ] **Step 3: Implement** `translatestore.cpp` (JSON via QJsonDocument; marker parsing mirrors `packs.cpp`), `translatepacks.cpp` (copy the queue logic of `LanguageDownloads`, job arguments `{"translate", code, TranslatePaths::packsDir()}`), register the singleton in `plugin.cpp` next to `LanguageDownloads`.

- [ ] **Step 4: Run to verify it passes [GHA]**, `no-network` still green.

- [ ] **Step 5: Commit**

```bash
git add plugin/src/translatepaths.h plugin/src/translatestore.* plugin/src/translatepacks.* plugin/src/plugin.cpp plugin/src/dconfwrite.h plugin/CMakeLists.txt tests/unit/translatestore-test.cpp tests/unit/translatepacks-test.cpp tests/CMakeLists.txt
git commit -m "feat(settings): manage translation language packs" -m "Add TranslatePacks for the settings: it lists the catalog's languages with their installed, update and broken states, runs one download at a time through parrotfish-download and tells the keyboard when a pack is added or removed. The pack scan is shared with the keyboard so both sides agree on which languages are usable."
```

### Task 7: Settings page [GHA] [DEVICE]

**Files:**
- Create: `settings/ParrotfishTranslate.qml`, `settings/TranslatePackItem.qml`
- Modify: `settings/ParrotfishSettings.qml` (row), `CMakeLists.txt` (install both pages), `tests/settings/run.sh`, `tests/settings/tst_settings.qml`, `README.md` (the downloads list)

**Interfaces:**
- Consumes: `TranslatePacks` (Task 6), `ParrotfishMobileData.qml`.
- Produces: page texts (exact, `qsTr`): header "Translation"; intro "Translate while you type, on the phone." and "Nothing you type is sent anywhere."; sections "Installed" (with total MB), "Updates", "Download"; footer "English is included with any language.", "Between two languages other than English, the translation goes through English." and "Models by Mozilla (Firefox Translations), MPL 2.0."; row errors "No connection. Tap to continue" (`network`), "Not enough space (needs %1 MB)" (`space`), "The file did not match and was removed" (`checksum`), "No longer available: update the keyboard" (`unavailable`), "Could not write the files" (`write`); running "%1 of %2 MB", "Checking..."; broken row "Damaged: tap to download again"; mobile data "Mobile data: tap again to download (%1 MB)". Delete through the context menu "Delete" with `Remorse` "Deleting %1". Settings row "Translation" with value "%n languages" (or "No languages") shown only when `TranslatePacks.available`.
- Language label: the catalog's `native` name, the English `name` and size on the second line; sorted by `native` with `localeCompare`.

- [ ] **Step 1: Write the failing test `test_translatePage` in `tests/settings/tst_settings.qml`**

`run.sh`: copy `data/translate.json` to `$TMP/data/`, export `PARROTFISH_TRANSLATE_HELPER=/bin/true`, create a complete `de` pack and a broken `it` pack with `tests/translate/fakepack.py` (catalog versions so that `de` is current, plus a `nl` pack with `model 0.1` for an update; `fakepack.py` gains `--version V`). `TranslatePackItem` exposes `pack` (the `TranslatePacks.languages` entry), `section` (`"installed"`, `"update"`, `"download"`) and `subtitle`; the test helper `packRow(page, code, section)` finds the shown item with those values, like `row()` does for languages.
```js
function test_translatePage() {
    var s = load("ParrotfishSettings.qml")
    verify(byLabel(s, "Translation") !== null, "row shown when the helper is installed")
    s.destroy()
    var p = load("ParrotfishTranslate.qml")
    compare(headers(p), ["Installed", "Updates", "Download"])
    verify(packRow(p, "de", "installed") !== null)
    verify(packRow(p, "nl", "update") !== null)
    compare(packRow(p, "it", "installed").subtitle, "Damaged: tap to download again")
    verify(packRow(p, "fr", "download") !== null && packRow(p, "fr", "installed") === null)
    verify(byLabel(p, "Models by Mozilla (Firefox Translations), MPL 2.0.") !== null)
    MobileData.route = "cellular"
    packRow(p, "fr", "download").clicked(null)
    compare(p.armed, "fr", "first tap on mobile data only warns")
    compare(TranslatePacks.jobs["fr"], undefined)
    compare(p.errorText("space 130000000"), "Not enough space (needs 130 MB)")
    compare(p.errorText("unavailable model.enfr.intgemm.alphas.bin"), "No longer available: update the keyboard")
    compare(p.errorText("checksum x"), "The file did not match and was removed")
    compare(p.errorText("network timeout"), "No connection. Tap to continue")
    p.destroy()
}
```

- [ ] **Step 2: Run to verify it fails [GHA]**

- [ ] **Step 3: Implement** the page after `ParrotfishLanguages.qml`'s patterns (`jobText`, `errorText`, `megabytes`, `armed`, the mobile-data loader) and `TranslatePackItem.qml` after `LanguageGetItem.qml` (property `pack`, `subtitle` readonly string, `ListItem` with `menu` for installed rows). Add the row to `ParrotfishSettings.qml` after "Voice input". README: add the pack download to the list of the only network accesses.

- [ ] **Step 4: Run to verify it passes [GHA]** (`settings` test, no QML warnings).

- [ ] **Step 5: Device check [DEVICE]**: download a tiny pack and a CJK pack on Wi-Fi; interrupt (airplane mode) and continue; first tap on mobile data warns; delete with the remorse timer; low storage message if a full disk can be simulated safely.

- [ ] **Step 6: Commit**

```bash
git add settings/ParrotfishTranslate.qml settings/TranslatePackItem.qml settings/ParrotfishSettings.qml CMakeLists.txt tests/settings/run.sh tests/settings/tst_settings.qml README.md
git commit -m "feat(settings): add the translation languages page" -m "Show the languages Mozilla publishes with their sizes, download one on a tap (two on mobile data), show progress, plain error texts and a repair action for a damaged pack, and delete with the usual remorse timer. The page and its row appear only on builds that include the translation helper."
```

## Phase C: The strip with live translation (spec step 4, section 17.1)

### Task 8: `Translator` (keyboard side, C++) [GHA]

**Files:**
- Create: `plugin/src/translator.h`, `plugin/src/translator.cpp`, `tests/unit/translator-test.cpp`
- Modify: `plugin/src/plugin.cpp`, `plugin/CMakeLists.txt`, `tests/CMakeLists.txt`

**Interfaces:**
- Consumes: `HelperProcess`, `TranslatePaths`, `TranslateStore::usableCodes` (Task 6), helper protocol (Task 1).
- Produces (QML singleton `Translator`):
  ```cpp
  Q_PROPERTY(bool available READ available NOTIFY availableChanged)       // helper executable && languages non-empty
  Q_PROPERTY(QStringList languages READ languages NOTIFY availableChanged) // TranslateStore::usableCodes
  Q_PROPERTY(QString from READ from WRITE setFrom NOTIFY pairChanged)
  Q_PROPERTY(QString to READ to WRITE setTo NOTIFY pairChanged)
  Q_PROPERTY(QString state READ state NOTIFY stateChanged)    // "", "loading", "working", "failed"
  Q_PROPERTY(QString error READ error NOTIFY stateChanged)    // "", "unsupported", "missing", "damaged", "memory", "stopped", "cannot run"
  Q_PROPERTY(QString errorLanguage READ errorLanguage NOTIFY stateChanged)   // the non-English side of the failing pair
  Q_PROPERTY(QString source READ source NOTIFY resultChanged)  // the text `result` translates
  Q_PROPERTY(QString result READ result NOTIFY resultChanged)
  Q_INVOKABLE void refresh();            // rescan packs; stop the helper (it may hold a deleted file)
  Q_INVOKABLE void prepare();            // load the current pair ahead of typing
  Q_INVOKABLE void translate(const QString &text);
  Q_INVOKABLE void swap();
  Q_INVOKABLE void clear();              // drop source/result, send forget
  ```
  Rules: at most one translate request in flight; a call while one is in flight only stores the latest text (sent when the reply arrives); a reply whose SEQ is not the in-flight one is ignored; `translate("")` clears the result without a request; same text as `source` with a result: no request. `setRestartAfterCrash(false)`. After `started()`, resend only the pending text. `exited` while a request is in flight or `failed`: `state "failed"`, `error "stopped"` (or `"cannot run"` when `HelperProcess::failed` says so), `source`/`result` unchanged. `model loading` -> `state "loading"`; request sent -> `"working"`; `ok` -> `""`. `from`/`to` are plain properties (the session binds them to dconf). Log file name `translate.log` (events only, never text).

- [ ] **Step 1: Write the failing test `tests/unit/translator-test.cpp`** (style of `voiceinput-test.cpp`; stand-in helper path from argv, packs made in a temp HOME with a local `makePack`, `PARROTFISH_TRANSLATE_IDLE=2`)

```cpp
// availableWithPack
check(!t.available(), "no pack"); makePack("de"); t.refresh(); check(t.available() && t.languages() == QStringList({"de", "en"}));
// directAndPivot
t.setFrom("de"); t.setTo("en"); t.translate("Hallo"); waitFor([&]{ return t.result() == "en:Hallo"; });
check(t.source() == "Hallo" && t.state().isEmpty());
makePack("es"); t.refresh(); t.setFrom("es"); t.setTo("de"); t.translate("Hola"); waitFor(result == "de:en:Hola");
// latestWins: translate("!slowa"), translate("ab"), translate("abc") at once -> exactly two requests sent, final result "en:abc", "en:ab" never shown
// staleReplyIgnored: covered by latestWins (no intermediate resultChanged with "en:ab")
// crashKeepsSource: translate("Hallo") ok, then translate("!crash") -> state "failed", error "stopped", source "Hallo", result "en:Hallo"; translate("Welt") afterwards works (helper restarted on demand)
// hangTimesOut: translate("!hang") -> within 3 s state "failed", error "stopped"
// damagedPack: makePack("it", damaged) -> not in languages; setFrom("it") translate("x") -> error "damaged", errorLanguage "it" (marker sizes differ)
// badModel: makePack("nl", bad) -> translate -> error "damaged", errorLanguage "nl"
// unsupported: setFrom("fr") (no pack) translate("x") -> error "unsupported"
// rescanStopsHelper: translate ok; remove de pack; refresh() -> helper exited (HelperProcess::exited seen), languages lacks "de"
// cannotRun: PARROTFISH_TRANSLATE_HELPER = a temp script `#!/bin/sh\nexit 2` -> translate("x") -> state "failed", error "cannot run"
// swap: from de to en -> swap() -> from en to de, result cleared
// idleExit: after a result, wait 3 s -> helper gone (exited signal); next translate works
```

- [ ] **Step 2: Run to verify it fails [GHA]**

- [ ] **Step 3: Implement `translator.cpp`** on `HelperProcess(TranslatePaths::helper(), {TranslatePaths::packsDir(), idle}, "translate.log")`; register `qmlRegisterSingletonType<Translator>(uri, 1, 0, "Translator", ...)`.

- [ ] **Step 4: Run to verify it passes [GHA]**; `no-network` green.

- [ ] **Step 5: Commit**

```bash
git add plugin/src/translator.* plugin/src/plugin.cpp plugin/CMakeLists.txt tests/unit/translator-test.cpp tests/CMakeLists.txt
git commit -m "feat(plugin): talk to the translation helper from the keyboard" -m "Add the Translator singleton: it keeps at most one request in flight and sends only the newest text after it, drops stale replies, reports loading, failures and damaged packs, and survives the helper crashing or hanging without losing what was typed. Rescanning after a pack change stops the helper so it never holds a deleted file."
```

### Task 9: `StripField` and the field seam [GHA]

No behaviour change for normal typing: every handler and helper object reads and writes the field through a `field` property that is `MInputMethodQuick` until a session opens.

**Files:**
- Create: `plugin/qml/StripField.qml`, `tests/qml/tst_stripfield.qml`, `tests/qml/run-stripfield.sh` (or a second `-input` in `run.sh`)
- Modify: `plugin/qmldir`, `handler/ParrotfishHandler.qml`, `handler/ParrotfishPlainHandler.qml`, `plugin/qml/FieldWriter.qml`, `plugin/qml/DeleteDrag.qml`, `layouts/parrotfish/BackspaceDrag.qml`, `layouts/parrotfish/SpaceCursor.qml`, `tests/CMakeLists.txt`

**Interfaces:**
- Produces (`StripField`, a `QtObject`):
  - Properties as `MInputMethodQuick`: `string surroundingText`, `bool surroundingTextValid: true`, `int cursorPosition`, `int anchorPosition` (equals `cursorPosition`: native-like), `bool hasSelection: false`, `bool hiddenText: false`, `bool predictionEnabled: true`, `bool autoCapitalizationEnabled: true`, `int contentType: Maliit.FreeTextContentType`; signals come from the properties (`surroundingTextChanged`, `cursorPositionChanged`) plus `signal focusTargetChanged(bool activeEditor)` (never emitted).
  - Own: `string preedit`, `readonly property string text` (surroundingText with preedit inserted at the cursor), `int maxLength: 1000`, `signal capped()`, `function clear()`.
  - Methods: `sendPreedit(text, attributes, replaceStart, replaceLength)`, `sendCommit(text, replaceStart, replaceLength, cursorPos)` (replace range relative to the cursor, as Maliit; text beyond `maxLength` cut and `capped()` emitted), `sendKey(key, modifiers, text, type)` handling `Qt.Key_Backspace` (one code point, surrogate pairs whole), `Qt.Key_Left`, `Qt.Key_Right`, `Qt.Key_Home`, `Qt.Key_End`; any other key ignored; release events (`type === Maliit.KeyRelease`) ignored.
- Produces (seam): `ParrotfishHandler` and `ParrotfishPlainHandler`:
  `readonly property QtObject field: keyboard.layout && keyboard.layout.translateSession && keyboard.layout.translateSession.open ? keyboard.layout.translateSession.field : MInputMethodQuick`. `FieldWriter`, `DeleteDrag`: `property QtObject field: MInputMethodQuick`, set by the handler (`FieldWriter { id: fieldWriter; field: inputHandler.field }`). `BackspaceDrag`, `SpaceCursor`: read `_handler.field` when it exists, else `MInputMethodQuick`. `fieldtext.js` unchanged (it already takes the object as `mim`).
  Rename only these members: `surroundingText`, `surroundingTextValid`, `cursorPosition`, `anchorPosition`, `hasSelection`, `hiddenText`, `predictionEnabled`, `autoCapitalizationEnabled`, `contentType`, `sendCommit`, `sendPreedit`, `sendKey`, and `Connections` that watch `onSurroundingTextChanged`/`onCursorPositionChanged`/`onFocusTargetChanged`. Keep `MInputMethodQuick.active`, `.extensions`, `.actionKeyOverride`, `onActiveChanged`, `onInputMethodReset` on the real object. The layout file `ParrotfishKeyboard.qml` and `FieldKind` stay on `MInputMethodQuick` (they describe the app's field).

- [ ] **Step 1: Write the failing test `tests/qml/tst_stripfield.qml`**

```js
function test_commitAndCursor() { f.sendCommit("hello"); compare(f.surroundingText, "hello"); compare(f.cursorPosition, 5) }
function test_preeditInText() { f.sendCommit("a "); f.sendPreedit("wor"); compare(f.text, "a wor"); compare(f.surroundingText, "a ") }
function test_replacingCommit() { f.sendCommit("teh "); f.sendCommit("the", -4, 3); compare(f.surroundingText, "the ") }
function test_backspaceSurrogates() { f.sendCommit("a😀"); f.sendKey(Qt.Key_Backspace, 0, "\b", 0); compare(f.surroundingText, "a") }
function test_arrows() { f.sendCommit("abc"); f.sendKey(Qt.Key_Left, 0, "", 0); f.sendCommit("X"); compare(f.surroundingText, "abXc") }
function test_returnIgnored() { f.sendKey(Qt.Key_Return, 0, "\r", 0); compare(f.surroundingText, "") }
function test_capStopsInput() { var n = 0; f.capped.connect(function() { ++n }); f.sendCommit(Array(1001).join("x") + "yz"); compare(f.surroundingText.length, 1000); compare(n, 1) }
function test_clear() { f.sendCommit("x"); f.sendPreedit("y"); f.clear(); compare(f.text, ""); compare(f.cursorPosition, 0) }
```
Seam guards: `test_fieldIsTheAppsWhenClosed` in `tests/qml/tst_handler.qml` (`compare(handler.field, MInputMethodQuick)`), and a new `tests/qml/seam-scan.sh SOURCE_DIR` registered as ctest `qml-seam`, which fails if `handler/ParrotfishHandler.qml`, `handler/ParrotfishPlainHandler.qml`, `plugin/qml/FieldWriter.qml` or `plugin/qml/DeleteDrag.qml` contain `MInputMethodQuick\.(surroundingText|surroundingTextValid|cursorPosition|anchorPosition|hasSelection|hiddenText|predictionEnabled|autoCapitalizationEnabled|contentType|send(Commit|Preedit|Key))` (so a later upstream merge that adds a direct reference shows at once).

- [ ] **Step 2: Run to verify it fails [GHA]**

- [ ] **Step 3: Implement** `StripField.qml` (model it on `tests/qml/stubs/com/meego/maliitquick/MInputMethodQuick.qml` with `insertsCommits` and `movesCursor` behaviour fixed on), add `StripField 1.0 StripField.qml` to `plugin/qmldir`, then do the rename per file (plain reads for QML, no language server). Keep each call site a one-identifier change so upstream merges stay easy.

- [ ] **Step 4: Run to verify it passes [GHA]**: `qml`, `qml-layout`, `qml-seam`, the new strip-field test and every existing test green with no change to their expectations.

- [ ] **Step 5: Commit** (two commits: StripField with its test, then the seam with its guard)

```bash
git add plugin/qml/StripField.qml plugin/qmldir tests/qml/tst_stripfield.qml tests/qml/run.sh tests/CMakeLists.txt
git commit -m "feat(plugin): add a text field model for the translation strip" -m "Add StripField, which offers the part of Maliit's field interface the handlers use, backed by a string and a cursor, and stops at 1000 characters so a translation request stays small."
git add handler/ParrotfishHandler.qml handler/ParrotfishPlainHandler.qml plugin/qml/FieldWriter.qml plugin/qml/DeleteDrag.qml layouts/parrotfish/BackspaceDrag.qml layouts/parrotfish/SpaceCursor.qml tests/qml/seam-scan.sh tests/qml/tst_handler.qml tests/CMakeLists.txt
git commit -m "refactor(handler): reach the field through one property" -m "Let the handlers, the field writer and the delete and cursor gestures use a field property instead of naming Maliit's object directly. It is still Maliit's field everywhere, so typing is unchanged; the translation strip will point it at its own text. A scan fails the checks if a merge brings a direct reference back."
```

### Task 10: `TranslateSession`, key routing and live preedit [GHA]

**Files:**
- Create: `plugin/qml/TranslateSession.qml`, `plugin/qml/LiveOutput.qml`
- Modify: `plugin/qmldir`, `layouts/parrotfish/ParrotfishKeyboard.qml` (session instance, `translateAllowed`), `handler/ParrotfishHandler.qml`, `handler/ParrotfishPlainHandler.qml`, `tests/qml/run.sh` (stand-in helper, packs), `tests/qml/tst_handler.qml`, `tests/qml/stubs/com/meego/maliitquick/MInputMethodQuick.qml` (a `preedit` property set by `sendPreedit`, only if missing)
- Create: `tests/qml/stubs/Sailfish/Silica/Clipboard.qml` (copy of `tests/settings/stubs/Sailfish/Silica/Clipboard.qml`) and its line in `tests/qml/stubs/Sailfish/Silica/qmldir`; upstream's handler stubs have none

**Interfaces:**
- Consumes: `StripField`, `field` seam (Task 9), `Translator` (Task 8), `FieldWriter` (for Task 11), `fieldtext.js`.
- Produces (`LiveOutput`, a `QtObject` owned by the session, the only writer of translations to the real field `MInputMethodQuick`):
  - `property string mode` (`"preedit"` or `"plain"`), chosen by `function start()` per plan ruling 16; `readonly property string shown` (the text now in the field, prefix included, `""` when nothing is shown); `readonly property bool tracking`.
  - `function show(result)`: the translation of the current strip text. The first non-empty show decides the prefix (ruling 21). Preedit mode: `MInputMethodQuick.sendPreedit(prefix + result)`; `show("")` sends `sendPreedit("")`. Plain mode in this task: nothing is sent while typing (Task 11 adds the live replacement); the result is only remembered.
  - `function finalise()`: preedit mode: `sendCommit(shown)` (which replaces the preedit); plain mode in this task: one plain `sendCommit(prefix + result)` of the remembered result. Then forgets everything (`shown = ""`, prefix undecided).
  - `function keep()` (X): preedit mode commits the preedit as `finalise()` does; plain mode forgets without sending. `function abandon()` (focus loss, hide, app reset): forgets without sending anything (ruling 17).
- Produces (`TranslateSession`, a `QtObject`, instantiated in the layout as `readonly property QtObject translateSession: TranslateSession {}`, not a child):
  - `readonly property bool open`, `readonly property QtObject field` (its `StripField`), `readonly property QtObject live` (its `LiveOutput`), `property bool accepting`, `property string notice` (`""`, `"cap"`, `"empty"`).
  - `function begin(handler)` -> bool: refuses (false) when `handler.translateBegin` is not a function, `MInputMethodQuick.hiddenText`, or `!Translator.available`; else calls `handler.translateBegin()` while the field is still the app's (the word being typed is committed to the app), sets `From` per decision 3 (`handler.typingLanguage` if it is in `Translator.languages` and differs from `to`), `Translator.prepare()`, `live.start()`, then `open = true`.
  - Live: on `Translator.resultChanged`, while open, when `Translator.source === field.text`, call `live.show(Translator.result)`. When `field.text` becomes empty: `live.show("")` (ruling 19) and `Translator.clear()`.
  - `function accept()` -> bool: false when `field.text` is blank; else `handler.translateFlush()`, then if `Translator.source === field.text` and `Translator.state === ""` and `result !== ""` finalise now, otherwise set `accepting`, call `Translator.translate(field.text)` and finalise when `Translator.source === field.text` arrives; on `Translator.state === "failed"` stop accepting and finalise nothing (the last live text stays, the strip keeps its text). Finalise: `live.show(result)` if not shown yet, `live.finalise()`, `field.clear()`, `Translator.clear()`; the strip stays open.
  - `function end()` (X and the bar button): `live.keep()`, then `handler.translateEnd()` while open, `field.clear()`, `Translator.clear()` (sends `forget`), `open = false`, `accepting = false`. `function drop()` (focus loss, hide, layout out of use): the same with `live.abandon()` instead of `live.keep()`.
  - Debounce: on `field.text` change, translate at once when the last character is whitespace or punctuation (`/[\s.,;:!?)\]"']$/`), otherwise restart a 350 ms `Timer`.
  - dconf: `ConfigurationValue`s for `translate-from` (default `""`), `translate-to` (default `"en"`, or the first non-English installed language when From is English), `translate-changed` (on change: `Translator.refresh()`; if From or To is no longer installed, pick per the defaults).
  - Calls `drop()` on `MInputMethodQuick.activeChanged` to false, `MInputMethodQuick.focusTargetChanged`, `MInputMethodQuick.hiddenText` becoming true, and when the layout's `layoutInUse` becomes false. On `MInputMethodQuick.inputMethodReset` while a live preedit is shown: implicit OK (ruling 18): `live.abandon()`, `field.clear()`, `Translator.clear()`, the strip stays open.
- Produces (handler hooks, both handlers): `function translateBegin()` (as `cursorSlideBegin`: commit preedit to the app, keep corrections, forget recent), `function translateFlush()` (`if (preedit !== "") commit(preedit)`), `function translateEnd()` (`fieldWriter.reset()`, `preedit = ""`, one-shots cleared, then `_committedOutside(FieldText.before(MInputMethodQuick), "translate")` so the next app report sets the context), `readonly property string typingLanguage` (`predictionEngine.leadingLanguage.split("_")[0]`, `""` in the plain handler), `readonly property bool translating: field !== MInputMethodQuick`. `PredictionEngine.learnPaused` binding gains `|| translating` (decision 5). The handler's own reactions to the app's field (`onSurroundingTextChanged`, `onInputMethodReset` and so on) must not treat the session's live preedit or live text as the user's word.
- Produces (routing in `_keyClick`, main handler; the plain handler mirrors it): while `translating`, a key path that would return false must not reach the app: Return -> `translateFlush()`, then `return keyboard.layout.translateSession.accept()` (false only for a blank strip, which lets Jolla's keyboard send Return to the app); Backspace returning false -> `field.sendKey(Qt.Key_Backspace, 0, "\b", Maliit.KeyClick)`, return true; any other key with text returning false -> `field.sendCommit(text)`, return true; `Qt.Key_Paste` -> `field.sendCommit(Clipboard.text)`, return true. `startVoice()` refuses while translating.

- [ ] **Step 1: Write the failing tests in `tests/qml/tst_handler.qml`**

`run.sh`: `export PARROTFISH_TRANSLATE_HELPER="$BUILD/translate/parrotfish-translate-standin"`, make `de` and `es` packs under `$TMP/home/.local/share/parrotfish-keyboard/translate` with `fakepack.py`. The `Letters` stand-in layout gains `property QtObject translateSession: TranslateSession {}` and `property bool layoutInUse: true`. Helpers: `type(s)` taps keys; `native()` sets the stub to a native field (`surroundingTextValid = true`, `anchorPosition = 0`); `android()` sets `anchorPosition = -1`; `openStrip()` calls `keyboard.layout.translateSession.begin(handler)`; `waitResult(text)`.

```js
function test_translateOpenCommitsWordToApp() { type("hel"); openStrip(); compare(MInputMethodQuick.committedText, "hel"); compare(handler.preedit, "") }
function test_translateKeysGoToStrip() { openStrip(); type("hallo welt"); compare(MInputMethodQuick.committedText, ""); compare(MInputMethodQuick.sentKeys.length, 0); compare(session.field.text, "hallo welt") }
function test_translateBackspaceInStrip() { openStrip(); type("ab "); tap(backspace); tap(backspace); compare(session.field.text, "a"); compare(MInputMethodQuick.sentKeys.length, 0) }
function test_translateSuggestionActsOnStrip() { openStrip(); type("helo"); handler.applyPrediction("hello", 0); compare(session.field.text.indexOf("hello"), 0); compare(MInputMethodQuick.committedText, "") }
function test_liveNativeShowsPreedit() { native(); openStrip(); Translator.from = "de"; Translator.to = "en"; type("Hallo"); waitResult("en:Hallo"); compare(MInputMethodQuick.preedit, "en:Hallo"); compare(MInputMethodQuick.committedText, "") }
function test_liveNativeUpdates() { native(); openStrip(); type("Hallo "); waitResult("en:Hallo "); type("Welt"); waitResult("en:Hallo Welt"); compare(MInputMethodQuick.preedit, "en:Hallo Welt"); compare(MInputMethodQuick.committedText, "") }
function test_translateOkFinalisesOnce() { native(); openStrip(); type("Hallo"); waitResult("en:Hallo"); verify(session.accept()); compare(MInputMethodQuick.committedText, "en:Hallo"); compare(MInputMethodQuick.preedit, ""); verify(session.open); compare(session.field.text, "") }
function test_translateOkWaitsForCurrentText() { native(); openStrip(); type("!slowa"); type("b"); verify(session.accept()); wait(50); compare(MInputMethodQuick.committedText, ""); tryCompare(MInputMethodQuick, "committedText", "en:!slowab", 2000) }
function test_translateEnterRules() { native(); openStrip(); type("Hallo"); waitResult("en:Hallo"); verify(tapReturn() === true); compare(MInputMethodQuick.committedText, "en:Hallo"); verify(tapReturn() === false, "empty strip: Return goes to the app") }
function test_translateSpaceBeforeLive() { native(); MInputMethodQuick.surroundingText = "ok"; MInputMethodQuick.cursorPosition = 2; openStrip(); type("Hallo"); waitResult("en:Hallo"); compare(MInputMethodQuick.preedit, " en:Hallo"); session.accept(); compare(MInputMethodQuick.committedText, " en:Hallo") }
function test_translateCloseKeepsField() { native(); openStrip(); type("Hallo"); waitResult("en:Hallo"); session.end(); compare(MInputMethodQuick.committedText, "en:Hallo"); verify(!session.open); compare(session.field.text, "") }
function test_translateEmptyStripRemovesLive() { native(); openStrip(); type("ab"); waitResult("en:ab"); tap(backspace); tap(backspace); tryCompare(MInputMethodQuick, "preedit", "", 1000); compare(MInputMethodQuick.committedText, "") }
function test_translateFocusLossSendsNothing() { native(); openStrip(); type("Hallo"); waitResult("en:Hallo"); var n = MInputMethodQuick.preedits.length; MInputMethodQuick.focusTargetChanged(true); verify(!session.open); compare(MInputMethodQuick.committedText, ""); compare(MInputMethodQuick.preedits.length, n, "nothing sent to the new field"); compare(Translator.result, "") }
function test_translateResetIsImplicitOk() { native(); openStrip(); type("Hallo"); waitResult("en:Hallo"); MInputMethodQuick.inputMethodReset(); verify(session.open); compare(session.field.text, ""); compare(session.live.shown, "") }
function test_translateHideCloses() { openStrip(); MInputMethodQuick.active = false; verify(!session.open); MInputMethodQuick.active = true }
function test_translateNoLearning() { openStrip(); verify(handler.engine.learnPaused); session.end(); verify(!handler.engine.learnPaused) }
function test_translatePasswordRefused() { MInputMethodQuick.hiddenText = true; verify(!session.begin(handler)); MInputMethodQuick.hiddenText = false }
function test_translateFromFollowsLayout() { /* leadingLanguage "es" installed */ openStrip(); compare(Translator.from, "es") }
function test_translateFailureFinalisesNothing() { native(); openStrip(); type("Hallo "); waitResult("en:Hallo "); type("!crash"); session.accept(); tryCompare(Translator, "state", "failed", 3000); compare(MInputMethodQuick.committedText, ""); compare(MInputMethodQuick.preedit, "en:Hallo ", "last live text stays"); compare(session.field.text, "Hallo !crash") }
function test_translatePlainFieldCommitsOnOk() { android(); openStrip(); type("Hallo"); waitResult("en:Hallo"); session.accept(); compare(MInputMethodQuick.committedText, "en:Hallo"); compare(MInputMethodQuick.preedits.length, 0, "no preedit in an Android field") }
function test_translatePasteGoesToStrip() { Clipboard.text = "Guten Tag"; openStrip(); tapKey(Qt.Key_Paste); compare(session.field.text, "Guten Tag"); compare(MInputMethodQuick.committedText, "") }
function test_translateVoiceRefused() { openStrip(); handler.startVoice(); compare(Voice.state, "off") }
function test_translatePlainHandler() { openStrip(plainHandler); tapWith(plainHandler, "a"); compare(MInputMethodQuick.committedText, ""); compare(session.field.text, "a") }
```
(`test_translatePlainFieldCommitsOnOk` is replaced by Task 11's live tests; Task 11 changes its expectation.)

- [ ] **Step 2: Run to verify it fails [GHA]**

- [ ] **Step 3: Implement** `LiveOutput.qml` and `TranslateSession.qml` (register both in `plugin/qmldir`), the layout's instance and `readonly property bool translateAllowed: !_fieldKind.password && ownHandler !== undefined && typeof ownHandler.translateBegin === "function"` (the pinyin handler has no `translateBegin`, so it is refused), and the handler hooks and routing above.

- [ ] **Step 4: Run to verify it passes [GHA]**; all earlier `tst_handler` tests unchanged and green.

- [ ] **Step 5: Commit**

```bash
git add plugin/qml/TranslateSession.qml plugin/qml/LiveOutput.qml plugin/qmldir layouts/parrotfish/ParrotfishKeyboard.qml handler/ParrotfishHandler.qml handler/ParrotfishPlainHandler.qml tests/qml/run.sh tests/qml/tst_handler.qml tests/qml/stubs
git commit -m "feat(handler): type into the translation strip and show the translation live" -m "Add TranslateSession: opening it commits the word being typed into the app, then every key, suggestion, gesture and paste acts on the strip's text, and in native fields the translation of that text appears in the field as preedit while typing. OK or Enter commits exactly the translation of the text in the strip and clears the strip, X keeps what the field shows, and losing focus or hiding the keyboard sends nothing more. Strip words are not learned, and password fields and the pinyin handler cannot open it."
```

### Task 11: Live translation in Android fields and terminals [GHA]

**Files:**
- Modify: `plugin/qml/LiveOutput.qml`, `plugin/qml/TranslateSession.qml` (only if the tracking signal needs wiring), `tests/qml/tst_handler.qml`, `tests/qml/stubs/com/meego/maliitquick/MInputMethodQuick.qml` (only if a missing behaviour shows up: Backspace applied to the text when `insertsCommits`)

**Interfaces:**
- Consumes: `LiveOutput` and `TranslateSession` (Task 10), `FieldWriter.backspace()` and the late-report tolerance of `FieldWriter.dropIfMoved` (reuse, do not copy logic blocks: a `FieldWriter` instance on the real field, or a small shared function in `fieldtext.js` if extraction is cleaner).
- Produces (plain mode of `LiveOutput`, spec 17.1 rule 1 and plan rulings 18 to 21):
  - `show(result)`: while `tracking`, replace the shown text with `prefix + result`: keep the common prefix of old and new, one `backspace()` per code point of the old remainder, then `sendCommit` of the new remainder (ruling 20). `show("")` deletes everything it inserted. Not tracking: nothing is sent.
  - Tracking starts with the first insertion and is lost for good (for this strip sentence) when a field report no longer matches: the text before the cursor does not end with what the keyboard inserted, allowing for late App Support reports of earlier states as `dropIfMoved` does, or the cursor moved away from the end of the inserted text. On loss: `signal lost()`; the session treats it as an implicit OK (ruling 18): nothing more sent, strip cleared, `Translator.clear()`.
  - `finalise()` and `keep()` in plain mode: stop tracking, send nothing (the text is already there). If no translation was shown yet (OK before the first result), `finalise()` inserts it once with one plain commit.
  - Terminals (`FieldWriter.maybeTerminal()`): the same path; `backspace()` already sends the deleting commit they need.

- [ ] **Step 1: Write the failing tests in `tests/qml/tst_handler.qml`** (stub with `insertsCommits = true` so commits and Backspace change `surroundingText`; `android()` sets `anchorPosition = -1`)

```js
function test_livePlainShowsWhileTyping() { android(); openStrip(); type("Hallo"); waitResult("en:Hallo"); compare(MInputMethodQuick.surroundingText, "en:Hallo"); compare(MInputMethodQuick.preedits.length, 0) }
function test_livePlainReplacesOnlyItsText() { android(); MInputMethodQuick.surroundingText = "Hi "; MInputMethodQuick.cursorPosition = 3; openStrip(); type("Hallo "); waitResult("en:Hallo "); type("Welt"); waitResult("en:Hallo Welt"); compare(MInputMethodQuick.surroundingText, "Hi en:Hallo Welt"); verify(backspacesSent() === 0, "only appended: no Backspace") }
function test_livePlainChangedWordUsesBackspace() { android(); openStrip(); type("ab"); waitResult("en:ab"); tap(backspace); type("c"); waitResult("en:ac"); compare(MInputMethodQuick.surroundingText, "en:ac"); compare(backspacesSent(), 1) }
function test_livePlainOkWaits() { android(); openStrip(); type("!slowa"); type("b"); verify(session.accept()); tryCompare(MInputMethodQuick, "surroundingText", "en:!slowab", 2000); compare(session.field.text, "") }
function test_livePlainOkStopsTracking() { android(); openStrip(); type("Hallo"); waitResult("en:Hallo"); session.accept(); type("x"); waitResult("en:x"); compare(MInputMethodQuick.surroundingText, "en:Hallo en:x") }
function test_livePlainStopsWhenMoved() { android(); openStrip(); type("Hallo "); waitResult("en:Hallo "); MInputMethodQuick.surroundingText = "something else"; MInputMethodQuick.cursorPosition = 4; compare(session.field.text, "", "implicit OK"); type("Welt"); waitResult("en:Welt"); verify(MInputMethodQuick.surroundingText.indexOf("something") === 0, "the user's text is never deleted") }
function test_livePlainLateReportKeepsTracking() { android(); openStrip(); type("Hallo "); waitResult("en:Hallo "); type("Welt"); waitResult("en:Hallo Welt"); reportLate("en:Hallo "); type("!"); waitResult("en:Hallo Welt!"); compare(session.field.text, "Hallo Welt!", "still tracking") }
function test_livePlainEmptyStripDeletes() { android(); openStrip(); type("ab"); waitResult("en:ab"); tap(backspace); tap(backspace); tryCompare(MInputMethodQuick, "surroundingText", "", 1000) }
function test_livePlainCloseKeeps() { android(); openStrip(); type("Hallo"); waitResult("en:Hallo"); session.end(); compare(MInputMethodQuick.surroundingText, "en:Hallo") }
function test_livePlainFocusLoss() { android(); openStrip(); type("Hallo"); waitResult("en:Hallo"); var n = MInputMethodQuick.sentKeys.length; MInputMethodQuick.focusTargetChanged(true); compare(MInputMethodQuick.sentKeys.length, n); verify(!session.open) }
function test_livePlainTerminal() { android(); MInputMethodQuick.autoCapitalizationEnabled = false; openStrip(); type("ab"); waitResult("en:ab"); tap(backspace); type("c"); waitResult("en:ac"); verify(deletingCommitsSent() >= 1, "terminal: deleting commit, not the Backspace key") }
```
`test_translatePlainFieldCommitsOnOk` from Task 10 is removed (superseded by `test_livePlainShowsWhileTyping`). `backspacesSent()`, `deletingCommitsSent()` and `reportLate(text)` are test helpers over the stub's records.

- [ ] **Step 2: Run to verify it fails [GHA]**
- [ ] **Step 3: Implement** the plain mode in `LiveOutput.qml`.
- [ ] **Step 4: Run to verify it passes [GHA]**; every Task 10 test and earlier `tst_handler` test green.
- [ ] **Step 5: Commit**
```bash
git add plugin/qml/LiveOutput.qml plugin/qml/TranslateSession.qml plugin/qml/FieldWriter.qml plugin/qml/fieldtext.js tests/qml/tst_handler.qml tests/qml/stubs/com/meego/maliitquick/MInputMethodQuick.qml
git commit -m "feat(handler): show the translation live in android fields and terminals" -m "Android app fields and terminals mishandle preedit, so the translation used to reach them only on OK. Now it is typed into the field as plain text while the user types in the strip: on each update only the part that changed is deleted with Backspace and the rest committed. If the field changes under it, the keyboard stops replacing and keeps what is there, so text the user or the app put in is never deleted."
```

### Task 12: Strip UI, bar button, landscape and height [GHA] [DEVICE]

**Files:**
- Create: `layouts/parrotfish/translate/TranslateStrip.qml`, `layouts/parrotfish/translate/LanguageGrid.qml`, `plugin/qml/TranslateBarButton.qml`
- Modify: `layouts/parrotfish/ParrotfishKeyboard.qml`, `plugin/qml/keysettings.js`, `plugin/qmldir`, `handler/ParrotfishHandler.qml` (bar button in `TopItem`), `tests/qml/run-layout.sh`, `tests/qml/tst_layout.qml`, `tests/qml/tst_handler.qml`, `README.md` (privacy), `CHANGELOG.md`

**Interfaces:**
- Consumes: `TranslateSession` (Task 10), `Translator` (Task 8), `TouchArea.find` (`layouts/parrotfish/toucharea.js`).
- Produces (layout): `TranslateStrip` as the layout's first child (before `numberRow`), so it sits between Jolla's bar and the keys; `visible: translateSession.open`; height `stripHeight` = portrait `2 * Theme.itemSizeExtraSmall + languageRowHeight` (language row, source line, translation line), landscape `Theme.itemSizeExtraSmall` (one row). `property bool pickerOpen` shows `LanguageGrid` in place of the key rows (`_rowsShown` gains `&& !pickerOpen`). Strip controls hear touches from Jolla's touch area exactly as `voice/VoicePanel.qml` does (`_controlAt`, press and release on the same control).
- Produces (strip content, `qsTr`): portrait row 1 `From` name (native), swap icon, `To` name, close icon; row 2 the source with a cursor mark and an `OK` button; row 3 the translation, or a busy indicator while `Translator.state` is `loading`, or the message. Landscape: `EN <-> DE | source | -> translation | OK | X` with upper-case codes. Messages: `missing`/`damaged` -> "%1 needs to be downloaded again" (native name), `cannot run` -> "Translation cannot start on this device", `stopped`/`memory` -> "Translation stopped. Tap to try again" (tap calls `Translator.translate(field.text)`), `cap` notice -> "That is as long as a translation can be".
- Produces (`keysettings.js`): `function stripCap(height, jolla, portrait, screenShort, bar, rows, strip)` returns `height` in portrait or when `strip <= 0`, else `Math.min(height, Math.max(Math.floor((0.75 * screenShort - bar - strip) / rows), Math.round(jolla * 0.8)))`. `_scaleKeyHeight()` applies it with `bar = Theme.itemSizeSmall`, `rows` = the shown key rows, `strip = translateSession.open ? stripHeight : 0`, and runs again on `translateSession.openChanged`.
- Produces (`TranslateBarButton`, in the handler's `TopItem` left of `EmojiBarButton`, suggestions anchored to its left edge): `property var layout`, `property bool allowed`; `visible: Translator.available && layout && layout.translateAllowed === true && allowed` (decision 4: no button without a pack); icon `image://theme/icon-m-keyboard` while open, else a translate icon (`image://theme/icon-m-language-choice` if present on Sailfish, checked on the device); tap: open -> `translateSession.end()`, closed -> `translateSession.begin(inputHandler)`; `allowed: !inputHandler.voiceActive`. Opening the strip closes the emoji panel; opening the emoji or voice panel while the strip is open keeps the strip (emoji go to the strip; voice is refused by Task 10).

- [ ] **Step 1: Write the failing tests**

`tst_layout.qml` (the real layout with stubs; `run-layout.sh` gains the stand-in helper env and packs):
```js
function test_stripFirstChild() { openStrip(); verify(strip().visible); verify(strip().y < firstKeyRow().y) }
function test_stripPortraitThreeRows() { openStrip(); compare(strip().height, layout.stripHeight); verify(strip().landscapeForm === false) }
function test_stripLandscapeOneRow() { layout.portraitMode = false; openStrip(); verify(strip().landscapeForm); compare(strip().height, Theme.itemSizeExtraSmall) }
function test_stripLandscapeHeightCap() { layout.portraitMode = false; layout.keyHeightPercent = 100; openStrip(); verify(layout.height + Theme.itemSizeSmall <= Math.ceil(0.75 * Screen.width) + 1) }
function test_stripCapFunction() {
    compare(KeySettings.stripCap(120, 100, true, 700, 80, 4, 60), 120, "portrait: no cap")
    compare(KeySettings.stripCap(120, 100, false, 1080, 80, 4, 60), 120, "room enough")
    compare(KeySettings.stripCap(120, 100, false, 700, 80, 4, 60), 96, "capped")
    compare(KeySettings.stripCap(120, 100, false, 400, 80, 4, 60), 80, "never below 80% of Jolla's")
    compare(KeySettings.stripCap(120, 100, false, 400, 80, 4, 0), 120, "strip closed: unchanged")
}
function test_pickerReplacesRows() { openStrip(); tapControl(strip(), "from"); verify(layout.pickerOpen && !firstKeyRow().visible); tapLanguage("es"); compare(Translator.from, "es"); verify(!layout.pickerOpen) }
function test_pickerListsInstalledPlusEnglish() { openStrip(); tapControl(strip(), "to"); compare(grid().codes, ["de", "en", "es"]) }
function test_swapControl() { openStrip(); Translator.from = "de"; Translator.to = "en"; tapControl(strip(), "swap"); compare(Translator.from, "en"); compare(Translator.to, "de") }
function test_closeControlKeepsField() { native(); openStrip(); session.field.sendCommit("Hallo"); waitResult("en:Hallo"); tapControl(strip(), "close"); verify(!session.open); compare(MInputMethodQuick.committedText, "en:Hallo"); compare(session.field.text, "") }
function test_messageStopped() { openStrip(); session.field.sendCommit("!crash"); tryCompare(strip(), "message", "Translation stopped. Tap to try again", 3000) }
function test_messageDamaged() { /* nl pack made with --bad */ openStrip(); Translator.from = "nl"; Translator.to = "en"; session.field.sendCommit("x "); tryCompare(strip(), "message", "Nederlands needs to be downloaded again", 3000) }
function test_messageCap() { openStrip(); session.field.sendCommit(Array(1002).join("x")); compare(strip().message, "That is as long as a translation can be") }
function test_pinyinLayoutNoStrip() { /* CJK handler active */ verify(!layout.translateAllowed) }
```
`tst_handler.qml`:
```js
function test_translateButtonHiddenWithoutPack() { /* HOME without packs, Translator.refresh() */ verify(!barButton().visible) }
function test_translateButtonOpensAndCloses() { barButton().clicked(null); verify(session.open); barButton().clicked(null); verify(!session.open) }
function test_translateButtonPasswordHidden() { MInputMethodQuick.hiddenText = true; verify(!barButton().visible) }
```
The message tests drive the states through the stand-in hooks from Task 1; do not add a test-only API to `Translator`. `TranslateStrip` exposes `readonly property string message` and `readonly property bool landscapeForm`; each control carries an `objectName` (`from`, `to`, `swap`, `close`, `ok`) for `tapControl`.

- [ ] **Step 2: Run to verify it fails [GHA]**

- [ ] **Step 3: Implement** the strip, grid, button and height cap (plain QML reads; no QML language server). README privacy section: translation runs "in a process that can't use the network"; nothing typed is stored. CHANGELOG: an entry under the next fork test version.

- [ ] **Step 4: Run to verify it passes [GHA]**

- [ ] **Step 5: Commit**

```bash
git add layouts/parrotfish/translate plugin/qml/TranslateBarButton.qml plugin/qml/keysettings.js plugin/qmldir layouts/parrotfish/ParrotfishKeyboard.qml handler/ParrotfishHandler.qml tests/qml/run-layout.sh tests/qml/tst_layout.qml tests/qml/tst_handler.qml README.md CHANGELOG.md
git commit -m "feat(layout): show the translation strip above the keys" -m "Add the strip with its language row, the text being typed and the translation, a one-row form for landscape, language pickers that list only installed languages plus English, and a bar button that appears once a language pack is installed. The landscape keyboard stays within three quarters of the screen with the strip open."
```

### Task 13: Device test round and tuning [DEVICE]

**Files:**
- Modify (only if a check fails): the files of the task that owns the failing behaviour, each fix test-first in that task's test file; `translate/helper/engine-bergamot.cpp` for `workspace` tuning; `DEVELOPMENT.md` (measured numbers).

- [ ] **Step 1: Build a test package** with Tasks 1 to 12 merged (dry-run release from Task 3, or the fork's test-build route), install on the phone.
- [ ] **Step 2: Performance [DEVICE]**: quiet phone, one tiny pack, one base-memory pack, one CJK pair, one pivot pair: first load from flash under 0.5 s, chat sentence under 150 ms, typing feels immediate; `ps -o rss` near 120 MB direct and 210 MB pivot; helper gone 60 s after the last request. Try `workspace: 64` and keep it only if speed is unchanged.
- [ ] **Step 3: Fields [DEVICE]**: Messages, Notes, Browser, Email; an Android chat app, an Android browser, a terminal (Fingerterm and an Android terminal): open strip, type: the translation shows live in the field (underlined preedit in native apps, plain text replaced in Android apps and terminals) with the right leading space, OK finalises once and clears the strip, Enter Enter sends, tapping elsewhere in an Android field stops the replacement and keeps the text, X keeps what the field shows, focus change and rotation close or keep the strip as specified, emoji go into the strip, Jolla's own paste button does not bypass the strip (if it does, hide it while the strip is open and add a test in Task 10's file).
- [ ] **Step 4: Failures [DEVICE]**: `kill -9` the helper while typing (message, retry works), delete a pack in the settings with the strip open (repair text), screen lock with the strip open.
- [ ] **Step 5: Battery [DEVICE]**: five minutes of translated typing, battery use compared with five minutes of normal typing.
- [ ] **Step 6: Commit** any fixes as `fix(<scope>): ...` with their tests, and the measured numbers:
```bash
git add DEVELOPMENT.md
git commit -m "docs(translate): record the measured translation speed and memory on the phone"
```

## Phase D: The fork's test build

### Task 14: Integration into the fork's test build [GHA] [DEVICE]

Done on a branch from `bigisoft-test` that merges `translate` (not on `translate` itself), because the tool row, edit and clipboard panels and `KeySettings.keyHeight` exist only there.

**Files:**
- Modify (on the merge branch): `plugin/qml/tools.js` (`ids` gains `"translate"`, `icon("translate")`, not in `defaultPinned`), `layouts/parrotfish/ParrotfishKeyboard.qml` (`runTool("translate")` toggles the session; `toolsBlocked` while the strip is open except the translate key; `keyHeight(...)` receives `toolRowHeight + stripHeight` and the strip cap from Task 12 is dropped in favour of it), `plugin/qml/EditBarButton.qml` and `ClipboardBarButton.qml` (hidden while the strip is open), `tests/qml/tst_panels.qml`, `tests/settings/tst_settings.qml` (tool row settings list the translate tool), `rpm/parrotfish-keyboard.spec` (test version), `CHANGELOG.md`.

**Interfaces:**
- Consumes: everything above; the fork's `Tools.pinned`, `ToolRow`, `KeySettings.keyHeight(jolla, percent, portrait, screenShort, bar, rows, toolRow)`.
- Produces: the translate tool in the tool row and its settings list; one panel at a time (opening edit or clipboard closes the strip; opening the strip closes them).

- [ ] **Step 1: Write the failing tests** in `tst_panels.qml`: `test_translateToolOpensStrip`, `test_translateToolHiddenWithoutPack`, `test_stripClosesEditPanel`, `test_editPanelClosesStrip`, `test_landscapeWithToolRowAndStrip` (keyboard within three quarters, rows not below 80% of Jolla's).
- [ ] **Step 2: Run to verify it fails [GHA]** (push the merge branch).
- [ ] **Step 3: Implement** the changes above; resolve merge conflicts at the seam by keeping one identifier per call site.
- [ ] **Step 4: Run to verify it passes [GHA]**
- [ ] **Step 5: Device check [DEVICE]**: tool row on and off, portrait and landscape, with the strip.
- [ ] **Step 6: Commit** on the merge branch:
```bash
git commit -m "build(test): merge offline translation into the test build" -m "Merge the translate branch into the fork's test build, add translation to the tool row and keep one panel open at a time, and count the strip in the landscape height together with the tool row."
```

---

### Task 15: Editing in the strip (device feedback on 1.6.2.2) [GHA] [DEVICE]

Device feedback from the owner: translation works, but in the strip "you cannot move the cursor (no drag handle / tap-to-position), and you cannot select text or edit in the middle; you can only type at the end and Backspace". Wanted: normal text editing in the strip, like a Silica text field.

**Requirements**
1. Tap to place the cursor: a tap on the source line places the cursor at the nearest character boundary (never inside a surrogate pair or a combining sequence where the repo already has helpers for that), including on the scrolled part of the line.
2. Silica-style cursor drag handle: a handle under the cursor mark (Theme colours, Silica TextField look) that can be dragged to move the cursor; the line auto-scrolls when the handle is dragged to an edge.
3. Selection: double tap or long press selects the word under the finger; two selection handles drag the ends; the selection is drawn highlighted (Theme.highlightBackgroundColor style). Typing replaces the selection, Backspace deletes it, the space-bar cursor drag (SpaceCursor) and arrow keys, if any, work with the strip as with an app field.
4. Edit in the middle: typing, Backspace, word prediction/autocorrect, emoji and paste act at the cursor, not only at the end. The handler's current preedit word must be finished (committed into the strip, as an app field's reset does) before the cursor moves by tap, handle, selection or SpaceCursor, exactly like the handler does when an app moves the cursor. Find how the handler hears a cursor move or reset in app fields (MInputMethodQuick reset/cursorPositionChanged connections, through the `field` seam or not) and give StripField the same behaviour so the handler code needs no strip-specific branch where possible.
5. Copy, Cut, Paste, Select all: while a selection exists (or after a long press on the cursor handle with no selection: Paste and Select all), show these as text controls in place of the language row in portrait (row 1) and in place of the language codes in landscape; they go back when the selection ends. Copy/Cut use the system clipboard as the rest of the keyboard does (find the existing Clipboard usage; the fork's clipboard panel stays blocked while the strip is open). Paste goes through the existing strip paste path (respects the 1000 character cap and the cap notice). Nothing typed is stored anywhere else.
6. Live translation follows the edited source: every edit changes the strip text and goes through TranslateSession and the existing LiveOutput paths unchanged. Do NOT change LiveOutput's sending rules (rulings 16-23, 25-31): editing the source must only change what is sent through the existing replace path. The source's cursor position is the strip's own; it never moves the app field's cursor.
7. Touches: the strip hears touches from Jolla's touch area as now (VoicePanel pattern, `_controlAt`, press and release on the same control, `keyboard.interactive = false` while pressed, restored on release and cancel). Long press and double tap timing from Theme or the repo's existing constants. Touches on the source line must not type keys, swipe layouts or close the keyboard.
8. Landscape one-row form gets tap-to-place, the handle and selection too (the source part of the row).
9. Out of scope: the tool row (an advisor is reviewing it separately: do not change tools.js, ToolRow, tool row layout); multi-line source display; undo.

**Files (expected, adjust to the code):** `plugin/qml/StripField.qml` (selection: anchorPosition independent of cursorPosition, hasSelection, selectedText, commit and Backspace replacing the selection, a reset-like signal on cursor moves), `layouts/parrotfish/translate/TranslateStrip.qml` (source line: hit testing, handles, selection drawing, edit controls), maybe a new `layouts/parrotfish/translate/StripSource.qml` and `StripHandle.qml`, `plugin/qml/TranslateSession.qml` only if needed, handler files only if the seam needs it, `tests/qml/tst_stripfield.qml`, `tests/qml/tst_strip.qml`, `tests/qml/tst_handler.qml`, `CHANGELOG.md`.

**Tests (adapt to real helpers; each must fail before the change):**
- StripField: anchor/cursor selection; commit replaces the selection; Backspace deletes the selection; insert and delete in the middle; cursor never splits a surrogate pair; cap applies to a paste over a selection.
- Strip (real layout): tap at a point on the source places the cursor at the right index (also after scrolling); dragging the handle moves the cursor; double tap selects a word; dragging a selection handle extends it; Copy puts the selected text on the clipboard stand-in, Cut removes it, Paste inserts at the cursor, Select all; edit controls replace the language row and go back; a touch on the source types nothing and leaves `keyboard.interactive` true afterwards.
- Handler: typing a word, then tapping earlier in the source commits the preedit word into the strip first and the next letters go in at the new cursor; Backspace in the middle deletes the character before the cursor; prediction acts on the word at the cursor.
- Live output: native field: edit in the middle of the source -> the preedit shows the new translation; Android field: edit in the middle -> replacement through the existing path with only the changed tail deleted (assert backspacesSent()), never more than LiveOutput inserted.

**Commits:** first a `docs(translate): plan editing in the strip` commit adding this Task 15 section to docs/superpowers/plans/2026-12-24-offline-translation.md (after Task 14), then `test(...)` commits (push, RED), then `feat(layout): ...` (push, GREEN). Angular, body mandatory except docs.

---

## Execution notes

- Order is strict for Phase A (Task 1 before 2 before 3); Task 4 can start after Task 1; Tasks 5 to 7 after Task 4; Task 8 after Task 6; Tasks 9 and 8 are independent; Task 10 needs 8 and 9; 11 needs 10; 12 needs 11; 13 (device round) needs 12; 14 last; 15 (device feedback on 1.6.2.2) after 14, on translate, re-merged into the test build.
- Nothing in this plan touches the phone from an agent session; every [DEVICE] step is for the user.
- No release is published and no PR is opened by this plan; Task 3 adds a dry-run path to the release workflow for verification.
