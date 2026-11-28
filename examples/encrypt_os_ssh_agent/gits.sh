#
# gits with encryption which starts and stops by itself (demo examples/encrypt_os_ssh_agent/ENCRYPT_PROCESS.md).
# The key is taken from the ssh-agent of your terminal (SSH_AUTH_SOCK): no agent is started.
# Use it in place of the gits binary, with the same arguments, from any directory:
#
#   /bin/bash examples/encrypt_os_ssh_agent/gits.sh state
#   /bin/bash examples/encrypt_os_ssh_agent/gits.sh diff
#   /bin/bash examples/encrypt_os_ssh_agent/gits.sh push --yes
#
# It only defines env vars and starts the binary. The rest is done by gits:
#
#   GITS_SOURCE              (env.sh) the storage: examples/encrypt_os_ssh_agent/gits_source, created by
#                            reset_setup.sh. GITS_SOURCE of your terminal is ignored
#   GITS_PULL_TO_SYNC        (env.sh) the directory where gits keeps its clone of the storage
#                            between the commands: examples/encrypt_os_ssh_agent/GITS_PULL_TO_SYNC.
#                            GITS_PULL_TO_SYNC of your terminal is ignored
#   GITS_ENCRYPTION_SOCKET   (env.sh) the socket gits sends its encode / decode requests to
#   GITS_START=start.sh      once, the first thing of a command: starts the server and tests it
#                            (the test fails when the key is not loaded in your ssh-agent).
#                            gits waits for it, and a failure stops gits
#   GITS_EXIT=stop.sh        the last thing of every start of gits, however it ends
#
# GITS_ENCRYPTION_SOCKET= /bin/bash examples/encrypt_os_ssh_agent/gits.sh push --yes
#   the socket defined as an empty text: gits without the socket and without the two scripts,
#   ':e:' is ignored
#
# GITS_BINARY="$(pwd)/bin/arm64/gits_combined" /bin/bash examples/encrypt_os_ssh_agent/gits.sh push --yes
#   another binary than the default one: gits_combined (/bin/bash compile_combined.sh), which
#   encrypts by itself. It is started without GITS_ENCRYPTION_SOCKET, GITS_START and GITS_EXIT:
#   no server at all. The key is still GITS_ENCRYPTION_SSH_PUBLIC_KEY of env.sh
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

if [[ ! -f "${GITS_BINARY}" ]]; then
  echo "${0} error: gits binary not found GITS_BINARY=>${GITS_BINARY}<, compile it: /bin/bash compile.sh"
  exit 1
fi

if [[ -z "${GITS_ENCRYPTION_SOCKET}" ]]; then
  # "GITS_ENCRYPTION_SOCKET= gits.sh ...": gits as if there was no encryption at all,
  # it ignores ':e:', nothing is started. (the old name of the variable would be read in its place)
  unset GITS_ENCRYPTION_SOCKET GITSTORAGETENCRYPTIONSOCKET
  # for gits_combined "no encryption" is: no key
  unset GITS_ENCRYPTION_SSH_PUBLIC_KEY
elif [[ "${GITS_BINARY_IS_DEFAULT}" == "1" ]]; then
  export GITS_START="${_DIR}/start.sh"
  export GITS_EXIT="${_DIR}/stop.sh"
else
  # GITS_BINARY is not the default binary: gits_combined (see env.sh). It encrypts by itself
  # with GITS_ENCRYPTION_SSH_PUBLIC_KEY: no socket, no server to start and to stop
  unset GITS_ENCRYPTION_SOCKET GITSTORAGETENCRYPTIONSOCKET GITS_START GITS_EXIT
fi

"${GITS_BINARY}" "${@}"
