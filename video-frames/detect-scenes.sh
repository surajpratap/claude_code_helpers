#!/usr/bin/env bash
#
# detect-scenes.sh — list timestamps where a video's content visibly changes
# (slide transitions, screen-share switches, camera cuts).
#
# Lineage (repo traceability rule): nothing imports this script. Its entry
# point is Claude Code's Bash tool — the video-frames skill (SKILL.md in this
# folder) tells the agent to run it to find moments worth extracting with
# extract-frames.sh. README.md documents how this folder plugs into a project.
#
# Output contract: one line per detected change on stdout:
#   HH:MM:SS.mmm SECONDS
# The first column feeds straight into extract-frames.sh. Decodes the whole
# file, so expect roughly 1-2 minutes per hour of 1080p video.

set -euo pipefail

usage() {
  cat >&2 <<'EOF'
Usage: detect-scenes.sh [-t THRESHOLD] VIDEO
  -t THRESHOLD  scene-change score 0..1; lower finds more changes (default
                0.3 — good for slide flips; try 0.1-0.2 for subtler updates)
EOF
  exit 2
}

threshold=0.3
while getopts t:h opt; do
  case $opt in
    t) threshold=$OPTARG ;;
    *) usage ;;
  esac
done
shift $((OPTIND - 1))
[ $# -eq 1 ] || usage

video=$1
command -v ffmpeg >/dev/null 2>&1 || { echo "ERROR: ffmpeg not found — brew install ffmpeg" >&2; exit 1; }
[ -f "$video" ] || { echo "ERROR: no such video: $video" >&2; exit 1; }

# Downscale before scoring: scene detection only needs coarse pixels and this
# cuts the wall-clock substantially on 1080p input. metadata=print:file=-
# emits "... pts_time:SECONDS" lines on stdout for each frame select keeps.
ffmpeg -nostdin -hide_banner -loglevel error -i "$video" \
    -vf "scale=480:-2,select='gt(scene,$threshold)',metadata=print:file=-" \
    -an -sn -f null - |
  awk -F'pts_time:' '/pts_time:/ {
    s = $2 + 0
    printf "%02d:%02d:%06.3f %.3f\n", int(s / 3600), int(s % 3600 / 60), s % 60, s
  }'
