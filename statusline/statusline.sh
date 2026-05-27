#!/usr/bin/env bash
# Claude Code statusLine command — compact info bar.
#
# Invoked by Claude Code on each prompt render; receives session JSON on stdin.
# Wire it up in settings.json:
#   "statusLine": { "type": "command", "command": "/abs/path/to/statusline.sh" }
#
# Layout:
#   Row 1: <folder> [<branch>] [worktree:<name>]  <model>
#   Row 2: <account>  <ctx%>  5h:<pct>% @<HH:MM>  7d:<pct>% @<Www HH:MM>

input=$(cat)

# Current working directory basename
cwd=$(echo "$input" | jq -r '.workspace.current_dir // .cwd // ""')
dir=$(basename "$cwd")

# Git branch — run against the cwd from the JSON so it works even if shell cwd differs
branch=""
if [ -n "$cwd" ]; then
  branch=$(env -u GIT_DIR git -C "$cwd" rev-parse --abbrev-ref HEAD 2>/dev/null || true)
fi

# Worktree name — present in JSON when Claude is in a --worktree session
worktree_name=$(echo "$input" | jq -r '.worktree.name // .workspace.git_worktree // empty')

# Model display name
model=$(echo "$input" | jq -r '.model.display_name // ""')

# Context used percentage (pre-calculated, null until first API call)
ctx=$(echo "$input" | jq -r '.context_window.used_percentage // empty')

# Claude.ai subscription rate limits — absent for API-key users or before first response
rate_5h=$(echo "$input" | jq -r '.rate_limits.five_hour.used_percentage // empty')
rate_5h_resets=$(echo "$input" | jq -r '.rate_limits.five_hour.resets_at // empty')
rate_7d=$(echo "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty')
rate_7d_resets=$(echo "$input" | jq -r '.rate_limits.seven_day.resets_at // empty')

# ANSI colors (dimmed by the terminal as per Claude Code spec)
CYAN='\033[0;36m'
MAGENTA='\033[0;35m'
BLUE='\033[0;34m'
RED='\033[0;31m'
YELLOW='\033[0;33m'
GREEN='\033[0;32m'
DIM='\033[2m'
RESET='\033[0m'

# Helper: format a unix epoch as HH:MM in local time (for 5h — same-day window)
fmt_time() {
  local epoch="$1"
  [ -z "$epoch" ] && return
  date -r "$epoch" "+%H:%M" 2>/dev/null || date -d "@$epoch" "+%H:%M" 2>/dev/null || true
}

# Helper: format a unix epoch as "Mon 19:30" (weekday + time) — for 7d window where
# the reset day matters; time alone is ambiguous across up to 7 days.
fmt_weekday_time() {
  local epoch="$1"
  [ -z "$epoch" ] && return
  date -r "$epoch" "+%a %H:%M" 2>/dev/null || date -d "@$epoch" "+%a %H:%M" 2>/dev/null || true
}

# --- Row 1: folder  [branch]  [worktree:<name>] ---
line1="${CYAN}${dir}${RESET}"

# Git branch — shown only when we could determine one
if [ -n "$branch" ] && [ "$branch" != "HEAD" ]; then
  line1="${line1} ${DIM}${BLUE}${branch}${RESET}"
fi

# Worktree label — shown only when inside a named worktree
if [ -n "$worktree_name" ]; then
  line1="${line1} ${MAGENTA}worktree:${worktree_name}${RESET}"
fi

# Model name — appended to line 1 in bright-black (grey) so it visually anchors
# as lower-priority info alongside the folder/branch/worktree identifiers.
DARK_GREY='\033[90m'
if [ -n "$model" ]; then
  line1="${line1}  ${DARK_GREY}${model}${RESET}"
fi

# --- Row 2: account  ctx%  5h rate  7d rate ---
# Account name — Claude Code / Anthropic account identity.
# Read from <config-dir>/.claude.json where Claude Code persists the logged-in OAuth
# profile (oauthAccount.emailAddress / displayName).  Honors $CLAUDE_CONFIG_DIR
# (per-profile layouts) and falls back to the default ~/.claude.json location.
account_file="${CLAUDE_CONFIG_DIR:+${CLAUDE_CONFIG_DIR}/.claude.json}"
if [ -z "$account_file" ] || [ ! -f "$account_file" ]; then
  account_file="${HOME}/.claude.json"
fi
account=$(jq -r '
  .oauthAccount |
  if . then
    (.emailAddress // (.displayName // ""))
  else "" end
' "$account_file" 2>/dev/null || true)
line2="${DIM}${account}${RESET}"

# Context used percentage — color shifts green -> yellow -> red as usage grows
if [ -n "$ctx" ]; then
  ctx_int=$(printf '%.0f' "$ctx")
  if [ "$ctx_int" -ge 80 ]; then
    ctx_color="$RED"
  elif [ "$ctx_int" -ge 50 ]; then
    ctx_color="$YELLOW"
  else
    ctx_color="$GREEN"
  fi
  line2="${line2}  ${ctx_color}${ctx_int}%${RESET}"
fi

# Rate limit section — only rendered when the fields are present (Claude.ai subscribers)
# Each limit shows percentage + reset time when the reset timestamp is available.
if [ -n "$rate_5h" ]; then
  rate_5h_int=$(printf '%.0f' "$rate_5h")
  if [ "$rate_5h_int" -ge 80 ]; then
    rate_5h_color="$RED"
  elif [ "$rate_5h_int" -ge 50 ]; then
    rate_5h_color="$YELLOW"
  else
    rate_5h_color="$GREEN"
  fi
  reset_5h_str=""
  if [ -n "$rate_5h_resets" ]; then
    t=$(fmt_time "$rate_5h_resets")
    [ -n "$t" ] && reset_5h_str=" ${DIM}@${t}${RESET}"
  fi
  line2="${line2}  ${rate_5h_color}5h:${rate_5h_int}%${RESET}${reset_5h_str}"
fi
if [ -n "$rate_7d" ]; then
  rate_7d_int=$(printf '%.0f' "$rate_7d")
  if [ "$rate_7d_int" -ge 80 ]; then
    rate_7d_color="$RED"
  elif [ "$rate_7d_int" -ge 50 ]; then
    rate_7d_color="$YELLOW"
  else
    rate_7d_color="$GREEN"
  fi
  reset_7d_str=""
  if [ -n "$rate_7d_resets" ]; then
    t=$(fmt_weekday_time "$rate_7d_resets")
    [ -n "$t" ] && reset_7d_str=" ${DIM}@${t}${RESET}"
  fi
  line2="${line2}  ${rate_7d_color}7d:${rate_7d_int}%${RESET}${reset_7d_str}"
fi

printf "%b\n" "$line1"
printf "%b\n" "$line2"
