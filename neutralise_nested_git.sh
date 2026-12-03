
# Purpose:
#   Running the tests and the examples of this project leaves many git repositories
#   inside of it (tests/test*/tmp/..., examples/*/repoa, s/..., __linked/STOPSOPA__encrypt ...).
#   This script makes them look like NOT git repositories: every nested directory ".git"
#   is renamed to "_.git". Nothing is deleted, the content of the directories is not touched.
#
#   The main repository (.git next to this script) is never touched and never searched.
#   Only DIRECTORIES named .git are renamed: a FILE named .git (that is how a submodule
#   or a git worktree points to its repository) is left alone.
#
# Usage (from any directory, it always works on the directory this script is in):
#
#   /bin/bash neutralise_nested_git.sh              # rename every nested .git -> _.git
#   /bin/bash neutralise_nested_git.sh --dry-run    # only list what would be renamed
#   /bin/bash neutralise_nested_git.sh --restore    # the way back: every nested _.git -> .git
#   /bin/bash neutralise_nested_git.sh --restore --dry-run
#
# Other:
#   - when the target name already exists next to the source (.git and _.git in the same
#     directory) that one is skipped and the script ends with exit code 1 after processing the rest
#   - safe to run again: second run finds nothing to rename
#   - __linked/STOPSOPA__encrypt, when it is a clone made by compile_combined.sh (not a symlink),
#     is neutralised too: compile_combined.sh then doesn't see a clone and stops with an error.
#     Use --restore before it

_SHELL="$(ps -p $$ -o comm=)"; # bash || sh || zsh
_SHELL="$(basename ${_SHELL//-/})"
case ${_SHELL} in
  zsh)
    _DIR="$( cd "$( dirname "${(%):-%x}" )" && pwd -P )"
    ;;
  sh)
    # be carefull this will not work when sourcing this file in sh shell
    # will though work when called /bin/sh my_script.sh from any shell
    _DIR="$( cd "$( dirname "${0}" )" && pwd -P )"
    ;;
  *)
    _DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd -P )"
    ;;
esac

GREEN=$'\033[32m'
YELLOW=$'\033[33m'
RED=$'\033[31m'
RESET=$'\033[0m'

FROM=".git"
TO="_.git"
DRY="0"

while [[ "${#}" -gt 0 ]]; do
  case "${1}" in
    --dry-run)
      DRY="1"
      ;;
    --restore)
      FROM="_.git"
      TO=".git"
      ;;
    *)
      echo "${0} error: unknown argument >${1}<, allowed: --dry-run, --restore"
      exit 1
      ;;
  esac
  shift
done

if [[ ! -d "${_DIR}/.git" ]]; then
  echo "${0} error: main repository not found, _DIR/.git=>${_DIR}/.git< is not a directory"
  exit 1
fi

# -prune on the main .git: never look inside of it
# -prune on every match: never look inside of a found repository directory
LIST="$(find "${_DIR}" -path "${_DIR}/.git" -prune -o -type d -name "${FROM}" -prune -print | sort)"

if [[ -z "${LIST}" ]]; then
  cat <<EEE

  no nested >${FROM}< directories found in >${_DIR}<

EEE
  exit 0
fi

RENAMED="0"
SKIPPED="0"

while IFS= read -r SOURCE; do
  TARGET="$(dirname "${SOURCE}")/${TO}"
  RELATIVE="${SOURCE#"${_DIR}/"}"

  if [[ -e "${TARGET}" || -L "${TARGET}" ]]; then
    echo "${RED}skipped${RESET} ${RELATIVE}: target already exists >${TARGET}<"
    SKIPPED="$((SKIPPED + 1))"
    continue
  fi

  if [[ "${DRY}" = "1" ]]; then
    echo "${YELLOW}would rename${RESET} ${RELATIVE} -> ${TO}"
  else
    if ! mv "${SOURCE}" "${TARGET}"; then
      echo "${0} error: failed to rename SOURCE=>${SOURCE}< to TARGET=>${TARGET}<"
      exit 1
    fi
    echo "${GREEN}renamed${RESET} ${RELATIVE} -> ${TO}"
  fi
  RENAMED="$((RENAMED + 1))"
done <<< "${LIST}"

if [[ "${DRY}" = "1" ]]; then
  SUMMARY="dry run, nothing changed. Would rename: ${RENAMED}"
else
  SUMMARY="renamed: ${RENAMED}"
fi

cat <<EEE

  ${FROM} -> ${TO}
  ${SUMMARY}
  skipped: ${SKIPPED}

EEE

if [[ "${SKIPPED}" != "0" ]]; then
  echo "${0} error: ${SKIPPED} director(y/ies) skipped because the target name >${TO}< already exists next to it"
  exit 1
fi
