# gits

**Encryption:** gits doesn't encrypt by itself, it uses `ssenc` of
[stopsopa/encrypt](https://github.com/stopsopa/encrypt) (format `ssenc1`,
[the specification](https://github.com/stopsopa/encrypt/blob/main/SPEC.md)):

- **cipher**: AES-256-CTR + HMAC-SHA-256 in a SIV construction (the 16-byte HMAC tag is also the
  IV): authenticated and deterministic, the same key and plaintext always give the same ciphertext
- **keys**: every file has a random 32-byte data key, its subkeys are derived with HKDF-SHA-256.
  The data key is stored in the file wrapped, one `#slot` line for each key which opens it: an ssh
  key (`ssh-ed25519` or `ssh-rsa`; the ssh-agent signs a salt, the signature goes through HKDF,
  the private key never leaves the agent) or a password (Argon2id)
- **text files** (`lines` mode): every line is encrypted separately, so an edit changes only the
  edited lines of the stored file. Leading / trailing whitespace and empty lines stay plain
- **binary files** (`blob` mode): chunks of 64 KiB, stored as base64url text

More: [9. Encrypted files](#9-encrypted-files).

## TLDR

gits with encrypted files, the key taken from the ssh-agent which is already running in your
terminal:

- [examples/encrypt_os_ssh_agent/ENCRYPT_PROCESS.md](examples/encrypt_os_ssh_agent/ENCRYPT_PROCESS.md):
  the setup for real use, command by command
- [examples/encrypt_os_ssh_agent/auto.sh](examples/encrypt_os_ssh_agent/auto.sh): the same guide
  as one script, every command with a check after it. How to run it (with `gits` and with
  `gits_combined`) is at its top
- [examples/encrypt_os_ssh_agent/FINAL_SETUP.md](examples/encrypt_os_ssh_agent/FINAL_SETUP.md):
  the final setup on your machine, what to install and what to define
- [examples/encrypt_os_ssh_agent/DIAGRAM.md](examples/encrypt_os_ssh_agent/DIAGRAM.md): diagrams
  of the components, who talks to whom and who starts whom

## What it is

Keeps the files which don't belong to the repository of a project (`.env`, local configs,
editor settings, dotfiles from the home directory) in **one private git repository, the storage**.
Every project owns one directory there.

Rust rewrite of `gitstorage.sh`
([what the original does](REVERSE_PLAN.md), [the idea in the owner's words](PLAN.md), [what changed](CHANGES.md)).

This page goes from the simplest use to the more involved ones. Every step here can be tried
by hand, command by command, in a throwaway directory: [examples/SUMMARY.md](examples/SUMMARY.md).

1. [Install](#1-install)
2. [The first project](#2-the-first-project)
3. [Every day: diff and push](#3-every-day-diff-and-push)
4. [Another machine: init and pull](#4-another-machine-init-and-pull)
5. [Adding files to the list](#5-adding-files-to-the-list)
6. [Many projects at once: state](#6-many-projects-at-once-state)
7. [The config is a shell script](#7-the-config-is-a-shell-script)
8. [Your own scripts between the stages: lifecycle events](#8-lifecycle-events)
9. [Encrypted files](#9-encrypted-files)
10. [Coming from gitstorage.sh, and the old names of the variables](#10-coming-from-gitstoragesh)
11. Reference: [commands](#commands), [environment variables](#environment-variables), [update](#update), [docker](#docker), [development](#development)

## 1. Install

### Download and verify

Go to [GitHub Releases](https://github.com/stopsopa/gits/releases), open the release you want (the
latest one normally) and run the block of your platform (`gits-darwin-arm64`, `gits-linux-x64`,
`gits-linux-arm64`). It creates a new temporary directory, `cd`s into it, downloads the binary
there as `gits` and verifies its checksum.

The verification has to end with `gits: OK`. Then come back here, **in the same terminal** (you
are in the directory with the downloaded file).

Or build it instead: `/bin/bash compile.sh` gives `bin/<arch>/gits`.

Every release has a second binary for each platform, `gits_combined-*`: the same gits with the
encryption of [encrypt](https://github.com/stopsopa/encrypt) compiled in. It needs no encoder
process and no socket, see [gits_combined](#gits_combined). Build:
`/bin/bash compile_combined.sh` gives `bin/<arch>/gits_combined`.

### Install

In the directory with the downloaded file:

```sh
mkdir -p ~/.gits
mv gits ~/.gits/
chmod 755 ~/.gits/gits

# check that it runs: the help page
~/.gits/gits --help
```

Add two lines to the startup file of your shell. Put the url of your storage repository in place
of the placeholder and run **one** of the two blocks: the first is for zsh (`~/.zshrc`), the
second for bash (`~/.bashrc`). It is safe to run it again: when the lines are already there (the
comment `# gits - https://github.com/stopsopa/gits` is what is looked for), nothing is added:

```sh
if grep -qF '# gits - https://github.com/stopsopa/gits' ~/.zshrc 2> /dev/null; then
  echo "already in ~/.zshrc, nothing added"
else
  cat <<'EEE' >> ~/.zshrc

# gits - https://github.com/stopsopa/gits
export PATH="${HOME}/.gits:${PATH}"
EEE
  echo "added to ~/.zshrc"
fi
```

```sh
if grep -qF '# gits - https://github.com/stopsopa/gits' ~/.bashrc 2> /dev/null; then
  echo "already in ~/.bashrc, nothing added"
else
  cat <<'EEE' >> ~/.bashrc

# gits - https://github.com/stopsopa/gits
export PATH="${HOME}/.gits:${PATH}"
EEE
  echo "added to ~/.bashrc"
fi
```

Open a **new terminal** and check that it works, without any path:

```sh
gits --version
gits --help
```

The file can live anywhere, `~/.gits` is only a suggestion: it only has to be found through `PATH`.

`GITS_SOURCE` is the storage: a private git repository of yours, empty at the beginning. It is
the only thing gits needs to know. Later: `gits --update`.

Needs `git`. `curl` or `wget` only for `gits --update` and for `gits init` with a template given as url.

## 2. The first project

In the root of a project (a git repository with a remote `origin`):

```sh
gits init          # creates .git/gits.sh
```

`.git/gits.sh` is the config of the project. It is inside `.git`, so it is never committed
with the project. It defines two things:

```bash
GITS_TARGETDIR="git@github.com:stopsopa__gits.git"

GITS_LIST=(
    "gits.sh::$GITS_TARGETDIR/gits.sh"       # "SOURCE::TARGET"
    "../.env::$GITS_TARGETDIR/.env"
    "~/.zshrc::$GITS_TARGETDIR/.zshrc"
)
```

| | |
| --- | --- |
| `GITS_TARGETDIR` | directory of this project in the storage. `gits init` makes it from the url of the remote `origin`, with every `/` replaced by `__` |
| SOURCE | file on this machine: absolute path, path starting with `~/`, or path relative to the directory of the config (`.git`): `../.env` is `.env` in the root of the project |
| TARGET | path in the storage, inside a directory, without `..` |

The first element stores the config itself: keep it, it is what lets another machine get the
list back. Then:

```sh
gits diff          # what would be stored: everything, the storage has nothing yet
gits push --yes    # local files -> storage
```

Everything which needs the storage clones it to a directory with a random name in the current
directory and removes it at the end, also after an error or Ctrl+C.

To not clone the whole storage every time, keep the clone:

```sh
export GITS_PULL_TO_SYNC="~/.gits/storage"     # ~/.zshrc or ~/.bashrc
```

The first command clones the storage there, every next one only fetches what is new. Nothing
is created in the project any more. See [environment variables](#environment-variables).

## 3. Every day: diff and push

```sh
gits diff          # git diff + git status: "-" is what is stored, "+" what is here
gits push --yes    # store it. Without --yes nothing is changed, gits only says whether there is something to push
gits isinsync      # no output, only the exit code: 0 in sync, 1 not in sync, 2 error
```

`gits diff` ends with the list of the files which differ, two lines for each: the absolute path
of the local file and, right under it, the link to the same file in the storage (in the terminal
of an editor both can be clicked; in a terminal they are blue). Pairs are separated with an empty
line. Then the address of the project in the storage.

**Orphans.** gits never removes anything from the storage. When an element is removed from
`GITS_LIST` (or its TARGET is changed) after its file was pushed, that file stays in the storage.
`gits push` (with and without `--yes`) lists every file stored in the directory `GITS_TARGETDIR`
which is not a TARGET of the list, just above the final url, each one as a link to the file
(github: `https://github.com/<owner>/<storage>/blob/<branch>/<GITS_TARGETDIR>/<file>`, ctrl/cmd +
click opens it). It is only a notice, the exit code doesn't change, and it is repeated by every
push until the files are removed from the storage by hand or are back on the list.

## 4. Another machine: init and pull

Clone the project, then:

```sh
gits init          # the storage has a config for this remote: it is restored
gits pull --yes    # storage -> local files, THEY ARE OVERWRITTEN
```

`pull` takes the stored config first: when the list changed on the other machine, the new list
is used in the same run.

## 5. Adding files to the list

```sh
gits add .env config/          # a file, or every file of a directory
gits add ~/.zshrc              # a file from home is written as ~/...
```

In a terminal `add` shows first what it found, one row per file which is not in the list yet:

```
  gits add: 3 found, 2 ticked, 1 encrypted   (1 already in the config)

    add enc  file
    [x] [ ]  .env
  > [x] [x]  config/secret.json
    [ ]      config/public.json
```

| key | |
| --- | --- |
| arrows (or `h` `j` `k` `l`) | up / down between the files, left / right between the two boxes |
| `space` | tick or untick the box under the cursor |
| `a` `n` `i` | column **add**: all, none, invert |
| `A` `N` `I` | column **enc**, among the ticked rows: all, none, invert |
| `ctrl+enter` | write the ticked files to the config |
| `q` `esc` `ctrl+c` | leave, nothing is written |

- **add**: the file goes to the list. Everything is ticked at the beginning.
- **enc**: the file is written as an [encrypted element](#9-encrypted-files) (`SOURCE:e:TARGET`).
  The box exists only in a ticked row.
- `gits add -e ...`: register the files as encrypted elements. In the list it only means that
  the box **enc** of every row is ticked at the beginning; without the list it applies to
  every file.
- Enter alone never writes. A terminal which can't tell `ctrl+enter` from Enter (Terminal.app
  of macOS, some terminals of editors): `ctrl+j` or `ctrl+s` do the same.
- The list is shown only when stdin is a terminal. To add everything found without it:
  `echo "" | gits add ...` (in a script without a terminal it happens by itself).
- Paths can also come from stdin, one file per line, the way `find` prints them. No list then:

  ```sh
  find . -name '.env*' -not -path './node_modules/*' | gits add
  find config -type f | gits add -e          # all of them as encrypted elements
  ```

  Only files are taken from stdin: a directory in such a list is skipped (not walked), empty
  lines too. Paths given as arguments are added as well.

`add` only appends lines to `GITS_LIST`, in the style the config already uses. Nothing is
copied or pushed, so the result can be reviewed: `gits diff`, then `gits push --yes`.

## 6. Many projects at once: state

In a directory with many projects (`~/Workspace`):

```sh
gits state         # every project below the current directory: in sync or not
gits find          # only the list of them
gits list          # the same list with absolute paths, for other scripts
```

For every project `state` prints `cd "<project>"` and `gits diff`, ready to paste into another
terminal. Exit code 1 when anything is not in sync.

A project is a directory with `.git/gits.sh`. `node_modules` is not entered, symlinks are not
followed. The search itself is a script you can replace: see [lifecycle events](#8-lifecycle-events).

## 7. The config is a shell script

`.git/gits.sh` is executed by the shell from `GITS_SHELL` (default `/bin/bash`) from the root
of the project, and gits reads the two variables afterwards. So the list can be computed, and
whatever the config prints is shown:

```bash
GITS_TARGETDIR="git@github.com:stopsopa__gits.git"

GITS_LIST=(
    "gits.sh::$GITS_TARGETDIR/gits.sh"
)

for FILE in .env*; do
    GITS_LIST+=("../$FILE::$GITS_TARGETDIR/$FILE")
done
```

`gits init` on a project the storage doesn't know yet uses a built-in template, or yours:
`GITS_TEMPLATE` is a file or a url; its line `GITS_TARGETDIR=...` is replaced.

## 8. Lifecycle events

Every command is a chain of stages (read the config, clone, copy, compare, commit, push, clean
up). Between the stages gits runs your scripts. The name of the variable says when, its value
is the path of the script:

```sh
export GITS_PUSH_AFTER_PUSH="~/.gits/events/after-push.sh"     # after "gits push --yes" pushed
export GITS_PUSH_BEFORE_PUSH="~/.gits/events/check.sh"         # a non-zero exit code refuses the push
export GITS_ALL="~/.gits/events/log.sh"                        # every event of every command
```

- The script is executed by the shell from `GITS_SHELL` and gets everything gits knows at that
  moment as `GITS_EVENT_*` env vars: which event it is, the directory, the temporary clone, the
  file being copied, the result, the commit.
- `START` and `BEFORE_*` scripts can stop the command; a failing `AFTER_*` script is only a warning.
- The same variables can be defined in `.git/gits.sh`: a project carries its own scripts.
- Some stages are scripts themselves and can be replaced, e.g. the search of `gits state`
  (`GITS_STATE_FIND`, default [events/defaults/FIND.sh](events/defaults/FIND.sh)).

```sh
gits events                              # every event of every command, and which ones are defined now
gits events --examples <directory>       # an example script of every event, its context documented at the top
```

Two more variables are not events of a command, and their scripts run exactly once: the
script of `GITS_START` as the first thing of a command (gits waits for it, a failure stops the
command), the script of `GITS_EXIT` as the last thing of every start of gits, however it ended
(error, Ctrl+C, `kill`), like `trap ... EXIT` of a shell. A complete example with both, an
encryption server started by `GITS_START` and stopped by `GITS_EXIT`: [examples/encrypt/ENCRYPT_PROCESS.md](examples/encrypt/ENCRYPT_PROCESS.md).

**Everything about them, with a graph of every command: [LIFECYCLE.md](LIFECYCLE.md).**
Example scripts: [events/examples/](events/examples/).

## 9. Encrypted files

An element written `SOURCE:e:TARGET` is stored encrypted. gits doesn't encrypt and starts no
program for it: it connects to the unix socket from `GITS_ENCRYPTION_SOCKET` and sends

```
encode "<plain file>" "<encrypted file>"
decode "<encrypted file>" "<plain file>"
```

to the process listening there, which is the encoder of
[submodules/encrypt](submodules/encrypt/examples/SUMMARY.md) (`examples/socket/server.ts`, chapter
`socket-002-encoder_process_on_a_socket`). The key never passes through gits.

- `diff`, `isinsync`, `state`: the stored files are decrypted inside the temporary clone, so the diff is in plain text.
- `push --yes`: the stored file is decrypted and compared first; when nothing was edited it is left
  byte for byte as it is. Otherwise SOURCE is copied next to TARGET under a name which doesn't exist
  (`TARGET.hash<random>`), encrypted over the existing TARGET (so only the edited lines change in the
  stored file) and the copy is removed.
- `pull --yes`: decrypted next to the stored file, then copied over SOURCE. A failed decryption never touches the local file.
  The config is pulled first: when the stored one differs from the local one the list is read again before any
  other file is copied, so a file another machine marked `:e:` is never copied over the local one encrypted.
- An element changed from `::` to `:e:` (or back) is converted by the next `gits push --yes`.

### Without the socket, and the form of what is stored

gits knows nothing about keys. It knows the socket, and it can tell whether a stored file is
an encrypted one: a text file (never a binary one) which starts with the lines `#ssenc1 ...` + `#slot ...`.

| | stored plain (or not stored yet) | stored encrypted |
|---|---|---|
| **no `GITS_ENCRYPTION_SOCKET`**, or nobody answers on it | `:e:` is ignored: the file is transported as it is, like `::` | error: the socket is needed, nothing is touched |
| **`GITS_ENCRYPTION_SOCKET`** | used as it is (said in the output); the next `push --yes` encrypts it | decrypted / encrypted through the socket |

`push` and `pull` say it before they do anything: the reason (the variable is not defined, or
the connection error), then the list of the `:e:` files which will go without encryption. In a
terminal they wait for a key: Enter goes on, Esc stops and nothing is changed. When stdin is not
a terminal (a script, CI) there is only the warning. A config without any `:e:` element is not
concerned: nothing is said, nothing is asked, the socket is not even tried.

So without an encoder process everything works, plain. Once files are encrypted, going back is
explicit. `gits crypt` changes the form of what is already in the storage (only the storage:
one commit, one push; local files are not touched):

```sh
gits crypt status              # every :e: file: encrypted [fingerprints of the keys which open it], plain, missing
gits crypt encrypt --yes       # :e: files stored plain -> encrypted
gits crypt decrypt --yes       # files stored encrypted -> plain, the rest is left as it is
gits crypt rekey --yes         # files stored encrypted -> the new keys of the encoder process
gits crypt rekey --rewrap-only --yes     # only the key lines at the top of each file change
```

- scope, after the verb: nothing = the `:e:` elements of this project; `all` = of every project
  below the current directory; `--storage` = every file of the storage which is encrypted,
  whatever config it belongs to, also projects which are not on this machine (not for `encrypt`:
  only a config says what should be encrypted)
- without `--yes`: only the list of files which would change, exit code 1
- `status` needs no socket, the fingerprints are written in the files
- `rekey` sends the requests `rekey "<file>" "<file>"` / `rewrap "<file>" "<file>"`: the encoder
  process has to be started with the key which opens the files and with the new keys. The server
  of `submodules/encrypt` doesn't answer them (yet); the one of the demo does
- a rekey doesn't clean the history of the storage: old commits stay readable with the old key

All of it step by step, with a server which starts and stops by itself, two keys and two
projects to play with: [examples/encrypt/ENCRYPT_PROCESS.md](examples/encrypt/ENCRYPT_PROCESS.md)
(steps 6 and 7). The design: [examples/encrypt/ENCRYPT_IN_GITS_PLAN.md](examples/encrypt/ENCRYPT_IN_GITS_PLAN.md).

### Keeping the encoder process running

The encoder process needs Node.js >= 22.18, a checkout of
[stopsopa/encrypt](https://github.com/stopsopa/encrypt) (here: `submodules/encrypt`) and an ssh key
whose private part is loaded in your `ssh-agent` (`ssh-add -l`).

```sh
export GITS_ENCRYPTION_SOCKET="${HOME}/.gits/ssenc.sock"   # where it listens, gits reads the same variable
export GITS_ENCODER_SSH_KEY="${HOME}/.ssh/id_ed25519.pub"       # .pub file or fingerprint (SHA256:...)

/bin/bash tests/encoder/encoder-start.sh     # starts it; when it already runs nothing happens. Call it as often as you like
gits diff
/bin/bash tests/encoder/encoder-stop.sh      # stops it; fine to call when it doesn't run
```

It keeps running after the terminal is closed. Next to the socket are `<socket>.pid` and
`<socket>.log` (one line per request). `GITS_ENCODER_DIR` points to the checkout of
stopsopa/encrypt when it is not `submodules/encrypt` of this repository.

### The wrapper: `gits.sh`

`gits.sh` calls `tests/encoder/encoder-start.sh` and then the binary with the same arguments, so the
encoder process doesn't have to be thought about:

```sh
export GITS_SOURCE="git@github.com:you/storage.git"
export GITS_BIN="/path/to/gits"                          # the binary
export GITS_ENCODER_SSH_KEY="~/.ssh/id_ed25519.pub"
alias gits='/bin/bash "/path/to/this/repository/gits.sh"'
```

- Without `GITS_ENCODER_SSH_KEY` nothing is started, the binary is called as it is.
- Without `GITS_ENCRYPTION_SOCKET` the socket is `~/.gits/ssenc.sock`.
- Nothing is printed about the encoder process unless it can't be started; then gits is not
  called and the exit code is 1.
- It works from a checkout of this repository (it finds `tests/encoder/encoder-start.sh` relative to itself).
  It is not part of a release and `gits --update` replaces only the binary.

## 10. Coming from gitstorage.sh

**The config.** The old tool kept it in `.git/gitstorage-config.sh`. gits finds such projects
and migrates them: the file becomes `.git/gits.sh`, the element which stores the config itself
gets the new name, and the two variables are renamed. Nothing else in the file is touched.

```sh
gits migrate          # in the root of a project
gits migrate all      # every project below the current directory
```

Any command which finds only the old config migrates it first. The old
`gitstorage-config.sh` stays in the storage until you remove it there by hand.

**The names of the variables.** Everything used to start with `GITSTORAGE`; now it is `GITS_`.
The old names are still read when the new one is not defined, so nothing breaks on the day of
the update; `gits --help` shows where a value came from.

| Old | New | Where |
| --- | --- | --- |
| `GITSTORAGESOURCE` | `GITS_SOURCE` | environment |
| `GITSTORAGETESHELL` | `GITS_SHELL` | environment |
| `GITSTORAGETENCRYPTIONSOCKET` | `GITS_ENCRYPTION_SOCKET` | environment |
| `GITSTORAGETEMPLATE` | `GITS_TEMPLATE` | environment |
| `GITSTORAGETARGETDIR` | `GITS_TARGETDIR` | `.git/gits.sh` |
| `GITSTORAGELIST` | `GITS_LIST` | `.git/gits.sh` |

A config with the old two names works as it is. `gits migrate` in a project which already has
`.git/gits.sh` renames them in the file.

## Commands

In any directory:

| | |
| --- | --- |
| `gits state` | finds all projects below the current directory and says for each whether it is in sync. For each it prints `cd "<project>"` and `gits diff`, ready to paste. Exit code 1 when anything is not in sync |
| `gits find` | only lists the directories of those projects, one per line (`.` or `./path`) |
| `gits list [--mode <variable>]` | the same projects with absolute paths, one per line and nothing else: `gits list \| /bin/bash script.sh`. Works without `GITS_SOURCE`, runs no lifecycle scripts besides the search. `--mode` is the name of the variable whose script does the search: `GITS_STATE_FIND` (default, the search of `gits state`), `GITS_FIND_FIND`, `GITS_MIGRATE_FIND`; when it is not defined the built-in search is used |
| `gits migrate all` | `.git/gitstorage-config.sh` -> `.git/gits.sh` in all of them |
| `gits events` | every lifecycle event of every command and which ones have a script now. `gits events --examples <directory>` writes an example script of each |
| `gits --env [export]` | the env vars of gits which are defined and change something, as `NAME=value` (or `export NAME=value`), with the value gits uses after [the env file](#the-env-file) was applied: `eval "$(gits --env export)"` |

In the root of a project:

| | |
| --- | --- |
| `gits init` | creates `.git/gits.sh`: the one from the storage when the project was set up on another machine, else from the template (`GITS_TEMPLATE`, else built-in) |
| `gits diff` | copies every SOURCE over TARGET in the clone and shows `git diff` + `git status`: `-` is what is stored, `+` what is here. Then the list of local files which differ, with absolute paths (clickable in the terminal of an editor), and the url of the project in the storage. Exit code 0 in sync, 1 not |
| `gits isinsync` | the same check, no output: exit code 0 in sync, 1 not in sync, 2 error |
| `gits push --yes` | local files -> storage: commit `gits push <GITS_TARGETDIR>` and push. Without `--yes` nothing is changed. Both end with the list of orphans (see [diff and push](#3-every-day-diff-and-push)) |
| `gits pull --yes` | storage -> local files, **they are overwritten**. Without `--yes` nothing is changed |
| `gits url` | web address of the directory of the project in the storage |
| `gits add [-e] <file\|directory> ...` | appends elements to `GITS_LIST`, nothing else, so it can be reviewed. In a terminal: [a list to tick](#5-adding-files-to-the-list) which files and which of them encrypted, written after `ctrl+enter`. Without the list: `echo "" \| gits add ...`. `-e`: as encrypted elements (`SOURCE:e:TARGET`); with the list it only pre-ticks **enc** |
| `gits crypt status\|encrypt\|decrypt\|rekey [all\|--storage] [--rewrap-only] [--yes]` | the form of the `:e:` files in the storage: [which are encrypted and with which keys, encrypt, decrypt, change the keys](#without-the-socket-and-the-form-of-what-is-stored) |
| `gits move <old remote> <new remote>` | prints the procedure of renaming the directory in the storage after the remote `origin` changed |
| `gits migrate` | `.git/gitstorage-config.sh` -> `.git/gits.sh`, old names of the variables -> new ones |

## Environment variables

`gits --help` lists **every** variable gits reacts to (also the old names, `HOME`, `NO_COLOR`
and one variable per lifecycle event), one block for each, every value between `>` and `<`:

```text
GITS_SHELL:
  shell which executes .git/gits.sh (the config is a shell script) and the scripts of
  events
    default       : >/bin/bash<
    shell         : ><
    used by gits  : >/bin/bash<
```

- `default`: what gits uses when nothing is defined
- `shell`: the value exactly as it is in the shell (`><`: not defined or empty)
- `.git/.env` or `.env`: only when [an env file](#the-env-file) was found. The line is named after that file, every variable has it, and it shows what the file defines for the variable (`><`: nothing)
- `used by gits`: what gits ends up using. An empty value counts as not defined, so the default is used

One variable: `gits --help | grep -A 5 '^GITS_SHELL:'`.

### The env file

What you export in `~/.zshrc` is the same for every project. To change a variable of gits, or
switch it off, in one project, write it to an env file. gits reads it at every start, and
**what the file defines wins over the shell**.

Where it is looked for, **the first file which exists is the one, the other is not looked at**:

1. `<root of the repository>/.git/.env`: `.git` is never cloned and never pushed, so this file
   is private to this clone
2. `<root of the repository>/.env`

The root of the repository is found from the current directory upwards, so it is the same
file in a subdirectory. Outside of a repository: only `./.env`. No file: gits works with what
the shell defines, as before.

```sh
# .git/.env
GITS_SOURCE=git@github.com:me/another-storage.git     # a comment
export GITS_PUSH_END="/bin/bash \"my scripts/end.sh\""
GITS_PULL_END='nothing $special #here'
GITS_START=
```

- **only the variables of gits are taken** (the ones `gits --help` lists, without `HOME`,
  `NO_COLOR` and `GITS_EVENT_RUNNING`), every other line is ignored: it can be the `.env` of
  the project
- **an empty value wins too**: `GITS_START=` means "not defined here", also when the shell
  exports a script
- a variable the file doesn't mention keeps the value of the shell, or its default
- one `NAME=value` in a line, `export ` in front is allowed. A value in `"double quotes"`
  (`\"` and `\\` inside), in `'single quotes'` (nothing inside is special), or without quotes
  (ends at ` #`, spaces around are removed). A name which is there twice: the last one counts
- **nothing is expanded**: `${HOME}` and `$(command)` stay as they are written, no shell reads
  the file. `~/` at the beginning of a path works where gits understands it anyway

**A command says in its first line which file was imported**, so the configuration never
changes silently:

```text
/path/project/.git/.env found and imported: GITS_SOURCE, GITS_START
```

Nothing is printed when there is no file, or when it has no variable of gits. The line is not
on stdout where stdout is read by a program: `gits find`, `gits list`, `gits url` and
`gits isinsync` print it on stderr, `gits --env` on stderr too, `gits --version` not at all,
and `gits --help` says it in its text (`Here: ...`).

**A `.env` which git tracks is not read** (when it has a variable of gits):

```text
/path/project/.env is tracked by git: it is NOT read (a file which comes with a clone must not configure gits). Use .git/.env
```

A tracked file arrives with `git clone` and `git pull`, and gits has variables which are
scripts it runs (lifecycle events): the repository of somebody else could run anything on
your machine. `.git/.env` can't be delivered that way, so it has no such rule.

### gits --env

Only the variables which are defined and change something, in a form a shell can read back:

```sh
gits --env             # GITS_SOURCE=git@github.com:owner/storage.git
gits --env export      # export GITS_SOURCE=git@github.com:owner/storage.git

eval "$(gits --env export)"
```

One line per variable, in the order of the list of env vars of `gits --help`, with the value gits uses
after the env file was applied (spaces at the ends removed, quoted in single quotes when a shell
would change it). **stdout has only these lines**; one line on stderr says where they came from:

```text
# /path/project/.git/.env found and imported: GITS_SOURCE
# /path/project/.env found, nothing in it is a variable of gits
# /path/project/.env is tracked by git: it is NOT read (...)
# no env file (.git/.env, .env): only what the shell defines
```

Not listed:

- a variable which is not defined or empty (the same for gits)
- one which has the value of its default (`GITS_SHELL=/bin/bash`, `GITS_CONFIRM=true`)
- a name from before the rename (`GITSTORAGE...`) when the new one is defined too: gits ignores it.
  Defined alone it is listed, under the old name
- variables of other programs (`HOME`, `NO_COLOR`) and what is defined in `.git/gits.sh`

Nothing is defined: nothing is printed on stdout, exit code 0. Anything else than `export`
after `--env`: an error, exit code 1.

| Variable | Default | |
| --- | --- | --- |
| `GITS_SOURCE` | required | the storage, e.g. `git@github.com:stopsopa/gitstorage.git`. Checked before anything else; only `--help`, `--version`, `events` and `--update` work without it |
| `GITS_SHELL` | `/bin/bash` | shell which executes `.git/gits.sh` and the lifecycle scripts |
| `GITS_ENCRYPTION_SOCKET` | | unix socket of the encoder process. Not defined: `:e:` is ignored, files are transported as they are (an error only when a file is already stored encrypted) |
| `GITS_ENCRYPTION_SSH_PUBLIC_KEY` | | **only the binary `gits_combined`**, and only when `GITS_ENCRYPTION_SOCKET` is not defined: the ssh key it encrypts and decrypts `:e:` files with by itself. The fingerprint (`SHA256:...`, see `ssh-add -l`) of a key loaded in your ssh-agent, or the path of its `.pub` file. See [gits_combined](#gits_combined) |
| `GITS_ENCRYPTION_REKEY_SSH_KEY` | | **only `gits_combined`**: the key the stored files get by `gits crypt rekey`, the same form |
| `GITS_ENCRYPTION_DETECT` | built-in | path of a script which says whether a stored file is an encrypted one, in place of the built-in rule (text starting with `#ssenc1 ...` + `#slot ...`, the files of [encrypt](https://github.com/stopsopa/encrypt)). Needed when another format is behind the socket. `<script> <absolute path of the file>`: exit code `0` encrypted (the lines it prints are shown by `gits crypt status` in `[...]`), `1` not, anything else is an error and gits stops. Executed by `GITS_SHELL`. Example: [examples/base64_md5](examples/base64_md5/ENCRYPT_PROCESS.md) |
| `GITS_TEMPLATE` | built-in | url or file: template for `gits init`. Its line `GITS_TARGETDIR=...` is replaced |
| `GITS_PULL_TO_SYNC` | | directory (absolute or `~/...`) where the clone of the storage is kept between the runs, for every command. Not defined: a fresh clone in a directory with a random name in the current directory, removed at the end. Defined: the first command clones there, the next ones run `git fetch` and put the clone back to what origin has, on the branch the clone started with (the default branch of the storage); whatever was left there (local commits, untracked files) is thrown away, also at the end of every command. A directory which is not empty and not a clone of `GITS_SOURCE` is refused and not touched. Don't run two gits commands at the same time with it: they would share the directory. Not an event of `pull`, despite the name |
| `GITS_START` | | path of a script which runs **once**, as the first thing of a command which has lifecycle events, before its event `START` (not for `--help`, `--version`, `events`, `list`). gits waits for it; when it fails or doesn't exist the command stops before doing anything. `$1` `START`, `$2` the command. See [LIFECYCLE.md](LIFECYCLE.md#gits_start-once-at-the-beginning) |
| `GITS_EXIT` | | path of a script which runs as the last thing of **every** start of gits, however it ends: success, error, Ctrl+C, `kill`, closed terminal (not `kill -9`). Like `trap ... EXIT` of a shell. `$1` `EXIT`, `$2` the command, `$3` the exit code. See [LIFECYCLE.md](LIFECYCLE.md#gits_exit-always-at-the-end) |
| `GITS_<COMMAND>_<EVENT>`, `GITS_<COMMAND>_ALL`, `GITS_ALL` | | path of a lifecycle script, see [LIFECYCLE.md](LIFECYCLE.md) and `gits events` |
| `GITS_RELEASES` | `https://github.com/stopsopa/gits/releases` | where `gits --update` takes releases from (url or directory) |
| `GITS_CONFIRM` | `true` | `false`: `gits --update` doesn't ask |

## Update

```
gits --update            update to the latest release
gits --update <tag>      install the given release (also an older one), e.g. v0.1.0
gits --update --check    only say whether there is something newer, change nothing
```

Implemented the way [submodules/xx/UPDATE_IMPLEMENTATION.md](submodules/xx/UPDATE_IMPLEMENTATION.md)
describes: the new binary is downloaded next to the installed one, its sha256 is compared with
`SHA256SUMS.txt` of the release, it is executed and has to report the expected version, and only
then the installed file is replaced (by rename). After any failure the installed file is what it was.
The checksum comes from the same release, so it protects against a broken download, not against
somebody who controls the release.

## Docker

The releases are bare binaries (not archives) - so one line of a Dockerfile downloads one, verifies
its checksum and makes it executable.

```dockerfile
# syntax=docker/dockerfile:1
FROM debian:13.8-slim

# gits calls git; openssh-client when the storage is cloned through ssh (git@github.com:...)
RUN apt-get update \
 && apt-get install -y --no-install-recommends git openssh-client ca-certificates \
 && rm -rf /var/lib/apt/lists/*

ADD --checksum=sha256:f69d7299029e55cf843fd3fb0c3664d89b7725ddcd2eb25ec1a4787a65582a26 --chmod=755 \
    https://github.com/stopsopa/gits/releases/download/v2.2.0/gits-linux-x64 \
    /usr/local/bin/gits
```

- **The build fails when the checksum doesn't match.** The hash is pinned in the Dockerfile on purpose, not
  downloaded next to the binary: a `SHA256SUMS.txt` fetched from the same place as the file would prove nothing.
- The version is in the url, the hash belongs to that one file: **change both together**. Both are on the page
  of the release (https://github.com/stopsopa/gits/releases), in the table "SHA-256 Checksums" at its bottom.
  The example is `v2.2.0`:

  | File | SHA-256 Checksum |
  | --- | --- |
  | `gits-linux-x64` | `f69d7299029e55cf843fd3fb0c3664d89b7725ddcd2eb25ec1a4787a65582a26` |
  | `gits-linux-arm64` | `68e070e7c0737fbac52285cd79e1171929a9dfa2ebd7f70009e8fe14782644dc` |
  | `gits_combined-linux-x64` | `f1398d7ca151f0909d0a029cfe9c4132f8f9961bed9319104e6cc47e56f6b969` |
  | `gits_combined-linux-arm64` | `15a86b45157c691f9b1e06248a9baf0087115b16be03135a54c71e383c8559ce` |

- [gits_combined](#gits_combined) (the encryption compiled in): the same line with its file and its hash.
  Keep `/usr/local/bin/gits` as the destination to call it `gits`.
- **The image has to have glibc**: the binaries are linked dynamically against it, they are not static.
  Debian and Ubuntu work; alpine (musl), `scratch` and distroless `static` don't. The binaries of `v2.2.0` need
  glibc 2.34+ (debian 12, ubuntu 22.04 or newer), `gits_combined-linux-arm64` needs 2.39+ (debian 13, ubuntu 24.04
  or newer). Too old a glibc: `version 'GLIBC_2.39' not found` at the start.
- **`git` has to be in the image**, and the shell from `GITS_SHELL` (`/bin/bash`, debian has it).
- `--chmod=755` is needed: a file added from a url gets the permissions `600`.
- `ADD --checksum` needs BuildKit (the default builder of current docker) and the Dockerfile syntax 1.6+,
  the first line (`# syntax=docker/dockerfile:1`) asks for the current one.
- Don't use `gits --update` in an image: the next build would bring the pinned version back.

### Both architectures

One Dockerfile for amd64 and arm64 (`docker build --platform linux/amd64,linux/arm64 ...`, or just whatever the
machine is): one stage per architecture, each with its own line, and docker picks the stage by `TARGETARCH`.
Only the picked one is built, so only one binary is downloaded.

```dockerfile
# syntax=docker/dockerfile:1

FROM scratch AS gits-amd64
ADD --checksum=sha256:f69d7299029e55cf843fd3fb0c3664d89b7725ddcd2eb25ec1a4787a65582a26 --chmod=755 \
    https://github.com/stopsopa/gits/releases/download/v2.2.0/gits-linux-x64 \
    /gits

FROM scratch AS gits-arm64
ADD --checksum=sha256:68e070e7c0737fbac52285cd79e1171929a9dfa2ebd7f70009e8fe14782644dc --chmod=755 \
    https://github.com/stopsopa/gits/releases/download/v2.2.0/gits-linux-arm64 \
    /gits

# TARGETARCH is defined by docker for the platform the image is built for: amd64 | arm64
FROM gits-${TARGETARCH} AS gits

FROM debian:13.8-slim

RUN apt-get update \
 && apt-get install -y --no-install-recommends git openssh-client ca-certificates \
 && rm -rf /var/lib/apt/lists/*

COPY --from=gits /gits /usr/local/bin/gits
```

(`scratch` is fine for the two stages which only hold the file: nothing is executed there.)

### Using it in a container

```dockerfile
# the storage (1. Install)
ENV GITS_SOURCE="git@github.com:you/storage.git"
```

- gits clones the storage with `git`, so the container needs the same access to it as your machine: for an ssh
  url the simplest is the ssh-agent of the host, its socket mounted and `SSH_AUTH_SOCK` pointing to it
  (`docker run -v "${SSH_AUTH_SOCK}:/ssh-agent" -e SSH_AUTH_SOCK=/ssh-agent ...`; Docker Desktop of macOS:
  `-v /run/host-services/ssh-auth.sock:/ssh-agent`). Don't copy a private key into an image.
- The same agent is what `gits_combined` takes the encryption key from (`GITS_ENCRYPTION_SSH_PUBLIC_KEY`).
- `gits add` (the list to tick) and `gits --update` (the question) need a terminal: `docker run -it ...`. Without
  it `add` takes everything found and nothing is asked anywhere, see [environment variables](#environment-variables).

### Without BuildKit

The same with what every docker can do - download, verify, in one `RUN` (it needs `curl` and `sha256sum` in the image;
two spaces between the hash and the name of the file are required by `sha256sum -c`):

```dockerfile
RUN curl -fsSL -o /usr/local/bin/gits https://github.com/stopsopa/gits/releases/download/v2.2.0/gits-linux-x64 \
 && echo "f69d7299029e55cf843fd3fb0c3664d89b7725ddcd2eb25ec1a4787a65582a26  /usr/local/bin/gits" | sha256sum -c - \
 && chmod 755 /usr/local/bin/gits
```

## gits_combined

The plain `gits` never encrypts by itself: it asks an encoder process behind
`GITS_ENCRYPTION_SOCKET`, which somebody has to start. `gits_combined` is the same source built
with the library of [encrypt](https://github.com/stopsopa/encrypt) inside
(`combined/Cargo.toml`, `src/embedded.rs`), so there is nothing to start:

```sh
ssh-add ~/.ssh/gits_encryption                 # the key in your ssh-agent, once per login
export GITS_ENCRYPTION_SSH_PUBLIC_KEY="$(ssh-keygen -lf ~/.ssh/gits_encryption.pub | cut -d " " -f 2)"   # ~/.zshrc or ~/.bashrc
gits_combined push
```

- Everything else is the same: the same commands, the same config, the same files in the
  storage. What one binary stored the other opens (with the same key behind the socket).
- `GITS_ENCRYPTION_SOCKET` defined: the socket is used, like in the plain binary. A socket
  always wins.
- Neither of the two variables defined: no encryption, `:e:` is ignored, like the plain binary
  without the socket.
- The private key never leaves the ssh-agent (`SSH_AUTH_SOCK`): the library asks it for a
  signature.
- `gits_combined --update` updates to `gits_combined` of the release.
- Why and what it replaces: [examples/encrypt_os_ssh_agent/RUST_SERVER.md](examples/encrypt_os_ssh_agent/RUST_SERVER.md).

## Development

```sh
/bin/bash compile.sh                  # bin/<arch>/gits, version "dev"
/bin/bash compile_combined.sh         # bin/<arch>/gits_combined: uses encrypt from __linked/STOPSOPA__encrypt (your linked checkout, or a clone it makes), builds combined/Cargo.toml
/bin/bash test.sh                     # cargo test + every tests/testNNN/test.sh, exit code 1 when anything fails
/bin/bash tests/test003/test.sh       # only this one
/bin/bash tag.sh patch                # next tag, pushed: the workflow builds and publishes the release
```

Releasing, the same way as in [xx](submodules/xx):

1. add a section `## <new tag>` to [changelog.md](changelog.md): it becomes the top of the release page
2. `xx "release notes preview" <new tag>` prints that page without releasing anything
3. `xx publish` (or `/bin/bash tag.sh [patch|minor|major]`) creates and pushes the tag
4. the pushed tag starts `.github/workflows/rust.yml`: tests, the three binaries, `SHA256SUMS.txt`,
   the GitHub release. That release is what `gits --update` installs

Every `tests/testNNN/test.sh` is a list of checks made with the function `test` of the library
`bash/test.sh`: a command (`COMMAND`) and what it has to give (`EXPECTED_STDOUT`, `EXPECTED_STDERR`,
`EXPECTED_CODE`). A single test can be executed alone: `/bin/bash tests/test003/test.sh`.
Every test works in `tests/testNNN/tmp/` with its own `HOME`, git config and an empty
repository as the storage (`tests/_lib.sh`, also the helpers used in the commands). That directory is
ignored by git (`tests/testNNN/.gitignore`), cleared at the beginning of the test and left there at its
end, to look at what the test produced.
`tests/test007` (encryption) uses the real encoder process of `submodules/encrypt`
(`examples/socket/server.ts`, with a demo ssh key in a private `ssh-agent` and `--seal`) and the `ssenc`
binary of the submodule to check the stored files from outside; the binary is compiled by the test when
it is not there yet. The submodule has to be there: `git submodule update --init submodules/encrypt`.
`tests/test012` registers a script for every lifecycle event and leaves what each of them saw in
`tests/test012/tmp/dumps/`.

| | |
| --- | --- |
| `src/main.rs` | arguments, `--help` |
| `src/config.rs` | reading `.git/gits.sh`, migration, finding projects |
| `src/ops.rs` | the temporary clone, `diff`, `isinsync`, `push`, `pull`, `state`, `url` |
| `src/commands.rs` | `init`, `add`, `find`, `migrate`, `move` |
| `src/events.rs` | lifecycle events: the list of events, running the scripts, `gits events`, the example scripts |
| `events/defaults/` | default scripts of the replaceable events, compiled into the binary |
| `events/examples/` | an example script per event, generated: `gits events --examples events/examples` (a test checks that it is up to date) |
| `src/cli.rs` | the only place where other programs are started (git, the shell reading the config, curl...): env, working directory, output forwarded while it flows and collected. Rust version of `workshop/cli/cli.ts` |
| `src/socket.rs` | client of the encoder process |
| `src/crypt.rs` | `gits crypt`, and the check whether a file is an encrypted one |
| `src/update.rs` | `--update` |
| `gits.sh` | wrapper: makes sure the encoder process runs, then calls the binary |
| `tests/encoder/encoder-start.sh`, `tests/encoder/encoder-stop.sh` | the encoder process of `submodules/encrypt` on `GITS_ENCRYPTION_SOCKET` |
| `.github/workflows/rust.yml` | test -> build (macOS arm64, Linux x64, Linux arm64) -> release on a tag |
