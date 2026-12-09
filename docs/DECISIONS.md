# Design decisions

Settled with the product owner on 2026-12-08. Change these only through an issue the
owner approves.

| # | Decision | Choice |
|---|----------|--------|
| 1 | What | A new build, inspired by a review of a single-file browser teleprompter. |
| 2 | Audience | Planned for the public; the owner is the first user. |
| 3 | Use cases | v1: to-camera recording. Next: presenting with slides. Later: live coaching. |
| 4 | Privacy | On-device speech by default. Cloud only as an opt-in, and only if the spike shows a real gap. |
| 5 | Business | Free and open source (MIT). Freemium possible later; no accounts or billing until there's pull. |
| 6 | Tracking | Verbatim tracking with stumble recovery. Semantic (paraphrase) fallback in v1.1, once fixtures can prove it helps. |
| 7 | Languages | English in v1, with Unicode-safe tokenizing and full number-to-words. |
| 8 | Architecture | Engine and tracker emit an event stream that a future coaching layer can subscribe to. |
| 9 | Platform | Native macOS 26+, SpeechAnalyzer, behind a `SpeechEngine` interface. Web and macOS 14 fallbacks are backlog. |
| 10 | Spike first | See below. |
| 11 | Tests | Unit tests plus fixture replay in CI; a tracker change can't merge if a fixture regresses. |
| 13 | Distribution | Unsigned builds on GitHub Releases while the owner tests; notarized DMG + Homebrew cask + Sparkle before any public launch. |
| 15 | Code layout | `PrompterCore` (pure Swift package, Linux-testable) + the app target. |
| 16 | Window | Non-activating `NSPanel`, floats over full-screen apps, hidden from screen capture by default (toggle in settings). |
| 17 | Cloud mode | None in v1 unless the spike fails; then Apple server recognition (`SFSpeechRecognizer`). |
| 18–21 | Slide control (v1.1) | v1 parses `[NEXT SLIDE]` as an action cue. v1.1 sends Right Arrow to a chosen app via `CGEvent.postToPid`, fires on the last word before the cue, fires every cue a confirmed jump passes, never on manual moves back, behind an "armed" toggle that's off by default. Global next/previous hotkeys as override. |
| 22 | v1 UX | Countdown, end-of-script state, keep-awake, recognition status, unclosed `[` warning, blank lines kept, one-key undo of the last big jump, font/lines/width/mirror with consistent limits, VoiceOver labels. |
| 23 | Scripts | Plain `.md`/`.txt` files; open, drag-drop, recents, reload on change. |
| 24 | Name | Cuesheet. |
| 25 | v1 done | Spike gate passes; owner records 5 real videos without keyboard recovery; fixtures pass in CI; notarized DMG for public launch. |

## The spike gate
Record about 5 real to-camera takes. Run SpeechAnalyzer live and Chrome's cloud Web
Speech at the same time on the same microphone, then replay both logs through the
same tracker.

- **Latency:** median time for the tracker to reach each word is within 150 ms of Chrome cloud.
- **Stalls:** no more stalls than Chrome cloud across all takes.

If it passes, on-device is the only engine in v1. If it fails, decide between the
cloud opt-in (decision 17) and tuning, with the numbers in hand.

## Backlog (Backburner milestone)
Auto-scroll fallback, pronunciation aliases and contractions, color and line-height
themes, phone remote, live coach, macOS 14 fallback engine, web/Chrome version (the
fixtures are its conformance suite), more languages.
