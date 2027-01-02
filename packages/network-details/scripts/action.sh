#!/bin/sh
# action.sh copy local|public   copies the address
# action.sh refresh [SECONDS]    forgets the public address, or only when it is at least this old
dir=${STABLEBAR_STATE_DIR:-$CONFIG_DIR}
cache="$dir/network-details"
case $1 in
  copy)
    if [ "$2" = public ]; then
      value=$(sed -n 2p "$cache")
    else
      iface=$(route -n get default | awk '/interface:/ {print $2}')
      value=$(ifconfig "$iface" | awk '$1 == "inet" {print $2; exit}')
    fi
    [ -n "$value" ] || exit 0
    printf %s "$value" | pbcopy
    printf %s "$2" > "$dir/network-details-copied"
    ;;
  refresh)
    [ -f "$cache" ] || exit 0
    [ $(($(date +%s) - $(stat -f %m "$cache"))) -lt "${2:-0}" ] || rm -f "$cache"
    ;;
esac
