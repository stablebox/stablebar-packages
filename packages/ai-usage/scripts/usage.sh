#!/bin/sh
set -e

json_escape() {
  printf '%s' "$1" | tr -d '\000-\037' | sed 's/\\/\\\\/g; s/"/\\"/g'
}

read_json() {
  printf '%s' "$json" | plutil -extract "$1" raw -o - -
}

duration() {
  if [ "$1" -ge 86400 ]; then
    printf '%dd %dh' $(($1 / 86400)) $(($1 % 86400 / 3600))
  elif [ "$1" -ge 3600 ]; then
    printf '%dh %dm' $(($1 / 3600)) $(($1 % 3600 / 60))
  else
    printf '%dm' $(($1 / 60))
  fi
}

# Seconds since 1970 of an RFC 3339 time, such as 2026-11-27T09:35:35.700894+01:00 or 2026-11-27T08:35:35Z.
epoch() {
  zone=$(printf '%s' "$1" | sed -n 's/.*\([+-][0-9][0-9]\):\{0,1\}\([0-9][0-9]\)$/\1\2/p')
  date -j -f %Y-%m-%dT%H:%M:%S%z "$(printf '%s' "$1" | cut -c 1-19)${zone:-+0000}" +%s
}

# Formats epoch $1 as HH:MM when it's today, or "Mon 18:15" when it's another day.
when_time() {
  if [ "$(date -r "$1" +%Y-%m-%d)" = "$(date -r "$now" +%Y-%m-%d)" ]; then
    date -r "$1" +%H:%M
  else
    date -r "$1" '+%a %H:%M'
  fi
}

weekly_pace() {
  elapsed=$((604800 - $2))
  [ "$elapsed" -gt 0 ] || elapsed=0
  delta=$(awk -v used="$1" -v elapsed="$elapsed" 'BEGIN { printf "%.0f", used - elapsed / 6048 }')
  if [ "$delta" -lt -2 ]; then
    printf '%d%% in reserve' $((-delta))
  elif [ "$delta" -gt 2 ]; then
    printf '%d%% in deficit' "$delta"
  else
    printf 'On pace'
  fi
  eta=$(awk -v used="$1" -v elapsed="$elapsed" 'BEGIN { if (used * 6048 > elapsed) printf "%d", (100 - used) * elapsed / used }')
  if [ -n "$eta" ]; then
    printf ' · Runs out in %s' "$(duration "$eta")"
  else
    printf ' · Lasts until reset'
  fi
}

# Sets $json to the usage response for the curl arguments, saving it in $saved. The request's headers
# come on standard input, one per line, so that a token never shows in the process list. When the request fails,
# it uses the response an earlier run saved, if any, and $note says why. $data_time is when it was fetched.
fetch() {
  wait_file="${saved%.json}-wait"
  if [ -f "$wait_file" ] && [ "$now" -lt "$(cat "$wait_file")" ]; then
    use_saved "$host is limiting requests; trying again at $(date -r "$(cat "$wait_file")" +%H:%M)"
    return
  fi
  # A setting change restarts the script at once. A response from the last minute is still current,
  # and asking again so soon is what makes Anthropic answer 429.
  if [ -f "$saved" ] && [ $((now - $(stat -f %m "$saved"))) -lt 60 ]; then
    json=$(cat "$saved")
    data_time=$(stat -f %m "$saved")
    note=""
    return
  fi
  # Every request shares the widget's 30-second timeout, so that the output arrives with what's saved:
  # each gets an equal share of the time left with the accounts still to come, up to 12 seconds.
  left=$((deadline - $(date +%s)))
  if [ "$left" -lt 2 ]; then
    use_saved "There was no time left to reach $host"
    return
  fi
  share=$((left / pending))
  [ "$share" -ge 2 ] || share=2
  [ "$share" -le 12 ] || share=12
  curl_status=0
  result=$(curl -sS --max-time "$share" -H @- -o "$saved.part" -w '%{http_code} %header{retry-after}' "$@") || curl_status=$?
  # A transfer cut short, such as by the deadline, can still report 200; keep the saved response then.
  [ "$curl_status" = 0 ] || result="000 "
  fetch_status=${result%% *}
  case $fetch_status in
    200)
      mv "$saved.part" "$saved"
      json=$(cat "$saved")
      data_time=$now
      note=""
      return
      ;;
    429)
      wait=${result#* }
      case $wait in '' | *[!0-9]*) wait=300 ;; esac
      # Anthropic has answered 429 with Retry-After: 0.
      [ "$wait" -ge 60 ] || wait=60
      echo $((now + wait)) > "$wait_file"
      reason="$host is limiting requests; trying again at $(date -r $((now + wait)) +%H:%M)"
      ;;
    401 | 403) reason="$app's sign-in has expired; open $app to renew it" ;;
    *) reason="Couldn't reach $host" ;;
  esac
  rm -f "$saved.part"
  use_saved "$reason"
}

# Uses the response an earlier run saved in $saved, with $1 saying why, or no response if there is none.
use_saved() {
  if [ -f "$saved" ]; then
    json=$(cat "$saved")
    data_time=$(stat -f %m "$saved")
    note="$1. Showing data from $(date -r "$data_time" +%H:%M)."
  else
    json=""
    note="$1."
  fi
}

# StableBar releases without STABLEBAR_STATE_DIR keep the saved responses beside the configuration.
state_dir=${STABLEBAR_STATE_DIR:-$CONFIG_DIR}
# Versions before 1.6.2 always did, so their files move, with the copies iCloud Drive made of them. Once
# all have, files beside the configuration are another Mac's; a move cut short carries on next time.
moved="$state_dir/ai-usage-moved"
if [ "$state_dir" != "$CONFIG_DIR" ] && [ ! -e "$moved" ]; then
  complete=true
  for earlier in "$CONFIG_DIR"/ai-usage-claude* "$CONFIG_DIR"/ai-usage-codex* "$CONFIG_DIR"/ai-usage-antigravity-*; do
    case $earlier in
      *.json | *-wait | *.log | *-version)
        [ -e "$state_dir/${earlier##*/}" ] || mv "$earlier" "$state_dir/" 2>/dev/null || complete=false
        ;;
    esac
  done
  ! $complete || : > "$moved"
fi

