#!/usr/bin/env bash
# HTTP/JSON adapter; the COBOL program controls the UI, paging and selection.
set -u
umask 077
state_dir=${COBOLIFY_SESSION_DIR:?Start via run.sh}
[[ -d "$state_dir" ]] || exit 1
work=$(mktemp -d "$state_dir/.request.XXXXXXXX") || exit 1
trap 'rm -rf -- "$work"' EXIT
body="$work/body.json"
headers="$work/headers"
state="$state_dir/player-state.txt"
list_state="$state_dir/library-state.txt"
list_cache="$state_dir/library-items.json"
action=${1:-refresh}
mode_file="$state_dir/playback-mode"
target_file=${COBOLIFY_TARGET_FILE:?Start via run.sh}
playback_mode=$(cat "$mode_file" 2>/dev/null || printf remote)
target_id=$(jq -r '.id // empty' "$target_file" 2>/dev/null || true)
target_name=$(jq -r '.name // empty' "$target_file" 2>/dev/null || true)

emit() {
    printf '%s\n' "$1" "$2" "$3" "$4" "$5" "$6" "${7:--}" "${8:--}" > "$work/state" || exit 1
    mv -f -- "$work/state" "$state" || exit 1
    exit 0
}
library_emit() {
    printf '%s\n' "$1" "$2" "$3" > "$work/list" || exit 1
    if [[ -f "$work/rows" ]]; then cat "$work/rows" >> "$work/list" || exit 1; fi
    mv -f -- "$work/list" "$list_state" || exit 1
    exit 0
}
fail() {
    if [[ $action == library ]]; then
        rm -f -- "$list_cache"
        library_emit "$1: $2" 0 0
    fi
    emit "$1" '-' '-' '-' 'UNKNOWN' "$2"
}
command -v curl >/dev/null && command -v jq >/dev/null || exit 1

request() {
    local method=$1 path=$2
    shift 2
    local -a opts=()
    if [[ $method != GET && $# == 0 ]]; then opts=(-H 'Content-Length: 0'); fi
    http=$(printf 'Authorization: Bearer %s\n' "$SPOTIFY_ACCESS_TOKEN" |
        curl -sS --connect-timeout 5 --max-time 15 --request "$method" \
             --header @- "${opts[@]}" --dump-header "$headers" \
             --output "$body" --write-out '%{http_code}' \
             "https://api.spotify.com/v1/$path" "$@") ||
        fail 'NETWORK ERROR' 'CANNOT CONNECT TO SPOTIFY.'
}
http_error() {
    local message retry
    case "$http" in
        401) message='TOKEN EXPIRED/INVALID. EXIT AND RESTART.' ;;
        403) message='CHECK PREMIUM, SCOPES AND APP ACCESS.' ;;
        404) message='DEVICE UNAVAILABLE. OPEN SPOTIFY; F11/D RESELECT.' ;;
        429) retry=$(awk 'tolower($1)=="retry-after:" {gsub(/\r/,"",$2); print $2}' "$headers" | tail -1)
             message="RATE LIMIT. RETRY AFTER ${retry:-A FEW} SECONDS." ;;
        *) message='SPOTIFY REQUEST FAILED.' ;;
    esac
    fail "HTTP $http" "$message"
}

