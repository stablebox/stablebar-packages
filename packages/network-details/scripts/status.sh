#!/bin/sh
# Reads the local address each time. Asks for the public one when the network changes, every 5 minutes, or after a failure.
dir=${STABLEBAR_STATE_DIR:-$CONFIG_DIR}
cache="$dir/network-details"       # line 1: network, line 2: public address
copied="$dir/network-details-copied"

route=$(route -n get default 2>/dev/null)
iface=$(printf '%s\n' "$route" | awk '/interface:/ {print $2}')
router=$(printf '%s\n' "$route" | awk '/gateway:/ {print $2}')
localip=
[ -n "$iface" ] && localip=$(ifconfig "$iface" 2>/dev/null | awk '$1 == "inet" {print $2; exit}')

network="$iface|$localip|$router"
age() { echo $(($(date +%s) - $(stat -f %m "$1" 2>/dev/null || echo 0))); }

public=
if [ -n "$localip" ]; then
  if [ "$(sed -n 1p "$cache" 2>/dev/null)" = "$network" ] && [ "$(age "$cache")" -lt 300 ]; then
    public=$(sed -n 2p "$cache")
  else
    public=$(curl -fsS --max-time 7 https://api.ipify.org 2>/dev/null)
    case $public in *[!0-9a-fA-F.:]*) public= ;; esac
    if [ -n "$public" ]; then printf '%s\n%s\n' "$network" "$public" > "$cache"; else rm -f "$cache"; fi
  fi
else
  rm -f "$cache"
fi

mark=
next=30
if [ -f "$copied" ]; then
  if [ "$(age "$copied")" -lt 2 ]; then mark=$(cat "$copied"); next=2; else rm -f "$copied"; fi
fi

updated=
[ -n "$public" ] && updated="Checked $(date -r "$(stat -f %m "$cache")" +%H:%M)"

jq -cn --arg local "$localip" --arg iface "$iface" --arg public "$public" \
  --arg mark "$mark" --arg updated "$updated" --argjson next "$next" '
  {
    text: "",
    interval: $next,
    fields: {
      local: (if $local == "" then "No network" else $local end),
      public: (if $public != "" then $public elif $local == "" then "-" else "No internet" end),
      iface: $iface, updated: $updated,
      localCopy: (if $local == "" then "" elif $mark == "local" then "checkmark" else "doc.on.doc" end),
      publicCopy: (if $public == "" then "" elif $mark == "public" then "checkmark" else "doc.on.doc" end)
    }
  }'
