#
# Production version of examples/encrypt_os_ssh_agent/start.sh (setup: FINAL_SETUP.md).
#
# Starts the server which encrypts and decrypts for gits, and ends only when it works:
#
#   1. the server server.ts (next to this file) on the socket ${GITS_ENCRYPTION_SOCKET}
#   2. a test through that socket: a file is encrypted, decrypted and compared
#
# Exit code 0: gits can use the socket. Anything else: an error was printed.
#
# Where it lives: this file, stop.sh and server.ts in one directory, e.g. ~/.ssenc/
#
#   mkdir -p ~/.ssenc
#   cp examples/encrypt_os_ssh_agent/prod/{start.sh,stop.sh,server.ts} ~/.ssenc/
#
# Registered once, in ~/.zshrc / ~/.bashrc. gits runs it as the first thing of every command,
# waits for it, and stops when it fails:
#
#   export GITS_START="${HOME}/.ssenc/start.sh"
#   export GITS_EXIT="${HOME}/.ssenc/stop.sh"
#
# By hand, from any directory (stop it with stop.sh):
#
#   /bin/bash ~/.ssenc/start.sh
#
# Different from the demo:
#   - no env.sh: the variables come from your terminal (~/.zshrc), this script only checks them
#   - no encrypt.sh, no esbuild, no server.js: Node.js >= 22.18 runs server.ts as it is
#   - no copy of ssenc: SSENC_BINARY is the installed binary
#   - the pid file is next to this file: server.pid
#
# Env vars (all from the terminal):
#   GITS_ENCRYPTION_SOCKET           required: the socket, e.g. ${HOME}/.ssenc/ssenc.sock
#                                    (at most about 100 characters)
#   GITS_ENCRYPTION_SSH_PUBLIC_KEY   required: fingerprint (SHA256:...) of a key which is
#                                    loaded in the ssh-agent (ssh-add -l)
#   SSENC_BINARY                     required: the ssenc binary, a path or a name found in PATH
#   SSH_AUTH_SOCK                    required: the ssh-agent of your terminal (it is there already)
#   GITS_SERVER_DEBUG                optional: "true" = the server writes its log (one line per
#                                    file, and the errors) to GITS_SOCKET_SERVER_LOG.
#                                    Anything else, or not defined: nothing is logged
#   GITS_SOCKET_SERVER_LOG           the file of that log, e.g. ${HOME}/.ssenc/server.log.
#                                    Required when GITS_SERVER_DEBUG is "true"
#   GITS_ENCRYPTION_REKEY_SSH_KEY    optional: only for "gits crypt rekey"
#
# It starts no ssh-agent and loads no key: "ssh-add ~/.ssh/gits_encryption" is done by you.
#
# WARNING: one server, one socket. Two gits commands at the same time (two terminals) share
# them: the second one restarts the server of the first, and the first one which ends stops
# it for both. Run one gits command at a time.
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

function fail {
  echo "${0} error: ${1}"
  /bin/bash "${_DIR}/stop.sh"
  exit 1
}

# A value written as "~/..." in quotes (export X="~/.ssenc/...") reaches this script with the
# "~" not expanded: the shell expands it only without the quotes. It is expanded here.
GITS_ENCRYPTION_SOCKET="${GITS_ENCRYPTION_SOCKET/#\~\//${HOME}/}"
GITS_SOCKET_SERVER_LOG="${GITS_SOCKET_SERVER_LOG/#\~\//${HOME}/}"
SSENC_BINARY="${SSENC_BINARY/#\~\//${HOME}/}"

# the server (a child of this script) reads them
export GITS_ENCRYPTION_SOCKET SSENC_BINARY

if [[ -z "${GITS_ENCRYPTION_SOCKET}" ]]; then
  fail "env var GITS_ENCRYPTION_SOCKET is not defined"
fi