now=$(date +%s)
deadline=$((now + 25))
# The next refresh, in seconds, from a choice such as "Every 5 minutes".
interval=$(($(printf '%s' "$REFRESH" | tr -cd '0-9') * 60))
updated=$now
failures=""
summary=""
# The tooltip: a line per provider, with the limits the bar shows.
tooltip=""
line=""
# A note in a provider's popup section that, unlike $note, doesn't dim it on the bar.
notice=""
expired_idle=false
# Whether the provider's weekly limit is used up, and whether paid extra usage carries on past it.
week_spent=false
extra_on=false
# The output styles that place pace marks.
pace_styles=""
popup=""
rows=""
group=""
bar=""

counted=left
[ "$PERCENTAGES_SHOW" = "What's used" ] && counted=used
arrangement=stacked
[ "$LAYOUT" = "One line" ] && arrangement=oneLine
# Which of the stacked layout's columns show.
columns=""
[ "$METERS" = Hide ] || columns="$columns,\"meters\":\"1\""
[ "$PERCENTAGES" = Hide ] || columns="$columns,\"percents\":\"1\""
[ "$RESET_TIMES" = Hide ] || columns="$columns,\"resets\":\"1\""

# Whether the bar shows window $1, session or weekly, of the provider whose choice is in $limits.
in_bar() {
  case $1:$limits in
    session:Session | weekly:Week | session:"Session and week" | weekly:"Session and week") return 0 ;;
  esac
  return 1
}

# Whether $1 percent used fills a limit whose reset at $2, if known, is still to come. A response
# saved before the reset says nothing about the new window.
spent() {
  { [ -z "$2" ] || [ "$2" -gt "$now" ]; } && awk -v used="$1" 'BEGIN { exit !(used != "" && used + 0 >= 100) }'
}

# Adds window $2 (session, weekly, or another kind the bar doesn't show) titled $1, with $3 percent used
# (or empty when unknown after a passed reset), resetting at $4, if known. A fifth argument, "popup",
# keeps it off the bar.
add_window() {
  # With the week used up, requests go on only through extra usage, and the session it reports stays
  # real. Without extra usage no session can start, so the session has no share left to show, and no
  # reset that would bring one.
  if [ "$2" = session ] && $week_spent; then
    if $extra_on; then
      notice="The weekly limit is used up, so requests use extra usage until the week resets."
    else
      set -- "$1" session "" "" "$5"
      notice="The weekly limit is used up, so no session can start until the week resets."
    fi
  fi
  title=$(json_escape "$1")
  if [ -z "$3" ]; then
    fraction="0.00"
    detail="–"
    bar_percent="–"
    label_text="–"
  else
    used=$(awk -v used="$3" 'BEGIN { printf "%.0f", used }')
    if [ "$counted" = used ]; then
      percent=$used
    else
      percent=$((100 - used))
    fi
    fraction=$(awk -v percent="$percent" 'BEGIN { printf "%.2f", percent / 100 }')
    detail="$percent% $counted"
    bar_percent="$percent%"
    label_text="$percent% $counted"
  fi
  reset=""
  countdown=""
  pace=""
  mark=""
  bar_mark=""
  # A reset that has passed belongs to a saved response; the next refresh brings the new window.
  if [ -n "$4" ] && [ "$4" -gt "$now" ]; then
    countdown=$(duration $(($4 - now)))
    reset="Resets in $countdown"
    # Pace is noise in the first 3% of the week. Weekly windows are taken to last 7 days, as Claude's,
    # Codex's and Antigravity's do.
    if [ "$2" = weekly ] && [ -n "$3" ] && [ $((604800 - ($4 - now))) -ge 18144 ]; then
      pace=$(weekly_pace "$3" $(($4 - now)))
      # A mark on the meter where it would be on pace: popup meters are 262 points wide and the bar's
      # 20, each with its 2- or 1.5-point mark after it.
      pace_mark popup "$4" 262 2
      mark=$mark_style
      if [ "$5" != popup ] && in_bar "$2"; then
        pace_mark bar "$4" 20 1.5
        bar_mark=$mark_style
      fi
    fi
    # Refresh a minute after the reset, when that comes before the next refresh; a response saved before
    # the reset is then more than a minute old, so it's fetched again.
    [ $(($4 - now + 60)) -ge "$interval" ] || interval=$(($4 - now + 60))
  fi
  rows="$rows${rows:+,}{\"title\":\"$title\",\"fraction\":\"$fraction\",\"detail\":\"$detail\",\"trailing\":\"$reset\",\"pace\":\"$pace\",\"brand\":\"$brand\"${mark:+,\"paceMark\":\"1\",\"paceAt\":\"$mark\"}}"
  if [ "$5" != popup ] && in_bar "$2"; then
    summary="$summary${summary:+ · }$provider $2 $label_text"
    line="$line${line:+ · }$2 $label_text"
    label=W
    [ "$2" = session ] && label=5h
    group="$group\"${2}Label\":\"$label\","
    [ "$METERS" = Hide ] || group="$group\"${2}Meter\":\"$fraction\","
    [ "$PERCENTAGES" = Hide ] || group="$group\"${2}Percent\":\"$bar_percent\","
    # A window without a countdown, such as a session that hasn't started, keeps its line in the
    # stacked layout, so the week's countdown stays on the week's line.
    [ "$RESET_TIMES" = Hide ] || group="$group\"${2}Reset\":\"${countdown:-–}\","
    [ "$METERS" = Hide ] || [ -z "$bar_mark" ] || group="$group\"${2}PaceMark\":\"1\",\"${2}PaceAt\":\"$bar_mark\","
  fi
}

# Sets $mark_style to an output style that moves a pace mark, drawn after a meter $3 points wide and itself $4
# wide, back onto the meter where the week would be on pace, given its reset at $2. The meter fills
# with what's left or what's used, so the mark sits at the share that should be left or used by now.
pace_mark() {
  offset=$(awk -v reset="$2" -v now="$now" -v width="$3" -v mark="$4" -v counted="$counted" 'BEGIN {
    on = (604800 - (reset - now)) / 604800
    if (counted != "used") on = 1 - on
    printf "%d", (on * width - width - mark / 2) * 4 - 0.5
  }')
  mark_style="pace-$1$offset"
  case $pace_styles in *"\"$mark_style\""*) ;; *)
    pace_styles="$pace_styles,\"$mark_style\":{\"offsetX\":$(awk -v offset="$offset" 'BEGIN { print offset / 4 }')}" ;;
  esac
}

# The logo of provider $1, a one-color image drawn in the provider's color, as fields.
logo() {
  printf '"logo":"%s","brand":"%s"' "$(json_escape "$PACKAGE_DIR/icons/$1.png")" "$1"
}

