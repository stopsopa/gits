
In this document we will discuss desired changes from original implementation:

first of all we will have to have different name for config location .git/gitstorage-config.sh

it should be .git/gits.sh

we will also have to have `gits migrate` command which will migrate .git/gitstorage-config.sh to .git/gits.sh

but remember that .git/gitstorage-config.sh normally ALWAYS have row ` "gitstorage-config.sh::$GITSTORAGETARGETDIR/gitstorage-config.sh"` in the GITSTORAGELIST

which is there to store that config file with the tool itself

we will have to find it during migrate and replace with 

 "gits.sh::$GITSTORAGETARGETDIR/gits.sh"

 all pretty much should stay the same

Actually migration should kick in evry time gits will be in position for looking for .git/gits.sh and it won't find it but it will find .git/gitstorage-config.sh, then automigration should kick in

Also knowing this our main `find` behind `gits state` should look for directories containing .git/gits.sh and/or .git/gitstorage-config.sh

after successful migration old .git/gitstorage-config.sh should be removed

we could also have command `gits migrate all` which would execute `find` as the `gits state` but looking only for .git/gitstorage-config.sh and then it would execute migration on all of them and that's all.

# changed gits init

Obviously `gits init` shouldn't generate .git/gitstorage-config.sh but .git/gits.sh

# encryption

I would like to introduce encryption for individual files when defining list in GITSTORAGELIST.

we have to figure out new special notation for list in GITSTORAGELIST for each .git/gits.sh

when asked for implementation first initiate conversation about that aspec, propose some formats to indicate that particular file sholuld be encrypted...

Actually I know it should be :

when that

```
"gitstorage-config.sh::$GITSTORAGETARGETDIR/gitstorage-config.sh"
```

then given file is not encrypted

but when defined like

```
"gitstorage-config.sh:e:$GITSTORAGETARGETDIR/gitstorage-config.sh"
```

then just before pushing to external repo file will have to be encrypted

We will use library from submodules/encrypt directory to encrypt (use with --seal flag from submodules/encrypt)

For encryption we will have to be little bit more clever:

becasue normally when doing `gits diff` we clone GITSTORAGESOURCE then we iterate over GITSTORAGELIST from .git/gitstorage-config.sh (in new implementation in .git/gits.sh) and we just copy SOURCE to TARGET for each elemenet on the list.

But now we will do the same for diff. 

But for push first state is the same but before doing git push we have encrypt these files

so the first part with normally is similar to `git diff` we will have to do something like:

sopy SOURCE to TARGET.raw and then encrypt 

```
$S encrypt --fresh --seal --password-file s/password.txt -i TARGET.raw -o TARGET
```

(look how to this encryption works in submodules/encrypt/examples/SUMMARY.md, pay attention to --seal flag - we have to use this one to encrypt in the way that in final git diff on new commit we will see how only in changed lines we can see encryption change)

Also for `gits diff` we have to decrypt, but that can be done in place: just clone then iterate over GITSTORAGELIST and copy SOURCE to TARGET and show diff.

Where `gits pull` will have to do what `gits diff` do and then decode each file with `:e:` and then copy from that repostiory GITSTORAGETARGETDIR from directory GITSTORAGETARGETDIR files specified in GITSTORAGELIST from TARGET to SOURCE.

# livecycle events

Actually Regarding encoding I don't want the rust process to call any processes, 
I would like it rather to look for env var GITSTORAGETENCRYPTIONSOCKET and then once given process would send requests to socket in the form of 

```
echo "encode \"$T/plain/01.yml\" \"$T/encrypted/01.yml.enc\"" | nc -U $T/ssenc.sock
echo "decode \"$T/encrypted/01.yml.enc\" \"$T/decoded/01.yml\"" | nc -U $T/ssenc.sock
```

(warning: nc is used only to send string to the socket but rust would connect to it directly)

look into `## socket-002-encoder_process_on_a_socket` chapter in submodules/encrypt/examples/SUMMARY.md

to understand how socket will be launched for rust to allow it to talk to it.

so internally we will achieve behind that socket

```
$S encrypt --fresh --seal --password-file s/password.txt -i TARGET.raw -o TARGET
```
but you don't have to worry about it, just worry about generating TARGET.raw but there might exist file *.raw so really generate temporary file like TARGET.hashc8874 (just an example but you have to find path which doesn't exist and only then copy and then send for encryption, once encryption is done remove TARGET.hashc8874

so we will have to juggle these files just before encryption, then encrypt and then remove that temporary TARGET.hashc8874

