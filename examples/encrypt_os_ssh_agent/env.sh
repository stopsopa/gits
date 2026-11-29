#
# Every env var of the demo examples/encrypt_os_ssh_agent/ENCRYPT_PROCESS.md, in one place.
#
# Not called by itself: gits.sh, keys.sh, start.sh, stop.sh and reset_setup.sh source it, after they found
# their own directory (${_DIR}, the directory examples/encrypt_os_ssh_agent/):
#
#   source "${_DIR}/env.sh"
#
# A variable which is already defined in the terminal wins: GITS_ENCRYPTION_SSH_PUBLIC_KEY=... /bin/bash gits.sh diff
#
# There is no variable for an ssh-agent here: this demo starts none. The agent is the one of
# your terminal, SSH_AUTH_SOCK, and the keys have to be loaded into it by you (ssh-add).
#

# Where everything generated goes: gits_source/, GITS_PULL_TO_SYNC/, repoa/, repob/, keys/, tmp/, server.log.
# Here, next to the scripts. The test tests/test018 points it to its own directory.
export GITS_MAIN_ENCRYPT_DIRECTORY_WHERE_ALL_LIVES="${GITS_MAIN_ENCRYPT_DIRECTORY_WHERE_ALL_LIVES:-${_DIR}}"

# The storage of the demo: a local git repository created by reset_setup.sh. gits reads it from
# GITS_SOURCE. Deliberately NOT "the one of the terminal wins" (no ${GITS_SOURCE:-...} here):
# GITS_SOURCE of your terminal is your real storage, the demo must never push there, and
# reset_setup.sh removes this directory. To have it somewhere else: GITS_MAIN_ENCRYPT_DIRECTORY_WHERE_ALL_LIVES.
export GITS_SOURCE="${GITS_MAIN_ENCRYPT_DIRECTORY_WHERE_ALL_LIVES}/gits_source"

# Where gits keeps its clone of the storage between the commands. Without this variable every
# command clones the whole storage again, into a directory with a random name inside the
# project, and removes it at the end. With it:
#   the first command      git clone of GITS_SOURCE into this directory
#   every next command     git fetch --prune origin
#                          git reset --hard <what origin has>      local commits, staged and changed files: gone
#                          git clean -f -d -x                      untracked files and directories, also ignored ones: gone
#   the end of a command   the same reset + clean again: nothing decrypted stays in it
# A directory which is not empty and not a clone of GITS_SOURCE is refused and not touched.
# Deliberately NOT "the one of the terminal wins": GITS_PULL_TO_SYNC of your terminal is the
# clone of your real storage. reset_setup.sh removes this directory (the storage is new then).
export GITS_PULL_TO_SYNC="${GITS_MAIN_ENCRYPT_DIRECTORY_WHERE_ALL_LIVES}/GITS_PULL_TO_SYNC"

# The second variable gits reads: the unix socket it sends encode / decode requests to.
# start.sh starts the server on it, stop.sh removes it. At most about 100 characters.
# Defined as an empty text: no socket. gits is started without it, and no server (decided at the end of this file):
#   GITS_ENCRYPTION_SOCKET= /bin/bash gits.sh push --yes
export GITS_ENCRYPTION_SOCKET="${GITS_ENCRYPTION_SOCKET-${GITS_MAIN_ENCRYPT_DIRECTORY_WHERE_ALL_LIVES}/tmp/ssenc.sock}"

# The one variable which says which ssh key is used: everything is encrypted with it, and it
# opens what is stored. The key itself has to be loaded in the agent of your terminal
# (SSH_AUTH_SOCK), this variable only says WHICH of the keys loaded there: its fingerprint,
#
#   SHA256:Gr0pY4nDEN8SSFajggNO3IBDdQlIx1v+kSU7buMeTWk
#
# the second word of what "ssh-keygen -lf <file>.pub" and "ssh-add -l" print. Not a path:
# once the key is loaded (ssh-add) no file of it is needed, not even the public one.
# The value goes to ssenc exactly as it is (--ssh-key).
# Read only by server.ts, not by gits.
#
# The default: the fingerprint of the key "key" which keys.sh created in keys/, read from its
# public key file (the demo can't know the fingerprint of a key it generates in advance; with
# your own key write the fingerprint itself here). No such file yet: empty, and the server says so.
# The other key of the demo, for one command:
#   GITS_ENCRYPTION_SSH_PUBLIC_KEY="$(ssh-keygen -lf keys/key2.pub | cut -d " " -f 2)" /bin/bash gits.sh crypt encrypt all --yes
export GITS_ENCRYPTION_SSH_PUBLIC_KEY="${GITS_ENCRYPTION_SSH_PUBLIC_KEY:-$(ssh-keygen -lf "${GITS_MAIN_ENCRYPT_DIRECTORY_WHERE_ALL_LIVES}/keys/key.pub" 2> /dev/null | cut -d " " -f 2)}"

