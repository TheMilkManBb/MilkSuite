#!/usr/bin/env bash
# Posts release .zip files to a Discord channel through a webhook.
#   post-to-discord.sh <title> <file.zip> [file.zip ...]
# Needs DISCORD_WEBHOOK_URL. Optional: NOTES (text under the title), LINK (a URL).
# DRY_RUN=1 prints what would be sent instead of sending it.
set -euo pipefail

title="$1"; shift
[ "$#" -gt 0 ] || { echo "No zip files to post."; exit 0; }
if [ -z "${DISCORD_WEBHOOK_URL:-}" ] && [ -z "${DRY_RUN:-}" ]; then
  echo "::error::The DISCORD_WEBHOOK_URL secret isn't set. See docs/GUIDE.md, 'Release downloads in Discord'."
  exit 1
fi

LIMIT=$((10 * 1024 * 1024))   # Discord's upload limit for webhooks without a boosted server
MAX_FILES=10                  # Discord allows 10 files per message

attach=(); too_big=()
for f in "$@"; do
  [ -f "$f" ] || { echo "::warning::$f not found, skipped"; continue; }
  if [ "$(stat -c %s "$f")" -gt "$LIMIT" ]; then too_big+=("$f"); else attach+=("$f"); fi
done

# Message text: title, optional notes and link, files too big to attach. Discord caps it at 2000.
text="**${title}**"
[ -n "${NOTES:-}" ] && text+=$'\n'"${NOTES}"
for f in "${too_big[@]}"; do text+=$'\n'"$(basename "$f") is over 10 MB, download it here: ${LINK:-}"; done
[ -n "${LINK:-}" ] && text+=$'\n'"<${LINK}>"
if [ "${#text}" -gt 1990 ]; then text="${text:0:1950}"$'\n'"... (more on GitHub)"; fi

send() {   # send <text> <files...>
  local msg="$1"; shift
  local payload; payload="$(jq -n --arg c "$msg" '{content: $c, allowed_mentions: {parse: []}}')"
  local args=(-sS --fail-with-body --retry 3 --form-string "payload_json=${payload}")   # --form-string: a ; or @ in the notes is plain text
  local i=0
  for f in "$@"; do args+=(-F "files[${i}]=@${f};filename=$(basename "$f")"); i=$((i + 1)); done
  if [ -n "${DRY_RUN:-}" ]; then
    echo "--- would post: ${payload}"; for f in "$@"; do echo "    + $(basename "$f") ($(stat -c %s "$f") bytes)"; done
  else
    curl "${args[@]}" "${DISCORD_WEBHOOK_URL}?wait=true" > /dev/null
    echo "Posted $# file(s) to Discord."
  fi
}

# First message carries the text; further batches of 10 files follow it.
first=1
for ((s = 0; s < ${#attach[@]} || first; s += MAX_FILES)); do
  batch=("${attach[@]:s:MAX_FILES}")
  if [ "$first" = 1 ]; then send "$text" "${batch[@]}"; first=0; else send "(more files)" "${batch[@]}"; fi
done