so we will be needing to decrypt for `gits diff` and `gits pull --yes`. And we will have to encrypt just before git commit and git push for `gits push --yes`



# auto update, --update argument

see how to implement in rust --update -> submodules/xx/UPDATE_IMPLEMENTATION.md

# testing

create tests each in separate directory - similarly like it starts in submodules/xx/test.sh and how each test case is spread across separate directories in submodules/xx/test.

for testing generally our rust implementation we will have to define for each test like test/test001/GITSTORAGESOURCE by running

```

rm -rf test/test001/GITSTORAGESOURCE
cd test/test001/GITSTORAGESOURCE
git init .


```

then for given test we define 

```
export GITSTORAGESOURCE=test/test001/GITSTORAGESOURCE

```

and then we can create another directory with structure

```

rm -rf test/test001/repo
cd test/test001/repo
git init .
echo 'test file' > test.txt
echo 'xx config' > .git/xx.ts
cat <<EEE > .git/gitstorage-config.sh

GITSTORAGETARGETDIR="git@github.com:tmp_repo.git"
GITSTORAGELIST=(

    "gits.sh::$GITSTORAGETARGETDIR/gits.sh"
    ..
    ..
)    
EEE
and then 

../../target/path_to_rust_implementation/gits diff

# capture the output and validate with test

```






# gits diff: list of changed files

`gits diff` (the command `gits state` prints to paste for every project which is not in sync) shows
`git diff` and `git status` of the temporary clone and the final url at the end. The paths in that
output are paths inside of the storage, not the files on this machine.

Just above the final url print a block with the files which differ from what is stored. Every file
is a pair of lines: the absolute path of the local file (SOURCE) and, right under it, the link to
the same file in the storage (TARGET). Pairs are separated with an empty line:

```
changed files:
  /Users/szdz/Workspace/pull.sh
  https://github.com/stopsopa/gitstorage/blob/master/git@github.com:stopsopa__gitstorage.git/Workspace/pull.sh

  /Users/szdz/.agents/.skill-lock.json
  https://github.com/stopsopa/gitstorage/blob/master/git@github.com:stopsopa__gitstorage.git/szm114_root/.agents/.skill-lock.json

  /Users/szdz/.claude/settings.json
  https://github.com/stopsopa/gitstorage/blob/master/git@github.com:stopsopa__gitstorage.git/szm114_root/.claude/settings.json

final url https://github.com/stopsopa/gitstorage/tree/master/git@github.com:stopsopa__gitstorage.git
```

This way, when `gits diff` is executed in the terminal of vscode, ctrl + click on a path opens the file.

- only the files which differ are listed (modified, or new for the storage), in the order of GITSTORAGELIST
- the path is the SOURCE resolved on this machine (`~/` expanded, relative ones resolved from `.git`),
  never a path in the temporary clone: that one is removed when the command ends
- for an encrypted element (`SOURCE:e:TARGET`) it is the plain local file too
- the second line of a pair is built like the links of the orphans printed by `gits push`
  (github: `.../blob/<branch>/<TARGET>`); a file which is new for the storage has it too, the link
  works after the push
- nothing is printed when the files are in sync
- a source file which doesn't exist is not in the list, it is reported as an error above

# all variables start with GITS_

Every variable of the project is prefixed `GITS_` now, nothing starts with `GITSTORAGE` any more:

| old | new |
|---|---|
| `GITSTORAGESOURCE` | `GITS_SOURCE` |
| `GITSTORAGETESHELL` | `GITS_SHELL` |
| `GITSTORAGETENCRYPTIONSOCKET` | `GITS_ENCRYPTION_SOCKET` |
| `GITSTORAGETEMPLATE` | `GITS_TEMPLATE` |
| `GITSTORAGETARGETDIR` | `GITS_TARGETDIR` |
| `GITSTORAGELIST` | `GITS_LIST` |

The chapters above were written before the rename and still use the old names.
The old names keep working when the new one is not defined (environment and config),
`gits migrate` renames the two variables inside of a config.

# lifecycle events

Scripts between the stages of every command: `GITS_<COMMAND>_<EVENT>`, `GITS_<COMMAND>_ALL`, `GITS_ALL`,
defined in the environment or in `.git/gits.sh`, executed by the shell from `GITS_SHELL`.

- requirements and decisions: IMPLEMENT_EVENTS.md
- documentation, with a graph of every command: LIFECYCLE.md
- list of all events: `gits events`, example scripts: events/examples/, defaults: events/defaults/

