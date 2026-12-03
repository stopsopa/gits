#
# The env file .git/.env: variables of gits defined for one project win over what the shell
# exports (the role of ~/.zshrc is played here by "export GITS_SOURCE" of tests/_lib.sh).
#
# The variable which is followed: GITS_SOURCE. The shell says ${WORK}/GITS_SOURCE, the file says
# ${WORK}/other: where a push lands shows which one gits worked with.
#
# What is tested, in this order:
#
#   1. no env file: no line about it, the push lands in the storage of the shell
#   2. .git/.env defines GITS_SOURCE: the first line of a command says which file was imported,
#      and the push lands in the storage of the file
#   3. the same from a subdirectory of the repository
#   4. --env: stdout is exactly the lines, stderr exactly the line "# ...". --env export, and
#      eval of it gives the value back
#   5. --help: the line "Here: ...", and shell / env file / used by gits of the variable
#   6. other commands start with the line; commands whose stdout is data (find, list, url,
#      isinsync) have it on stderr; --version is still one line
#   7. .git/.env AND .env: only .git/.env counts, nothing is taken from .env
#   8. an empty value in the file switches the variable of the shell off
#   9. a script gits starts (a lifecycle event defined in the file), and a gits started by that
#      script, see the value of the file
#  10. --env with a wrong argument: an error, exit code 1
#  11. gits ... | head -n 1: no panic message when the reader closes the pipe
#
# The test directory is inside of the repository of gits: tests/_lib.sh sets
# GIT_CEILING_DIRECTORIES, so an env file of the developer above it can't be found, and it
# unsets every variable of gits of the developer.
#
# Needs: the compiled binary (/bin/bash compile.sh).
#
# /bin/bash tests/test021/test.sh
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

# Remove what the previous run of this test left in tests/testNNN/tmp.
if [[ -d "${_DIR}/tmp" ]]; then
  chmod -R u+w "${_DIR}/tmp"
  rm -rf "${_DIR}/tmp"
fi

# Shared setup, see tests/_lib.sh. It defines GITS_SOURCE and unsets every other variable of gits.
# The testing library: function "test" and the result at the end of the script
source "${_DIR}/../../bash/test.sh" "${0}"

# What the tests of gits share (not the library): the isolated place ${WORK} and the helpers
source "${_DIR}/../_lib.sh"


# the second storage: the one the env file will name
OTHER="${WORK}/other"
git init -q "${OTHER}"
git -C "${OTHER}" config receive.denyCurrentBranch updateInstead

function other_commits {
  git -C "${OTHER}" rev-list --count --all 2> /dev/null || echo 0
}

REPO="${WORK}/repo"
project "${REPO}" "git@github.com:tmp/repo.git"
mkdir -p "${REPO}/sub"
echo "content" > "${REPO}/file.txt"
cat <<'EEE' > "${REPO}/.git/gits.sh"
GITS_TARGETDIR="git@github.com:tmp__repo.git"
GITS_LIST=(
    "../file.txt::$GITS_TARGETDIR/file.txt"
)
EEE

ENVFILE="${REPO}/.git/.env"

# ---------- 1. no env file ----------

# Nothing is said about an env file, and the push goes where the shell says:
# one commit in ${GITS_SOURCE}, none in ${OTHER}.
COMMAND='cd "${REPO}" && gits push --yes 2>&1 | has "found and imported" "env file"; echo "shell storage: $(storage_commits), other: $(other_commits)"'
EXPECTED_STDOUT="shell storage: 1, other: 0"
EXPECTED_STDERR=""
EXPECTED_CODE="0"
test "no env file: nothing said, the value of the shell is used"

# ---------- 2. .git/.env wins over the shell ----------

cat <<EEE > "${ENVFILE}"
# variables of gits for this project only
GITS_SOURCE=${OTHER}
NOT_OF_GITS=ignored
EEE

# The first line of the command names the file and the variable. The push lands in ${OTHER}.
COMMAND='cd "${REPO}" && gits push --yes 2> /dev/null | sed -n 1p; echo "shell storage: $(storage_commits), other: $(other_commits)"'
EXPECTED_STDOUT="${ENVFILE} found and imported: GITS_SOURCE
shell storage: 1, other: 1"
EXPECTED_STDERR=""
EXPECTED_CODE="0"
test ".git/.env: said in the first line, its value is the one gits works with"

