# video-frames

Lets Claude Code "watch" a video by extracting still frames it can Read as
images. Built for the meeting-analysis workflow: hand an agent a meeting
recording plus its VTT transcript; it pulls frames at the moments that
matter and writes a meeting recap — a chronological narrative with frame
evidence — that downstream agents mine for tasks, bugs, and tickets without
touching the video again.

This folder is a self-contained Claude Code **skill**: SKILL.md is the entry
point Claude Code loads, and it directs the agent to the two scripts beside
it — that is how every file here connects to the dependency graph.

## Files

| file | role |
| --- | --- |
| SKILL.md | skill definition + meeting-analysis procedure (entry point) |
| extract-frames.sh | timestamps → JPEG frames (run via Bash, per SKILL.md) |
| detect-scenes.sh | slide/screen-share changes → timestamps (run via Bash, per SKILL.md) |

## Requirements

ffmpeg on PATH: `brew install ffmpeg`

## Wire into a project

Symlink (or copy) this folder into the consuming project's skills dir:

    ln -s ~/projects/claude_code_helpers/video-frames \
          /path/to/workflow-project/.claude/skills/video-frames

Claude Code discovers `.claude/skills/video-frames/SKILL.md` automatically.

## Direct use (no skill)

    ./extract-frames.sh meeting.mp4 00:14:35.120 0:42 3600   # → ./meeting-frames/
    ./detect-scenes.sh -t 0.3 meeting.mp4

Frames default to `<video-dir>/<video-name>-frames/` so every meeting folder
keeps its own generated artifacts as a record; `-o` overrides.
