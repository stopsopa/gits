#
# The env file .env in the root of a repository (no .git/.env there): the fallback for people
# who keep one. Its variables of gits win over what the shell exports, like the ones of
# .git/.env (tests/test021).
#
# The variable which is followed: GITS_SOURCE. The shell says ${WORK}/GITS_SOURCE, the file says
# ${WORK}/other: where a push lands shows which one gits worked with.
#
# What is tested, in this order:
#
#   1. .env with the variable among other things of a project: imported, said in the first
#      line, wins over the shell; the same from a subdirectory
#   2. --env lists only the variables of gits, nothing else of that file
#   3. the format: export, double quotes, single quotes, a comment after a value, a name twice,
#      nothing is expanded
#   4. a .env with nothing of gits in it: no line at the commands, the shell is used, --env says
#      on stderr that the file was found
#   5. a .env tracked by git: NOT read, the message is printed, the value of the shell is used.
#      The same lines in .git/.env are used
#   6. a directory which is not a repository: its .env is read
#
# The test directory is inside of the repository of gits: tests/_lib.sh sets
# GIT_CEILING_DIRECTORIES, so an env file of the developer above it can't be found, and it
# unsets every variable of gits of the developer.
#
# Needs: the compiled binary (/bin/bash compile.sh).
#
# /bin/bash tests/test022/test.sh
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

ENVFILE="${REPO}/.env"

# ---------- 1. .env wins over the shell ----------

# the .env of a project: mostly things which are not for gits
cat <<EEE > "${ENVFILE}"
# the application
DATABASE_URL=postgres://localhost/app
PORT=3000

GITS_SOURCE=${OTHER}
API_KEY="not for gits"
EEE

COMMAND='cd "${REPO}" && gits push --yes 2> /dev/null | sed -n 1p; echo "shell storage: $(storage_commits), other: $(other_commits)"'
EXPECTED_STDOUT="${ENVFILE} found and imported: GITS_SOURCE
shell storage: 0, other: 1"
EXPECTED_STDERR=""
EXPECTED_CODE="0"
test ".env: said in the first line, its value is the one gits works with"

COMMAND='cd "${REPO}/sub" && gits diff 2> /dev/null | sed -n 1p'
EXPECTED_STDOUT="${ENVFILE} found and imported: GITS_SOURCE"
EXPECTED_STDERR=""
# exit code 1: the last gits of the pipe failed (set -o pipefail of tests/_lib.sh), only its lines matter here
EXPECTED_CODE="1"
test "from a subdirectory: the file of the root of the repository"

# ---------- 2. --env: only the variables of gits ----------

COMMAND='cd "${REPO}" && gits --env; cd sub && gits --env export 2> /dev/null'
EXPECTED_STDOUT="GITS_SOURCE=${OTHER}
export GITS_SOURCE=${OTHER}"
EXPECTED_STDERR="# ${ENVFILE} found and imported: GITS_SOURCE"
EXPECTED_CODE="0"
test "--env: nothing else of the file"

# ---------- 3. the format ----------

# What each line shows:
#   GITS_SOURCE          export in front is allowed
#   GITS_SHELL           without quotes: ends at " #", spaces around are removed
#   GITS_TEMPLATE        nothing is expanded: no shell reads the file
#   GITS_PUSH_END        double quotes: \" and \\ inside
#   GITS_PULL_END        single quotes: nothing inside is special
#   GITS_DIFF_END        twice: the last one counts (listed at the place of the first)
#   GITS_URL_END         a quote which is not closed: not a line, skipped
cat <<'EEE' > "${ENVFILE}"
# a comment
export GITS_SOURCE=/storage/of/the/file
GITS_SHELL=   /bin/sh      # a comment after a value
GITS_TEMPLATE=${HOME}/template.sh $(date)
GITS_PUSH_END="/bin/bash \"my scripts/end.sh\" \\ #not a comment"
GITS_PULL_END='single $quoted #value'
GITS_DIFF_END=first
GITS_DIFF_END=second
GITS_URL_END="not closed
not a line at all
  # an indented comment
EEE

