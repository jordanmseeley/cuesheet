# Product brief: Cuesheet

This file is the contract between the product owner and the agents that work on
this repo (interviewer, builder, reviewer). Keep it short and current.

## What it is
A voice-following teleprompter for macOS. You open a script, press Start, and read.
Cuesheet listens on-device and keeps your place word by word, recovering when you
stumble, skip or ad-lib. It floats in a small panel under your webcam, over any app
(including full-screen presentations), and is hidden from screen recordings and
screen shares.

## Who it's for
People who record to-camera video (Loom, LinkedIn, course content) and present with
slides. The product owner is the primary user today; the audience is anyone on a Mac.

## What good looks like
- You never touch the keyboard to recover your place during a take.
- The highlight keeps up with your voice; it never feels like it's waiting.
- Your audio and your script never leave your Mac.
- The prompter is invisible to Loom, QuickTime, Zoom and Meet screen capture.
- Open a `.md` or `.txt` script and start in under ten seconds.

## Non-goals (for now)
- No accounts, servers, sync, tracking or analytics.
- No cloud speech recognition unless the spike gate fails (see docs/DECISIONS.md).
- No live coaching yet; the tracker's event stream is the seam for it later.
- English only in v1. Tokenizing is Unicode-safe so other languages can follow.

## How to run and test
- `swift test` runs the PrompterCore unit tests and replays every fixture.
- `swift run cuesheet-spike` is the speech spike tooling (see spike/README.md).
- Visual changes: include a screenshot or short screen recording in the PR.

## Rules for agents
- Work only from an issue with an approved plan (the `approved` label).
- One issue per PR; stay inside the plan. Put anything extra in the PR under "Not done".
- `PrompterCore` stays pure Swift: no AppKit, SwiftUI, AVFoundation or Speech imports.
  It must build and test on Linux.
- Never commit audio. Fixtures are transcript logs only, and only ones the owner has
  reviewed. Never quote confidential script text in issues, PRs or notes.
- A tracker change must not make any fixture worse. Add a fixture for every tracking
  bug you fix.
- Don't add dependencies without saying why in the plan.
- Never push to `main`, publish a release, or change workflows or secrets.

## Interviews
- Cadence: after the owner has used the product, at most once a day.
- Research notes live in `research/` as `YYYY-MM-DD.md`.
- Findings become issues using the "Interview finding" template, linked to their note.

## Autonomy
- Every plan needs owner approval (`approved` label).
- Every PR is merged by the owner.
- Revisit after four weeks: candidates for auto-merge are `docs` and `copy` changes.