# gits add: a list to tick

`gits add <file|directory> ...` in a terminal doesn't write straight away any more. It shows
the files it found (the ones which are not in the config yet, with paths relative to the
project) and waits:

```
    add enc  file
    [x] [ ]  .env
  > [x] [x]  config/secret.json
    [ ]      config/public.json
```

- column `add`: the file goes to `GITS_LIST`; column `enc`: as `SOURCE:e:TARGET`. The box `enc`
  exists only in a ticked row, the paths stay in one column anyway
- arrows move (left / right between the two boxes), `space` ticks
- `a` `n` `i`: all / none / invert in the column `add`; `A` `N` `I`: the same in the column `enc`,
  among the ticked rows
- only `ctrl+enter` writes the config. Enter alone does nothing. gits asks the terminal to tell the
  two apart (kitty keyboard protocol, modifyOtherKeys of xterm); for a terminal which can't:
  `ctrl+j`, `ctrl+s`
- `q`, `esc`: nothing is written, exit code 1. `ctrl+c`: exit code 130
- at the beginning everything is ticked
- `-e`: the files are registered as encrypted elements (`SOURCE:e:TARGET`). With the list it
  ticks `enc` of every row at the beginning, without the list it applies to every file
- the list is shown only when stdin is a terminal: `echo "" | gits add ...` (or a script) adds
  everything found, as before. `add` takes no `--yes`
- paths from stdin: `find ... | gits add`, `find ... | gits add -e`. One file per line; a
  directory in the list is skipped (not walked), empty lines are skipped, arguments are still taken
- code: `src/menu.rs`, tests: `tests/test014` (keys pressed in a pseudo terminal by `tests/terminal.py`)

# --help: every env var, three values

The list of env vars in `gits --help` has every variable gits reacts to: its own eight, the
four names from before the rename, `HOME`, `NO_COLOR`, `GITS_EVENT_RUNNING`, `GITS_START`,
`GITS_EXIT` and the 148 variables of lifecycle events.

For each of them:

- `default`: what gits uses when nothing is defined
- `shell`: the value exactly as it is in the shell
- `used by gits`: the value gits uses in the end (the value, the default, where it came from
  when it was read from an old name, or what happens without it)

It was a table with these three columns first, see "--help: env vars as a list of blocks"
at the end of this file.

# gits list

`gits list [--mode <variable>]`: the projects `gits state` would visit, absolute paths, one per
line and nothing else on stdout: `gits list | /bin/bash script.sh`.

- works without `GITS_SOURCE` (it only searches)
- `--mode`: the name of the variable whose script does the search: `GITS_STATE_FIND` (default),
  `GITS_FIND_FIND`, `GITS_MIGRATE_FIND`. Not defined: the built-in search
- no other lifecycle script runs (no `START`, `FOUND`, `END`, `*_ALL`)
- tests: `tests/test004`

# GITS_PULL_TO_SYNC: the clone of the storage is kept

Not in the original. Every command cloned the whole storage into a directory with a random name
and removed it. With `GITS_PULL_TO_SYNC=<directory>` (absolute or `~/...`) all commands use that
directory instead:

- no clone there yet: `git clone`
- a clone of `GITS_SOURCE` there: `git fetch`, then the branch (the one the clone started with,
  the default branch of the storage) is reset to what origin has and the directory is cleaned.
  Not `git pull`: a commit left by a previous run (the decrypted view, a push which failed) must
  not be merged and pushed later
- the same reset and clean at the end of every command, instead of removing the directory
- anything else in that directory (not empty and not a clone, a clone of another repository):
  an error, nothing is touched
- limits: two gits commands at the same time would share the directory (no lock). Objects of
  local commits with decrypted files can stay in `.git` of the kept clone until git collects them
- `gits --help` lists it: 7 variables of gits itself now
- code: `src/ops.rs` (`Temp`, `Storage::clone`, `restore`), tests: `tests/test015`

# GITS_EXIT: a script which always runs at the end

Not in the original. `GITS_EXIT=<script>`: the last thing of every start of gits, like
`trap ... EXIT` of a shell.

- after success, error, Ctrl+C, `kill` (SIGTERM), a closed terminal (SIGHUP, handled from now on
  like the other two: cleanup first). Not `kill -9`
- also for `--help`, `--version`, `events`, `list`, an unknown command
- after `END` and after the cleanup. `$1` `EXIT`, `$2` the command, `$3` the exit code
- not an event of a command: only from the environment, no `*_ALL`, can't change the exit code,
  a failing script is a warning, its output goes to stderr. Not run by a nested gits