# Shows note $1 with a button that opens StableBar's AI assistants, in place of limits, and ends the script.
signed_out_view() {
  printf '{"text":"Sign in","tooltip":"%s","lists":{"popup":[{"note":"%s","signIn":"1"}],"bar":[{"name":"Sign in","stacked":"1"}]}}\n' \
    "$(json_escape "$1")" "$(json_escape "$1")"
  exit 0
}

# The initials of name $1: of its first two words, or the first two letters of a single word. Perl reads
# UTF-8 whatever the locale, and \X takes a letter with its accents, also when they're separate characters.
initials() {
  [ -n "$1" ] || return 0
  printf '%s' "$1" | perl -CS -0777 -ne \
    '@words = /[\p{L}\p{N}][\p{L}\p{N}\p{M}]*/g; print uc(join "", @words > 1 ? map { /^\X/g } @words[0, 1] : ($words[0] // "") =~ /^\X{1,2}/g)'
}

# Adds a provider's section to the popup and, with data, its group to the bar: $1 is its logo, $2 its
# title, $3 its usage dashboard, if any, and $4 the account's name, if any, whose
# initials go on the logo. $brand, which colors the rows of its limits, is $1 too.
add_provider() {
  image=$(logo "$1")
  plan=$(json_escape "$(printf '%s' "$plan" | awk '{ print toupper(substr($0, 1, 1)) substr($0, 2) }')")
  divider=""
  [ -z "$popup" ] || divider=",\"divider\":\"1\""
  popup="$popup${popup:+,}{$image,\"header\":\"$(json_escape "$2")\",\"plan\":\"$plan\"$divider}"
  [ -z "$note" ] || popup="$popup,{\"note\":\"$(json_escape "$note")\"}"
  [ -z "$notice" ] || popup="$popup,{\"note\":\"$(json_escape "$notice")\"}"
  popup="$popup${rows:+,}$rows"
  [ -z "$3" ] || popup="$popup,{\"dashboard\":\"$3\"}"
  if [ -n "$json" ]; then
    look=""
    [ -z "$note" ] || look=",\"look\":\"stale\""
    bar="$bar${bar:+,}{$group$image,\"badge\":\"$(json_escape "$(initials "$4")")\",\"$arrangement\":\"1\"$columns$look}"
    [ "$data_time" -ge "$updated" ] || updated=$data_time
  else
    failures="$failures${failures:+ }$note"
  fi
  # A line from a saved response says when it was fetched.
  if [ -n "$line" ] && { [ -n "$note" ] || $expired_idle; }; then
    line="$line · as of $(when_time "$data_time")"
  fi
  # A provider on the bar without any of the limits it shows, such as only a week with Session chosen,
  # says so.
  [ -z "$json" ] || [ -n "$line" ] || line="none of the limits the bar shows; click for the others"
  [ -z "$line" ] || tooltip="$tooltip${tooltip:+\\n}$provider: $line"
  line=""
  notice=""
  expired_idle=false
  week_spent=false
  extra_on=false
  rows=""
  group=""
  account_done
}

# Counts an account as done, whether it made a request or not, so that only the accounts still to come
# share the time left.
account_done() {
  [ "$pending" -le 1 ] || pending=$((pending - 1))
}

# Claude Code renews an expired access token with its refresh token whenever it starts, and
# `claude doctor` starts it without asking a model anything. Renews the sign-in in Keychain item
# $credentials of the folder $claude_folder, or of the default folder when it's empty, and backs off
# for 15 minutes when that doesn't work, such as when Claude Code isn't installed or is signed out.
renew_claude_signin() {
  refresh_wait="${saved%.json}-refresh-wait"
  wait_until=$(cat "$refresh_wait" 2>/dev/null || true)
  case $wait_until in *[!0-9]*) wait_until="" ;; esac
  if [ -n "$wait_until" ] && [ "$now" -lt "$wait_until" ]; then
    return 1
  fi
  cli=$(find_cli claude 2>/dev/null || true)
  if [ -z "$cli" ]; then
    echo $((now + 900)) > "$refresh_wait"
    return 1
  fi
  # At most 6 seconds of the time left, so that a Claude Code that hangs never stalls the widget.
  # If too little time is left to try, skip without backing off so the next run can try.
  left=$((deadline - $(date +%s)))
  if [ "$left" -lt 5 ]; then
    return 1
  fi
  set -- env -u CLAUDE_CONFIG_DIR
  [ -z "$claude_folder" ] || set -- env CLAUDE_CONFIG_DIR="$claude_folder"
  cap=$((left - 2))
  [ "$cap" -le 6 ] || cap=6
  run_capped "$cap" /dev/null "$@" DISABLE_AUTOUPDATER=1 "$cli" doctor
  # Read the Keychain item back whatever `doctor` returned: it can renew the token and still exit
  # non-zero or hit the 6-second cap, and the token and expiry below already show whether it worked.
  renewed=$(security find-generic-password -s "$credentials" -w 2>/dev/null || true)
  new_token=$(printf '%s' "$renewed" | plutil -extract claudeAiOauth.accessToken raw -o - - 2>/dev/null || true)
  new_expires=$(printf '%s' "$renewed" | plutil -extract claudeAiOauth.expiresAt raw -o - - 2>/dev/null || true)
  case $new_expires in '' | *[!0-9]*) new_expires=0 ;; esac
  if [ -n "$new_token" ] && [ $((new_expires / 1000)) -gt "$now" ]; then
    json=$renewed
    token=$new_token
    expires=$new_expires
    rm -f "$refresh_wait"
    return 0
  fi
  echo $((now + 900)) > "$refresh_wait"
  return 1
}

# When Claude's limit $1 resets, in seconds since 1970, or nothing when the response gives no time.
claude_resets() {
  resets_at=$(read_json "limits.$1.resets_at" 2>/dev/null || true)
  [ -z "$resets_at" ] || date -j -u -f %Y-%m-%dT%H:%M:%S "$(printf '%s' "$resets_at" | cut -c 1-19)" +%s
}

