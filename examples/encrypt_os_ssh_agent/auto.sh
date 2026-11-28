#
# PURPOSE
#
# The whole guide examples/encrypt_os_ssh_agent/ENCRYPT_PROCESS.md as one script which can be
# started by hand at any time, to see whether the whole workflow of the demo still works and,
# when it doesn't, in which place exactly it broke.
#
# Every command of the guide is executed in the order of the guide, and after it the script
# checks what the command was supposed to change (a file, the storage, the last commit of
# gits_source, the keys of the ssh-agent, the server). The first check which fails prints
#
#   .../auto.sh error: step N: what was expected and what was found
#
# and ends the script with exit code 1 (the output of the command is right above the error).
# At the end "all N steps passed" and exit code 0: the demo works from the first to the last line.
#
#   /bin/bash examples/encrypt_os_ssh_agent/auto.sh        (from any directory)
#
# Which gits binary is tested: env var GITS_BINARY. Not defined: the one compiled here
# (/bin/bash compile.sh: bin/<arch>/gits), which encrypts through the server of this demo
# (start.sh, the socket, stop.sh). Any other binary is taken for "gits_combined"
# (/bin/bash compile_combined.sh), the gits with the encryption compiled in:
#
#   GITS_BINARY=bin/arm64/gits_combined /bin/bash examples/encrypt_os_ssh_agent/auto.sh
#
# Then gits.sh starts it without GITS_START, GITS_EXIT and GITS_ENCRYPTION_SOCKET (see env.sh)
# and the steps which are about the server itself are skipped ("skipped: gits_combined has no
# server"). Every other step is the same command with the same checks: both binaries have to
# do the same with the storage. Both runs have to reach "all N steps passed".
#
# WARNING: it works on the ssh-agent of the terminal it is started in (SSH_AUTH_SOCK), like the
# guide: it loads keys/key and keys/key2 with ssh-add, and removes them (reset_setup.sh removes
# every key with "gits" in its label). Your other keys are not touched. It also generates
# everything of the demo again (repoa, repob, gits_source, keys, ...: reset_setup.sh).
# After a failed check the state is left as it is, to look at it. To clean:
#
#   /bin/bash examples/encrypt_os_ssh_agent/reset_setup.sh
#
# Not from the guide: the Ctrl+C step (it needs a person) and the "rm -rf" of everything at
# the end.
#
# RULES FOR EDITING THIS FILE
#
#  1. Flat and simple. No functions, no loops, no helper script, nothing sourced: the file is
#     read from top to bottom and every line does what it says. Repeating the same "if" many
#     times is fine and wanted. Don't replace it with something clever.
#  2. One file. The scripts of the demo (reset_setup.sh, start.sh ...) are what is tested:
#     they are only called.
#  3. It is a reflection of ENCRYPT_PROCESS.md: the same commands in the same order, under the
#     same section titles (the "# ===== N. title" comments). A command which is added to,
#     changed in or removed from the guide is added, changed or removed here.
#  4. One step is always this, in this order:
#
#       echo "=========================== step N"
#       echo "what will happen and what is expected, one sentence for a person"
#
#       OUT="$(the command 2>&1)"          when its output is checked (then: echo "${OUT}")
#       STATUS="${?}"                      immediately after the command, nothing between
#
#       if [[ ... ]]; then                 one "if" for one thing which is checked
#         echo "${0} error: step N: what was expected and what was found, values in >...<"
#         exit 1
#       fi
#
#     A command whose output is not checked is called directly, without OUT="$(...)".
#  5. The number N is written by hand, in the two "echo" lines and in every error of the step.
#     After adding or removing a step in the middle, number the steps after it again.
#  6. The directory: the script does "cd" to its own directory once, at the top, and every
#     command is written relative to it. A command of a project is
#     "(cd repoa && /bin/bash ../gits.sh ...)", inside OUT="$(...)" without the brackets
#     ("$(...)" is a subshell already). Never a "cd" which stays. A variable for one command
#     is written in front of it: GITS_ENCRYPTION_SOCKET= /bin/bash ...
#  7. What to check: what the command was SUPPOSED TO CHANGE and, when it was supposed to
#     change nothing, that nothing changed. Look at the result itself (the file in the storage,
#     the number of commits and the last commit of gits_source, the keys in the ssh-agent, the
#     socket and the pid file in tmp), not only at what the command printed. A command which
#     only shows something (cat, ls, ssh-keygen -lf) gets a check of its output. Not every
#     command needs many checks, but every step has at least one.
#  8. A command which is expected to fail is a normal step: check its exit code and its
#     message, and that nothing was changed.
#  9. Every check ends the script when it fails ("exit 1"): no check is skipped.
# 10. Nothing is hardcoded which is generated: fingerprints come from the key files (KEY,
#     KEY2), paths from _DIR. A and B are the directories of the two projects in the storage.
# 11. No questions and no waiting: the script never needs a person. A command which would wait
#     for Enter gets "< /dev/null".
# 12. It has to end clean after success: no server running, the keys of the demo out of the
#     ssh-agent.
#
# 13. Two binaries, one list of steps (COMBINED: 0 the default binary with the server, 1
#     gits_combined). A step which makes sense only with the server is wrapped as a whole in
#     "if [[ "${COMBINED}" == "1" ]]; then echo skipped; else ... fi". A single check which
#     makes sense only with the server gets "${COMBINED}" == "0" in its condition. Nothing
#     else may depend on COMBINED: a difference in what the two binaries do with the storage
#     is a bug, not something to write around.
#
# How an encrypted file is recognized in the checks: its first line is "#ssenc1 lines ..."
# (text) or "#ssenc1 blob ..." (binary), and the key line "#slot ssh ssh-ed25519 <fingerprint> ..."
# says which key opens it.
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

# The gits binary which is tested (gits.sh starts it: env.sh reads the same variable).
# Default: the one compiled here by compile.sh
GITS_BINARY_DEFAULT="$(ls "${_DIR}"/../../bin/*/gits 2> /dev/null | head -n 1)"
GITS_BINARY="${GITS_BINARY:-${GITS_BINARY_DEFAULT}}"

