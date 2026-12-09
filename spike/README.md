# Speech spike

Question: does on-device SpeechAnalyzer follow a reader as well as Chrome's cloud Web
Speech? Gate: median tracking latency within 150 ms of Chrome cloud, and no more
stalls. Details in docs/DECISIONS.md.

## One-time setup
```sh
swift build
python3 -m http.server 8765 -d spike/web    # leave running; serves the Chrome logger
```
Open http://localhost:8765 in Google Chrome (not Brave or Arc: they block Google's
speech servers, so the cloud baseline fails with a `network` error) and allow the microphone once. Your terminal
app will also ask for microphone access the first time you run `live`.

Use the same microphone for everything (AirPods or a USB mic: pick the one you'll
record with). Chrome and the CLI both read it at the same time.

## Record a take (about 2 minutes each)
1. Copy a script into the take folder as `spike/takes/<name>/script.md`. The five in
   `spike/scripts/` each exercise one kind of take, with stage directions in
   `[brackets]`; or use a script you'd really record.
2. Start the on-device engine:
   ```sh
   .build/debug/cuesheet-spike live spike/takes/<name>
   ```
3. In Chrome, choose **Cloud**, press **Start**, read the script out loud to camera
   the way you normally would, then press **Stop** and **Download log**.
4. Press Return in the terminal to stop recording.
5. Move `chrome-cloud.jsonl` from Downloads into `spike/takes/<name>/`.

Aim for variety across the five takes:
- a clean read
- stumbles and restarts ("our biggest, um, our biggest customer…")
- skipping a sentence or a paragraph
- numbers, years, money and acronyms
- ad-libbing a line, then returning to the script

## Score
```sh
.build/debug/cuesheet-spike score spike/takes/*
```
The score shows coverage, stalls (with the word it got stuck on), jumps and latency
against Chrome cloud for each take, then the gate verdict across all takes.

Optional, on the same audio without re-recording:
```sh
.build/debug/cuesheet-spike replay spike/takes/<name> --module sa-transcriber   # without .fastResults
.build/debug/cuesheet-spike replay spike/takes/<name> --module sa-dictation     # DictationTranscriber
```
Replays run in real time on the original take's clock, so they're comparable with
the Chrome log. Chrome's on-device mode (`processLocally`) can be logged too, but only
in a separate take, since Chrome runs one recognizer at a time.

## Privacy
`spike/takes/` is git-ignored: it holds your voice and your scripts. When a take
becomes a fixture, copy only `script.md` (if it's shareable) and the `.jsonl` logs
into `Tests/PrompterCoreTests/Fixtures/<name>/`, add `expect.json`, and review them
before committing.
