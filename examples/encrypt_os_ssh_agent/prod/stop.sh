#
# Production version of examples/encrypt_os_ssh_agent/stop.sh (setup: FINAL_SETUP.md).
#
# Stops what start.sh (next to this file) started: the server server.ts, and removes its
# socket and its pid file (server.pid, next to this file). Returns when the server is gone.
# The ssh-agent is not touched: the keys stay loaded in it.
# Nothing runs: nothing happens, exit code 0. Prints nothing.
#
# Registered once, in ~/.zshrc / ~/.bashrc. gits runs it as the last thing of every command,
# however it ended (also after an error, Ctrl+C or kill):
#
#   export GITS_EXIT="${HOME}/.ssenc/stop.sh"
#
# By hand, from any directory:
#
#   /bin/bash ~/.ssenc/stop.sh
#
# Env vars: GITS_ENCRYPTION_SOCKET (the socket file to remove), from the terminal.
#

_SHELL="$(ps -p $$ -o comm=)"; # bash || sh || zsh
_SHELL="$(basename ${_SHELL//-/})"
case ${_SHELL} in
  zsh)
    _DIR="$( cd "$( dirname "${(%):-%x}" )" && pwd -P )"
    ;;
  sh)
    _DIR="$( cd "$( dirname "${0}" )" && pwd -P )"
    ;;
  *)
    _DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd -P )"
    ;;
esac

# A value written as "~/..." in quotes (export X="~/.ssenc/...") reaches this script with the
# "~" not expanded: the shell expands it only without the quotes. It is expanded here.
GITS_ENCRYPTION_SOCKET="${GITS_ENCRYPTION_SOCKET/#\~\//${HOME}/}"

PID_FILE="${_DIR}/server.pid"

# The pid could belong to another program by now (after a reboot): only this server is killed.
PID="$(cat "${PID_FILE}" 2> /dev/null)"
if [[ -n "${PID}" && "$(ps -p "${PID}" -o command= 2> /dev/null)" == *"${_DIR}/server.ts"* ]]; then
  kill "${PID}"
  # kill only sends the signal: the process ends a moment later. This script returns when the
  # server is really gone (it gives up after 3 seconds), so "stopped" is true for what runs next
  for _ in $(seq 1 30); do
    if ! kill -0 "${PID}" 2> /dev/null; then
      break
    fi
    sleep 0.1
  done
fi

rm -f "${PID_FILE}"

# only a socket is removed, never another kind of file a wrong value could point to
if [[ -S "${GITS_ENCRYPTION_SOCKET}" ]]; then
  rm -f "${GITS_ENCRYPTION_SOCKET}"
fi
