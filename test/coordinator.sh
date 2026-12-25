#!/bin/bash
# A coordinator on this runner, its program and folders apart from the action's: with no
# argument, starts it and puts its address and a fresh code in the event's `run`. GitHub writes
# the event's file anew for each step, so a `jq` on PATH reads the changed copy in its place.
set -euo pipefail
coord() {
  env HOME=/tmp/coord XDG_RUNTIME_DIR=/tmp/coord/run XDG_CONFIG_HOME=/tmp/coord/config \
    XDG_STATE_HOME=/tmp/coord/state /tmp/coord/bin/vendetta coordinator "$@"
}
if [ $# -gt 0 ]; then coord "$@"; exit; fi
mkdir -p -m 700 /tmp/coord /tmp/coord/run /tmp/coord/bin /tmp/coord/config/vendetta /tmp/coord/state
# The run's own Vendetta: the kit, or the release.
from=https://github.com/vendetta-corp/vendetta/releases/download/v0.1.0
! grep -q v0.1.1-live "$GITHUB_EVENT_PATH" || from=$KIT
curl -fsSL "$from/vendetta-core-x86_64-unknown-linux-gnu.tar.gz" | tar -xz -C /tmp/coord/bin
printf '[coordinator]\nlisten = "127.0.0.1:8760"\npublic_url = "http://127.0.0.1:8760"\n' >/tmp/coord/config/vendetta/coordinator.toml
nohup env HOME=/tmp/coord XDG_RUNTIME_DIR=/tmp/coord/run XDG_CONFIG_HOME=/tmp/coord/config \
  XDG_STATE_HOME=/tmp/coord/state /tmp/coord/bin/vendetta coordinator run >/tmp/coord/log 2>&1 </dev/null &
for _ in $(seq 60); do coord workers >/dev/null 2>&1 && break; sleep .5; done
name=$(jq -r '.inputs.run | fromjson | .enroll.worker_name' "$GITHUB_EVENT_PATH")
code=$(coord invite "$name" 2>&1 | grep -oE '[A-Z0-9]{20}' | head -1)
echo "::add-mask::$code"
export code
# github-noreach gets an address nothing answers at.
port=8760; [ "$name" != github-noreach ] || port=8761
export port
jq '.inputs.run |= (fromjson | .enroll.code = env.code | .enroll.url = "http://127.0.0.1:" + env.port | tojson)' \
  "$GITHUB_EVENT_PATH" >/tmp/event.json
mkdir -p /tmp/shim
cat >/tmp/shim/jq <<'JQ'
#!/bin/bash
for word; do
  [ "$word" != "$GITHUB_EVENT_PATH" ] || word=/tmp/event.json
  words+=("$word")
done
exec /usr/bin/jq "${words[@]}"
JQ
chmod +x /tmp/shim/jq
echo /tmp/shim >>"$GITHUB_PATH"
# A key of nobody's: Claude starts, and no login is anywhere.
echo ANTHROPIC_API_KEY=sk-ant-none-00000000000000000000 >>"$GITHUB_ENV"
