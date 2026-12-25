#!/bin/bash
# Starts an agent once the action's worker has joined, and ends it as the run's name says:
# github-done, github-stopped, github-killed, github-quick (within a second), github-failed (Claude's
# own exit code: its run's config gives it an option it does not know), github-two (a second agent
# outlives it), github-cancel (left running). Any other name gets none.
export PATH="$HOME/.local/bin:$PATH"
how=$(jq -r .inputs.name "$GITHUB_EVENT_PATH"); how=${how#github-}
until_true() { for _ in $(seq "${2:-120}"); do eval "$1" && return 0; sleep .5; done; echo "never: $1"; return 1; }
own() { vendetta agent list 2>/dev/null | jq -r ".agents[0]$1 // empty"; }
until_true 'test/coordinator.sh workers 2>/dev/null | grep -q " linked"'
test/coordinator.sh workers
case $how in done|stopped|killed|quick|failed|two|cancel) ;; *) exit ;; esac
# Taken only by a run whose config has Claude on its own login: no login at all, but no dialog.
jq '.customApiKeyResponses = {approved: ["00000000000000000000"], rejected: []}' ~/.claude.json >/tmp/c.json && cp /tmp/c.json ~/.claude.json
echo "the agents' GH_TOKEN: $(tmux show-environment -g GH_TOKEN)"
# As the terminal plugin of a newer Vendetta keeps its own.
tmux set-hook -g 'after-new-window[112]' 'display-message plugins-own'
hooks() { echo "tmux hooks $1: $(tmux show-hooks -g after-new-window | tr '\n' ';')"; }
hooks 'before an agent'
until_true 'vendetta agent create --provider claude --project actions-sandbox --cwd "$PWD" --name probe >/tmp/created 2>&1' || cat /tmp/created
if [ "$how" = quick ] || [ "$how" = failed ]; then
  launched() { tmux list-panes -a -f '#{@vendetta_launch}' -F "$1"; }
  until_true '[ -n "$(launched "#{pane_id}")" ]'
  [ "$how" = failed ] || kill -TERM "$(launched '#{pane_pid}')"
  until_true '[ "$(launched "#{pane_dead}")" = 1 ]'
  echo "ended ($how): $(launched '#{pane_dead}/#{pane_dead_status}/#{pane_dead_signal}')"
  sleep 3; hooks 'after it'
  exit
fi
until_true '[ -n "$(own .process_key)" ]'
# As a tool of the agent's would: its own variables, and a line for the next step's.
mapfile -d '' -t its <"/proc/$(own .pid)/environ"
echo "the agent's variables of the job:" $(printf '%s\n' "${its[@]%%=*}" | grep -E '^(GITHUB|ACTIONS)_' | sort)
env -i "${its[@]}" bash -c 'if [ -n "${GITHUB_ENV-}" ]; then echo AGENT_WROTE=this >>"$GITHUB_ENV"; echo "wrote to GITHUB_ENV"; else echo "no GITHUB_ENV to write to"; fi
  [ -n "${ACTIONS_ID_TOKEN_REQUEST_TOKEN-}" ] && echo "can mint a token" || echo "cannot mint a token"'
echo "the worker's:" $(tr '\0' '\n' <"/proc/$(pgrep -of 'vendetta notify')/environ" | cut -d= -f1 | grep -E '^(GITHUB|ACTIONS)_' | sort)
until_true '[ "$(own .state)" = idle ]' 30 || {
  vendetta agent list | jq -c '.agents[] | {provider, state, source, detail, starting}'
  vendetta plugin list; tail -15 ~/.local/state/vendetta/worker.log
  jq -c . ~/.claude/settings.json; ls -a ~/.claude; jq -c 'del(.projects)' ~/.claude.json | cut -c1-600
  journalctl --user -u vendetta-notify --no-pager -o cat | tail -20
}
vendetta agent list | jq -c '.agents[] | {state, managed, permission_mode, cwd, project}'
pane=$(own .pane)
until_true '[ -n "$(tmux show-options -p -t "$pane" remain-on-exit)" ]'
tmux capture-pane -p -t "$pane" | grep -v '^ *$' | tail -8
hooks 'with an agent'
if [ "$how" = two ]; then
  until_true 'vendetta agent create --provider claude --project actions-sandbox --cwd "$PWD" --name second >/tmp/second 2>&1' || cat /tmp/second
  first=$(own .process_key)
  other() { vendetta agent list | jq -r --arg first "$first" ".agents[] | select(.process_key != \$first) | $1"; }
  until_true '[ "$(other .state)" = idle ]' 60
fi
case $how in
  cancel) echo "left running at $(date -u +%T)"; exit ;;
  done|two) tmux send-keys -t "$pane" -l /exit; sleep 1; tmux send-keys -t "$pane" Enter ;;
  stopped) vendetta agent close "$(own .process_key)" | jq -c . ;;
  killed) kill -KILL "$(own .pid)" ;;
esac
until_true '[ "$(tmux display -p -t "$pane" "#{pane_dead}")" = 1 ]'
echo "ended ($how): $(tmux display -p -t "$pane" '#{pane_dead_status}/#{pane_dead_signal}')"
if [ "$how" = two ]; then
  sleep 25
  echo "25 s after the first ended: $(vendetta agent list | jq -c '[.agents[].state]'), worker $(test/coordinator.sh workers | grep -o ' linked')"
  kill -KILL "$(other .pid)"; echo "the second was killed at $(date -u +%T)"
fi
