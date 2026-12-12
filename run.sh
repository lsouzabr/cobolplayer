#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
for dep in timeout flock cobc python3 curl jq; do
    command -v "$dep" >/dev/null || { echo "Dependencia ausente: $dep" >&2; exit 1; }
done
umask 077
config="${XDG_CONFIG_HOME:-$HOME/.config}/cobolify"
export COBOLIFY_SOLOIST_DATA="$config/soloist-data"
mkdir -p -- "$config" "$COBOLIFY_SOLOIST_DATA"
chmod 700 "$COBOLIFY_SOLOIST_DATA"
exec 9>"$config/soloist.lock"
flock -n 9 || { echo 'Outra instancia do COBOLify esta em execucao.' >&2; exit 1; }
mode=${1:---remote}
[[ $# -le 1 && ( $mode == --remote || $mode == --local || $mode == --pair ) ]] || { echo 'Uso: ./start.sh [--remote|--local|--pair]' >&2; exit 1; }
if [[ $mode != --remote ]]; then
command -v soloist >/dev/null || { echo 'Instale Soloist para modo local.' >&2; exit 1; }
keyfile="$config/soloist.key"
if [[ -z ${SOLOIST_API_KEY:-} && -s "$keyfile" ]]; then
    SOLOIST_API_KEY=$(<"$keyfile")
fi
if [[ -z ${SOLOIST_API_KEY:-} ]]; then
    printf 'Informe sua chave Soloist (entrada oculta): ' >&2
    IFS= read -rs SOLOIST_API_KEY
    printf '\n' >&2
    [[ -n $SOLOIST_API_KEY ]] || { echo 'Chave ausente.' >&2; exit 1; }
    printf '%s\n' "$SOLOIST_API_KEY" > "$keyfile"
    chmod 600 "$keyfile"
fi
if [[ ${1:-} == --pair ]]; then
    echo 'Abra o Spotify na mesma rede e selecione COBOLify no Spotify Connect.'
    soloist --device-name COBOLify --api-key "$SOLOIST_API_KEY" \
        --data-dir "$COBOLIFY_SOLOIST_DATA" --pair
    exit
fi
fi
for file in spotify.cbl spotify-control.sh spotify-auth.py terminal-bridge.c; do
    [[ -f "$file" ]] || { echo "Arquivo ausente: $file" >&2; exit 1; }
done
grep -qF 'V0.5.1' spotify.cbl || { echo 'Fonte incorreto.' >&2; exit 1; }
cobc -x -free -Wall spotify.cbl terminal-bridge.c -o cobolify-v051
SPOTIFY_ACCESS_TOKEN=$(python3 spotify-auth.py --access-token)
[[ -n "$SPOTIFY_ACCESS_TOKEN" && "$SPOTIFY_ACCESS_TOKEN" != null ]] || { echo 'Token ausente.' >&2; exit 1; }
COBOLIFY_SESSION_DIR=$(mktemp -d "${TMPDIR:-/tmp}/cobolify.XXXXXXXX")
daemon_pid=''
cleanup() {
    if [[ -n $daemon_pid ]]; then kill "$daemon_pid" 2>/dev/null || true; wait "$daemon_pid" 2>/dev/null || true; fi
    rm -rf -- "$COBOLIFY_SESSION_DIR"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
export SPOTIFY_ACCESS_TOKEN COBOLIFY_SESSION_DIR COB_SCREEN_EXCEPTIONS=Y COB_TIMEOUT_SCALE=0 COB_BELL=FALSE
export COBOLIFY_TARGET_FILE="$config/playback-device.json"
if [[ $mode == --remote ]]; then
    printf '%s\n' remote > "$COBOLIFY_SESSION_DIR/playback-mode"
    ./cobolify-v051
    exit
fi
printf '%s\n' local > "$COBOLIFY_SESSION_DIR/playback-mode"
# Port zero lets Soloist choose a free port; ctl reads the persistent data dir.
soloist --device-name COBOLify --api-key "$SOLOIST_API_KEY" \
    --data-dir "$COBOLIFY_SOLOIST_DATA" --ws 127.0.0.1:0 \
    </dev/null >"$COBOLIFY_SESSION_DIR/soloist.log" 2>&1 &
daemon_pid=$!
unset SOLOIST_API_KEY
ready=0
for ((i=0; i<20; i++)); do
    if ! kill -0 "$daemon_pid" 2>/dev/null; then
        wait "$daemon_pid" || code=$?
        echo "Soloist encerrou (codigo ${code:-0}). Confira chave e versao instalada." >&2
        exit 1
    fi
    if timeout 2s soloist ctl --data-dir "$COBOLIFY_SOLOIST_DATA" now --json 2>/dev/null |
        jq -e '.type == "playback_state"' >/dev/null 2>&1; then ready=1; break; fi
    sleep 1
done
if [[ $ready != 1 ]]; then
    echo 'Soloist nao esta pronto. Execute ./start.sh --pair para parear; confira a rede e a saida de audio.' >&2
    exit 1
fi
./cobolify-v051
