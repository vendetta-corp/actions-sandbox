#!/bin/bash
# What tmux says of the first agent's pane, each change with its second: dead, exit status, signal,
# whether it is piped; and once its program is gone, who still has its terminal open and what waits
# unread in tmux's sockets. Programs by name alone, never their arguments.
until P=$(tmux list-panes -a -f '#{@vendetta_launch}' -F '#{pane_id}' 2>/dev/null | head -1) && [ -n "$P" ]; do sleep .3; done
read -r pid tty < <(tmux display -p -t "$P" '#{pane_pid} #{pane_tty}')
echo "$(tmux -V), session made for the agent: $(tmux display -p -t "$P" '#{?#{==:#{session_id},$0},no,yes}'), remain-on-exit: $(tmux show-options -pv -t "$P" remain-on-exit)"
server=$(tmux display -p '#{pid}'); last=""
holders() { sudo find /proc/[0-9]*/fd -lname "$tty*" 2>/dev/null | cut -d/ -f3 | sort -un | while read -r p; do echo "$(cat "/proc/$p/comm" 2>/dev/null)<$(ps -o comm= -p "$(ps -o ppid= -p "$p" | tr -d ' ')" 2>/dev/null)"; done | sort | uniq -c | tr -s ' \n' ' '; }
for _ in $(seq 6000); do
  now="dead=$(tmux display -p -t "$P" '#{pane_dead} status=#{pane_dead_status} signal=#{pane_dead_signal} pipe=#{pane_pipe}' 2>&1)"
  if ! kill -0 "$pid" 2>/dev/null; then
    now="$now | gone; terminal open in: $(holders)| tmux's sockets with bytes: $(sudo ss -xpnH 2>/dev/null | grep "pid=$server," | awk '$3 || $4 {print $3"/"$4}' | tr '\n' ' ')"
  fi
  [ "$now" = "$last" ] || echo "$(date -u +%T.%1N) $now"
  last=$now; sleep .3
done
