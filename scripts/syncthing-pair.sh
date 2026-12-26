#!/usr/bin/env bash
# Mirror this machine's Syncthing folders onto a peer: same id, label, path.
set -euo pipefail

REMOTE=${REMOTE:-facu@192.168.1.235}
CFG="$HOME/.local/state/syncthing/config.xml"
L=http://127.0.0.1:8384
R=http://127.0.0.1:8385          # the peer's GUI, tunnelled

LK=$(grep -oP '(?<=<apikey>)[^<]+' "$CFG")

CTL=$(mktemp -u "${TMPDIR:-/tmp}/st-pair-XXXXXX")
ssh -M -S "$CTL" -fN -L 8385:127.0.0.1:8384 "$REMOTE"
trap 'ssh -S "$CTL" -O exit "$REMOTE" 2>/dev/null || true' EXIT
sh() { ssh -S "$CTL" "$REMOTE" "$@"; }

RK=$(sh 'grep -oP "(?<=<apikey>)[^<]+" ~/.local/state/syncthing/config.xml')
RN=$(sh 'uname -n')
LN=$(uname -n)

api() { # base key path [method] ; body on stdin
  curl -fsS -H "X-API-Key: $2" -H 'Content-Type: application/json' \
       ${4:+-X "$4"} ${4:+--data-binary @-} "$1$3"
}
myid() { api "$1" "$2" /rest/system/status |
         python3 -c 'import json,sys;print(json.load(sys.stdin)["myID"])'; }

LID=$(myid $L "$LK"); RID=$(myid $R "$RK")
echo "local  $LN  $LID"
echo "remote $RN  $RID"

# 1. introduce the two devices to each other (both sides, so neither waits
#    on a manual "accept" prompt)
echo "{\"deviceID\":\"$RID\",\"name\":\"$RN\"}" | api $L "$LK" /rest/config/devices POST
echo "{\"deviceID\":\"$LID\",\"name\":\"$LN\"}" | api $R "$RK" /rest/config/devices POST

# 2. add the peer to every local folder, then create that same folder there
api $L "$LK" /rest/config/folders |
python3 -c '
import json,sys
rid=sys.argv[1]
for f in json.load(sys.stdin):
    if rid not in [d["deviceID"] for d in f["devices"]]:
        f["devices"].append({"deviceID":rid,"introducedBy":"","encryptionPassword":""})
    print(json.dumps(f))' "$RID" |
while IFS= read -r f; do
  id=$(python3 -c 'import json,sys;print(json.loads(sys.argv[1])["id"])' "$f")
  printf '%s' "$f" | api $L "$LK" "/rest/config/folders/$id" PUT
  printf '%s' "$f" | api $R "$RK" /rest/config/folders POST
  echo "  mirrored $id"
done