# Empty by default, and it should stay empty. It exists only for one example of
# ENCRYPT_PROCESS.md, step 7 "gits crypt rekey": the only operation which needs two keys at the
# same time. GITS_ENCRYPTION_SSH_PUBLIC_KEY opens what is stored, this one is the key the stored files
# get in its place. Empty: the server refuses rekey requests. A fingerprint too, and this key
# has to be loaded in the agent too. Given only in the command itself:
#   GITS_ENCRYPTION_REKEY_SSH_KEY="$(ssh-keygen -lf keys/key2.pub | cut -d " " -f 2)" /bin/bash gits.sh crypt rekey --storage --yes
export GITS_ENCRYPTION_REKEY_SSH_KEY="${GITS_ENCRYPTION_REKEY_SSH_KEY:-}"

# Log of the server: one line per file, "encrypted <file> -> <file>" or "decrypted <file> -> <file>".
# Defined as an empty text (GITS_SOCKET_SERVER_LOG=""): nothing is logged.
GITS_SOCKET_SERVER_LOG="${GITS_SOCKET_SERVER_LOG-${GITS_MAIN_ENCRYPT_DIRECTORY_WHERE_ALL_LIVES}/server.log}"

# The program which really encrypts: server.js starts it for every request.
#
# It is the Rust binary "ssenc" of https://github.com/stopsopa/encrypt, in a checkout of it:
#
#   rust/target/release/ssenc        built by: /bin/bash rust/compile.sh   (cargo build --release)
#
# (not rust/bin/ssenc: that one is a shell script which starts the file above.)
# One file, no other file of that repository is needed next to it.
#
# For the demo encrypt.sh copies it to examples/encrypt_os_ssh_agent/bin/ssenc, from
# __linked/STOPSOPA__encrypt/STOPSOPA__encrypt or from submodules/encrypt (GITS_LINKED_ENCRYPT_DIR).
# For real: install that file wherever you want and point this variable to it,
# a path (SSENC_BINARY=/usr/local/bin/ssenc) or a name found in PATH (SSENC_BINARY=ssenc).
# encrypt.sh copies nothing then.
export SSENC_BINARY="${SSENC_BINARY:-${_DIR}/bin/ssenc}"

# Only for encrypt.sh: the checkout of the encrypt repository the binary above is copied from.
# Not defined: __linked/STOPSOPA__encrypt/STOPSOPA__encrypt, then submodules/encrypt.
GITS_LINKED_ENCRYPT_DIR="${GITS_LINKED_ENCRYPT_DIR:-}"

# The gits binary which gits.sh starts. Default: the one compiled here (/bin/bash compile.sh).
GITS_BINARY_DEFAULT="$(ls "${_DIR}"/../../bin/*/gits 2> /dev/null | head -n 1)"
GITS_BINARY="${GITS_BINARY:-${GITS_BINARY_DEFAULT}}"

# Another binary than the default one: it is taken for "gits_combined" (/bin/bash
# compile_combined.sh: bin/<arch>/gits_combined), the gits which has the encryption compiled
# in. It needs nothing of the server: it is started without GITS_START, GITS_EXIT and
# GITS_ENCRYPTION_SOCKET (decided below), and reset_setup.sh doesn't build the server. Only
# GITS_ENCRYPTION_SSH_PUBLIC_KEY (and GITS_ENCRYPTION_REKEY_SSH_KEY) of this file are used:
#   GITS_BINARY="$(pwd)/bin/arm64/gits_combined" /bin/bash examples/encrypt_os_ssh_agent/gits.sh diff
# 1: the default binary, with the server. 0: another binary, without it
GITS_BINARY_IS_DEFAULT="$([[ "${GITS_BINARY}" -ef "${GITS_BINARY_DEFAULT}" ]] && echo 1 || echo 0)"

# The conclusion of everything above: how gits is started. Three cases, decided here and
# nowhere else (gits.sh only sources this file and starts GITS_BINARY):
#
#   1. GITS_ENCRYPTION_SOCKET defined as an empty text: no encryption at all. gits ignores
#      ':e:', nothing is started. For gits_combined "no encryption" is: no key
#   2. the default binary: it encrypts through the server. gits starts the server before each
#      command (GITS_START) and stops it at the end (GITS_EXIT)
#   3. another binary (gits_combined): it encrypts by itself with
#      GITS_ENCRYPTION_SSH_PUBLIC_KEY. No socket, no server to start and to stop
#
# (GITSTORAGETENCRYPTIONSOCKET: the old name of the variable, gits would read it in its place)
if [[ -z "${GITS_ENCRYPTION_SOCKET}" ]]; then
  # GITS_START, GITS_EXIT: a script of the demo which sourced this file (case 2) and now calls
  # "GITS_ENCRYPTION_SOCKET= gits.sh ..." (reset_setup.sh) would hand them down to gits
  unset GITS_ENCRYPTION_SOCKET GITSTORAGETENCRYPTIONSOCKET GITS_ENCRYPTION_SSH_PUBLIC_KEY GITS_START GITS_EXIT
elif [[ "${GITS_BINARY_IS_DEFAULT}" == "1" ]]; then
  export GITS_START="${_DIR}/start.sh"
  export GITS_EXIT="${_DIR}/stop.sh"
else
  unset GITS_ENCRYPTION_SOCKET GITSTORAGETENCRYPTIONSOCKET GITS_START GITS_EXIT
fi