# ---------- 3. from a subdirectory ----------

# gits itself has to be started in the root of a project, so the command fails here, but the
# file of the root of the repository was found: the first line, and --env.
COMMAND='cd "${REPO}/sub" && gits diff 2> /dev/null | sed -n 1p; gits --env 2> /dev/null'
EXPECTED_STDOUT="${ENVFILE} found and imported: GITS_SOURCE
GITS_SOURCE=${OTHER}"
EXPECTED_STDERR=""
EXPECTED_CODE="0"
test "from a subdirectory: the file of the root of the repository"

# ---------- 4. --env ----------

COMMAND='cd "${REPO}" && gits --env'
EXPECTED_STDOUT="GITS_SOURCE=${OTHER}"
EXPECTED_STDERR="# ${ENVFILE} found and imported: GITS_SOURCE"
EXPECTED_CODE="0"
test "--env: stdout only the lines, stderr the line about the file"

COMMAND='cd "${REPO}" && gits --env export'
EXPECTED_STDOUT="export GITS_SOURCE=${OTHER}"
EXPECTED_STDERR="# ${ENVFILE} found and imported: GITS_SOURCE"
EXPECTED_CODE="0"
test "--env export"

# eval in a shell which has another value: the one of the file comes back
COMMAND='cd "${REPO}" && (eval "$(gits --env export 2> /dev/null)"; /bin/bash -c "echo \">\${GITS_SOURCE}<\"")'
EXPECTED_STDOUT=">${OTHER}<"
EXPECTED_STDERR=""
EXPECTED_CODE="0"
test "eval of --env export gives the value of the file"

# ---------- 5. --help ----------

# The block of the variable has one more line, named after the env file: ".git/.env". "shell" is what the shell had before.
COMMAND='cd "${REPO}" && gits --help | grep "^  Here: "; gits --help | grep -A 6 "^GITS_SOURCE:" | tail -n 4'
EXPECTED_STDOUT="  Here: ${ENVFILE} found and imported: GITS_SOURCE
    default       : ><
    shell         : >${GITS_SOURCE}<
    .git/.env     : >${OTHER}<
    used by gits  : >${OTHER}<"
EXPECTED_STDERR=""
EXPECTED_CODE="0"
test "--help: Here, and shell / .git/.env / used by gits"

# a variable the file doesn't have: the line is there too, empty; and no line is called "env file"
COMMAND='cd "${REPO}" && gits --help | sed -n "/^GITS_SHELL:/,/used by gits/p" | tail -n 2 | head -n 1; gits --help | grep -c "^    env file  "'
EXPECTED_STDOUT="    .git/.env     : ><
0"
EXPECTED_STDERR=""
EXPECTED_CODE="1"
test "--help: every variable has the line .git/.env, empty when the file doesn't define it"

# ---------- 6. the other commands ----------

LINE="${ENVFILE} found and imported: GITS_SOURCE"

COMMAND='cd "${REPO}" && for C in state diff "pull --yes" events "crypt status" nonsense; do gits ${C} 2> /dev/null | sed -n 1p; done'
EXPECTED_STDOUT="${LINE}
${LINE}
${LINE}
${LINE}
${LINE}
${LINE}"
EXPECTED_STDERR=""
# exit code 1: the last gits of the pipe failed (set -o pipefail of tests/_lib.sh), only its lines matter here
EXPECTED_CODE="1"
test "state, diff, pull, events, crypt, an unknown command: the first line of stdout"

# stdout of these is data for another program: the line is the first one of stderr, and not on stdout
COMMAND='cd "${REPO}" && for C in find list url isinsync; do gits ${C} 2>&1 > /dev/null | sed -n 1p; gits ${C} 2> /dev/null | grep -c "found and imported"; done'
EXPECTED_STDOUT="${LINE}
0
${LINE}
0
${LINE}
0
${LINE}
0"
EXPECTED_STDERR=""
# exit code 1: the last gits of the pipe failed (set -o pipefail of tests/_lib.sh), only its lines matter here
EXPECTED_CODE="1"
test "find, list, url, isinsync: the line on stderr, stdout stays data"

# gits --update of an installed gits compares this stdout with one exact line
COMMAND='cd "${REPO}" && gits --version 2> /dev/null'
EXPECTED_STDOUT="gits dev"
EXPECTED_STDERR=""
EXPECTED_CODE="0"
test "--version is still one line"

