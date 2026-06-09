#!/usr/bin/env bash
#
# extract-frames.sh — extract still frames from a video at given timestamps.
#
# Lineage (repo traceability rule): nothing imports this script. Its entry
# point is Claude Code's Bash tool — the video-frames skill (SKILL.md in this
# folder) tells the agent to run it to turn video timestamps into images it
# can then Read. README.md documents how this folder plugs into a project.
#
# Output contract: prints "WROTE <path>" per frame on stdout so the calling
# agent can collect the paths to Read; problems are "SKIP <ts>: <why>" on
# stderr. Exits 1 only when nothing at all was extracted.

set -euo pipefail

usage() {
  cat >&2 <<'EOF'
Usage: extract-frames.sh [-o OUTDIR] [-e MAX_EDGE] [-q QUALITY] VIDEO TS [TS...]
  TS          SS[.mmm] | MM:SS[.mmm] | HH:MM:SS[.mmm] — VTT cue times work
              as-is, SRT comma decimals (00:14:35,120) are normalized
  -o OUTDIR   output directory, created if missing
              (default: <video-dir>/<video-name>-frames — frames stay next
              to the meeting they came from, as a record)
  -e MAX_EDGE longest output edge in px, never upscales (default 1568 —
              Claude vision's ceiling; larger frames just burn tokens)
  -q QUALITY  JPEG quality 2-31, lower is better (default 2)
EOF
  exit 2
}

outdir=
max_edge=1568
quality=2
while getopts o:e:q:h opt; do
  case $opt in
    o) outdir=$OPTARG ;;
    e) max_edge=$OPTARG ;;
    q) quality=$OPTARG ;;
    *) usage ;;
  esac
done
shift $((OPTIND - 1))
[ $# -ge 2 ] || usage

video=$1
shift

command -v ffmpeg >/dev/null 2>&1 || { echo "ERROR: ffmpeg not found — brew install ffmpeg" >&2; exit 1; }
[ -f "$video" ] || { echo "ERROR: no such video: $video" >&2; exit 1; }

# Default: keep frames beside their video (<video-dir>/<name>-frames) so a
# meeting folder accumulates its own analysis artifacts as a record.
if [ -z "$outdir" ]; then
  base=$(basename "$video")
  outdir="$(dirname "$video")/${base%.*}-frames"
fi

# Container duration in seconds; empty/N/A (rare, e.g. raw streams) disables
# the past-the-end guard rather than blocking extraction.
duration=$(ffprobe -v error -show_entries format=duration -of default=noprint_wrappers=1:nokey=1 "$video" 2>/dev/null || true)
case $duration in ('' | N/A) duration= ;; esac

ts_to_seconds() {
  awk -F: '{ s = 0; for (i = 1; i <= NF; i++) s = s * 60 + $i; print s }' <<<"$1"
}

mkdir -p "$outdir"
wrote=0
for ts in "$@"; do
  ts=${ts//,/.}  # SRT-style decimal comma -> dot
  if ! [[ $ts =~ ^[0-9]+(:[0-9]{1,2}){0,2}(\.[0-9]+)?$ ]]; then
    echo "SKIP $ts: not a timestamp" >&2
    continue
  fi
  if [ -n "$duration" ] && awk -v s="$(ts_to_seconds "$ts")" -v d="$duration" 'BEGIN { exit !(s >= d) }'; then
    echo "SKIP $ts: beyond video end (${duration}s)" >&2
    continue
  fi
  out="$outdir/frame_${ts//:/-}.jpg"
  # -ss before -i: fast keyframe seek, then decode forward to the exact frame.
  # The scale box keeps the long edge <= max_edge whatever the orientation.
  if ffmpeg -nostdin -hide_banner -loglevel error -y -ss "$ts" -i "$video" \
      -frames:v 1 -update 1 \
      -vf "scale=w='min($max_edge,iw)':h='min($max_edge,ih)':force_original_aspect_ratio=decrease:force_divisible_by=2:flags=lanczos" \
      -q:v "$quality" "$out"; then
    echo "WROTE $out"
    wrote=$((wrote + 1))
  else
    echo "SKIP $ts: ffmpeg failed" >&2
  fi
done

[ "$wrote" -gt 0 ] || { echo "ERROR: nothing extracted" >&2; exit 1; }
