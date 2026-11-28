#
# Stops what start.sh started (demo examples/base64_md5/ENCRYPT_PROCESS.md): the server
# examples/base64_md5/server.ts, and removes its socket and pid file.
# Nothing runs: nothing happens, exit code 0. Prints nothing.
#
# gits.sh registers it in GITS_EXIT: gits runs it as the last thing of every start, however
# it ended (also after an error, Ctrl+C or kill). By hand (from any directory):
#
#   /bin/bash examples/base64_md5/stop.sh
#
# All variables: env.sh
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

source "${_DIR}/env.sh"

PID_FILE="${GITS_MAIN_ENCRYPT_DIRECTORY_WHERE_ALL_LIVES}/tmp/server.pid"

# The pid could belong to another program by now (after a reboot): only the server is killed.
PID="$(cat "${PID_FILE}" 2> /dev/null)"
if [[ -n "${PID}" && "$(ps -p "${PID}" -o command= 2> /dev/null)" == *"base64_md5/server."* ]]; then
  kill "${PID}"
  # kill only sends the signal: the process ends a moment later. This script returns when the
  # server is really gone (it gives up after 3 seconds), so "stopped" is true for what runs next
  for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30; do
    if ! kill -0 "${PID}" 2> /dev/null; then
      break
    fi
    sleep 0.1
  done
fi

rm -f "${PID_FILE}" "${GITS_ENCRYPTION_SOCKET}"