if [[ $action == library ]]; then
    [[ -n ${SPOTIFY_ACCESS_TOKEN:-} && ${SPOTIFY_ACCESS_TOKEN} != null ]] ||
        fail 'NOT AUTHENTICATED' 'START WITH bash run.sh.'
    rm -f -- "$list_cache" || exit 1
    offset=${COBOLIFY_OFFSET:-0}
    [[ $offset =~ ^[0-9]{1,4}$ ]] || fail 'LOCAL ERROR' 'INVALID PAGE.'
    mode=${COBOLIFY_MODE:-playlists}
    case "$mode" in
        devices)
            request GET 'me/player/devices'
            [[ $http == 200 ]] || http_error
            jq -e --arg target "$target_id" --arg mode "$playback_mode" --argjson offset "$((10#$offset))" '
                def clean: tostring | gsub("[[:cntrl:]]"; " ") | .[0:55];
                if (.devices | type) != "array" then error("missing devices") else
                [.devices[] | select(.is_restricted != true and (.id | type) == "string" and (.id | length) > 0) |
                  {id, name: (.name | clean), kind: "device", label: ((.name | clean) +
                  (if .id == $target and $mode == "remote" then " [SELECTED]" else "" end) +
                  (if .is_active then " [ACTIVE]" else "" end))}] as $items |
                {more: (if ($items | length) > ($offset + 6) then 1 else 0 end), items: $items[$offset:$offset+6]} end
            ' "$body" > "$work/items" || fail 'JSON ERROR' 'INVALID DEVICE RESPONSE.'
            count=$(jq -r '.items | length' "$work/items") || exit 1
            more=$(jq -r '.more' "$work/items") || exit 1
            jq -r '.items[].label' "$work/items" > "$work/rows" || exit 1
            mv -f -- "$work/items" "$list_cache" || exit 1
            if [[ $count == 0 ]]; then library_emit 'NO DEVICES. OPEN SPOTIFY ON MAC; PRESS F5.' "$more" "$count"; fi
            library_emit 'SELECT OUTPUT 1-6. F8/F9 CHANGE PAGE.' "$more" "$count" ;;
        playlists)
            request GET "me/playlists?limit=6&offset=$((10#$offset))" ;;
        search)
            query=${COBOLIFY_QUERY:-}
            query=${query%"${query##*[! ]}"}
            [[ -n $query ]] || fail 'LOCAL ERROR' 'ENTER A SEARCH TERM.'
            request GET search --get --data-urlencode "q=$query" \
                --data-urlencode 'type=track' --data-urlencode 'limit=6' \
                --data-urlencode "offset=$((10#$offset))" ;;
        *) fail 'LOCAL ERROR' 'INVALID LIBRARY MODE.' ;;
    esac
    [[ $http == 200 ]] || http_error
    jq -e --arg mode "$mode" '
        def clean: tostring | gsub("[[:cntrl:]]"; " ") | .[0:100];
        (if $mode == "search" then .tracks else . end) as $page |
        if ($page.items | type) != "array" then error("missing items") else
          {more: (if $page.next == null then 0 else 1 end),
           items: [$page.items[] | select(type == "object") |
             select((.uri // "") | test("^spotify:(track|playlist):[A-Za-z0-9]+$")) |
             {uri, label: (if $mode == "search" then
                 ((.name // "-") + " / " + ((.artists // []) | map(.name // "-") | join(", ")))
                 else (.name // "-") end | clean)}][:6]}
        end' "$body" > "$work/items" || fail 'JSON ERROR' 'INVALID LIBRARY RESPONSE.'
    count=$(jq -r '.items | length' "$work/items") || exit 1
    more=$(jq -r '.more' "$work/items") || exit 1
    jq -r '.items[].label' "$work/items" > "$work/rows" || exit 1
    mv -f -- "$work/items" "$list_cache" || exit 1
    if [[ $count == 0 ]]; then library_emit 'NO ITEMS ON THIS PAGE.' "$more" "$count"; fi
    library_emit 'SELECT AN ITEM 1-6. F8/F9 CHANGE PAGE.' "$more" "$count"
fi

# Device selection is explicit; never fall back to another audio destination.
if [[ $action == play-selection && ${COBOLIFY_MODE:-} == devices ]]; then
    idx=${COBOLIFY_SELECTION:-0}
    [[ $idx =~ ^[1-6]$ && -f "$list_cache" ]] || fail 'LOCAL ERROR' 'NO DEVICE SELECTED.'
    device=$(jq -ec --argjson i "$((idx-1))" '.items[$i] | select(.kind == "device" and (.id | type) == "string") | {id,name}' "$list_cache") || fail 'LOCAL ERROR' 'DEVICE NOT AVAILABLE.'
    target_id=$(jq -r '.id' <<< "$device")
    target_name=$(jq -r '.name' <<< "$device")
    # Cache preference only; selecting a device does not transfer or start audio.
    tmp_target=$(mktemp "${target_file}.XXXXXXXX") || fail 'LOCAL ERROR' 'CANNOT SAVE DEVICE.'
    if ! printf '%s\n' "$device" > "$tmp_target" || ! mv -f -- "$tmp_target" "$target_file"; then
        rm -f -- "$tmp_target"
        fail 'LOCAL ERROR' 'CANNOT SAVE DEVICE.'
    fi
    printf '%s\n' remote > "$mode_file" || exit 1
    playback_mode=remote
    action=refresh
fi

if [[ $playback_mode == remote ]]; then
    [[ -n ${SPOTIFY_ACCESS_TOKEN:-} && $SPOTIFY_ACCESS_TOKEN != null ]] || fail 'NOT AUTHENTICATED' 'START WITH ./start.sh.'
    if [[ -z $target_id ]]; then
        emit 'ONLINE / SELECT DEVICE' '-' '-' '-' 'IDLE' 'F11/D: SELECT YOUR MAC BEFORE PLAYING.'
    fi
    encoded_id=$(jq -rn --arg id "$target_id" '$id | @uri') || exit 1
    message='REMOTE PLAYBACK STATE UPDATED.'
    case "$action" in
        refresh) ;;
        play) request PUT "me/player/play?device_id=$encoded_id" ;;
        pause) request PUT "me/player/pause?device_id=$encoded_id" ;;
        next) request POST "me/player/next?device_id=$encoded_id" ;;
        previous) request POST "me/player/previous?device_id=$encoded_id" ;;
        play-selection)
            idx=${COBOLIFY_SELECTION:-0}
            [[ $idx =~ ^[1-6]$ && -f "$list_cache" ]] || fail 'LOCAL ERROR' 'NO ITEM SELECTED.'
            uri=$(jq -er --argjson i "$((idx-1))" '.items[$i].uri' "$list_cache") || fail 'LOCAL ERROR' 'ITEM NOT AVAILABLE.'
            case "$uri" in
                spotify:track:*) payload=$(jq -cn --arg uri "$uri" '{uris:[$uri]}') ;;
                spotify:playlist:*) payload=$(jq -cn --arg uri "$uri" '{context_uri:$uri}') ;;
                *) fail 'LOCAL ERROR' 'UNSUPPORTED ITEM.' ;;
            esac
            request PUT "me/player/play?device_id=$encoded_id" -H 'Content-Type: application/json' --data-binary "$payload" ;;
        *) fail 'LOCAL ERROR' 'UNKNOWN ACTION.' ;;
    esac
    if [[ $action != refresh ]]; then
        [[ $http == 204 || $http == 200 ]] || http_error
        message='REMOTE COMMAND ACCEPTED.'
        sleep 0.5
    fi
    request GET 'me/player'
    session="ONLINE / ${target_name:-REMOTE}"
    if [[ $http == 204 ]]; then
        emit "$session" '-' '-' '-' 'IDLE' 'SELECT A TRACK OR PLAYLIST TO START ON THIS DEVICE.'
    fi
    [[ $http == 200 ]] || http_error
    if ! jq -er --arg id "$target_id" '
        def clean: tostring | gsub("[[:cntrl:]]"; " ") | .[0:100];
        def ms: if type == "number" and . >= 0 and . < 1000000000000 then floor | tostring else "-" end;
        if .device.id != $id or .item == null then ["-","-","-","IDLE","-","-"] else
        [(.item.name // "-"), ((.item.artists // [] | map(.name // "-") | join(", ")) | if . == "" then "-" else . end),
        (.item.album.name // "-"), (if .is_playing then "PLAYING" else "PAUSED" end), (.progress_ms | ms), (.item.duration_ms | ms)] end | .[] | clean
    ' "$body" > "$work/fields"; then fail 'JSON ERROR' 'INVALID REMOTE PLAYBACK STATE.'; fi
    mapfile -t fields < "$work/fields"
    [[ ${#fields[@]} == 6 ]] || fail 'JSON ERROR' 'INCOMPLETE PLAYBACK DATA.'
    if [[ ${fields[3]} == IDLE && $action == refresh ]]; then message='READY. SELECT A TRACK OR PLAYLIST TO START HERE.'; fi
    emit "$session" "${fields[0]}" "${fields[1]}" "${fields[2]}" "${fields[3]}" "$message" "${fields[4]}" "${fields[5]}"
fi

# Local mode retains the Soloist audio engine.

command -v soloist >/dev/null || fail 'LOCAL ERROR' 'INSTALL SPOTIFY SOLOIST.'
ctl() { timeout 12s soloist ctl --data-dir "${COBOLIFY_SOLOIST_DATA:?Start via run.sh}" "$@"; }
local_command() {
    ctl "$@" > "$work/control.out" 2> "$work/control.err" ||
        fail 'SOLOIST ERROR' 'LOCAL COMMAND FAILED. CHECK PAIRING / F5.'
}
message='LOCAL PLAYBACK STATE UPDATED.'
case "$action" in
    refresh) ;;
    play) local_command activate; local_command play; message='PLAY COMMAND ACCEPTED.' ;;
    pause) local_command pause; message='PAUSE COMMAND ACCEPTED.' ;;
    next) local_command next; message='NEXT COMMAND ACCEPTED.' ;;
    previous) local_command prev; message='PREVIOUS COMMAND ACCEPTED.' ;;
    play-selection)
        idx=${COBOLIFY_SELECTION:-0}
        [[ $idx =~ ^[1-6]$ && -f "$list_cache" ]] || fail 'LOCAL ERROR' 'NO ITEM SELECTED.'
        uri=$(jq -er --argjson i "$((idx-1))" '.items[$i].uri' "$list_cache") || fail 'LOCAL ERROR' 'ITEM NOT AVAILABLE.'
        [[ $uri =~ ^spotify:(track|playlist):[A-Za-z0-9]+$ ]] || fail 'LOCAL ERROR' 'UNSUPPORTED ITEM.'
        local_command activate
        local_command play "$uri"
        message='SELECTED ITEM PLAY COMMAND ACCEPTED.' ;;
    *) fail 'LOCAL ERROR' 'UNKNOWN ACTION.' ;;