# a relative path is relative to the directory this script was started from
if [[ "${GITS_BINARY}" != /* ]]; then
  GITS_BINARY="$(pwd)/${GITS_BINARY}"
fi

export GITS_BINARY

if [[ ! -f "${GITS_BINARY}" ]]; then
  echo "${0} error: gits binary not found GITS_BINARY=>${GITS_BINARY}<, compile it: /bin/bash compile.sh (or compile_combined.sh)"
  exit 1
fi

# 0: the default binary, it encrypts through the server of this demo
# 1: another binary: gits_combined, it encrypts by itself, there is no server
COMBINED="1"
if [[ "${GITS_BINARY}" -ef "${GITS_BINARY_DEFAULT}" ]]; then
  COMBINED="0"
fi

echo "GITS_BINARY=${GITS_BINARY} COMBINED=${COMBINED}"

# every command below is started from this directory
cd "${_DIR}"

# the files of the two projects as they are in the storage
A="gits_source/git@github.com:demo__repoa.git"
B="gits_source/git@github.com:demo__repob.git"

# ================================================================
# 1. State 0: reset_setup.sh
# ================================================================

echo "=========================== step 1"
echo "reset_setup.sh: everything of the demo is generated again, nothing is stored yet"

OUT="$(/bin/bash reset_setup.sh 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 1: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"state 0 is ready"* ]]; then
  echo "${0} error: step 1: the output doesn't have >state 0 is ready<"
  exit 1
fi

if [[ ! -e "repoa/.git/gits.sh" ]]; then
  echo "${0} error: step 1: file or directory >repoa/.git/gits.sh< doesn't exist"
  exit 1
fi

if [[ ! -e "repob/.git/gits.sh" ]]; then
  echo "${0} error: step 1: file or directory >repob/.git/gits.sh< doesn't exist"
  exit 1
fi

if [[ ! -e "keys/key.pub" ]]; then
  echo "${0} error: step 1: file or directory >keys/key.pub< doesn't exist"
  exit 1
fi

if [[ ! -e "keys/key2.pub" ]]; then
  echo "${0} error: step 1: file or directory >keys/key2.pub< doesn't exist"
  exit 1
fi

if [[ "$(git -C gits_source rev-list --count HEAD 2> /dev/null || echo 0)" != "0" ]]; then
  echo "${0} error: step 1: the storage >gits_source< was supposed to have >0< commits, it has: >$(git -C gits_source log --oneline 2>&1)<"
  exit 1
fi

# the fingerprints of the two keys: this is how a key is named everywhere below
KEY="$(ssh-keygen -lf keys/key.pub | cut -d " " -f 2)"
KEY2="$(ssh-keygen -lf keys/key2.pub | cut -d " " -f 2)"

echo "=========================== step 2"
echo "the fingerprints of the two keys of the demo: two different SHA256:... values"

echo "KEY=${KEY} KEY2=${KEY2}"
STATUS="${?}"

if [[ "${KEY}" != "SHA256:"* || "${KEY2}" != "SHA256:"* || "${KEY}" == "${KEY2}" ]]; then
  echo "${0} error: step 2: the fingerprints are not two different SHA256:... values: KEY=>${KEY}< KEY2=>${KEY2}<"
  exit 1
fi

echo "=========================== step 3"
echo "reset_setup.sh took the keys of the demo out of the ssh-agent: they are not loaded"

ssh-add -l
STATUS="${?}"

if ssh-add -l | grep -q -F " ${KEY} "; then
  echo "${0} error: step 3: the key KEY=>${KEY}< is loaded in the ssh-agent, it was not supposed to be"
  exit 1
fi

if ssh-add -l | grep -q -F " ${KEY2} "; then
  echo "${0} error: step 3: the key KEY2=>${KEY2}< is loaded in the ssh-agent, it was not supposed to be"
  exit 1
fi

echo "=========================== step 4"
echo "encrypt.sh: server.ts -> server.js, and the ssenc binary copied to bin/"

# a step of the server: not for gits_combined, which has none
if [[ "${COMBINED}" == "1" ]]; then
  echo "skipped: gits_combined has no server"
else

  /bin/bash encrypt.sh
  STATUS="${?}"

  if [[ "${STATUS}" != "0" ]]; then
    echo "${0} error: step 4: the command ended with exit code >${STATUS}<, expected >0<"
    exit 1
  fi

  if [[ ! -e "server.js" ]]; then
    echo "${0} error: step 4: file or directory >server.js< doesn't exist"
    exit 1
  fi

  if [[ ! -e "bin/ssenc" ]]; then
    echo "${0} error: step 4: file or directory >bin/ssenc< doesn't exist"
    exit 1
  fi

fi

# ================================================================
# 3. The keys: ssh-add
# ================================================================

echo "=========================== step 5"
echo "a command which needs the key, while the key is not loaded: gits stops, nothing is stored"

OUT="$(cd repoa && /bin/bash ../gits.sh push --yes 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "1" ]]; then
  echo "${0} error: step 5: the command ended with exit code >${STATUS}<, expected >1<"
  exit 1
fi

if [[ "${OUT}" != *"key ${KEY} is not loaded in ssh-agent"* ]]; then
  echo "${0} error: step 5: the output doesn't have >key ${KEY} is not loaded in ssh-agent<"
  exit 1
fi

if [[ "$(git -C gits_source rev-list --count HEAD 2> /dev/null || echo 0)" != "0" ]]; then
  echo "${0} error: step 5: the storage >gits_source< was supposed to have >0< commits, it has: >$(git -C gits_source log --oneline 2>&1)<"
  exit 1
fi

if [[ -e tmp/ssenc.sock || -e tmp/server.pid ]]; then
  echo "${0} error: step 5: the server was not stopped, directory >tmp< has: >$(ls tmp)<"
  exit 1
fi

echo "=========================== step 6"
echo "ssh-add: both keys of the demo are loaded into the ssh-agent of this terminal"

ssh-add keys/key keys/key2
STATUS="${?}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 6: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if ! ssh-add -l | grep -q -F " ${KEY} "; then
  echo "${0} error: step 6: the key KEY=>${KEY}< is not loaded in the ssh-agent, it has: >$(ssh-add -l 2>&1)<"
  exit 1
fi

if ! ssh-add -l | grep -q -F " ${KEY2} "; then
  echo "${0} error: step 6: the key KEY2=>${KEY2}< is not loaded in the ssh-agent, it has: >$(ssh-add -l 2>&1)<"
  exit 1
fi

echo "=========================== step 7"
echo "ssh-add -l shows them, with the same fingerprints as the key files have"

OUT="$(ssh-add -l 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 7: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"${KEY} gits-os-agent-demo-key "* ]]; then
  echo "${0} error: step 7: the output doesn't have >${KEY} gits-os-agent-demo-key <"
  exit 1
fi

if [[ "${OUT}" != *"${KEY2} gits-os-agent-demo-key2 "* ]]; then
  echo "${0} error: step 7: the output doesn't have >${KEY2} gits-os-agent-demo-key2 <"
  exit 1
fi

echo "=========================== step 8"
echo "keys.sh: creates nothing (the keys are there) and says that both are loaded"

OUT="$(/bin/bash keys.sh 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 8: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"both keys are loaded"* ]]; then
  echo "${0} error: step 8: the output doesn't have >both keys are loaded<"
  exit 1
fi

if [[ "$(ssh-keygen -lf keys/key.pub | cut -d " " -f 2)" != "${KEY}" ]]; then
  echo "${0} error: step 8: keys.sh changed the key >keys/key<: its fingerprint is not >${KEY}< any more"
  exit 1
fi

echo "=========================== step 9"
echo "the same kind of command works now: the files are compared (nothing is stored yet)"

OUT="$(cd repoa && /bin/bash ../gits.sh diff 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${OUT}" == *"is not loaded in ssh-agent"* ]]; then
  echo "${0} error: step 9: the output has >is not loaded in ssh-agent<, it was not supposed to"
  exit 1
fi

if [[ "${OUT}" == *"gits error"* ]]; then
  echo "${0} error: step 9: the output has >gits error<, it was not supposed to"
  exit 1
fi

if [[ "$(git -C gits_source rev-list --count HEAD 2> /dev/null || echo 0)" != "0" ]]; then
  echo "${0} error: step 9: the storage >gits_source< was supposed to have >0< commits, it has: >$(git -C gits_source log --oneline 2>&1)<"
  exit 1
fi

if [[ -e tmp/ssenc.sock || -e tmp/server.pid ]]; then
  echo "${0} error: step 9: the server was not stopped, directory >tmp< has: >$(ls tmp)<"
  exit 1
fi

# ================================================================
# 4. The server and the socket by hand: start.sh, stop.sh
# ================================================================

echo "=========================== step 10"
echo "start.sh by hand: the server runs, and one test file went through the socket"

# a step of the server: not for gits_combined, which has none
if [[ "${COMBINED}" == "1" ]]; then
  echo "skipped: gits_combined has no server"
else

  /bin/bash start.sh
  STATUS="${?}"

  if [[ "${STATUS}" != "0" ]]; then
    echo "${0} error: step 10: the command ended with exit code >${STATUS}<, expected >0<"
    exit 1
  fi

  if [[ ! -S tmp/ssenc.sock ]] || ! kill -0 "$(cat tmp/server.pid)" 2> /dev/null; then
    echo "${0} error: step 10: the server is not running: no socket >tmp/ssenc.sock< or no process of >tmp/server.pid<, directory >tmp< has: >$(ls tmp)<"
    exit 1
  fi

fi

echo "=========================== step 11"
echo "ls tmp: the socket and the pid file of the server"

# a step of the server: not for gits_combined, which has none
if [[ "${COMBINED}" == "1" ]]; then
  echo "skipped: gits_combined has no server"
else

  OUT="$(ls tmp 2>&1)"
  STATUS="${?}"
  echo "${OUT}"

  if [[ "${STATUS}" != "0" ]]; then
    echo "${0} error: step 11: the command ended with exit code >${STATUS}<, expected >0<"
    exit 1
  fi

  if [[ "${OUT}" != *"ssenc.sock"* ]]; then
    echo "${0} error: step 11: the output doesn't have >ssenc.sock<"
    exit 1
  fi

  if [[ "${OUT}" != *"server.pid"* ]]; then
    echo "${0} error: step 11: the output doesn't have >server.pid<"
    exit 1
  fi

fi

echo "=========================== step 12"
echo "the log of the server: it listens, and the test of start.sh encrypted and decrypted a file"

# a step of the server: not for gits_combined, which has none
if [[ "${COMBINED}" == "1" ]]; then
  echo "skipped: gits_combined has no server"
else

  OUT="$(cat server.log 2>&1)"
  STATUS="${?}"
  echo "${OUT}"

  if [[ "${STATUS}" != "0" ]]; then
    echo "${0} error: step 12: the command ended with exit code >${STATUS}<, expected >0<"
    exit 1
  fi

  if [[ "${OUT}" != *"listening on"* ]]; then
    echo "${0} error: step 12: the output doesn't have >listening on<"
    exit 1
  fi

  if [[ "${OUT}" != *" encrypted "* ]]; then
    echo "${0} error: step 12: the output doesn't have > encrypted <"
    exit 1
  fi

  if [[ "${OUT}" != *" decrypted "* ]]; then
    echo "${0} error: step 12: the output doesn't have > decrypted <"
    exit 1
  fi

fi

# (only used by the steps of the server)
# absolute: the server resolves paths against the directory it was started in
H="${_DIR}/tmp/hand"

echo "=========================== step 13"
echo "a file to encrypt by hand"

# a step of the server: not for gits_combined, which has none
if [[ "${COMBINED}" == "1" ]]; then
  echo "skipped: gits_combined has no server"
else

  mkdir -p tmp/hand && printf "API_KEY=by-hand\nDB_PASSWORD=secret\n" > "${H}/plain.txt"
  STATUS="${?}"

  if [[ "${STATUS}" != "0" ]]; then
    echo "${0} error: step 13: the command ended with exit code >${STATUS}<, expected >0<"
    exit 1
  fi

  if ! grep -q -F "API_KEY=by-hand" "${H}/plain.txt"; then
    echo "${0} error: step 13: file >${H}/plain.txt< doesn't have >API_KEY=by-hand<"
    exit 1
  fi

fi

echo "=========================== step 14"
echo "one request by hand: encode. sleep: nc of macOS must not close the connection before the reply came. -w 1: nc of Linux must not wait forever after it"

# a step of the server: not for gits_combined, which has none
if [[ "${COMBINED}" == "1" ]]; then
  echo "skipped: gits_combined has no server"
else

  OUT="$( ((echo "encode \"${H}/plain.txt\" \"${H}/encrypted.txt\""; sleep 0.3) | nc -w 1 -U tmp/ssenc.sock) 2>&1)"
  STATUS="${?}"
  echo "${OUT}"

  if [[ "${OUT}" != *"ok encode"* ]]; then
    echo "${0} error: step 14: the output doesn't have >ok encode<"
    exit 1
  fi

  if [[ "$(head -n 1 "${H}/encrypted.txt")" != "#ssenc1 lines "* ]] || ! grep -a -q "^#slot ssh ssh-ed25519 ${KEY} " "${H}/encrypted.txt"; then
    echo "${0} error: step 14: file >${H}/encrypted.txt< is not encrypted (lines) with the key KEY=>${KEY}<, its first lines: >$(head -n 2 "${H}/encrypted.txt" | cut -c 1-90)<"
    exit 1
  fi

  if grep -q -F "by-hand" "${H}/encrypted.txt"; then
    echo "${0} error: step 14: file >${H}/encrypted.txt< has >by-hand<, it was not supposed to"
    exit 1
  fi

fi

echo "=========================== step 15"
echo "the encrypted file: the header, one key line with the fingerprint of the key, one line for a line"

# a step of the server: not for gits_combined, which has none
if [[ "${COMBINED}" == "1" ]]; then
  echo "skipped: gits_combined has no server"
else

  OUT="$(cat "${H}/encrypted.txt" 2>&1)"
  STATUS="${?}"
  echo "${OUT}"

  if [[ "${STATUS}" != "0" ]]; then
    echo "${0} error: step 15: the command ended with exit code >${STATUS}<, expected >0<"
    exit 1
  fi

  if [[ "${OUT}" != *"#ssenc1 lines"* ]]; then
    echo "${0} error: step 15: the output doesn't have >#ssenc1 lines<"
    exit 1
  fi

  if [[ "${OUT}" != *"#slot ssh ssh-ed25519 ${KEY} "* ]]; then
    echo "${0} error: step 15: the output doesn't have >#slot ssh ssh-ed25519 ${KEY} <"
    exit 1
  fi

  if [[ "$(echo "${OUT}" | wc -l | tr -d " ")" != "4" ]]; then
    echo "${0} error: step 15: the encrypted file was supposed to have 4 lines (header, key line, 2 lines of the content)"
    exit 1
  fi

fi

echo "=========================== step 16"
echo "decode: the encrypted file back to a plain one"

# a step of the server: not for gits_combined, which has none
if [[ "${COMBINED}" == "1" ]]; then
  echo "skipped: gits_combined has no server"
else

  OUT="$( ((echo "decode \"${H}/encrypted.txt\" \"${H}/back.txt\""; sleep 0.3) | nc -w 1 -U tmp/ssenc.sock) 2>&1)"
  STATUS="${?}"
  echo "${OUT}"

  if [[ "${OUT}" != *"ok decode"* ]]; then
    echo "${0} error: step 16: the output doesn't have >ok decode<"
    exit 1
  fi

  if ! cmp -s "${H}/plain.txt" "${H}/back.txt"; then
    echo "${0} error: step 16: files >${H}/plain.txt< and >${H}/back.txt< differ (or one of them doesn't exist)"
    exit 1
  fi

fi

echo "=========================== step 17"
echo "what was decrypted is what was encrypted"

# a step of the server: not for gits_combined, which has none
if [[ "${COMBINED}" == "1" ]]; then
  echo "skipped: gits_combined has no server"
else

  OUT="$( (diff "${H}/plain.txt" "${H}/back.txt" && echo identical) 2>&1)"
  STATUS="${?}"
  echo "${OUT}"

  if [[ "${STATUS}" != "0" ]]; then
    echo "${0} error: step 17: the command ended with exit code >${STATUS}<, expected >0<"
    exit 1
  fi

  if [[ "${OUT}" != *"identical"* ]]; then
    echo "${0} error: step 17: the output doesn't have >identical<"
    exit 1
  fi

fi

echo "=========================== step 18"
echo "a binary file: the same request, ssenc stores it in its other form (blob)"

# a step of the server: not for gits_combined, which has none
if [[ "${COMBINED}" == "1" ]]; then
  echo "skipped: gits_combined has no server"
else

  OUT="$( (head -c 100 /dev/urandom > "${H}/plain.bin" && (echo "encode \"${H}/plain.bin\" \"${H}/encrypted.bin\""; sleep 0.3) | nc -w 1 -U tmp/ssenc.sock) 2>&1)"
  STATUS="${?}"
  echo "${OUT}"

  if [[ "${OUT}" != *"ok encode"* ]]; then
    echo "${0} error: step 18: the output doesn't have >ok encode<"
    exit 1
  fi

  if [[ "$(head -n 1 "${H}/encrypted.bin")" != "#ssenc1 blob "* ]] || ! grep -a -q "^#slot ssh ssh-ed25519 ${KEY} " "${H}/encrypted.bin"; then
    echo "${0} error: step 18: file >${H}/encrypted.bin< is not encrypted (blob) with the key KEY=>${KEY}<, its first lines: >$(head -n 2 "${H}/encrypted.bin" | cut -c 1-90)<"
    exit 1
  fi

fi

echo "=========================== step 19"
echo "the first line of the encrypted binary file"

# a step of the server: not for gits_combined, which has none
if [[ "${COMBINED}" == "1" ]]; then
  echo "skipped: gits_combined has no server"
else

  OUT="$(head -n 1 "${H}/encrypted.bin" 2>&1)"
  STATUS="${?}"
  echo "${OUT}"

  if [[ "${STATUS}" != "0" ]]; then
    echo "${0} error: step 19: the command ended with exit code >${STATUS}<, expected >0<"
    exit 1
  fi

  if [[ "${OUT}" != *"#ssenc1 blob"* ]]; then
    echo "${0} error: step 19: the output doesn't have >#ssenc1 blob<"
    exit 1
  fi

fi

echo "=========================== step 20"
echo "an error is a reply too: decode of a file which is not encrypted -> MALFORMED, no output file"

# a step of the server: not for gits_combined, which has none
if [[ "${COMBINED}" == "1" ]]; then
  echo "skipped: gits_combined has no server"
else

  OUT="$( ((echo "decode \"${H}/plain.txt\" \"${H}/x.txt\""; sleep 0.3) | nc -w 1 -U tmp/ssenc.sock) 2>&1)"
  STATUS="${?}"
  echo "${OUT}"

  if [[ "${OUT}" != *"error MALFORMED"* ]]; then
    echo "${0} error: step 20: the output doesn't have >error MALFORMED<"
    exit 1
  fi

  if [[ -e "${H}/x.txt" ]]; then
    echo "${0} error: step 20: file or directory >${H}/x.txt< exists, it was not supposed to"
    exit 1
  fi

fi

echo "=========================== step 21"
echo "something which is not a request -> USAGE"

# a step of the server: not for gits_combined, which has none
if [[ "${COMBINED}" == "1" ]]; then
  echo "skipped: gits_combined has no server"
else

  OUT="$( ((echo "hello"; sleep 0.3) | nc -w 1 -U tmp/ssenc.sock) 2>&1)"
  STATUS="${?}"
  echo "${OUT}"

  if [[ "${OUT}" != *"error USAGE"* ]]; then
    echo "${0} error: step 21: the output doesn't have >error USAGE<"
    exit 1
  fi

  if [[ "${OUT}" != *"not a request >hello<"* ]]; then
    echo "${0} error: step 21: the output doesn't have >not a request >hello<<"
    exit 1
  fi

fi

echo "=========================== step 22"
echo "rekey from a server started without GITS_ENCRYPTION_REKEY_SSH_KEY -> USAGE, no output file"

# a step of the server: not for gits_combined, which has none
if [[ "${COMBINED}" == "1" ]]; then
  echo "skipped: gits_combined has no server"
else

  OUT="$( ((echo "rekey \"${H}/encrypted.txt\" \"${H}/rekeyed.txt\""; sleep 0.3) | nc -w 1 -U tmp/ssenc.sock) 2>&1)"
  STATUS="${?}"
  echo "${OUT}"

  if [[ "${OUT}" != *"error USAGE"* ]]; then
    echo "${0} error: step 22: the output doesn't have >error USAGE<"
    exit 1
  fi

  if [[ "${OUT}" != *"GITS_ENCRYPTION_REKEY_SSH_KEY"* ]]; then
    echo "${0} error: step 22: the output doesn't have >GITS_ENCRYPTION_REKEY_SSH_KEY<"
    exit 1
  fi

  if [[ -e "${H}/rekeyed.txt" ]]; then
    echo "${0} error: step 22: file or directory >${H}/rekeyed.txt< exists, it was not supposed to"
    exit 1
  fi

fi

echo "=========================== step 23"
echo "the log has all of it: what was encrypted, decrypted, and the errors"

# a step of the server: not for gits_combined, which has none
if [[ "${COMBINED}" == "1" ]]; then
  echo "skipped: gits_combined has no server"
else

  OUT="$(tail -n 8 server.log 2>&1)"
  STATUS="${?}"
  echo "${OUT}"

  if [[ "${STATUS}" != "0" ]]; then
    echo "${0} error: step 23: the command ended with exit code >${STATUS}<, expected >0<"
    exit 1
  fi

  if [[ "${OUT}" != *"encrypted ${H}/plain.txt -> ${H}/encrypted.txt"* ]]; then
    echo "${0} error: step 23: the output doesn't have >encrypted ${H}/plain.txt -> ${H}/encrypted.txt<"
    exit 1
  fi

  if [[ "${OUT}" != *"decrypted ${H}/encrypted.txt -> ${H}/back.txt"* ]]; then
    echo "${0} error: step 23: the output doesn't have >decrypted ${H}/encrypted.txt -> ${H}/back.txt<"
    exit 1
  fi

  if [[ "${OUT}" != *"error hello"* ]]; then
    echo "${0} error: step 23: the output doesn't have >error hello<"
    exit 1
  fi

  if [[ "${OUT}" != *"error rekey"* ]]; then
    echo "${0} error: step 23: the output doesn't have >error rekey<"
    exit 1
  fi

fi

echo "=========================== step 24"
echo "the files made by hand are removed"

# a step of the server: not for gits_combined, which has none
if [[ "${COMBINED}" == "1" ]]; then
  echo "skipped: gits_combined has no server"
else

  rm -rf tmp/hand
  STATUS="${?}"

  if [[ "${STATUS}" != "0" ]]; then
    echo "${0} error: step 24: the command ended with exit code >${STATUS}<, expected >0<"
    exit 1
  fi

  if [[ -e "tmp/hand" ]]; then
    echo "${0} error: step 24: file or directory >tmp/hand< exists, it was not supposed to"
    exit 1
  fi

fi

echo "=========================== step 25"
echo "stop.sh: the server is killed, the socket and the pid file are removed. It prints nothing"

# a step of the server: not for gits_combined, which has none
if [[ "${COMBINED}" == "1" ]]; then
  echo "skipped: gits_combined has no server"
else

  SERVER_PID="$(cat tmp/server.pid)"
  /bin/bash stop.sh
  STATUS="${?}"

  if [[ "${STATUS}" != "0" ]]; then
    echo "${0} error: step 25: the command ended with exit code >${STATUS}<, expected >0<"
    exit 1
  fi

  if [[ -e tmp/ssenc.sock || -e tmp/server.pid ]]; then
    echo "${0} error: step 25: the server was not stopped, directory >tmp< has: >$(ls tmp)<"
    exit 1
  fi

  if kill -0 "${SERVER_PID}" 2> /dev/null; then
    echo "${0} error: step 25: the process of the server, pid >${SERVER_PID}<, is still running after stop.sh"
    exit 1
  fi

  if ! ssh-add -l | grep -q -F " ${KEY} "; then
    echo "${0} error: step 25: the key KEY=>${KEY}< is not loaded in the ssh-agent, it has: >$(ssh-add -l 2>&1)<"
    exit 1
  fi

  if ! ssh-add -l | grep -q -F " ${KEY2} "; then
    echo "${0} error: step 25: the key KEY2=>${KEY2}< is not loaded in the ssh-agent, it has: >$(ssh-add -l 2>&1)<"
    exit 1
  fi

fi

echo "=========================== step 26"
echo "ls tmp: empty"

# a step of the server: not for gits_combined, which has none
if [[ "${COMBINED}" == "1" ]]; then
  echo "skipped: gits_combined has no server"
else

  OUT="$(ls tmp 2>&1)"
  STATUS="${?}"
  echo "${OUT}"

  if [[ "${STATUS}" != "0" ]]; then
    echo "${0} error: step 26: the command ended with exit code >${STATUS}<, expected >0<"
    exit 1
  fi

  if [[ -n "${OUT}" ]]; then
    echo "${0} error: step 26: directory >tmp< was supposed to be empty, it has >${OUT}<"
    exit 1
  fi

fi

echo "=========================== step 27"
echo "stop.sh again: nothing to stop, still exit code 0"

# a step of the server: not for gits_combined, which has none
if [[ "${COMBINED}" == "1" ]]; then
  echo "skipped: gits_combined has no server"
else

  /bin/bash stop.sh
  STATUS="${?}"

  if [[ "${STATUS}" != "0" ]]; then
    echo "${0} error: step 27: the command ended with exit code >${STATUS}<, expected >0<"
    exit 1
  fi

  if [[ -e tmp/ssenc.sock || -e tmp/server.pid ]]; then
    echo "${0} error: step 27: the server was not stopped, directory >tmp< has: >$(ls tmp)<"
    exit 1
  fi

fi

# ================================================================
# 5. gits through the wrapper
# ================================================================

echo "=========================== step 28"
echo "gits state: both projects are found, their files are not in sync (nothing is stored yet)"

OUT="$(/bin/bash gits.sh state 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${OUT}" != *"repoa"* ]]; then
  echo "${0} error: step 28: the output doesn't have >repoa<"
  exit 1
fi

if [[ "${OUT}" != *"repob"* ]]; then
  echo "${0} error: step 28: the output doesn't have >repob<"
  exit 1
fi

if [[ "${OUT}" == *"COUNT_SUCCESS : 2"* ]]; then
  echo "${0} error: step 28: the output has >COUNT_SUCCESS : 2<, it was not supposed to"
  exit 1
fi

if [[ "$(git -C gits_source rev-list --count HEAD 2> /dev/null || echo 0)" != "0" ]]; then
  echo "${0} error: step 28: the storage >gits_source< was supposed to have >0< commits, it has: >$(git -C gits_source log --oneline 2>&1)<"
  exit 1
fi

echo "=========================== step 29"
echo "push of repoa: .env goes through the socket (encrypted), config/local.json as it is"

OUT="$(cd repoa && /bin/bash ../gits.sh push --yes 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 29: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"(encrypted)"* ]]; then
  echo "${0} error: step 29: the output doesn't have >(encrypted)<"
  exit 1
fi

if [[ "$(git -C gits_source rev-list --count HEAD 2> /dev/null || echo 0)" != "1" ]]; then
  echo "${0} error: step 29: the storage >gits_source< was supposed to have >1< commits, it has: >$(git -C gits_source log --oneline 2>&1)<"
  exit 1
fi

if [[ "$(head -n 1 "${A}/.env")" != "#ssenc1 lines "* ]] || ! grep -a -q "^#slot ssh ssh-ed25519 ${KEY} " "${A}/.env"; then
  echo "${0} error: step 29: file >${A}/.env< is not encrypted (lines) with the key KEY=>${KEY}<, its first lines: >$(head -n 2 "${A}/.env" | cut -c 1-90)<"
  exit 1
fi

if grep -q -F "repoa-abc123" "${A}/.env"; then
  echo "${0} error: step 29: file >${A}/.env< has >repoa-abc123<, it was not supposed to"
  exit 1
fi

if ! cmp -s "repoa/config/local.json" "${A}/config/local.json"; then
  echo "${0} error: step 29: files >repoa/config/local.json< and >${A}/config/local.json< differ (or one of them doesn't exist)"
  exit 1
fi

if [[ -e tmp/ssenc.sock || -e tmp/server.pid ]]; then
  echo "${0} error: step 29: the server was not stopped, directory >tmp< has: >$(ls tmp)<"
  exit 1
fi

echo "=========================== step 30"
echo "push of repob: three encrypted files (one binary), notes.txt as it is"

(cd repob && /bin/bash ../gits.sh push --yes)
STATUS="${?}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 30: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "$(git -C gits_source rev-list --count HEAD 2> /dev/null || echo 0)" != "2" ]]; then
  echo "${0} error: step 30: the storage >gits_source< was supposed to have >2< commits, it has: >$(git -C gits_source log --oneline 2>&1)<"
  exit 1
fi

if [[ "$(head -n 1 "${B}/.env.local")" != "#ssenc1 lines "* ]] || ! grep -a -q "^#slot ssh ssh-ed25519 ${KEY} " "${B}/.env.local"; then
  echo "${0} error: step 30: file >${B}/.env.local< is not encrypted (lines) with the key KEY=>${KEY}<, its first lines: >$(head -n 2 "${B}/.env.local" | cut -c 1-90)<"
  exit 1
fi

if [[ "$(head -n 1 "${B}/secrets/token.txt")" != "#ssenc1 lines "* ]] || ! grep -a -q "^#slot ssh ssh-ed25519 ${KEY} " "${B}/secrets/token.txt"; then
  echo "${0} error: step 30: file >${B}/secrets/token.txt< is not encrypted (lines) with the key KEY=>${KEY}<, its first lines: >$(head -n 2 "${B}/secrets/token.txt" | cut -c 1-90)<"
  exit 1
fi

if [[ "$(head -n 1 "${B}/secrets/cert.bin")" != "#ssenc1 blob "* ]] || ! grep -a -q "^#slot ssh ssh-ed25519 ${KEY} " "${B}/secrets/cert.bin"; then
  echo "${0} error: step 30: file >${B}/secrets/cert.bin< is not encrypted (blob) with the key KEY=>${KEY}<, its first lines: >$(head -n 2 "${B}/secrets/cert.bin" | cut -c 1-90)<"
  exit 1
fi

if ! cmp -s "repob/notes.txt" "${B}/notes.txt"; then
  echo "${0} error: step 30: files >repob/notes.txt< and >${B}/notes.txt< differ (or one of them doesn't exist)"
  exit 1
fi

if [[ -e tmp/ssenc.sock || -e tmp/server.pid ]]; then
  echo "${0} error: step 30: the server was not stopped, directory >tmp< has: >$(ls tmp)<"
  exit 1
fi

echo "=========================== step 31"
echo "gits state: both projects are in sync with the storage now"

OUT="$(/bin/bash gits.sh state 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${OUT}" != *"COUNT_SUCCESS : 2"* ]]; then
  echo "${0} error: step 31: the output doesn't have >COUNT_SUCCESS : 2<"
  exit 1
fi

echo "=========================== step 32"
echo "the stored .env: encrypted"

OUT="$(cat "${A}/.env" 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 32: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"#ssenc1 lines"* ]]; then
  echo "${0} error: step 32: the output doesn't have >#ssenc1 lines<"
  exit 1
fi

if [[ "${OUT}" != *"#slot ssh ssh-ed25519 ${KEY} "* ]]; then
  echo "${0} error: step 32: the output doesn't have >#slot ssh ssh-ed25519 ${KEY} <"
  exit 1
fi

if [[ "${OUT}" == *"repoa-abc123"* ]]; then
  echo "${0} error: step 32: the output has >repoa-abc123<, it was not supposed to"
  exit 1
fi

echo "=========================== step 33"
echo "the stored config/local.json: as it is (it is not registered with :e:)"

OUT="$(cat "${A}/config/local.json" 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 33: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"\"debug\": true"* ]]; then
  echo "${0} error: step 33: the output doesn't have >\"debug\": true<"
  exit 1
fi

echo "=========================== step 34"
echo "the local .env is as it was: a push never changes local files"

OUT="$(cat repoa/.env 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 34: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"API_KEY=repoa-abc123"* ]]; then
  echo "${0} error: step 34: the output doesn't have >API_KEY=repoa-abc123<"
  exit 1
fi

if [[ "${OUT}" != *"DB_PASSWORD=repoa-secret"* ]]; then
  echo "${0} error: step 34: the output doesn't have >DB_PASSWORD=repoa-secret<"
  exit 1
fi

echo "=========================== step 35"
echo "isinsync: exit code 0"

(cd repoa && /bin/bash ../gits.sh isinsync)
STATUS="${?}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 35: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ -e tmp/ssenc.sock || -e tmp/server.pid ]]; then
  echo "${0} error: step 35: the server was not stopped, directory >tmp< has: >$(ls tmp)<"
  exit 1
fi

echo "=========================== step 36"
echo "a local change of the encrypted file"

echo "API_KEY=changed" > repoa/.env
STATUS="${?}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 36: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if ! grep -q -F "API_KEY=changed" "repoa/.env"; then
  echo "${0} error: step 36: file >repoa/.env< doesn't have >API_KEY=changed<"
  exit 1
fi

echo "=========================== step 37"
echo "diff: the stored file is decrypted first, so the diff shows plain lines. Nothing changes"

OUT="$(cd repoa && /bin/bash ../gits.sh diff 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${OUT}" != *"API_KEY=repoa-abc123"* ]]; then
  echo "${0} error: step 37: the output doesn't have >API_KEY=repoa-abc123<"
  exit 1
fi

if [[ "${OUT}" != *"API_KEY=changed"* ]]; then
  echo "${0} error: step 37: the output doesn't have >API_KEY=changed<"
  exit 1
fi

if [[ "$(git -C gits_source rev-list --count HEAD 2> /dev/null || echo 0)" != "2" ]]; then
  echo "${0} error: step 37: the storage >gits_source< was supposed to have >2< commits, it has: >$(git -C gits_source log --oneline 2>&1)<"
  exit 1
fi

if ! grep -q -F "API_KEY=changed" "repoa/.env"; then
  echo "${0} error: step 37: file >repoa/.env< doesn't have >API_KEY=changed<"
  exit 1
fi

if [[ -e tmp/ssenc.sock || -e tmp/server.pid ]]; then
  echo "${0} error: step 37: the server was not stopped, directory >tmp< has: >$(ls tmp)<"
  exit 1
fi

echo "=========================== step 38"
echo "isinsync says the same with its exit code: not 0"

(cd repoa && /bin/bash ../gits.sh isinsync)
STATUS="${?}"

if [[ "${STATUS}" == "0" ]]; then
  echo "${0} error: step 38: the command ended with exit code 0, but it was supposed to fail"
  exit 1
fi

echo "=========================== step 39"
echo "pull: storage -> local files, .env is decrypted back to what was pushed"

(cd repoa && /bin/bash ../gits.sh pull --yes)
STATUS="${?}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 39: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if ! grep -q -F "API_KEY=repoa-abc123" "repoa/.env"; then
  echo "${0} error: step 39: file >repoa/.env< doesn't have >API_KEY=repoa-abc123<"
  exit 1
fi

if grep -q -F "API_KEY=changed" "repoa/.env"; then
  echo "${0} error: step 39: file >repoa/.env< has >API_KEY=changed<, it was not supposed to"
  exit 1
fi

if [[ "$(git -C gits_source rev-list --count HEAD 2> /dev/null || echo 0)" != "2" ]]; then
  echo "${0} error: step 39: the storage >gits_source< was supposed to have >2< commits, it has: >$(git -C gits_source log --oneline 2>&1)<"
  exit 1
fi

if [[ -e tmp/ssenc.sock || -e tmp/server.pid ]]; then
  echo "${0} error: step 39: the server was not stopped, directory >tmp< has: >$(ls tmp)<"
  exit 1
fi

echo "=========================== step 40"
echo "the local .env after the pull"

OUT="$(cat repoa/.env 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 40: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"DB_PASSWORD=repoa-secret"* ]]; then
  echo "${0} error: step 40: the output doesn't have >DB_PASSWORD=repoa-secret<"
  exit 1
fi

echo "=========================== step 41"
echo "ls tmp: empty, the server started and stopped with every gits command"

# a step of the server: not for gits_combined, which has none
if [[ "${COMBINED}" == "1" ]]; then
  echo "skipped: gits_combined has no server"
else

  OUT="$(ls tmp 2>&1)"
  STATUS="${?}"
  echo "${OUT}"

  if [[ "${STATUS}" != "0" ]]; then
    echo "${0} error: step 41: the command ended with exit code >${STATUS}<, expected >0<"
    exit 1
  fi

  if [[ -n "${OUT}" ]]; then
    echo "${0} error: step 41: directory >tmp< was supposed to be empty, it has >${OUT}<"
    exit 1
  fi

fi

echo "=========================== step 42"
echo "the log: one start of the server (listening on) for every gits command above"

# a step of the server: not for gits_combined, which has none
if [[ "${COMBINED}" == "1" ]]; then
  echo "skipped: gits_combined has no server"
else

  OUT="$(grep -c "listening on" server.log 2>&1)"
  STATUS="${?}"
  echo "${OUT}"

  if [[ "${STATUS}" != "0" ]]; then
    echo "${0} error: step 42: the command ended with exit code >${STATUS}<, expected >0<"
    exit 1
  fi

  if [[ "${OUT}" -lt 5 ]]; then
    echo "${0} error: step 42: the log >server.log< has only >${OUT}< lines with >listening on<, expected one for every gits command"
    exit 1
  fi

fi

# ================================================================
# 6. The whole storage: plain, encrypted, plain again, another key
# ================================================================

echo "=========================== step 43"
echo "reset_setup.sh again: empty storage, the same key files, the keys out of the ssh-agent"

OUT="$(/bin/bash reset_setup.sh 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 43: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"removed from the ssh-agent: gits-os-agent-demo-key"* ]]; then
  echo "${0} error: step 43: the output doesn't have >removed from the ssh-agent: gits-os-agent-demo-key<"
  exit 1
fi

if [[ "$(git -C gits_source rev-list --count HEAD 2> /dev/null || echo 0)" != "0" ]]; then
  echo "${0} error: step 43: the storage >gits_source< was supposed to have >0< commits, it has: >$(git -C gits_source log --oneline 2>&1)<"
  exit 1
fi

if ssh-add -l | grep -q -F " ${KEY} "; then
  echo "${0} error: step 43: the key KEY=>${KEY}< is loaded in the ssh-agent, it was not supposed to be"
  exit 1
fi

if ssh-add -l | grep -q -F " ${KEY2} "; then
  echo "${0} error: step 43: the key KEY2=>${KEY2}< is loaded in the ssh-agent, it was not supposed to be"
  exit 1
fi

if [[ "$(ssh-keygen -lf keys/key.pub | cut -d " " -f 2)" != "${KEY}" ]]; then
  echo "${0} error: step 43: reset_setup.sh was supposed to keep the key files, but the fingerprint of >keys/key< changed"
  exit 1
fi

echo "=========================== step 44"
echo "so the keys are loaded again"

ssh-add keys/key keys/key2
STATUS="${?}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 44: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if ! ssh-add -l | grep -q -F " ${KEY} "; then
  echo "${0} error: step 44: the key KEY=>${KEY}< is not loaded in the ssh-agent, it has: >$(ssh-add -l 2>&1)<"
  exit 1
fi

if ! ssh-add -l | grep -q -F " ${KEY2} "; then
  echo "${0} error: step 44: the key KEY2=>${KEY2}< is not loaded in the ssh-agent, it has: >$(ssh-add -l 2>&1)<"
  exit 1
fi

echo "=========================== step 45"
echo "push without the socket: :e: is ignored, .env is stored as it is, no server is started"

OUT="$(cd repoa && GITS_ENCRYPTION_SOCKET= /bin/bash ../gits.sh push --yes < /dev/null 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 45: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"WITHOUT ENCRYPTION"* ]]; then
  echo "${0} error: step 45: the output doesn't have >WITHOUT ENCRYPTION<"
  exit 1
fi

if [[ "$(git -C gits_source rev-list --count HEAD 2> /dev/null || echo 0)" != "1" ]]; then
  echo "${0} error: step 45: the storage >gits_source< was supposed to have >1< commits, it has: >$(git -C gits_source log --oneline 2>&1)<"
  exit 1
fi

if ! cmp -s "repoa/.env" "${A}/.env"; then
  echo "${0} error: step 45: files >repoa/.env< and >${A}/.env< differ (or one of them doesn't exist)"
  exit 1
fi

if [[ -e "server.log" ]]; then
  echo "${0} error: step 45: file or directory >server.log< exists, it was not supposed to"
  exit 1
fi

echo "=========================== step 46"
echo "the stored .env: plain text"

OUT="$(cat "${A}/.env" 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 46: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"API_KEY=repoa-abc123"* ]]; then
  echo "${0} error: step 46: the output doesn't have >API_KEY=repoa-abc123<"
  exit 1
fi

echo "=========================== step 47"
echo "diff without the socket: in sync"

OUT="$(cd repoa && GITS_ENCRYPTION_SOCKET= /bin/bash ../gits.sh diff 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 47: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"files are in sync"* ]]; then
  echo "${0} error: step 47: the output doesn't have >files are in sync<"
  exit 1
fi

echo "=========================== step 48"
echo "the socket appears: a :e: file which is stored plain is used as it is, with a note"

OUT="$(cd repoa && /bin/bash ../gits.sh diff 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 48: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"is marked :e: but it is stored not encrypted"* ]]; then
  echo "${0} error: step 48: the output doesn't have >is marked :e: but it is stored not encrypted<"
  exit 1
fi

if [[ "${OUT}" != *"files are in sync"* ]]; then
  echo "${0} error: step 48: the output doesn't have >files are in sync<"
  exit 1
fi

if [[ ! -f "${A}/.env" ]] || grep -a -q "^#ssenc1 " "${A}/.env"; then
  echo "${0} error: step 48: file >${A}/.env< was supposed to be stored plain, but it is encrypted (or it doesn't exist)"
  exit 1
fi

if [[ -e tmp/ssenc.sock || -e tmp/server.pid ]]; then
  echo "${0} error: step 48: the server was not stopped, directory >tmp< has: >$(ls tmp)<"
  exit 1
fi

echo "=========================== step 49"
echo "crypt status: the form of the stored :e: files of this project"

OUT="$(cd repoa && /bin/bash ../gits.sh crypt status 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${OUT}" != *"git@github.com:demo__repoa.git/.env"* ]]; then
  echo "${0} error: step 49: the output doesn't have >git@github.com:demo__repoa.git/.env<"
  exit 1
fi

if [[ "${OUT}" != *"encrypted: 0, plain: 1, not stored yet: 0"* ]]; then
  echo "${0} error: step 49: the output doesn't have >encrypted: 0, plain: 1, not stored yet: 0<"
  exit 1
fi

echo "=========================== step 50"
echo "crypt encrypt without --yes: only the list of what would change, exit code 1"

OUT="$(cd repoa && /bin/bash ../gits.sh crypt encrypt 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "1" ]]; then
  echo "${0} error: step 50: the command ended with exit code >${STATUS}<, expected >1<"
  exit 1
fi

if [[ "${OUT}" != *"would change in the storage"* ]]; then
  echo "${0} error: step 50: the output doesn't have >would change in the storage<"
  exit 1
fi

if [[ "$(git -C gits_source rev-list --count HEAD 2> /dev/null || echo 0)" != "1" ]]; then
  echo "${0} error: step 50: the storage >gits_source< was supposed to have >1< commits, it has: >$(git -C gits_source log --oneline 2>&1)<"
  exit 1
fi

if [[ ! -f "${A}/.env" ]] || grep -a -q "^#ssenc1 " "${A}/.env"; then
  echo "${0} error: step 50: file >${A}/.env< was supposed to be stored plain, but it is encrypted (or it doesn't exist)"
  exit 1
fi

echo "=========================== step 51"
echo "crypt encrypt --yes: the stored .env is encrypted, one commit. The local file is not touched"

(cd repoa && /bin/bash ../gits.sh crypt encrypt --yes)
STATUS="${?}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 51: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "$(git -C gits_source rev-list --count HEAD 2> /dev/null || echo 0)" != "2" ]]; then
  echo "${0} error: step 51: the storage >gits_source< was supposed to have >2< commits, it has: >$(git -C gits_source log --oneline 2>&1)<"
  exit 1
fi

if [[ "$(git -C gits_source log -1 --format=%s)" != *"gits crypt encrypt"* ]]; then
  echo "${0} error: step 51: the last commit of the storage >gits_source< is >$(git -C gits_source log -1 --format=%s)<, expected one with >gits crypt encrypt<"
  exit 1
fi

if [[ "$(head -n 1 "${A}/.env")" != "#ssenc1 lines "* ]] || ! grep -a -q "^#slot ssh ssh-ed25519 ${KEY} " "${A}/.env"; then
  echo "${0} error: step 51: file >${A}/.env< is not encrypted (lines) with the key KEY=>${KEY}<, its first lines: >$(head -n 2 "${A}/.env" | cut -c 1-90)<"
  exit 1
fi

if ! grep -q -F "API_KEY=repoa-abc123" "repoa/.env"; then
  echo "${0} error: step 51: file >repoa/.env< doesn't have >API_KEY=repoa-abc123<"
  exit 1
fi

if [[ -e tmp/ssenc.sock || -e tmp/server.pid ]]; then
  echo "${0} error: step 51: the server was not stopped, directory >tmp< has: >$(ls tmp)<"
  exit 1
fi

echo "=========================== step 52"
echo "push of repob with the socket: it encrypts too"

(cd repob && /bin/bash ../gits.sh push --yes)
STATUS="${?}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 52: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "$(git -C gits_source rev-list --count HEAD 2> /dev/null || echo 0)" != "3" ]]; then
  echo "${0} error: step 52: the storage >gits_source< was supposed to have >3< commits, it has: >$(git -C gits_source log --oneline 2>&1)<"
  exit 1
fi

if [[ "$(head -n 1 "${B}/.env.local")" != "#ssenc1 lines "* ]] || ! grep -a -q "^#slot ssh ssh-ed25519 ${KEY} " "${B}/.env.local"; then
  echo "${0} error: step 52: file >${B}/.env.local< is not encrypted (lines) with the key KEY=>${KEY}<, its first lines: >$(head -n 2 "${B}/.env.local" | cut -c 1-90)<"
  exit 1
fi

if [[ "$(head -n 1 "${B}/secrets/token.txt")" != "#ssenc1 lines "* ]] || ! grep -a -q "^#slot ssh ssh-ed25519 ${KEY} " "${B}/secrets/token.txt"; then
  echo "${0} error: step 52: file >${B}/secrets/token.txt< is not encrypted (lines) with the key KEY=>${KEY}<, its first lines: >$(head -n 2 "${B}/secrets/token.txt" | cut -c 1-90)<"
  exit 1
fi

if [[ "$(head -n 1 "${B}/secrets/cert.bin")" != "#ssenc1 blob "* ]] || ! grep -a -q "^#slot ssh ssh-ed25519 ${KEY} " "${B}/secrets/cert.bin"; then
  echo "${0} error: step 52: file >${B}/secrets/cert.bin< is not encrypted (blob) with the key KEY=>${KEY}<, its first lines: >$(head -n 2 "${B}/secrets/cert.bin" | cut -c 1-90)<"
  exit 1
fi

echo "=========================== step 53"
echo "crypt status all: 4 encrypted files, each with the fingerprint of the key"

OUT="$(/bin/bash gits.sh crypt status all 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 53: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"encrypted: 4, plain: 0, not stored yet: 0"* ]]; then
  echo "${0} error: step 53: the output doesn't have >encrypted: 4, plain: 0, not stored yet: 0<"
  exit 1
fi

if [[ "${OUT}" != *"git@github.com:demo__repoa.git/.env  [${KEY}]"* ]]; then
  echo "${0} error: step 53: the output doesn't have >git@github.com:demo__repoa.git/.env  [${KEY}]<"
  exit 1
fi

if [[ "${OUT}" != *"git@github.com:demo__repob.git/secrets/cert.bin  [${KEY}]"* ]]; then
  echo "${0} error: step 53: the output doesn't have >git@github.com:demo__repob.git/secrets/cert.bin  [${KEY}]<"
  exit 1
fi

if [[ "${OUT}" == *"${KEY2}"* ]]; then
  echo "${0} error: step 53: the output has >${KEY2}<, it was not supposed to"
  exit 1
fi

echo "=========================== step 54"
echo "the same fingerprint as the key file has"

OUT="$(ssh-keygen -lf keys/key.pub 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 54: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"${KEY}"* ]]; then
  echo "${0} error: step 54: the output doesn't have >${KEY}<"
  exit 1
fi

echo "=========================== step 55"
echo "a text file is stored line by line"

OUT="$(head -n 1 "${B}/secrets/token.txt" 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 55: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"#ssenc1 lines"* ]]; then
  echo "${0} error: step 55: the output doesn't have >#ssenc1 lines<"
  exit 1
fi

echo "=========================== step 56"
echo "a binary file is stored as a whole"

OUT="$(head -n 1 "${B}/secrets/cert.bin" 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 56: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"#ssenc1 blob"* ]]; then
  echo "${0} error: step 56: the output doesn't have >#ssenc1 blob<"
  exit 1
fi

echo "=========================== step 57"
echo "no socket + stored encrypted: an error, gits doesn't compare with an encrypted file"

OUT="$(cd repoa && GITS_ENCRYPTION_SOCKET= /bin/bash ../gits.sh diff 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" == "0" ]]; then
  echo "${0} error: step 57: the command ended with exit code 0, but it was supposed to fail"
  exit 1
fi

if [[ "${OUT}" != *"is stored encrypted"* ]]; then
  echo "${0} error: step 57: the output doesn't have >is stored encrypted<"
  exit 1
fi

if [[ "${OUT}" != *"GITS_ENCRYPTION_SOCKET is not defined"* ]]; then
  echo "${0} error: step 57: the output doesn't have >GITS_ENCRYPTION_SOCKET is not defined<"
  exit 1
fi

echo "=========================== step 58"
echo "crypt decrypt --storage without --yes: the list of the 4 files, nothing changes"

OUT="$(/bin/bash gits.sh crypt decrypt --storage 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "1" ]]; then
  echo "${0} error: step 58: the command ended with exit code >${STATUS}<, expected >1<"
  exit 1
fi

if [[ "${OUT}" != *"would change in the storage"* ]]; then
  echo "${0} error: step 58: the output doesn't have >would change in the storage<"
  exit 1
fi

if [[ "$(git -C gits_source rev-list --count HEAD 2> /dev/null || echo 0)" != "3" ]]; then
  echo "${0} error: step 58: the storage >gits_source< was supposed to have >3< commits, it has: >$(git -C gits_source log --oneline 2>&1)<"
  exit 1
fi

if [[ "$(head -n 1 "${A}/.env")" != "#ssenc1 lines "* ]] || ! grep -a -q "^#slot ssh ssh-ed25519 ${KEY} " "${A}/.env"; then
  echo "${0} error: step 58: file >${A}/.env< is not encrypted (lines) with the key KEY=>${KEY}<, its first lines: >$(head -n 2 "${A}/.env" | cut -c 1-90)<"
  exit 1
fi

echo "=========================== step 59"
echo "crypt decrypt --storage --yes: the whole storage is plain again, one commit"

OUT="$(/bin/bash gits.sh crypt decrypt --storage --yes 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 59: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"4 files changed in the storage"* ]]; then
  echo "${0} error: step 59: the output doesn't have >4 files changed in the storage<"
  exit 1
fi

if [[ "$(git -C gits_source rev-list --count HEAD 2> /dev/null || echo 0)" != "4" ]]; then
  echo "${0} error: step 59: the storage >gits_source< was supposed to have >4< commits, it has: >$(git -C gits_source log --oneline 2>&1)<"
  exit 1
fi

if [[ "$(git -C gits_source log -1 --format=%s)" != *"gits crypt decrypt (storage, 4 files)"* ]]; then
  echo "${0} error: step 59: the last commit of the storage >gits_source< is >$(git -C gits_source log -1 --format=%s)<, expected one with >gits crypt decrypt (storage, 4 files)<"
  exit 1
fi

if ! cmp -s "repoa/.env" "${A}/.env"; then
  echo "${0} error: step 59: files >repoa/.env< and >${A}/.env< differ (or one of them doesn't exist)"
  exit 1
fi

if ! cmp -s "repob/.env.local" "${B}/.env.local"; then
  echo "${0} error: step 59: files >repob/.env.local< and >${B}/.env.local< differ (or one of them doesn't exist)"
  exit 1
fi

if ! cmp -s "repob/secrets/token.txt" "${B}/secrets/token.txt"; then
  echo "${0} error: step 59: files >repob/secrets/token.txt< and >${B}/secrets/token.txt< differ (or one of them doesn't exist)"
  exit 1
fi

if [[ -e tmp/ssenc.sock || -e tmp/server.pid ]]; then
  echo "${0} error: step 59: the server was not stopped, directory >tmp< has: >$(ls tmp)<"
  exit 1
fi

echo "=========================== step 60"
echo "the stored .env: plain text again"

OUT="$(cat "${A}/.env" 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 60: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"API_KEY=repoa-abc123"* ]]; then
  echo "${0} error: step 60: the output doesn't have >API_KEY=repoa-abc123<"
  exit 1
fi

echo "=========================== step 61"
echo "the binary file came back byte for byte"

OUT="$( (cmp repob/secrets/cert.bin "${B}/secrets/cert.bin" && echo identical) 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 61: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"identical"* ]]; then
  echo "${0} error: step 61: the output doesn't have >identical<"
  exit 1
fi

echo "=========================== step 62"
echo "the history of the storage: every change above is one commit"

OUT="$(git -C gits_source log --oneline 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 62: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"gits crypt decrypt (storage, 4 files)"* ]]; then
  echo "${0} error: step 62: the output doesn't have >gits crypt decrypt (storage, 4 files)<"
  exit 1
fi

if [[ "${OUT}" != *"gits crypt encrypt"* ]]; then
  echo "${0} error: step 62: the output doesn't have >gits crypt encrypt<"
  exit 1
fi

if [[ "$(echo "${OUT}" | wc -l | tr -d " ")" != "4" ]]; then
  echo "${0} error: step 62: the log of the storage was supposed to have 4 commits"
  exit 1
fi

echo "=========================== step 63"
echo "diff works without the socket again"

OUT="$(cd repoa && GITS_ENCRYPTION_SOCKET= /bin/bash ../gits.sh diff 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 63: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"files are in sync"* ]]; then
  echo "${0} error: step 63: the output doesn't have >files are in sync<"
  exit 1
fi

echo "=========================== step 64"
echo "crypt encrypt all, with the second key for this one command: every file gets key2"

GITS_ENCRYPTION_SSH_PUBLIC_KEY="${KEY2}" /bin/bash gits.sh crypt encrypt all --yes
STATUS="${?}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 64: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "$(head -n 1 "${A}/.env")" != "#ssenc1 lines "* ]] || ! grep -a -q "^#slot ssh ssh-ed25519 ${KEY2} " "${A}/.env"; then
  echo "${0} error: step 64: file >${A}/.env< is not encrypted (lines) with the key KEY2=>${KEY2}<, its first lines: >$(head -n 2 "${A}/.env" | cut -c 1-90)<"
  exit 1
fi

if [[ "$(head -n 1 "${B}/.env.local")" != "#ssenc1 lines "* ]] || ! grep -a -q "^#slot ssh ssh-ed25519 ${KEY2} " "${B}/.env.local"; then
  echo "${0} error: step 64: file >${B}/.env.local< is not encrypted (lines) with the key KEY2=>${KEY2}<, its first lines: >$(head -n 2 "${B}/.env.local" | cut -c 1-90)<"
  exit 1
fi

if [[ "$(head -n 1 "${B}/secrets/token.txt")" != "#ssenc1 lines "* ]] || ! grep -a -q "^#slot ssh ssh-ed25519 ${KEY2} " "${B}/secrets/token.txt"; then
  echo "${0} error: step 64: file >${B}/secrets/token.txt< is not encrypted (lines) with the key KEY2=>${KEY2}<, its first lines: >$(head -n 2 "${B}/secrets/token.txt" | cut -c 1-90)<"
  exit 1
fi

if [[ "$(head -n 1 "${B}/secrets/cert.bin")" != "#ssenc1 blob "* ]] || ! grep -a -q "^#slot ssh ssh-ed25519 ${KEY2} " "${B}/secrets/cert.bin"; then
  echo "${0} error: step 64: file >${B}/secrets/cert.bin< is not encrypted (blob) with the key KEY2=>${KEY2}<, its first lines: >$(head -n 2 "${B}/secrets/cert.bin" | cut -c 1-90)<"
  exit 1
fi

if [[ "$(git -C gits_source log -1 --format=%s)" != *"gits crypt encrypt"* ]]; then
  echo "${0} error: step 64: the last commit of the storage >gits_source< is >$(git -C gits_source log -1 --format=%s)<, expected one with >gits crypt encrypt<"
  exit 1
fi

if [[ -e tmp/ssenc.sock || -e tmp/server.pid ]]; then
  echo "${0} error: step 64: the server was not stopped, directory >tmp< has: >$(ls tmp)<"
  exit 1
fi

echo "=========================== step 65"
echo "crypt status --storage: 4 encrypted files, the fingerprint of key2"

OUT="$(/bin/bash gits.sh crypt status --storage 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 65: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"encrypted: 4, plain: 0, not stored yet: 0"* ]]; then
  echo "${0} error: step 65: the output doesn't have >encrypted: 4, plain: 0, not stored yet: 0<"
  exit 1
fi

if [[ "${OUT}" != *"[${KEY2}]"* ]]; then
  echo "${0} error: step 65: the output doesn't have >[${KEY2}]<"
  exit 1
fi

if [[ "${OUT}" == *"[${KEY}]"* ]]; then
  echo "${0} error: step 65: the output has >[${KEY}]<, it was not supposed to"
  exit 1
fi

echo "=========================== step 66"
echo "the fingerprint of key2"

OUT="$(ssh-keygen -lf keys/key2.pub 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 66: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"${KEY2}"* ]]; then
  echo "${0} error: step 66: the output doesn't have >${KEY2}<"
  exit 1
fi

echo "=========================== step 67"
echo "diff with the key of the demo (the first one): it doesn't open the files -> AUTH"

OUT="$(cd repoa && /bin/bash ../gits.sh diff 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" == "0" ]]; then
  echo "${0} error: step 67: the command ended with exit code 0, but it was supposed to fail"
  exit 1
fi

if [[ "${OUT}" != *"AUTH"* ]]; then
  echo "${0} error: step 67: the output doesn't have >AUTH<"
  exit 1
fi

if [[ -e tmp/ssenc.sock || -e tmp/server.pid ]]; then
  echo "${0} error: step 67: the server was not stopped, directory >tmp< has: >$(ls tmp)<"
  exit 1
fi

echo "=========================== step 68"
echo "diff with key2: in sync"

OUT="$(cd repoa && GITS_ENCRYPTION_SSH_PUBLIC_KEY="${KEY2}" /bin/bash ../gits.sh diff 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 68: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"files are in sync"* ]]; then
  echo "${0} error: step 68: the output doesn't have >files are in sync<"
  exit 1
fi

# ================================================================
# 7. Rekey: another key without decrypting to the storage
# ================================================================

echo "=========================== step 69"
echo "reset_setup.sh: empty storage again, the keys out of the ssh-agent"

/bin/bash reset_setup.sh
STATUS="${?}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 69: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "$(git -C gits_source rev-list --count HEAD 2> /dev/null || echo 0)" != "0" ]]; then
  echo "${0} error: step 69: the storage >gits_source< was supposed to have >0< commits, it has: >$(git -C gits_source log --oneline 2>&1)<"
  exit 1
fi

if ssh-add -l | grep -q -F " ${KEY} "; then
  echo "${0} error: step 69: the key KEY=>${KEY}< is loaded in the ssh-agent, it was not supposed to be"
  exit 1
fi

if ssh-add -l | grep -q -F " ${KEY2} "; then
  echo "${0} error: step 69: the key KEY2=>${KEY2}< is loaded in the ssh-agent, it was not supposed to be"
  exit 1
fi

echo "=========================== step 70"
echo "the keys are loaded again"

ssh-add keys/key keys/key2
STATUS="${?}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 70: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if ! ssh-add -l | grep -q -F " ${KEY} "; then
  echo "${0} error: step 70: the key KEY=>${KEY}< is not loaded in the ssh-agent, it has: >$(ssh-add -l 2>&1)<"
  exit 1
fi

if ! ssh-add -l | grep -q -F " ${KEY2} "; then
  echo "${0} error: step 70: the key KEY2=>${KEY2}< is not loaded in the ssh-agent, it has: >$(ssh-add -l 2>&1)<"
  exit 1
fi

echo "=========================== step 71"
echo "push of repoa with the first key"

(cd repoa && /bin/bash ../gits.sh push --yes)
STATUS="${?}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 71: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "$(git -C gits_source rev-list --count HEAD 2> /dev/null || echo 0)" != "1" ]]; then
  echo "${0} error: step 71: the storage >gits_source< was supposed to have >1< commits, it has: >$(git -C gits_source log --oneline 2>&1)<"
  exit 1
fi

if [[ "$(head -n 1 "${A}/.env")" != "#ssenc1 lines "* ]] || ! grep -a -q "^#slot ssh ssh-ed25519 ${KEY} " "${A}/.env"; then
  echo "${0} error: step 71: file >${A}/.env< is not encrypted (lines) with the key KEY=>${KEY}<, its first lines: >$(head -n 2 "${A}/.env" | cut -c 1-90)<"
  exit 1
fi

echo "=========================== step 72"
echo "push of repob with the first key"

(cd repob && /bin/bash ../gits.sh push --yes)
STATUS="${?}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 72: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "$(git -C gits_source rev-list --count HEAD 2> /dev/null || echo 0)" != "2" ]]; then
  echo "${0} error: step 72: the storage >gits_source< was supposed to have >2< commits, it has: >$(git -C gits_source log --oneline 2>&1)<"
  exit 1
fi

if [[ "$(head -n 1 "${B}/secrets/cert.bin")" != "#ssenc1 blob "* ]] || ! grep -a -q "^#slot ssh ssh-ed25519 ${KEY} " "${B}/secrets/cert.bin"; then
  echo "${0} error: step 72: file >${B}/secrets/cert.bin< is not encrypted (blob) with the key KEY=>${KEY}<, its first lines: >$(head -n 2 "${B}/secrets/cert.bin" | cut -c 1-90)<"
  exit 1
fi

echo "=========================== step 73"
echo "crypt status all: 4 encrypted files with the first key"

OUT="$(/bin/bash gits.sh crypt status all 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 73: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"encrypted: 4, plain: 0, not stored yet: 0"* ]]; then
  echo "${0} error: step 73: the output doesn't have >encrypted: 4, plain: 0, not stored yet: 0<"
  exit 1
fi

if [[ "${OUT}" != *"[${KEY}]"* ]]; then
  echo "${0} error: step 73: the output doesn't have >[${KEY}]<"
  exit 1
fi

if [[ "${OUT}" == *"[${KEY2}]"* ]]; then
  echo "${0} error: step 73: the output has >[${KEY2}]<, it was not supposed to"
  exit 1
fi

echo "=========================== step 74"
echo "rekey without a new key: the server refuses it, nothing changes in the storage"

OUT="$(/bin/bash gits.sh crypt rekey --storage --yes 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" == "0" ]]; then
  echo "${0} error: step 74: the command ended with exit code 0, but it was supposed to fail"
  exit 1
fi

if [[ "${OUT}" != *"GITS_ENCRYPTION_REKEY_SSH_KEY"* ]]; then
  echo "${0} error: step 74: the output doesn't have >GITS_ENCRYPTION_REKEY_SSH_KEY<"
  exit 1
fi

if [[ "$(git -C gits_source rev-list --count HEAD 2> /dev/null || echo 0)" != "2" ]]; then
  echo "${0} error: step 74: the storage >gits_source< was supposed to have >2< commits, it has: >$(git -C gits_source log --oneline 2>&1)<"
  exit 1
fi

if [[ "$(head -n 1 "${A}/.env")" != "#ssenc1 lines "* ]] || ! grep -a -q "^#slot ssh ssh-ed25519 ${KEY} " "${A}/.env"; then
  echo "${0} error: step 74: file >${A}/.env< is not encrypted (lines) with the key KEY=>${KEY}<, its first lines: >$(head -n 2 "${A}/.env" | cut -c 1-90)<"
  exit 1
fi

if [[ -e tmp/ssenc.sock || -e tmp/server.pid ]]; then
  echo "${0} error: step 74: the server was not stopped, directory >tmp< has: >$(ls tmp)<"
  exit 1
fi

echo "=========================== step 75"
echo "rekey with the new key, without --yes: only the list"

OUT="$(GITS_ENCRYPTION_REKEY_SSH_KEY="${KEY2}" /bin/bash gits.sh crypt rekey --storage 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "1" ]]; then
  echo "${0} error: step 75: the command ended with exit code >${STATUS}<, expected >1<"
  exit 1
fi

if [[ "${OUT}" != *"would change in the storage"* ]]; then
  echo "${0} error: step 75: the output doesn't have >would change in the storage<"
  exit 1
fi

if [[ "$(git -C gits_source rev-list --count HEAD 2> /dev/null || echo 0)" != "2" ]]; then
  echo "${0} error: step 75: the storage >gits_source< was supposed to have >2< commits, it has: >$(git -C gits_source log --oneline 2>&1)<"
  exit 1
fi

if [[ "$(head -n 1 "${A}/.env")" != "#ssenc1 lines "* ]] || ! grep -a -q "^#slot ssh ssh-ed25519 ${KEY} " "${A}/.env"; then
  echo "${0} error: step 75: file >${A}/.env< is not encrypted (lines) with the key KEY=>${KEY}<, its first lines: >$(head -n 2 "${A}/.env" | cut -c 1-90)<"
  exit 1
fi

echo "=========================== step 76"
echo "rekey --yes: every file is opened with the first key and stored with key2, in ONE commit"

BEFORE="$(tail -n +3 "${A}/.env")"
OUT="$(GITS_ENCRYPTION_REKEY_SSH_KEY="${KEY2}" /bin/bash gits.sh crypt rekey --storage --yes 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 76: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"4 files changed in the storage"* ]]; then
  echo "${0} error: step 76: the output doesn't have >4 files changed in the storage<"
  exit 1
fi

if [[ "$(git -C gits_source rev-list --count HEAD 2> /dev/null || echo 0)" != "3" ]]; then
  echo "${0} error: step 76: the storage >gits_source< was supposed to have >3< commits, it has: >$(git -C gits_source log --oneline 2>&1)<"
  exit 1
fi

if [[ "$(git -C gits_source log -1 --format=%s)" != *"gits crypt rekey"* ]]; then
  echo "${0} error: step 76: the last commit of the storage >gits_source< is >$(git -C gits_source log -1 --format=%s)<, expected one with >gits crypt rekey<"
  exit 1
fi

if [[ "$(head -n 1 "${A}/.env")" != "#ssenc1 lines "* ]] || ! grep -a -q "^#slot ssh ssh-ed25519 ${KEY2} " "${A}/.env"; then
  echo "${0} error: step 76: file >${A}/.env< is not encrypted (lines) with the key KEY2=>${KEY2}<, its first lines: >$(head -n 2 "${A}/.env" | cut -c 1-90)<"
  exit 1
fi

if [[ "$(head -n 1 "${B}/.env.local")" != "#ssenc1 lines "* ]] || ! grep -a -q "^#slot ssh ssh-ed25519 ${KEY2} " "${B}/.env.local"; then
  echo "${0} error: step 76: file >${B}/.env.local< is not encrypted (lines) with the key KEY2=>${KEY2}<, its first lines: >$(head -n 2 "${B}/.env.local" | cut -c 1-90)<"
  exit 1
fi

if [[ "$(head -n 1 "${B}/secrets/token.txt")" != "#ssenc1 lines "* ]] || ! grep -a -q "^#slot ssh ssh-ed25519 ${KEY2} " "${B}/secrets/token.txt"; then
  echo "${0} error: step 76: file >${B}/secrets/token.txt< is not encrypted (lines) with the key KEY2=>${KEY2}<, its first lines: >$(head -n 2 "${B}/secrets/token.txt" | cut -c 1-90)<"
  exit 1
fi

if [[ "$(head -n 1 "${B}/secrets/cert.bin")" != "#ssenc1 blob "* ]] || ! grep -a -q "^#slot ssh ssh-ed25519 ${KEY2} " "${B}/secrets/cert.bin"; then
  echo "${0} error: step 76: file >${B}/secrets/cert.bin< is not encrypted (blob) with the key KEY2=>${KEY2}<, its first lines: >$(head -n 2 "${B}/secrets/cert.bin" | cut -c 1-90)<"
  exit 1
fi

if [[ "$(tail -n +3 "${A}/.env")" == "${BEFORE}" ]]; then
  echo "${0} error: step 76: rekey was supposed to encrypt the content of >${A}/.env< again (new data key), but its content lines are the same as before"
  exit 1
fi

if [[ -e tmp/ssenc.sock || -e tmp/server.pid ]]; then
  echo "${0} error: step 76: the server was not stopped, directory >tmp< has: >$(ls tmp)<"
  exit 1
fi

echo "=========================== step 77"
echo "crypt status --storage: key2 everywhere"

OUT="$(/bin/bash gits.sh crypt status --storage 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 77: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"encrypted: 4, plain: 0, not stored yet: 0"* ]]; then
  echo "${0} error: step 77: the output doesn't have >encrypted: 4, plain: 0, not stored yet: 0<"
  exit 1
fi

if [[ "${OUT}" != *"[${KEY2}]"* ]]; then
  echo "${0} error: step 77: the output doesn't have >[${KEY2}]<"
  exit 1
fi

if [[ "${OUT}" == *"[${KEY}]"* ]]; then
  echo "${0} error: step 77: the output has >[${KEY}]<, it was not supposed to"
  exit 1
fi

echo "=========================== step 78"
echo "diff with the first key: it is out -> AUTH"

OUT="$(cd repoa && /bin/bash ../gits.sh diff 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" == "0" ]]; then
  echo "${0} error: step 78: the command ended with exit code 0, but it was supposed to fail"
  exit 1
fi

if [[ "${OUT}" != *"AUTH"* ]]; then
  echo "${0} error: step 78: the output doesn't have >AUTH<"
  exit 1
fi

echo "=========================== step 79"
echo "diff with key2: in sync, the content was not changed by the rekey"

OUT="$(cd repoa && GITS_ENCRYPTION_SSH_PUBLIC_KEY="${KEY2}" /bin/bash ../gits.sh diff 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 79: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"files are in sync"* ]]; then
  echo "${0} error: step 79: the output doesn't have >files are in sync<"
  exit 1
fi

echo "=========================== step 80"
echo "the last commit of the storage before the rewrap"

OUT="$( (git -C gits_source log --oneline | head -n 1) 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${OUT}" != *"gits crypt rekey"* ]]; then
  echo "${0} error: step 80: the output doesn't have >gits crypt rekey<"
  exit 1
fi

echo "=========================== step 81"
echo "rekey --rewrap-only of repoa back to the first key: only the key line changes"

BEFORE="$(tail -n +3 "${A}/.env")"
(cd repoa && GITS_ENCRYPTION_SSH_PUBLIC_KEY="${KEY2}" GITS_ENCRYPTION_REKEY_SSH_KEY="${KEY}" /bin/bash ../gits.sh crypt rekey --rewrap-only --yes)
STATUS="${?}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 81: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "$(git -C gits_source rev-list --count HEAD 2> /dev/null || echo 0)" != "4" ]]; then
  echo "${0} error: step 81: the storage >gits_source< was supposed to have >4< commits, it has: >$(git -C gits_source log --oneline 2>&1)<"
  exit 1
fi

if [[ "$(git -C gits_source log -1 --format=%s)" != *"gits crypt rekey --rewrap-only"* ]]; then
  echo "${0} error: step 81: the last commit of the storage >gits_source< is >$(git -C gits_source log -1 --format=%s)<, expected one with >gits crypt rekey --rewrap-only<"
  exit 1
fi

if [[ "$(head -n 1 "${A}/.env")" != "#ssenc1 lines "* ]] || ! grep -a -q "^#slot ssh ssh-ed25519 ${KEY} " "${A}/.env"; then
  echo "${0} error: step 81: file >${A}/.env< is not encrypted (lines) with the key KEY=>${KEY}<, its first lines: >$(head -n 2 "${A}/.env" | cut -c 1-90)<"
  exit 1
fi

if [[ "$(head -n 1 "${B}/.env.local")" != "#ssenc1 lines "* ]] || ! grep -a -q "^#slot ssh ssh-ed25519 ${KEY2} " "${B}/.env.local"; then
  echo "${0} error: step 81: file >${B}/.env.local< is not encrypted (lines) with the key KEY2=>${KEY2}<, its first lines: >$(head -n 2 "${B}/.env.local" | cut -c 1-90)<"
  exit 1
fi

if [[ "$(tail -n +3 "${A}/.env")" != "${BEFORE}" ]]; then
  echo "${0} error: step 81: rekey --rewrap-only was supposed to change only the key line of >${A}/.env<, but its content lines changed too"
  exit 1
fi

echo "=========================== step 82"
echo "that commit: one file, one line changed"

OUT="$(git -C gits_source show --stat HEAD 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 82: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"1 file changed, 1 insertion(+), 1 deletion(-)"* ]]; then
  echo "${0} error: step 82: the output doesn't have >1 file changed, 1 insertion(+), 1 deletion(-)<"
  exit 1
fi

if [[ "${OUT}" != *"git@github.com:demo__repoa.git/.env"* ]]; then
  echo "${0} error: step 82: the output doesn't have >git@github.com:demo__repoa.git/.env<"
  exit 1
fi

echo "=========================== step 83"
echo "diff with the first key: it opens repoa again"

OUT="$(cd repoa && /bin/bash ../gits.sh diff 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 83: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"files are in sync"* ]]; then
  echo "${0} error: step 83: the output doesn't have >files are in sync<"
  exit 1
fi

echo "=========================== step 84"
echo "crypt status --storage: repoa has the first key, repob has key2"

OUT="$(/bin/bash gits.sh crypt status --storage 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 84: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"git@github.com:demo__repoa.git/.env  [${KEY}]"* ]]; then
  echo "${0} error: step 84: the output doesn't have >git@github.com:demo__repoa.git/.env  [${KEY}]<"
  exit 1
fi

if [[ "${OUT}" != *"git@github.com:demo__repob.git/.env.local  [${KEY2}]"* ]]; then
  echo "${0} error: step 84: the output doesn't have >git@github.com:demo__repob.git/.env.local  [${KEY2}]<"
  exit 1
fi

if [[ "${OUT}" != *"git@github.com:demo__repob.git/secrets/cert.bin  [${KEY2}]"* ]]; then
  echo "${0} error: step 84: the output doesn't have >git@github.com:demo__repob.git/secrets/cert.bin  [${KEY2}]<"
  exit 1
fi

# ================================================================
# 8. How it is wired: a start which fails
# ================================================================

echo "=========================== step 85"
echo "a start which fails (a fingerprint of no key): gits stops before doing anything"

OUT="$(cd repoa && GITS_ENCRYPTION_SSH_PUBLIC_KEY="SHA256:nosuchkey" /bin/bash ../gits.sh diff 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "1" ]]; then
  echo "${0} error: step 85: the command ended with exit code >${STATUS}<, expected >1<"
  exit 1
fi

if [[ "${OUT}" != *"key SHA256:nosuchkey is not loaded in ssh-agent"* ]]; then
  echo "${0} error: step 85: the output doesn't have >key SHA256:nosuchkey is not loaded in ssh-agent<"
  exit 1
fi

# only with the server: gits_combined has no GITS_START
if [[ "${COMBINED}" == "0" && "${OUT}" != *"GITS_START"* ]]; then
  echo "${0} error: step 85: the output doesn't have >GITS_START<"
  exit 1
fi

if [[ "$(git -C gits_source rev-list --count HEAD 2> /dev/null || echo 0)" != "4" ]]; then
  echo "${0} error: step 85: the storage >gits_source< was supposed to have >4< commits, it has: >$(git -C gits_source log --oneline 2>&1)<"
  exit 1
fi

echo "=========================== step 86"
echo "and stop.sh still ran: tmp is empty"

# a step of the server: not for gits_combined, which has none
if [[ "${COMBINED}" == "1" ]]; then
  echo "skipped: gits_combined has no server"
else

  OUT="$(ls tmp 2>&1)"
  STATUS="${?}"
  echo "${OUT}"

  if [[ "${STATUS}" != "0" ]]; then
    echo "${0} error: step 86: the command ended with exit code >${STATUS}<, expected >0<"
    exit 1
  fi

  if [[ -n "${OUT}" ]]; then
    echo "${0} error: step 86: directory >tmp< was supposed to be empty, it has >${OUT}<"
    exit 1
  fi

fi

echo "=========================== step 87"
echo "the key taken out of the ssh-agent (ssh-add -d takes the public key file)"

ssh-add -d keys/key.pub
STATUS="${?}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 87: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if ssh-add -l | grep -q -F " ${KEY} "; then
  echo "${0} error: step 87: the key KEY=>${KEY}< is loaded in the ssh-agent, it was not supposed to be"
  exit 1
fi

if ! ssh-add -l | grep -q -F " ${KEY2} "; then
  echo "${0} error: step 87: the key KEY2=>${KEY2}< is not loaded in the ssh-agent, it has: >$(ssh-add -l 2>&1)<"
  exit 1
fi

echo "=========================== step 88"
echo "the same error as with a key which was never loaded"

OUT="$(cd repoa && /bin/bash ../gits.sh diff 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" == "0" ]]; then
  echo "${0} error: step 88: the command ended with exit code 0, but it was supposed to fail"
  exit 1
fi

if [[ "${OUT}" != *"key ${KEY} is not loaded in ssh-agent"* ]]; then
  echo "${0} error: step 88: the output doesn't have >key ${KEY} is not loaded in ssh-agent<"
  exit 1
fi

if [[ -e tmp/ssenc.sock || -e tmp/server.pid ]]; then
  echo "${0} error: step 88: the server was not stopped, directory >tmp< has: >$(ls tmp)<"
  exit 1
fi

echo "=========================== step 89"
echo "the key back in"

ssh-add keys/key
STATUS="${?}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 89: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if ! ssh-add -l | grep -q -F " ${KEY} "; then
  echo "${0} error: step 89: the key KEY=>${KEY}< is not loaded in the ssh-agent, it has: >$(ssh-add -l 2>&1)<"
  exit 1
fi

echo "=========================== step 90"
echo "and everything works again"

OUT="$(cd repoa && /bin/bash ../gits.sh diff 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 90: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ "${OUT}" != *"files are in sync"* ]]; then
  echo "${0} error: step 90: the output doesn't have >files are in sync<"
  exit 1
fi

if [[ -e tmp/ssenc.sock || -e tmp/server.pid ]]; then
  echo "${0} error: step 90: the server was not stopped, directory >tmp< has: >$(ls tmp)<"
  exit 1
fi

# ================================================================
# 9. Cleaning
# ================================================================

echo "=========================== step 91"
echo "the keys of the demo out of the ssh-agent"

ssh-add -d keys/key.pub keys/key2.pub
STATUS="${?}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 91: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if ssh-add -l | grep -q -F " ${KEY} "; then
  echo "${0} error: step 91: the key KEY=>${KEY}< is loaded in the ssh-agent, it was not supposed to be"
  exit 1
fi

if ssh-add -l | grep -q -F " ${KEY2} "; then
  echo "${0} error: step 91: the key KEY2=>${KEY2}< is loaded in the ssh-agent, it was not supposed to be"
  exit 1
fi

echo "=========================== step 92"
echo "ssh-add -l: only your own keys"

OUT="$(ssh-add -l 2>&1)"
STATUS="${?}"
echo "${OUT}"

if [[ "${OUT}" == *"gits-os-agent-demo-key"* ]]; then
  echo "${0} error: step 92: the output has >gits-os-agent-demo-key<, it was not supposed to"
  exit 1
fi

echo "=========================== step 93"
echo "stop.sh: nothing is running"

/bin/bash stop.sh
STATUS="${?}"

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: step 93: the command ended with exit code >${STATUS}<, expected >0<"
  exit 1
fi

if [[ -e tmp/ssenc.sock || -e tmp/server.pid ]]; then
  echo "${0} error: step 93: the server was not stopped, directory >tmp< has: >$(ls tmp)<"
  exit 1
fi

echo "==========================="
echo "all 93 steps passed (GITS_BINARY=${GITS_BINARY})"