# ---------- 7. .git/.env and .env ----------

# The first file which exists is the one: .env is not looked at, also for a variable which
# .git/.env doesn't have (GITS_SHELL).
cat <<EEE > "${REPO}/.env"
GITS_SOURCE=${WORK}/from-dot-env
GITS_SHELL=/bin/sh
EEE

COMMAND='cd "${REPO}" && gits --env'
EXPECTED_STDOUT="GITS_SOURCE=${OTHER}"
EXPECTED_STDERR="# ${ENVFILE} found and imported: GITS_SOURCE"
EXPECTED_CODE="0"
test ".git/.env and .env: only .git/.env counts"

rm "${REPO}/.env"

# ---------- 8. an empty value switches the variable off ----------

cat <<EEE > "${ENVFILE}"
GITS_SOURCE=
EEE

# The shell still exports GITS_SOURCE, but for gits it is not defined now: nothing to list,
# and a command says that the required variable is missing.
COMMAND='cd "${REPO}" && echo ">${GITS_SOURCE:+the shell has it}<"; gits --env; gits diff 2>&1 | has "env var GITS_SOURCE is not defined or empty"'
EXPECTED_STDOUT=">the shell has it<
env var GITS_SOURCE is not defined or empty"
EXPECTED_STDERR="# ${ENVFILE} found and imported: GITS_SOURCE"
# exit code 1: the last gits of the pipe failed (set -o pipefail of tests/_lib.sh), only its lines matter here
EXPECTED_CODE="1"
test "an empty value in the file: the variable of the shell is switched off"

COMMAND='cd "${REPO}" && gits --help | grep -A 6 "^GITS_SOURCE:" | tail -n 3'
EXPECTED_STDOUT="    shell         : >${GITS_SOURCE}<
    .git/.env     : ><
    used by gits  : >MISSING (required)<"
EXPECTED_STDERR=""
EXPECTED_CODE="0"
test "an empty value in the file: --help"

# ---------- 9. what gits starts sees the value of the file ----------

# A lifecycle script defined in the file (so the variable of an event is taken from it too).
# The script is a child process of gits: it sees GITS_SOURCE of the file. The gits it starts
# (in another directory, where there is no env file) inherits it as well.
mkdir -p "${WORK}/scripts" "${WORK}/elsewhere"
LOG="${WORK}/script.log"
cat <<EEE > "${WORK}/scripts/start.sh"
echo "the script sees: >\${GITS_SOURCE}<" >> "${LOG}"
cd "${WORK}/elsewhere"
"${BIN}" --env 2>> "${LOG}" | grep "^GITS_SOURCE=" >> "${LOG}"
EEE
cat <<EEE > "${ENVFILE}"
GITS_SOURCE=${OTHER}
GITS_DIFF_START="${WORK}/scripts/start.sh"
EEE

COMMAND='cd "${REPO}" && gits diff 2> /dev/null | sed -n 1p; cat "${LOG}"'
EXPECTED_STDOUT="${ENVFILE} found and imported: GITS_SOURCE, GITS_DIFF_START
the script sees: >${OTHER}<
# no env file (.git/.env, .env): only what the shell defines
GITS_SOURCE=${OTHER}"
EXPECTED_STDERR=""
EXPECTED_CODE="0"
test "a script started by gits, and the gits it starts, see the value of the file"

cat <<EEE > "${ENVFILE}"
GITS_SOURCE=${OTHER}
EEE

# ---------- 10. a wrong argument ----------

COMMAND='cd "${REPO}" && gits --env exports'
EXPECTED_STDOUT=""
EXPECTED_STDERR="gits error: --env takes nothing or 'export': gits --env, gits --env export"
EXPECTED_CODE="1"
test "--env with a wrong argument"

# ---------- 11. a closed pipe ----------

# head takes one line and closes the pipe while gits still prints (the help has hundreds of
# lines): no "panicked at ... Broken pipe" on stderr.
COMMAND='cd "${REPO}" && gits --help 2>&1 | head -n 2 | tail -n 1 | cut -d " " -f 1-2; gits --help | head -n 1 > /dev/null'
EXPECTED_STDOUT="gits dev"
EXPECTED_STDERR=""
EXPECTED_CODE="0"
test "gits ... | head: no panic message"