- listed by `gits --help` (list of env vars) and `gits events`
- code: `src/events.rs` (`exit`), `src/main.rs`; tests: `tests/test013`, `tests/test010` (after Ctrl+C)

# GITS_START: a script which runs once at the beginning

Not in the original. `GITS_START=<script>`: the counterpart of `GITS_EXIT`.

- once, the first thing of a command which has lifecycle events, before its event `START`.
  Not for `--help`, `--version`, `events`, `list`, an unknown command
- gits waits for it; a script which fails or doesn't exist stops the command (`GITS_EXIT` still runs)
- `$1` `START`, `$2` the command. Only from the environment, no `*_ALL`, its output goes to
  stderr. Not run by a nested gits
- why: a script in `GITS_ALL` is called for every event of a command, so many times
- listed by `gits --help` and `gits events`
- code: `src/events.rs` (`start`, `global`), `src/main.rs` (`dispatch`); tests: `tests/test013`

# examples/encrypt/ENCRYPT_PROCESS.md

A self-contained demo of encryption which lives exactly as long as one gits command:
`examples/encrypt/gits.sh` (wrapper) registers `examples/encrypt/start.sh` in `GITS_START` and
`examples/encrypt/stop.sh` in `GITS_EXIT`. `start.sh` starts an ssh-agent of its own with the demo key
and `examples/encrypt/server.js` (the simplest server of the socket protocol: `server.ts` turned into JavaScript by
`examples/encrypt/encrypt.sh`; for every request it starts the Rust binary `ssenc` of the encrypt
repository, `SSENC_BINARY`) and tests the encryption
through the socket before gits goes on. All variables: `examples/encrypt/env.sh`, the key: `examples/encrypt/keys.sh`.
`examples/encrypt/reset_setup.sh` brings the demo to its state 0: a local storage
(`examples/encrypt/gits_source`, the `GITS_SOURCE` of the demo, set in `env.sh` whatever the terminal has)
and two projects (`repoa`, `repob`) with `gits init` and `gits add` already done.

# gits without the socket, gits crypt

The design and the decisions: `examples/encrypt/ENCRYPT_IN_GITS_PLAN.md`.

- **no `GITS_ENCRYPTION_SOCKET`: `:e:` is ignored**, files are transported as they are (it used
  to be an error for every command). Still an error: a file which is already stored encrypted
  (`src/ops.rs`, `without_socket`)
- **a socket nobody answers on is like no socket** (it used to be an error): the connection
  error is the reason shown in the warning
- **`push` and `pull` list the `:e:` files which go without encryption and wait** for Enter
  (go on) or Esc (stop, nothing changed), only when stdin is a terminal; otherwise only the
  warning. Also with `--yes`. Nothing is said or asked for a config without `:e:` elements
  (`src/menu.rs`, `confirm`; tests: `tests/test016`, `tests/test011`)
- **a file is an encrypted one** when it is not binary (no NUL byte at its beginning) and starts
  with `#ssenc1 lines|blob ...` followed by `#slot ...` lines (`src/crypt.rs`, `slots`). No key
  and no socket needed; the slot lines also give the fingerprints of the keys
- **`gits crypt status | encrypt | decrypt | rekey`** with the scopes: this project, `all`,
  `--storage`. `--yes` required to change anything, `--rewrap-only` for rekey. One clone, one
  commit, one push; a failed request changes nothing in the storage
- **socket protocol**: two new requests, `rekey "<in>" "<out>"` and `rewrap "<in>" "<out>"`
  (`src/socket.rs`). Answered by `examples/encrypt/server.ts` when `GITS_ENCRYPTION_REKEY_SSH_KEY` is
  defined; not by `submodules/encrypt/examples/socket/server.ts` (not changed)
- `AUTH` from the encoder process is explained: the file is stored with another key
- lifecycle: command `crypt` with 14 events (`GITS_CRYPT_*`), 148 event variables in total
- demo: two keys (`key`, `key2`), `GITS_ENCRYPTION_REKEY_SSH_KEY`, an empty `GITS_ENCRYPTION_SOCKET` for the wrapper (no socket),
  `GITS_MAIN_ENCRYPT_DIRECTORY_WHERE_ALL_LIVES`, a binary file in `repob`, mode `auto` (the library decides lines / blob),
  steps 6 and 7 of `ENCRYPT_PROCESS.md`
- test: `tests/test016` (runs the demo in `tests/test016/tmp/demo`)