# Reads the usage of the Claude Code account whose Keychain sign-in is in $json.
claude_usage() {
  token=$(read_json claudeAiOauth.accessToken 2>/dev/null || true)
  expires=$(read_json claudeAiOauth.expiresAt 2>/dev/null || true)
  # An expiry that's missing or not a number is unknown: the request then tells whether it still works.
  case $expires in *[!0-9]*) expires="" ;; esac
  if [ -n "$token" ] && [ -n "$expires" ] && [ $((expires / 1000)) -le "$now" ]; then
    renew_claude_signin || true
  fi
  plan=$(read_json claudeAiOauth.subscriptionType 2>/dev/null || true)
  # A sign-in without a token, such as one the Keychain gave back damaged, is a note, not a failure.
  if [ -z "$token" ]; then
    json="" note="StableBar couldn't read Claude Code's sign-in from the Keychain."
  elif [ -n "$expires" ] && [ $((expires / 1000)) -le "$now" ]; then
    use_saved "Claude Code's sign-in has expired; open Claude Code to renew it"
  else
    fetch "https://api.anthropic.com/api/oauth/usage" <<END
Authorization: Bearer $token
anthropic-beta: oauth-2025-04-20
END
  fi
  [ -n "$json" ] || return 0
  total=$(read_json limits)
  extra_enabled=$(read_json extra_usage.is_enabled 2>/dev/null || true)
  extra_spent=$(read_json extra_usage.used_credits 2>/dev/null || true)
  extra_limit=$(read_json extra_usage.monthly_limit 2>/dev/null || true)
  # Extra usage carries requests past the weekly limit until its monthly cap, when it has one above
  # zero, is spent.
  if [ "$extra_enabled" = true ] &&
    awk -v spent="$extra_spent" -v limit="$extra_limit" 'BEGIN { exit !(limit + 0 <= 0 || (spent != "" && spent + 0 < limit + 0)) }'; then
    extra_on=true
  fi
  i=0
  while [ "$i" -lt "$total" ]; do
    if [ "$(read_json "limits.$i.kind")" = weekly_all ] && spent "$(read_json "limits.$i.percent")" "$(claude_resets "$i")"; then
      week_spent=true
    fi
    i=$((i + 1))
  done
  # Claude reports no session until one starts, so a session that hasn't started is unused.
  i=0
  while [ "$i" -lt "$total" ] && [ "$(read_json "limits.$i.kind")" != session ]; do i=$((i + 1)); done
  [ "$i" -lt "$total" ] || add_window Session session 0 ""
  i=0
  while [ "$i" -lt "$total" ]; do
    used=$(read_json "limits.$i.percent")
    resets=$(claude_resets "$i")
    case $(read_json "limits.$i.kind") in
      session) add_window Session session "$used" "$resets" ;;
      weekly_all) add_window Weekly weekly "$used" "$resets" ;;
      weekly_scoped) add_window "$(read_json "limits.$i.scope.model.display_name") only" model "$used" "$resets" ;;
    esac
    i=$((i + 1))
  done

  if [ "$extra_enabled" = true ]; then
    spent=$extra_spent limit=$extra_limit
    # Without a cap above zero, there's no share of it to show.
    if [ -n "$spent" ] && awk -v limit="$limit" 'BEGIN { exit !(limit > 0) }'; then
      currency=$(json_escape "$(read_json extra_usage.currency)")
      fraction=$(awk -v spent="$spent" -v limit="$limit" -v usage="$counted" \
        'BEGIN { used = spent / limit; if (used > 1) used = 1; if (usage != "used") used = 1 - used; printf "%.2f", used }')
      detail=$(awk -v spent="$spent" -v limit="$limit" 'BEGIN { printf "%.2f / %.2f", spent / 100, limit / 100 }')
      rows="$rows,{\"title\":\"Extra usage\",\"fraction\":\"$fraction\",\"detail\":\"$detail $currency\",\"trailing\":\"This month\",\"brand\":\"$brand\"}"
    fi
  fi
}

# Claude Code keeps the sign-in of the folder CLAUDE_CONFIG_DIR names in "Claude Code-credentials-"
# followed by the first 8 hex digits of the SHA-256 of that path, exactly as written, and the sign-in of
# its default folder, used without CLAUDE_CONFIG_DIR, in "Claude Code-credentials".
hashed() {
  printf -- '-%s' "$(printf '%s' "$1" | shasum -a 256 | cut -c 1-8)"
}
main_suffix=""
[ -z "$CLAUDE_CONFIG_DIR" ] || main_suffix=$(hashed "$CLAUDE_CONFIG_DIR")

# More Claude Code accounts, as entries such as "Work=~/.claude-work": a name and the folder that
# CLAUDE_CONFIG_DIR names for that account, or the folder alone. The Claude setting covers them too.
extras=""
# One entry per line, without blank entries, so that counting and reading them agree.
[ "$CLAUDE" = Off ] || extras=$(printf '%s' "$CLAUDE_ACCOUNTS" | tr ',' '\n' | sed 's/^ *//; s/ *$//' | grep -v '^$' || true)