if [[ "${#GITS_ENCRYPTION_SOCKET}" -gt 100 ]]; then
  fail "the path of the socket is too long (${#GITS_ENCRYPTION_SOCKET}, the limit of the system is about 100): GITS_ENCRYPTION_SOCKET=>${GITS_ENCRYPTION_SOCKET}<"
fi

if [[ -z "${GITS_ENCRYPTION_SSH_PUBLIC_KEY}" ]]; then
  fail "env var GITS_ENCRYPTION_SSH_PUBLIC_KEY is not defined: the fingerprint of the key, second word of: ssh-keygen -lf ~/.ssh/gits_encryption.pub"
fi

if [[ -z "${SSENC_BINARY}" ]]; then
  fail "env var SSENC_BINARY is not defined: the ssenc binary, e.g. ${HOME}/.ssenc/ssenc"
fi

if ! command -v "${SSENC_BINARY}" > /dev/null; then
  fail "the ssenc binary is not there or can't be executed: SSENC_BINARY=>${SSENC_BINARY}<"
fi

if [[ -z "${SSH_AUTH_SOCK}" ]]; then
  fail "env var SSH_AUTH_SOCK is not defined: there is no ssh-agent in this terminal"
fi

if ! command -v node > /dev/null; then
  fail "node is not in PATH: the server needs Node.js >= 22.18"
fi

if [[ ! -f "${_DIR}/server.ts" ]]; then
  fail "file >${_DIR}/server.ts< doesn't exist: it has to be next to this script"
fi

# whatever a previous run left: start from nothing
/bin/bash "${_DIR}/stop.sh"

mkdir -p "$(dirname "${GITS_ENCRYPTION_SOCKET}")" || fail "can't create the directory of the socket GITS_ENCRYPTION_SOCKET=>${GITS_ENCRYPTION_SOCKET}<"

# where the output of the server goes: the log file only when GITS_SERVER_DEBUG is "true"
LOG="/dev/null"
if [[ "${GITS_SERVER_DEBUG}" == "true" ]]; then
  if [[ -z "${GITS_SOCKET_SERVER_LOG}" ]]; then
    fail "GITS_SERVER_DEBUG is >true< but env var GITS_SOCKET_SERVER_LOG (the file of the log) is not defined"
  fi
  LOG="${GITS_SOCKET_SERVER_LOG}"
  mkdir -p "$(dirname "${GITS_SOCKET_SERVER_LOG}")" || fail "can't create the directory of the log GITS_SOCKET_SERVER_LOG=>${GITS_SOCKET_SERVER_LOG}<"
fi

# 1. The server, in the background. Its output is the log (or nothing).
#    --disable-warning: without a package.json next to server.ts Node.js warns that it had to
#    find out by itself that the file is an ES module. Only that one warning is silenced
NODE_OPTIONS="" nohup node --disable-warning=MODULE_TYPELESS_PACKAGE_JSON "${_DIR}/server.ts" < /dev/null >> "${LOG}" 2>&1 &
PID="${!}"
# not a job of this shell any more: when stop.sh kills it (a failed test below), bash doesn't
# print "Terminated: 15"
disown "${PID}"
echo "${PID}" > "${_DIR}/server.pid"

# it listens: the socket file appears (at most 5 seconds). It died: no reason to wait.
for _ in $(seq 1 100); do
  if [[ -S "${GITS_ENCRYPTION_SOCKET}" ]] || ! kill -0 "${PID}" 2> /dev/null; then
    break
  fi
  sleep 0.05
done

# 2. The test. It also fails when nobody listens, and when the key is not loaded in the agent.
NODE_OPTIONS="" node --disable-warning=MODULE_TYPELESS_PACKAGE_JSON "${_DIR}/server.ts" test || fail "encryption through GITS_ENCRYPTION_SOCKET=>${GITS_ENCRYPTION_SOCKET}< doesn't work (is the key loaded? ssh-add -l). The log of the server: >${LOG}< (GITS_SERVER_DEBUG=>${GITS_SERVER_DEBUG}<, \"true\" switches it on)"
