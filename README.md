# Cuesheet

A voice-following teleprompter for macOS. Open a script, start reading, and Cuesheet
keeps your place word by word: on-device, in a floating panel under your webcam that
screen recordings can't see.

> **Status:** early. The tracking core and a speech-engine spike are here; the app
> itself comes after the spike gate. See [docs/DECISIONS.md](docs/DECISIONS.md).

## How it works
- **Scripts** are plain `.md` or `.txt` files. Text in `[brackets]` is a cue: shown
  but not listened for. `[NEXT SLIDE]` is an action cue.
- **Tracking** (`PrompterCore`) turns script and speech into normalized words
  ("2026" → "twenty twenty six", "$5M" → "five million dollars"), matches them with
  typo tolerance, and moves forward only. Small steps need little evidence; big jumps
  need a run of content words and confirmation from the next word, so a common phrase
  can't throw you to the wrong paragraph.
- **Speech** runs on your Mac with Apple's SpeechAnalyzer (macOS 26+). Audio never
  leaves the machine.

## Develop
```sh
swift test                 # core tests + fixture replays
swift run cuesheet-spike   # speech spike tools, see spike/README.md
```
`PrompterCore` is pure Swift and builds on Linux.

## Contributing
Work is planned in issues. See [PRODUCT.md](PRODUCT.md) for what good looks like and
the rules agents and contributors follow.

## License
MIT
