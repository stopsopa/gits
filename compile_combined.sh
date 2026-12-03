#
# Builds the binary "gits_combined" for the machine it is executed on: the same gits, with the
# library of https://github.com/stopsopa/encrypt compiled in, so files registered as
# SOURCE:e:TARGET are encrypted by gits itself. No encoder process, no socket, nothing to
# start and stop: it is enough to define GITS_ENCRYPTION_SSH_PUBLIC_KEY (a key of your
# ssh-agent). See examples/encrypt_os_ssh_agent/RUST_SERVER.md
#
#   /bin/bash compile_combined.sh           (from any directory)
#
# What it does:
#
#   1. the encrypt repository is expected in __linked/STOPSOPA__encrypt:
#        - a symlink to a directory (your own checkout of encrypt, linked by "ai linkrepo",
#          see __linked.json): used as it is, never changed
#        - a symlink which points to nothing: the link is committed in this repository, and on
#          a machine without that checkout (CI) it leads nowhere. The link (only the link) is
#          removed and the repository is cloned in its place: git clone --depth 1
#        - no directory, or an empty one: git clone --depth 1
#        - a clone made by this script before: git fetch + git reset --hard + git clean
#          (it is a throwaway copy: whatever was changed in it is gone)
#        - anything else: an error, nothing is removed
#   2. nothing is copied out of it: combined/Cargo.toml uses the library right there
#      (ssenc = { path = "../__linked/STOPSOPA__encrypt/rust" })
#   3. cargo build --release --manifest-path combined/Cargo.toml
#   4. the result: bin/<arch>/gits_combined
#
# The last line it prints is the path of the binary, relative to the root of this project.
#
# Env vars (all optional):
#   GITS_ENCRYPT_REPO        what is cloned. Default: git@github.com:stopsopa/encrypt.git
#   GITS_VERSION             the version the binary reports. Default: dev (a "dev" binary
#                            refuses to --update). The release workflow gives the tag
#   GITS_COMBINED_TARGET     build for this rust target instead of the one of this machine
#                            (CI: aarch64-unknown-linux-gnu). The result is then
#                            bin/<target>/gits_combined
#
# The plain binary (without encryption) is built by compile.sh, as before.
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

# TARGET, ARCH_DIR of this machine
source "${_DIR}/bash/detect_arch.sh" > /dev/null

GREEN=$'\033[32m'
RESET=$'\033[0m'

REPO="${GITS_ENCRYPT_REPO:-git@github.com:stopsopa/encrypt.git}"
ENCRYPT="${_DIR}/__linked/STOPSOPA__encrypt"

# --- 1. the encrypt repository, latest commit

# a symlink which points to nothing (the committed link, on a machine without that checkout):
# only the link is removed, the clone below takes its place
if [[ -L "${ENCRYPT}" && ! -e "${ENCRYPT}" ]]; then
  echo "${ENCRYPT} is a symlink to >$(readlink "${ENCRYPT}")< which doesn't exist: the link is replaced with a clone"
  rm "${ENCRYPT}"
fi

if [[ -L "${ENCRYPT}" ]]; then
  echo "${ENCRYPT} is a symlink: used as it is, not updated"
elif [[ -d "${ENCRYPT}/.git" ]]; then
  ORIGIN="$(git -C "${ENCRYPT}" remote get-url origin 2> /dev/null)"
  if [[ "${ORIGIN}" != "${REPO}" ]]; then
    echo "${0} error: directory >${ENCRYPT}< is a clone of >${ORIGIN}<, not of GITS_ENCRYPT_REPO=>${REPO}<. Remove it and start again"
    exit 1
  fi
  echo "updating ${ENCRYPT} to the latest commit of ${REPO}"
  git -C "${ENCRYPT}" fetch --depth 1 origin HEAD
  STATUS="${?}"
  if [[ "${STATUS}" != "0" ]]; then
    echo "${0} error: git fetch failed in >${ENCRYPT}< with exit code >${STATUS}<"
    exit 1
  fi
  git -C "${ENCRYPT}" reset --hard FETCH_HEAD && git -C "${ENCRYPT}" clean -f -d -q
  STATUS="${?}"
  if [[ "${STATUS}" != "0" ]]; then
    echo "${0} error: git reset / clean failed in >${ENCRYPT}< with exit code >${STATUS}<"
    exit 1
  fi
elif [[ ! -e "${ENCRYPT}" || -z "$(ls -A "${ENCRYPT}" 2> /dev/null)" ]]; then
  echo "cloning ${REPO} to ${ENCRYPT}"
  mkdir -p "${_DIR}/__linked"
  git clone --depth 1 "${REPO}" "${ENCRYPT}"
  STATUS="${?}"
  if [[ "${STATUS}" != "0" ]]; then
    echo "${0} error: git clone of GITS_ENCRYPT_REPO=>${REPO}< to >${ENCRYPT}< failed with exit code >${STATUS}<"
    exit 1
  fi
else
  echo "${0} error: >${ENCRYPT}< exists, is not empty and is not a git clone: nothing is removed by this script, remove it yourself"
  exit 1
fi

if [[ ! -f "${ENCRYPT}/rust/Cargo.toml" ]]; then
  echo "${0} error: the library is not where it is expected: file >${ENCRYPT}/rust/Cargo.toml< doesn't exist"
  exit 1
fi

echo "encrypt: $(git -C "${ENCRYPT}" log -1 --format='%h %cd %s' --date=short 2> /dev/null)"

# --- 3. the build

OUT_DIR="${ARCH_DIR}"
if [[ -n "${GITS_COMBINED_TARGET}" ]]; then
  TARGET="${GITS_COMBINED_TARGET}"
  OUT_DIR="${GITS_COMBINED_TARGET}"
fi

# a local build never pretends to be a release ("gits --update" refuses to replace it)
export GITS_VERSION="${GITS_VERSION:-dev}"

echo "Building gits_combined for target '${TARGET}' (GITS_VERSION=${GITS_VERSION})..."

if [[ -n "${TARGET}" ]]; then
  cargo build --release --target "${TARGET}" --manifest-path "${_DIR}/combined/Cargo.toml"
  STATUS="${?}"
else
  cargo build --release --manifest-path "${_DIR}/combined/Cargo.toml"
  STATUS="${?}"
fi

if [[ "${STATUS}" != "0" ]]; then
  echo "${0} error: cargo build failed with exit code >${STATUS}<"
  exit "${STATUS}"
fi

# --- 4. bin/<arch>/gits_combined

SRC_BIN="${_DIR}/combined/target/${TARGET}/release/gits_combined"
if [[ ! -f "${SRC_BIN}" ]]; then
  SRC_BIN="${_DIR}/combined/target/release/gits_combined"
fi

if [[ ! -f "${SRC_BIN}" ]]; then
  echo "${0} error: built binary not found at >${SRC_BIN}<"
  exit 1
fi

BIN="${_DIR}/bin/${OUT_DIR}/gits_combined"

mkdir -p "${_DIR}/bin/${OUT_DIR}"

# A new file, not the old one overwritten in place: macOS kills (exit code 137) a binary whose
# file was overwritten while a process started from it was still running
rm -f "${BIN}"
cp "${SRC_BIN}" "${BIN}"

echo "${GREEN}Done. Binary:${RESET}"

# relative to the root of the project
echo "${BIN#"${_DIR}/"}"