# gits --env [export]

- **`gits --env`** prints the env vars of gits which are defined in the environment and change
  something, one per line as `NAME=value`; **`gits --env export`** as `export NAME=value`. Both
  can be read back by a shell: `eval "$(gits --env export)"` (`src/main.rs`, `env_set`, `env_lines`)
- not listed: not defined or empty, the value of the default (`GITS_SHELL=/bin/bash`,
  `GITS_CONFIRM=true`), an old name (`GITSTORAGE...`) when the new one is defined too, `HOME`,
  `NO_COLOR`, and what is defined only in `.git/gits.sh`
- the value is the one gits uses (spaces at the ends removed), in single quotes when a shell
  would change it. The order is the one of the list of env vars of `gits --help`
- works without `GITS_SOURCE`; nothing defined: nothing printed, exit code 0
- test: `tests/test017`

# examples/encrypt_os_ssh_agent

- a second demo, the same steps as `examples/encrypt`, with the key taken from **the ssh-agent
  of the terminal** (`SSH_AUTH_SOCK`): no agent is started, no key is loaded by a script.
  `start.sh` is only the server and its test; with a key which is not loaded the test fails
  and gits stops. Loading the keys (`ssh-add`) is a step of the guide, `reset_setup.sh` takes
  them out of the agent again
- `GITS_ENCRYPTION_SSH_PUBLIC_KEY` / `GITS_ENCRYPTION_REKEY_SSH_KEY` there: a fingerprint
  `SHA256:...` (the default: `ssh-keygen -lf keys/key.pub`), passed to `ssenc --ssh-key` as it is
- its key files are in `keys/` and survive `reset_setup.sh`
- it sets `GITS_PULL_TO_SYNC` to `examples/encrypt_os_ssh_agent/GITS_PULL_TO_SYNC`: the clone of
  the storage is kept there between the commands (the one of the terminal is ignored)
- `examples/encrypt`: `GITS_DEMO_AGENT`, `GITS_DEMO_TMP`, `GITS_DEMO_SOURCE` are gone. `env.sh`
  sets `SSH_AUTH_SOCK` to the socket of the agent of the demo (never the one of the terminal),
  the key variables are paths used as they are
- `examples/README.md`: the two demos compared
- test: `tests/test018`

# GITS_ENCRYPTION_DETECT, examples/base64_md5

- gits had one rule about the format of an encrypted file built in: "text which starts with
  `#ssenc1 ...` + `#slot ...`" (`src/crypt.rs`, `slots`), used by `gits crypt` and by the error
  "stored encrypted but there is no socket". Everything else already went through the protocol
- **`GITS_ENCRYPTION_DETECT=<script>`** replaces that rule: `<script> <absolute path>`, exit
  code 0 encrypted (its lines are shown by `gits crypt status` in `[...]`), 1 not, anything else
  an error. Environment only, executed by `GITS_SHELL`. Not defined: the built-in rule, as before
- `examples/base64_md5`: a demo with an encoder process which is not the encrypt project, one
  line `<md5 of the base64>:<base64>`, with its `detect.sh`. No keys, nothing to build
- test: `tests/test019`

# gits_combined: the encryption compiled in

- a second binary, **`gits_combined`**: the same `src/`, built with the library of
  https://github.com/stopsopa/encrypt inside (cargo feature `combined`, `src/embedded.rs`,
  `combined/Cargo.toml`). `:e:` files are encrypted by a function call: no encoder process, no
  socket, nothing to start and stop. Plan and reasons: `examples/encrypt_os_ssh_agent/RUST_SERVER.md`
- its variables: `GITS_ENCRYPTION_SSH_PUBLIC_KEY` (fingerprint `SHA256:...` of a key in the
  ssh-agent, or a `.pub` file), `GITS_ENCRYPTION_REKEY_SSH_KEY` for `gits crypt rekey`. Used
  only when `GITS_ENCRYPTION_SOCKET` is not defined: a socket always wins. Neither defined: no
  encryption, like the plain binary without the socket
- the plain `gits` is unchanged and still has no cryptography in it
- **`compile_combined.sh`**: uses encrypt from `__linked/STOPSOPA__encrypt`: the linked checkout (`__linked.json`), or the latest encrypt cloned there when the link leads nowhere,
  builds `bin/<arch>/gits_combined`. `compile.sh` and `compile_combined.sh` print the path of
  the binary relative to the root of the project
