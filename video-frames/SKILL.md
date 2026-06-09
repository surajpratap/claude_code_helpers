---
name: video-frames
description: Analyze a local video (meeting recording, screen capture, demo) by extracting still frames at chosen timestamps and Reading them as images, then write a meeting recap — a chronological narrative with frame evidence — beside the video. Use when given a video file (usually with a VTT/SRT transcript) to understand what happened or to produce the recap that downstream agents mine for tasks, bugs, and tickets. Provides extract-frames.sh (timestamps → JPEGs) and detect-scenes.sh (slide/screen-share change detection).
---

# video-frames — see inside a video via still frames

You cannot play a video, but you can Read images. Turn the video into a small
set of well-chosen frames, sized so each costs the minimum tokens at full
vision fidelity, then Read them. The usual deliverable is a recap — a
narrative of the meeting with frames as evidence — that downstream agents
act on directly.

Both scripts sit in this skill's folder — call them via Bash by absolute
path. They need ffmpeg on PATH (`brew install ffmpeg`).

## Scripts

`extract-frames.sh [-o OUTDIR] [-e MAX_EDGE] [-q QUALITY] VIDEO TS [TS...]`
- One JPEG per timestamp: `OUTDIR/frame_<ts>.jpg` (colons → dashes), long
  edge capped at 1568 px. OUTDIR defaults to `<video-dir>/<video-name>-frames`
  so frames stay in the meeting's folder as a record — only pass `-o` to
  override that. Prints `WROTE <path>` per frame; timestamps past the end of
  the video are skipped with a stderr note, not fatal.
- TS formats: `00:14:35.120` (VTT), `00:14:35,120` (SRT), `14:35`, `875`.
- Fast: sub-second per frame even on a 2 h recording — taking 20-40 frames
  is cheap.

`detect-scenes.sh [-t THRESHOLD] VIDEO`
- Prints `HH:MM:SS.mmm SECONDS` per visible content change (slide flip,
  screen-share switch, camera cut). Default threshold 0.3; use 0.1-0.2 to
  catch subtler changes. The first column feeds straight into
  extract-frames.sh.
- Decodes the whole file: ~1-2 min per hour of video. Skip it when the
  transcript already pinpoints the moments.

## Procedure: video + transcript → recap

1. Probe the video first so you never seek past the end:
   `ffprobe -v error -show_entries format=duration:stream=width,height -of default=noprint_wrappers=1 VIDEO`
2. Read the transcript fully (VTT/SRT is plain text).
3. Pick the timestamps worth seeing — your judgment, not a checklist. The
   transcript (what was *said*) and detect-scenes.sh (what was *shown*) are
   the two signal sources; weigh them however this video warrants. When you
   run scene detection, keep its output beside the video as a record:
   `detect-scenes.sh VIDEO | tee <video-dir>/<video-name>-scenes.txt`
4. Extract everything in one call: `extract-frames.sh VIDEO TS TS ...` —
   frames land in `<video-dir>/<video-name>-frames/`, keeping the meeting
   folder self-contained. Frames are cheap: extract further rounds whenever
   a moment deserves a closer look.
5. Read the frames in batches of ≤5 and interpret each against its
   transcript context — filenames carry the timestamp.
6. Write `meeting-recap.md` beside the video: a chronological narrative
   interleaving what was said with what was shown, citing frames by
   filename. Open with a provenance header (source files, date,
   participants — plus a note that more frames can be extracted from the
   recording on demand). Close with whatever consolidated sections the
   content calls for (decisions, action items, bugs, open questions — let
   the meeting decide).
7. Completeness pass: re-read the transcript end to end against the recap
   and fill in anything significant you skipped, extracting more frames if
   a section is visually under-evidenced.

## The recap is the handoff

Downstream agents usually consume the recap as-is — mining it for tasks,
bugs, tickets, follow-ups — without touching the video again. Write it
self-contained: someone who never saw the meeting should be able to act on
it. The video stays the source of truth; any agent that needs a closer look
at a moment can pull more frames with extract-frames.sh.

## Notes

- Keep `-e` at 1568 (the default): Claude's vision downscales anything
  larger, so bigger frames add tokens, not detail. Dropping it (e.g.
  `-e 1024`) is a fair trade when only gross layout matters.
- Frames land as ~100-400 KB JPEGs — well under Read's image size limits.
- Timing mechanics: sample mid-cue rather than at a cue's start; ~0.5 s
  after a scene change so transition animations settle; drop near-duplicate
  timestamps within ~2 s of each other.
- The transcript tells you when something interesting was *said*; scene
  detection tells you when something interesting was *shown*. Good recaps
  use both.
