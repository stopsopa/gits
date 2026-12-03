#
# The whole guide of the demo examples/encrypt_os_ssh_agent, executed by its own script
# examples/encrypt_os_ssh_agent/auto.sh (every command of ENCRYPT_PROCESS.md with checks after
# it), with both binaries:
#
#   1. the default binary bin/<arch>/gits (compile.sh): it encrypts through the server of the
#      demo (start.sh, the socket, stop.sh)
#   2. bin/<arch>/gits_combined (compile_combined.sh): the encryption is compiled in, the demo
#      starts it without GITS_START, GITS_EXIT and GITS_ENCRYPTION_SOCKET, there is no server
#
# Both runs have to reach "all N steps passed": the two binaries do the same with the storage.
# When a run stops, the last lines of its log are printed (the whole log: tests/test020/tmp/).
#
# auto.sh works on "the agent of the terminal" (SSH_AUTH_SOCK): here that is a private agent
# the test starts itself (agent_start of tests/_lib.sh), the agent of the developer is never
# asked and never changed.
#
# WARNING: unlike tests/test018, auto.sh works in examples/encrypt_os_ssh_agent itself (that is
# what it is for), so this test generates everything of the demo there again (repoa, repob,
# gits_source, ...: all ignored by git) and leaves it in the state of the end of the guide.
#
# Needs: both binaries (/bin/bash compile.sh, /bin/bash compile_combined.sh), and for the first
# run what tests/test018 needs: Node.js >= 22.18, ssh-keygen / ssh-agent / ssh-add, esbuild,
# the ssenc binary of the encrypt repository, nc.
#
# /bin/bash tests/test020/test.sh
#
# Checks are done with function "test" of bash/test.sh, see tests/_lib.sh
#

# _DIR: the directory of this file, whatever shell runs it and wherever it was called from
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

# Remove what the previous run of this test left in tests/testNNN/tmp. It is not removed at the end
# of the test, to look at it afterwards (ignored by git: .gitignore next to this file).
# chmod first: a test may leave a directory which is not writable.
if [[ -d "${_DIR}/tmp" ]]; then
  chmod -R u+w "${_DIR}/tmp"
  rm -rf "${_DIR}/tmp"
fi

# Shared setup: creates ${WORK} (= tmp/ next to this file) with an empty HOME and own git config,
# goes to ${WORK}, and defines function "test" (bash/test.sh) and the helpers used below
# The testing library: function "test" and the result at the end of the script
source "${_DIR}/../../bash/test.sh" "${0}"

# What the tests of gits share (not the library): the isolated place ${WORK} and the helpers
source "${_DIR}/../_lib.sh"

AUTO="${_ROOT}/examples/encrypt_os_ssh_agent/auto.sh"

# the binary with the encryption compiled in, next to the default one
COMBINED="$(dirname "${BIN}")/gits_combined"

if [[ ! -f "${COMBINED}" ]]; then
  fail "binary >${COMBINED}< doesn't exist, compile it: /bin/bash compile_combined.sh"
fi

# "the agent of the terminal": a private one of this test, see the comment at the top.
# agent_start stops the test when that agent doesn't answer, so nothing below can reach another one
agent_start
export SSH_AUTH_SOCK="${AGENT_SOCK}"

# the demo must decide everything by itself
unset GITS_BINARY GITS_MAIN_ENCRYPT_DIRECTORY_WHERE_ALL_LIVES GITS_ENCRYPTION_SOCKET GITS_ENCRYPTION_SSH_PUBLIC_KEY GITS_ENCRYPTION_REKEY_SSH_KEY

# Runs auto.sh with its output in ${WORK}/${1}.log. Prints its exit code, which of the two kinds
# of binary auto.sh took it for (COMBINED=0|1) and its last line (without the path of the
# binary), and, when it failed, the end of the log: that is where auto.sh says which step and
# what was wrong. A run longer than ${LIMIT} seconds is stopped
function auto {
  /bin/bash "${AUTO}" > "${WORK}/${1}.log" 2>&1 < /dev/null &
  local PID="${!}"
  # the guard: a step which waits for something which never comes (it happened on Linux, where
  # nc doesn't end when its input ends) must end here with the log, not with the time limit of
  # the whole pipeline, which shows nothing. The step which waits is the last one in the log
  (
    sleep "${LIMIT}"
    echo "${0} error: auto.sh still runs after ${LIMIT} seconds, it is stopped" >> "${WORK}/${1}.log"
    pkill -P "${PID}"
    kill "${PID}"
  ) > /dev/null 2>&1 &
  local GUARD="${!}"
  wait "${PID}" 2> /dev/null
  local CODE="${?}"
  pkill -P "${GUARD}" 2> /dev/null
  kill "${GUARD}" 2> /dev/null
  wait "${GUARD}" 2> /dev/null
  if [[ "${CODE}" != "0" ]]; then
    tail -n 25 "${WORK}/${1}.log"
    # a run which stopped in the middle may leave the server of the demo running: it would hold
    # the output of this test open, and the test would wait for it forever
    /bin/bash "${_ROOT}/examples/encrypt_os_ssh_agent/stop.sh" > /dev/null 2>&1
  fi
  echo "exit code ${CODE}"
  grep -o "COMBINED=[01]" "${WORK}/${1}.log" | head -n 1
  tail -n 1 "${WORK}/${1}.log" | sed 's/ (GITS_BINARY=.*//'
}

# seconds one run of auto.sh may take (about 15 on a laptop), see function auto
LIMIT="90"

STEPS="$(grep -c '^echo "=========================== step ' "${AUTO}")"

# ---------- 1. the default binary, with the server ----------

COMMAND='auto default; grep -c "^skipped: " "${WORK}/default.log"'
EXPECTED_STDOUT="exit code 0
COMBINED=0
all ${STEPS} steps passed
0"
EXPECTED_STDERR=""
EXPECTED_CODE="1"
test "auto.sh with the default binary: the whole guide, no step skipped"

# ---------- 2. gits_combined, without the server ----------

COMMAND='GITS_BINARY="${COMBINED}" auto combined; grep -c "listening on" "${_ROOT}/examples/encrypt_os_ssh_agent/server.log" 2> /dev/null'
EXPECTED_STDOUT="exit code 0
COMBINED=1
all ${STEPS} steps passed"
EXPECTED_STDERR=""
EXPECTED_CODE="2"
test "auto.sh with gits_combined: the same guide, and no server was ever started"

# ---------- 3. nothing left ----------

COMMAND='ps -A -o command= | grep -c "[e]ncrypt_os_ssh_agent/server.js"; ssh-add -l'
EXPECTED_STDOUT="0
The agent has no identities."
EXPECTED_STDERR=""
EXPECTED_CODE="1"
test "no server is running, the keys of the demo are out of the agent"