- release: `gits_combined-darwin-arm64`, `gits_combined-linux-x64`, `gits_combined-linux-arm64`
  next to the three `gits-*`, all six in `SHA256SUMS.txt`. `gits_combined --update` updates to
  `gits_combined`
- demos and tests: `GITS_DEMO_BIN` is now **`GITS_BINARY`**
- `examples/encrypt_os_ssh_agent`: with a `GITS_BINARY` which is not the default binary,
  `gits.sh` starts it without `GITS_START`, `GITS_EXIT` and `GITS_ENCRYPTION_SOCKET`, and
  `reset_setup.sh` doesn't build the server
- `examples/encrypt_os_ssh_agent/auto.sh`: the whole guide as one flat script, every command
  with checks after it; runs with either binary (`GITS_BINARY`)
- test: `tests/test020` (auto.sh with both binaries)

# --help: env vars as a list of blocks

The env vars at the end of `gits --help` were a table. A table in a terminal is as wide as its
longest value: one url or one path made every row wider than the terminal, the rows wrapped and
the columns were gone. And the descriptions were a second list below it.

Now one block for each variable (a record list, the layout of `man` pages and of `\x` in psql):

```text
GITS_RELEASES:
  where 'gits --update' takes releases from (url or directory)
    default       : >https://github.com/stopsopa/gits/releases<
    shell         : ><
    used by gits  : >https://github.com/stopsopa/gits/releases<
```

- the name and a colon at column 0: `gits --help | grep -A 4 '^GITS_RELEASES:'`
- the description (only the eight variables of gits itself have one), wrapped at spaces
- always three values, each between `>` and `<`: an empty one is `><`, spaces at the ends are
  visible. A value is never cut and never wrapped by gits
- the lines `# ...` between the groups stayed
- not changed: the variables, their defaults, what they mean, the order
- changed with it:
  - `shell` shows `><` also for a variable which is not defined (the table said
    `(not defined)` and `"" (empty)`). For gits both are the same: no value. The exception is
    `NO_COLOR`, and its line `used by gits` says which one it is
  - no default is `><` (was `(none)`), and that `GITS_SOURCE` is required is the first word of
    its description (was `(none, required)` in the column of the default)
  - the sentence above the list explains the three labels (was below the table)
- code: `env_list()` in `src/main.rs`, tests: `tests/test001`, `tests/test013`

# The env file: .git/.env, else .env, wins over the shell

Variables of gits are exported once, in `~/.zshrc`, for every project. There was no way to
change one of them, or to switch a lifecycle script off, in one project.

- at every start gits looks for `<root of the repository>/.git/.env`, and only when it is not
  there for `<root of the repository>/.env`. The first one which exists is the one. The root is
  found by walking up from the current directory until a `.git` (no git process;
  `GIT_CEILING_DIRECTORIES` is respected; a `.git` which is a file, `gitdir: <path>`:
  `<path>/.env`). Outside of a repository: `./.env`
- only the variables of gits are taken from it (everything `gits --help` lists, the two keys
  of `gits_combined`, without `HOME`, `NO_COLOR` and `GITS_EVENT_RUNNING`: gits defines that one
  for the scripts it starts). **What the file defines wins over the shell**, an empty value too:
  `GITS_START=` switches off what the shell exports
- the format: `NAME=value`, `export ` allowed, `#` comments, double quotes (`\"`, `\\`), single
  quotes, nothing is expanded
- **a `.env` tracked by git is not read** when it has a variable of gits, and gits says so. It
  arrives with a clone, and a lifecycle variable is a script gits runs: a repository of
  somebody else could run anything. `.git/.env` has no such rule
- it is the first thing `main()` does: the values are put into the environment of the process,
  so all the code which reads env vars, the scripts of events and a gits started by them see
  the same values
- **every command prints as its first line** `<file> found and imported: A, B`. On stderr for
  `find`, `list`, `url`, `isinsync` (their stdout is data) and for `--env`; not for `--version`
  (`gits --update` compares its stdout with one exact line); `--help` has `Here: ...`
- `gits --help`: a paragraph about the file, and the line `env file` in the block of a variable
  the file defines (`shell` is what the shell had before)
- `gits --env`: one line on stderr, `# ...`, says where the values came from (stdout is still
  only the lines)
- `gits ... | head -n 1` doesn't print the panic message of a broken pipe any more
- not changed: the variables, their defaults, their meaning. Without an env file gits behaves
  as before, besides the line on stderr of `--env`
- code: `src/envfile.rs`, tests: `tests/test021` (`.git/.env`), `tests/test022` (`.env`), the
  parser in `cargo test`