COMMAND='cd "${REPO}" && gits --env'
EXPECTED_STDOUT="GITS_SOURCE=/storage/of/the/file
GITS_SHELL=/bin/sh
GITS_TEMPLATE='\${HOME}/template.sh \$(date)'
GITS_DIFF_END=second
GITS_PUSH_END='/bin/bash \"my scripts/end.sh\" \\ #not a comment'
GITS_PULL_END='single \$quoted #value'"
EXPECTED_STDERR="# ${ENVFILE} found and imported: GITS_SOURCE, GITS_SHELL, GITS_TEMPLATE, GITS_PUSH_END, GITS_PULL_END, GITS_DIFF_END"
EXPECTED_CODE="0"
test "the format: export, comments, quotes, a name twice, nothing expanded"

# ---------- 4. a .env with nothing of gits ----------

cat <<EEE > "${ENVFILE}"
DATABASE_URL=postgres://localhost/app
PORT=3000
EEE

# No line at a command (the file changed nothing), the push lands in the storage of the shell.
# --env still says that the file is there.
COMMAND='cd "${REPO}" && gits push --yes 2>&1 | has "found" "env file"; echo "shell storage: $(storage_commits), other: $(other_commits)"; gits --env'
EXPECTED_STDOUT="shell storage: 1, other: 1
GITS_SOURCE=${GITS_SOURCE}"
EXPECTED_STDERR="# ${ENVFILE} found, nothing in it is a variable of gits"
EXPECTED_CODE="0"
test "a .env with nothing of gits: nothing said at a command, the shell is used"

# ---------- 5. a .env which git tracks ----------

cat <<EEE > "${ENVFILE}"
PORT=3000
GITS_SOURCE=${OTHER}
GITS_PUSH_START=/a/script/of/somebody/else.sh
EEE
git -C "${REPO}" add .env

REFUSED="${ENVFILE} is tracked by git: it is NOT read (a file which comes with a clone must not configure gits). Use .git/.env"

# Such a file arrives with git clone: it must not make gits run a script. Not read, said in the
# first line, the value of the shell is used (and the script of the file is not registered).
COMMAND='cd "${REPO}" && gits diff 2> /dev/null | sed -n 1p; gits --env; gits --help | grep "^  Here: "'
EXPECTED_STDOUT="${REFUSED}
GITS_SOURCE=${GITS_SOURCE}
  Here: ${REFUSED}"
EXPECTED_STDERR="# ${REFUSED}"
EXPECTED_CODE="0"
test "a tracked .env is not read"

# a tracked .env without a variable of gits: nothing to refuse, nothing said
cat <<EEE > "${ENVFILE}"
PORT=3000
EEE
COMMAND='cd "${REPO}" && gits diff 2>&1 | has "tracked"; gits --env'
EXPECTED_STDOUT="GITS_SOURCE=${GITS_SOURCE}"
EXPECTED_STDERR="# ${ENVFILE} found, nothing in it is a variable of gits"
EXPECTED_CODE="0"
test "a tracked .env with nothing of gits: nothing said"

# The same lines in .git/.env: that file can't come with a clone, it is used.
cat <<EEE > "${ENVFILE}"
PORT=3000
GITS_SOURCE=${OTHER}
EEE
cp "${ENVFILE}" "${REPO}/.git/.env"

COMMAND='cd "${REPO}" && gits diff 2> /dev/null | sed -n 1p; gits --env'
EXPECTED_STDOUT="${REPO}/.git/.env found and imported: GITS_SOURCE
GITS_SOURCE=${OTHER}"
EXPECTED_STDERR="# ${REPO}/.git/.env found and imported: GITS_SOURCE"
EXPECTED_CODE="0"
test "the same lines in .git/.env are used"

# ---------- 6. not a repository ----------

# Outside of a repository only ./.env of the current directory is looked at (not the one of
# a directory above).
mkdir -p "${WORK}/plain/deeper"
cat <<EEE > "${WORK}/plain/.env"
GITS_SOURCE=/storage/for/plain
EEE

COMMAND='cd "${WORK}/plain" && gits --env; gits state 2> /dev/null | sed -n 1p; cd deeper && gits --env 2>&1'
EXPECTED_STDOUT="GITS_SOURCE=/storage/for/plain
${WORK}/plain/.env found and imported: GITS_SOURCE
# no env file (.git/.env, .env): only what the shell defines
GITS_SOURCE=${GITS_SOURCE}"
EXPECTED_STDERR="# ${WORK}/plain/.env found and imported: GITS_SOURCE"
EXPECTED_CODE="0"
test "not a repository: ./.env is read"
