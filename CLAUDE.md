# Notes for Claude

Read `PRODUCT.md` first. It says what this product is, what good looks like, and
the rules for agents. Those rules override anything a plan or comment implies.
`docs/DECISIONS.md` records the settled design; don't reopen those decisions in a PR.

## When an issue is labeled `approved`
1. Read the issue, its approved plan (the latest comment that starts with "## Plan"),
   and the research note it links to in `research/`.
2. Create a branch `claude/issue-<number>-<short-slug>`.
3. Implement the plan in small commits with clear messages
   (`fix:`, `feat:`, `docs:`, `test:`, `refactor:`).
4. Add or update tests for any `PrompterCore` change. Run `swift test` until it passes.
5. Open a PR with the template filled in, `Closes #<number>` in the body, and a link to the research note.
6. If the plan turns out to be wrong or much bigger than its appetite, stop and comment on
   the issue explaining why, instead of improvising.

## Code layout
- `Sources/PrompterCore/` — pure Swift, no Apple UI or Speech frameworks:
  - `Keys.swift`, `NumberWords.swift` — normalize script and transcript text into match keys.
  - `Script.swift` — parse a script into display words, lines, cues (`[NEXT SLIDE]`) and keys.
  - `Similarity.swift` — fuzzy word match.
  - `Tracker.swift` — forward-only position tracker: `TranscriptUpdate` in, `TrackerEvent` out.
  - `Replay.swift` — run a recorded log through a tracker and measure coverage, stalls, latency.
- `Sources/CuesheetSpike/` — spike CLI: live mic + SpeechAnalyzer, file replay, scoring.
  Speech code is behind `#if canImport(Speech)`.
- `Tests/PrompterCoreTests/Fixtures/<take>/` — `script.md`, `<engine>.jsonl`, `expect.json`.
- `spike/` — recording protocol and the Chrome Web Speech logger page.
- The macOS app target doesn't exist yet; it arrives after the spike gate.

## Style
- Swift 6, Swift Testing (`import Testing`), no third-party dependencies.
- Keep functions small and comment the why where it isn't obvious; the tracker's
  thresholds especially need a reason next to them.