# Reads $entry into $name, $written (the folder as entered), $folder and its Keychain $suffix.
read_entry() {
  case $entry in
    *=*)
      name=$(printf '%s' "${entry%%=*}" | sed 's/ *$//')
      written=$(printf '%s' "${entry#*=}" | sed 's/^ *//')
      ;;
    *) name="" written=$entry ;;
  esac
  folder=$written
  case $folder in \~/*) folder="$HOME/${folder#\~/}" ;; esac
  suffix=""
  [ "$folder" = "$HOME/.claude" ] || suffix=$(hashed "$folder")
  # The folder CLAUDE_CONFIG_DIR names is the main account's, also when that is ~/.claude itself.
  case $CLAUDE_CONFIG_DIR in
    "") ;;
    "$folder" | "$written") suffix=$main_suffix ;;
  esac
}

# An entry with the main account's folder only names that account.
main_name=""
while IFS= read -r entry; do
  [ -n "$entry" ] || continue
  read_entry
  if [ "$suffix" = "$main_suffix" ] && [ -n "$name" ]; then
    main_name=$name
    break
  fi
done <<END
$extras
END

# With more than one account on, the widget shows the ones signed in on this Mac. One on alone must be.
show_claude=true
show_codex=true
show_antigravity=true
[ "$CLAUDE" != Off ] || show_claude=false
[ "$CODEX" != Off ] || show_codex=false
[ "$ANTIGRAVITY" != Off ] || show_antigravity=false
on=0
for shown in $show_claude $show_codex $show_antigravity; do
  ! $shown || on=$((on + 1))
done
[ -z "$extras" ] || on=$((on + 1))
if [ "$on" = 0 ]; then
  echo "Claude, Codex and Antigravity are all off in AI usage's settings." >&2
  exit 1
fi
both=false
[ "$on" -le 1 ] || both=true

if $show_claude; then
  status=0
  main_signin=$(security find-generic-password -s "Claude Code-credentials$main_suffix" -w 2>/dev/null) || status=$?
  # 44: the Keychain has no Claude Code sign-in.
  if [ "$status" = 44 ] && $both; then
    show_claude=false
  elif [ "$status" = 44 ]; then
    signed_out_view "Claude Code isn't signed in on this Mac. Sign in to Claude Code to see its limits."
  elif [ "$status" != 0 ] && ! $both; then
    echo "StableBar couldn't read Claude Code's sign-in from the Keychain." >&2
    exit 1
  elif [ "$status" != 0 ]; then
    # With other providers on, a sign-in that can't be read is a note in Claude's section.
    main_signin=""
  fi
fi

# Finds Codex's CLI (`codex`), also where the bar's PATH doesn't reach.
find_codex_cli() {
  for candidate in \
    "$(command -v codex 2>/dev/null || true)" \
    "$HOME/.local/bin/codex" \
    /opt/homebrew/bin/codex \
    /usr/local/bin/codex; do
    [ -n "$candidate" ] && [ -x "$candidate" ] || continue
    printf '%s' "$candidate"
    return 0
  done
  return 1
}

# Codex keeps its sign-in in auth.json or, as cli_auth_credentials_store in its settings can choose, in
# the Keychain, in a form only Codex reads. Without the file, the widget asks Codex's CLI for the limits.
codex_cli=""
if $show_codex && [ ! -f "$HOME/.codex/auth.json" ]; then
  # Codex makes its folder when it first runs, so without one there's no sign-in to ask about.
  if [ -d "${CODEX_HOME:-$HOME/.codex}" ]; then
    codex_cli=$(find_codex_cli || true)
  fi
  if [ -z "$codex_cli" ] && ! $both; then
    signed_out_view "Codex isn't signed in on this Mac. Sign in to Codex to see its limits."
  fi
  [ -n "$codex_cli" ] || show_codex=false
fi

# Reads Antigravity's Google sign-in from the Keychain, decoding go-keyring-base64 if present.
read_antigravity_signin() {
  signin_status=0
  signin=$(security find-generic-password -s gemini -a antigravity -w 2>/dev/null) || signin_status=$?
  case $signin in
    go-keyring-base64:*) signin=$(printf '%s' "${signin#go-keyring-base64:}" | base64 -D 2>/dev/null) || signin="" ;;
  esac
}

# Finds the CLI named $1, such as `agy` or `claude`, also where the bar's PATH doesn't reach. Skips any
# symlink into a macOS .app bundle so a desktop app launcher isn't started from the bar, except Claude
# Code's own: its installer puts the CLI in claude.app, while the desktop app is Claude.app.
find_cli() {
  for candidate in \
    "$(command -v "$1" 2>/dev/null || true)" \
    "$HOME/.local/bin/$1" \
    "/opt/homebrew/bin/$1" \
    "/usr/local/bin/$1"; do
    [ -n "$candidate" ] && [ -x "$candidate" ] || continue
    target=$candidate
    depth=0
    while [ -L "$target" ] && [ "$depth" -lt 10 ]; do
      link=$(readlink "$target" 2>/dev/null || true)
      [ -n "$link" ] || break
      case $link in
        /*) target=$link ;;
        *) target="$(dirname "$target")/$link" ;;
      esac
      depth=$((depth + 1))
    done
    case $target in
      */claude.app/Contents/MacOS/claude) ;;
      *.app/* | *.app) continue ;;
    esac
    printf '%s' "$candidate"
    return 0
  done
  return 1
}

# Whether the Antigravity CLI $1 has `agy usage`, which reports the limits; it came in agy 1.5.22. A
# CLI that doesn't tell its version within 3 seconds counts as one without it.
has_usage_command() {
  run_capped 3 "$state_dir/ai-usage-antigravity-cli-version" env AGY_CLI_DISABLE_AUTO_UPDATE=true "$1" --version
  [ "$run_status" = 0 ] || return 1
  version=$(grep -Eo '[0-9]+\.[0-9]+\.[0-9]+' "$state_dir/ai-usage-antigravity-cli-version" | head -n 1) || true
  [ -n "$version" ] || return 1
  printf '%s' "$version" | awk -F. '{ exit !($1 > 1 || ($1 == 1 && ($2 > 5 || ($2 == 5 && $3 >= 22)))) }'
}

# Runs a command from /, with nothing on its input or what $run_input names, its output in file $2, for at
# most $1 seconds. $run_status is its exit status, or 124 when it ran out of time and was stopped. The function's error
# output goes nowhere, so that the shell's own "Terminated" line stays out of the widget's.
run_input=""
run_capped() {
  cap=$1 out=$2
  shift 2
  (cd / && exec "$@") <"${run_input:-/dev/null}" >"$out" 2>/dev/null &
  run_pid=$!
  ticks=0
  while kill -0 "$run_pid" 2>/dev/null && [ "$ticks" -lt $((cap * 5)) ]; do
    sleep 0.2
    ticks=$((ticks + 1))
  done
  run_status=0
  if kill -0 "$run_pid" 2>/dev/null; then
    kill "$run_pid" 2>/dev/null || true
    grace=0
    while kill -0 "$run_pid" 2>/dev/null && [ "$grace" -lt 5 ]; do
      sleep 0.2
      grace=$((grace + 1))
    done
    kill -0 "$run_pid" 2>/dev/null && kill -9 "$run_pid" 2>/dev/null || true
    wait "$run_pid" 2>/dev/null || true
    run_status=124
  else
    wait "$run_pid" 2>/dev/null || run_status=$?
  fi
} 2>/dev/null

# Sets $json to Antigravity's limits as `agy usage --json` reports them, saving them in $saved. agy
# renews its own sign-in. When it can't answer, $json is the response an earlier run saved, if any,
# and $note says why. $data_time is when the limits were fetched.
antigravity_cli_usage() {
  # A response from the last minute is still current, as in fetch.
  if [ -f "$saved" ] && [ $((now - $(stat -f %m "$saved"))) -lt 60 ]; then
    json=$(cat "$saved")
    data_time=$(stat -f %m "$saved")
    note=""
    return
  fi
  left=$((deadline - $(date +%s)))
  if [ "$left" -lt 3 ]; then
    use_saved "There was no time left to ask Antigravity's CLI (agy)"
    return
  fi
  share=$((left / pending))
  [ "$share" -ge 3 ] || share=3
  [ "$share" -le 12 ] || share=12
  # agy otherwise keeps a new log for every run in ~/.gemini/antigravity-cli/log; this one holds the last.
  log="$state_dir/ai-usage-antigravity-cli.log"
  : > "$log"
  run_capped "$share" "$saved.part" env AGY_CLI_DISABLE_AUTO_UPDATE=true "$antigravity_cli" --log-file "$log" usage --json
  if [ "$run_status" = 0 ] &&
    [ "$(plutil -extract status raw -o - "$saved.part" 2>/dev/null)" = SUCCESS ] &&
    plutil -extract command.data.groups raw -o - "$saved.part" >/dev/null 2>&1; then
    mv "$saved.part" "$saved"
    json=$(cat "$saved")
    data_time=$now
    note=""
    return
  fi
  rm -f "$saved.part"
  if [ "$run_status" = 124 ]; then
    reason="Antigravity's CLI (agy) took too long to answer"
  else
    reason="Antigravity's CLI (agy) couldn't get its limits; run agy to check its sign-in"
  fi
  use_saved "$reason"
}

# The line of Codex's app server that answers request $1, or nothing when it hasn't.
codex_answer() {
  grep -m 1 "\"id\":\"$1\"" "$saved.part" 2>/dev/null || true
}

# Waits for the answer to request $1, for at most $waits fifths of a second, and takes them off $waits.
await_codex_answer() {
  while [ "$waits" -gt 0 ] && [ -z "$(codex_answer "$1")" ]; do
    sleep 0.2
    waits=$((waits - 1))
  done
}

# Sets $json to Codex's limits as its app server reports them, saving them in $saved. Codex renews its
# own sign-in. When it can't answer, $json is the response an earlier run saved, if any, and $note says
# why. $signed_out is whether Codex says that nobody is signed in. $data_time is when the limits were fetched.
codex_cli_usage() {
  # A response from the last minute is still current, as in fetch.
  if [ -f "$saved" ] && [ $((now - $(stat -f %m "$saved"))) -lt 60 ]; then
    json=$(cat "$saved")
    data_time=$(stat -f %m "$saved")
    note=""
    return
  fi
  left=$((deadline - $(date +%s)))
  if [ "$left" -lt 3 ]; then
    use_saved "There was no time left to ask Codex's CLI (codex)"
    return
  fi
  share=$((left / pending))
  [ "$share" -ge 3 ] || share=3
  [ "$share" -le 12 ] || share=12
  : > "$saved.part"
  # The app server takes requests once it has answered initialize. It stops at the end of its input,
  # answered or not, so the input stays open until both answers are there.
  requests=$(mktemp -d "${TMPDIR:-/tmp}/ai-usage.XXXXXX")
  mkfifo "$requests/input"
  {
    waits=$((share * 5))
    printf '%s\n' '{"id":"start","method":"initialize","params":{"clientInfo":{"name":"stablebar","version":"1"}}}'
    await_codex_answer start
    printf '%s\n' \
      '{"method":"initialized"}' \
      '{"id":"account","method":"account/read","params":{}}' \
      '{"id":"limits","method":"account/rateLimits/read"}'
    await_codex_answer account
    await_codex_answer limits
  } >"$requests/input" 2>/dev/null &
  requests_pid=$!
  run_input="$requests/input"
  # A codex that npm installed needs the node beside it.
  run_capped "$share" "$saved.part" env PATH="$(dirname "$codex_cli"):$PATH" "$codex_cli" app-server
  run_input=""
  kill "$requests_pid" 2>/dev/null || true
  wait "$requests_pid" 2>/dev/null || true
  rm -rf "$requests"
  json=$(codex_answer limits)
  if read_json result.rateLimits >/dev/null 2>&1; then
    printf '%s\n' "$json" > "$saved.part"
    mv "$saved.part" "$saved"
    data_time=$now
    note=""
    return
  fi
  json=$(codex_answer account)
  rm -f "$saved.part"
  account=$(read_json result.account.type 2>/dev/null || true)
  if [ -z "$account" ] && read_json result >/dev/null 2>&1; then
    signed_out=true
    # The saved limits were the signed-out account's, so a later failure must not bring them back.
    rm -f "$saved"
    json="" note="Codex isn't signed in on this Mac. Sign in to Codex to see its limits."
  elif [ -n "$account" ] && [ "$account" != chatgpt ]; then
    rm -f "$saved"
    json="" note="Codex isn't signed in with a ChatGPT account, so it has no plan limits to show."
  elif [ "$run_status" = 124 ]; then
    use_saved "Codex's CLI (codex) took too long to answer"
  else
    use_saved "Codex's CLI (codex) couldn't get its limits; run codex to check its sign-in"
  fi
}

# Reads window $1, primary or secondary, of Codex's limits: its $length in seconds, or nothing when there's
# no such window, and its share $used and when it $resets.
codex_window() {
  if [ -n "$codex_cli" ]; then
    length=$(read_json "result.rateLimits.$1.windowDurationMins" 2>/dev/null || true)
    [ -z "$length" ] || length=$((length * 60))
    used=$(read_json "result.rateLimits.$1.usedPercent" 2>/dev/null || true)
    resets=$(read_json "result.rateLimits.$1.resetsAt" 2>/dev/null || true)
  else
    length=$(read_json "rate_limit.$1_window.limit_window_seconds" 2>/dev/null || true)
    used=$(read_json "rate_limit.$1_window.used_percent" 2>/dev/null || true)
    resets=$(read_json "rate_limit.$1_window.reset_at" 2>/dev/null || true)
  fi
}

# Antigravity's CLI (agy), from 1.5.22, reports the limits itself and renews its own sign-in. Without
# it, the widget reads Antigravity's Google sign-in from the Keychain, as JSON or as "go-keyring-base64:"
# and the JSON in Base64. With other providers on, a sign-in that can't be read is a note in
# Antigravity's section.
antigravity_cli=""
signin_problem=""
if $show_antigravity; then
  antigravity_cli=$(find_cli agy 2>/dev/null || true)
  if [ -n "$antigravity_cli" ] && ! has_usage_command "$antigravity_cli"; then
    antigravity_cli=""
  fi
fi
if $show_antigravity && [ -z "$antigravity_cli" ]; then
  read_antigravity_signin
  status=$signin_status
  if [ "$status" = 44 ] && $both; then
    show_antigravity=false
  elif [ "$status" = 44 ]; then
    signed_out_view "Antigravity isn't signed in on this Mac. Sign in to Antigravity to see its limits."
  elif [ "$status" != 0 ] || ! printf '%s' "$signin" | plutil -extract token.access_token raw -o - - >/dev/null 2>&1; then
    signin_problem="StableBar couldn't read Antigravity's sign-in from the Keychain."
    if ! $both; then
      echo "$signin_problem" >&2
      exit 1
    fi
  fi
fi

if ! $show_claude && ! $show_codex && ! $show_antigravity && [ -z "$extras" ]; then
  signed_out_view "None of Claude Code, Codex and Antigravity is signed in on this Mac."
fi

# The accounts still to come, each with at most one request, which share the time left.
pending=0
for shown in $show_claude $show_codex $show_antigravity; do
  ! $shown || pending=$((pending + 1))
done
[ -z "$extras" ] || pending=$((pending + $(printf '%s\n' "$extras" | wc -l)))
[ "$pending" -ge 1 ] || pending=1

if $show_claude; then
  provider="Claude${main_name:+ $(json_escape "$main_name")}" app="Claude Code" brand=claude host=api.anthropic.com saved="$state_dir/ai-usage-claude$main_suffix.json"
  limits=$CLAUDE
  json=$main_signin
  credentials="Claude Code-credentials$main_suffix" claude_folder=$CLAUDE_CONFIG_DIR
  claude_usage
  add_provider claude "Claude${main_name:+ · $main_name}" https://claude.ai/settings/usage "$main_name"
fi

# The Keychain items already shown, so that a folder listed twice, or the main account's, shows once.
seen="[$main_suffix]"
while IFS= read -r entry; do
  # Without extra accounts, the loop reads one empty line.
  [ -n "$entry" ] || continue
  read_entry
  case $seen in *"[$suffix]"*) account_done; continue ;; esac
  seen="${seen}[$suffix]"
  heading=${name:-$written}
  provider="Claude $(json_escape "$heading")" app="Claude Code" brand=claude host=api.anthropic.com saved="$state_dir/ai-usage-claude$suffix.json"
  limits=$CLAUDE
  plan=""
  status=0
  credentials="Claude Code-credentials$suffix" claude_folder=""
  [ -z "$suffix" ] || claude_folder=$folder
  json=$(security find-generic-password -s "$credentials" -w 2>/dev/null) || status=$?
  if [ "$status" = 0 ]; then
    claude_usage
  elif [ "$status" = 44 ]; then
    json="" note="Claude Code isn't signed in with $written."
  else
    json="" note="StableBar couldn't read the sign-in for $written from the Keychain."
  fi
  # Only a name the entry gives has initials on the bar; the popup and the tooltip name the folder otherwise.
  add_provider claude "Claude · $heading" https://claude.ai/settings/usage "$name"
done <<END
$extras
END

if $show_codex; then
  provider=Codex app=Codex brand=codex host=chatgpt.com saved="$state_dir/ai-usage-codex.json"
  limits=$CODEX
  signed_out=false
  if [ -n "$codex_cli" ]; then
    saved="$state_dir/ai-usage-codex-cli.json"
    codex_cli_usage
  else
    json=$(cat "$HOME/.codex/auth.json")
    token=$(read_json tokens.access_token 2>/dev/null || true)
    account=$(read_json tokens.account_id 2>/dev/null || true)
    # Signed in with an API key instead of a ChatGPT account, Codex has no plan limits to show.
    if [ -z "$token" ] || [ -z "$account" ]; then
      json="" note="Codex isn't signed in with a ChatGPT account, so it has no plan limits to show."
    else
      fetch "https://chatgpt.com/backend-api/wham/usage" <<END
Authorization: Bearer $token
ChatGPT-Account-Id: $account
END
    fi
  fi
  plan=""
  if [ -n "$json" ]; then
    plan=$(read_json plan_type 2>/dev/null || read_json result.rateLimits.planType 2>/dev/null || true)
    for window in primary secondary; do
      codex_window "$window"
      if [ -n "$length" ] && [ "$length" -ge 86400 ] && spent "$used" "$resets"; then
        week_spent=true
      fi
    done
    for window in primary secondary; do
      codex_window "$window"
      [ -n "$length" ] || continue
      if [ "$length" -lt 86400 ]; then
        add_window Session session "$used" "$resets"
      else
        add_window Weekly weekly "$used" "$resets"
      fi
    done
  fi
  # With other providers on, a signed-out Codex hides, as without its CLI.
  if $signed_out && $both; then
    account_done
  else
    add_provider codex Codex https://chatgpt.com/codex/settings/usage ""
  fi
fi

# Antigravity groups the models that share limits, such as Gemini Models and Claude and GPT models,
# each with a 5-hour and a weekly limit. The bar shows the group the setting names, and the popup every
# group. agy reports them when installed. Otherwise the widget asks Google with Antigravity's sign-in,
# whose access token lasts an hour and only Antigravity renews: once it has expired, the widget shows
# the last saved limits calmly while Antigravity is idle.
if $show_antigravity; then
  provider=Antigravity app=Antigravity brand=antigravity
  limits=$ANTIGRAVITY
  plan=""
  expired_idle=false
  hidden=false
  if [ -n "$antigravity_cli" ]; then
    host=agy saved="$state_dir/ai-usage-antigravity-cli.json"
    groups=command.data.groups name_key=name left_key=remaining_fraction reset_key=reset_time
    antigravity_cli_usage
    # Until agy first answers, the limits saved from Google by an earlier version stand in.
    if [ -z "$json" ] && [ -f "$state_dir/ai-usage-antigravity-quota.json" ]; then
      saved="$state_dir/ai-usage-antigravity-quota.json"
      groups=summary.response.groups name_key=displayName left_key=remainingFraction reset_key=resetTime
      use_saved "${note%.}"
    fi
    # With other providers on, Antigravity hides, as without agy, when agy can't answer and the Keychain
    # has no sign-in, even with limits saved before. This asks only whether the sign-in is there, not
    # for the sign-in itself.
    if [ -n "$note" ] && $both; then
      signin_status=0
      security find-generic-password -s gemini -a antigravity >/dev/null 2>&1 || signin_status=$?
      if [ "$signin_status" = 44 ]; then
        hidden=true
        json=""
      fi
    fi
  else
    host=aicode.googleapis.com saved="$state_dir/ai-usage-antigravity-quota.json"
    groups=summary.response.groups name_key=displayName left_key=remainingFraction reset_key=resetTime
    if [ -n "$signin_problem" ]; then
      json="" note=$signin_problem
    else
      json=$signin
      token=$(read_json token.access_token)
      # An expiry that's missing or unreadable is unknown: the request then tells whether it still works.
      expires=$(epoch "$(read_json token.expiry 2>/dev/null || true)" 2>/dev/null || true)
      if [ -n "$expires" ] && [ "$expires" -le "$now" ]; then
        if [ -f "$saved" ]; then
          json=$(cat "$saved")
          data_time=$(stat -f %m "$saved")
          since=$(when_time "$data_time")
          expired_idle=true
          if [ $((now - data_time)) -lt 18000 ]; then
            note=""
            notice="Antigravity hasn't run on this Mac since $since. Open Antigravity to refresh."
          else
            note="Antigravity hasn't run on this Mac since $since; open Antigravity to refresh."
          fi
        else
          json=""
          note="Antigravity's sign-in has expired; open Antigravity to renew it."
        fi
      else
        fetch "https://aicode.googleapis.com/v1alpha/remote:getUserQuotaSummary" <<END
Authorization: Bearer $token
User-Agent: antigravity
END
      fi
    fi
  fi
  if [ -n "$json" ]; then
    total=$(read_json "$groups" 2>/dev/null || echo 0)
    case $total in '' | *[!0-9]*) total=0 ;; esac
    # The group on the bar: the first whose name starts with the setting's, such as "Gemini".
    wanted=$(printf '%s' "$ANTIGRAVITY_MODELS" | tr '[:upper:]' '[:lower:]')
    shown=""
    g=0
    while [ "$g" -lt "$total" ]; do
      models=$(read_json "$groups.$g.$name_key" 2>/dev/null | tr '[:upper:]' '[:lower:]' || true)
      case $models in "$wanted"*) shown=$g && break ;; esac
      g=$((g + 1))
    done
    if [ -z "$shown" ] && [ "$total" -gt 0 ]; then
      shown=0
      notice="${notice:+$notice }Antigravity lists no $ANTIGRAVITY_MODELS models, so the bar shows $(read_json "$groups.0.$name_key" 2>/dev/null || printf 'its first group')."
    fi
    # The tooltip names the group the bar shows.
    models=$(read_json "$groups.${shown:-0}.$name_key" 2>/dev/null | sed 's/ [Mm]odels$//' || true)
    provider="Antigravity${models:+ ($(json_escape "$models"))}"
    g=0
    while [ "$g" -lt "$total" ]; do
      models=$(read_json "$groups.$g.$name_key" 2>/dev/null | sed 's/ [Mm]odels$//' || true)
      buckets=$(read_json "$groups.$g.buckets" 2>/dev/null || echo 0)
      case $buckets in '' | *[!0-9]*) buckets=0 ;; esac
      # The session first and the week second, as for Claude and Codex, then any other limit.
      for kind in 5h weekly other; do
        b=0
        while [ "$b" -lt "$buckets" ]; do
          at="$groups.$g.buckets.$b"
          b=$((b + 1))
          window=$(read_json "$at.window" 2>/dev/null || true)
          case $kind:$window in
            5h:5h | weekly:weekly) ;;
            other:5h | other:weekly) continue ;;
            other:*) ;;
            *) continue ;;
          esac
          # A window that hasn't started has no reset time, or agy's 1970-01-01T00:00:00Z.
          resets=$(read_json "$at.$reset_key" 2>/dev/null || true)
          [ -z "$resets" ] || resets=$(epoch "$resets" 2>/dev/null || true)
          [ "${resets:-0}" -gt 0 ] || resets=""
          left=$(read_json "$at.$left_key" 2>/dev/null || true)
          # agy and Google may leave out a share left of 0, as JSON from Go and Protocol Buffers drops zero
          # values: a window under way without one has nothing left.
          [ -n "$left" ] || [ -z "$resets" ] || [ "$resets" -le "$now" ] || left=0
          # A limit without a share left from 0 to 1 measures nothing to show.
          awk -v left="$left" 'BEGIN { exit !(left ~ /^([0-9]+(\.[0-9]*)?|\.[0-9]+)([eE][-+]?[0-9]+)?$/ && left + 0 <= 1) }' || continue
          used=$(awk -v left="$left" 'BEGIN { printf "%.2f", 100 - left * 100 }')
          # While Antigravity hasn't run on this Mac, a window whose reset time has already passed is unknown.
          if $expired_idle && [ -n "$resets" ] && [ "$resets" -le "$now" ]; then
            used=""
            resets=""
          fi
          # Only the shown group's limits go on the bar.
          where=popup
          [ "$g" != "$shown" ] || where=bar
          case $window in
            5h) add_window "${models:+$models · }Session" session "$used" "$resets" "$where" ;;
            weekly) add_window "${models:+$models · }Weekly" weekly "$used" "$resets" "$where" ;;
            *) add_window "${models:+$models · }$(read_json "$at.$name_key" 2>/dev/null || printf Limit)" group "$used" "$resets" ;;
          esac
        done
      done
      g=$((g + 1))
    done
    # Without a limit for the bar, as the setting chooses them, the bar shows Antigravity's logo, which
    # opens the popup and its limits, or, without any limit, Antigravity shows in the popup only.
    if [ -z "$rows" ]; then
      json="" note="Antigravity reported no limits."
    elif [ -z "$group" ]; then
      notice="${notice:+$notice }Antigravity reported none of the limits the bar shows."
    fi
  fi
  if $hidden; then
    account_done
  else
    add_provider antigravity Antigravity "" ""
  fi
fi

if [ -z "$bar" ]; then
  failures=${failures:-None of Claude Code, Codex and Antigravity is signed in on this Mac.}
  case $failures in *"signed in on this Mac"*) signed_out_view "$failures" ;; esac
  echo "$failures" >&2
  exit 1
fi

# Each provider's color: Claude's orange, OpenAI's green and Google's blue.
styles='"stale":{"opacity":0.55}'"$pace_styles"
for brand in claude:D97757 codex:10A37F antigravity:4285F4; do
  styles="$styles,\"${brand%%:*}\":{\"foreground\":\"#${brand#*:}\",\"accent\":\"#${brand#*:}\"}"
done

printf '{"text":"%s","tooltip":"%s","interval":%s,"styles":{%s},"fields":{"updated":"Updated at %s"},"lists":{"popup":[%s],"bar":[%s]}}\n' \
  "$summary" "$tooltip" "$interval" "$styles" "$(date -r "$updated" +%H:%M)" "$popup" "$bar"