esac
[[ $action == refresh ]] || sleep 0.5
ctl now --json > "$body" 2> "$work/control.err" ||
    fail 'SOLOIST ERROR' 'LOCAL ENGINE UNAVAILABLE. CHECK PAIRING / F5.'
if ! jq -er '
    def ms: if type == "number" then floor | if . >= 0 and . < 1000000000000 then tostring else "-" end else "-" end;
    def clean: tostring | gsub("[[:cntrl:]]"; " ") | .[0:100];
    if .type != "playback_state" then error("invalid playback state") else
    (.item.decorations // {}) as $d |
    (.position // {}) as $p |
    ($d.playback.duration_ms // null) as $duration |
    (if ($p.position_ms | type) == "number" then
        ($p.position_ms + (if ($p.timestamp_ms | type) == "number" and .status == "playing" then
            ([0, (now * 1000 - $p.timestamp_ms)] | max) * ($p.speed // 0) else 0 end)) |
        if ($duration | type) == "number" then [., $duration] | min else . end
      else null end) as $progress |
    [($d.identity.name // "-"),
     (($d.creators // [] | map(.entity.decorations.identity.name // empty) | join(", ")) | if . == "" then "-" else . end),
     ($d.parent.entity.decorations.identity.name // "-"),
     ((.status // "idle") | ascii_upcase),
     ($progress | ms), ($duration | ms)] | .[] | clean end
' "$body" > "$work/fields"; then
    fail 'SOLOIST ERROR' 'COULD NOT PARSE LOCAL PLAYBACK STATE.'
fi
mapfile -t fields < "$work/fields"
[[ ${#fields[@]} -eq 6 ]] || fail 'JSON ERROR' 'INCOMPLETE PLAYBACK DATA.'
if [[ ${fields[3]} == IDLE && $action == refresh ]]; then message='READY. SELECT A PLAYLIST OR SEARCH (F7).'; fi
emit 'ONLINE / LOCAL AUDIO' "${fields[0]}" "${fields[1]}" "${fields[2]}" "${fields[3]}" "$message" "${fields[4]}" "${fields[5]}"
