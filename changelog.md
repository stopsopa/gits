# Release Notes

Each release has its own `## vX.Y.Z` section. The release workflow copies the section matching the pushed tag to the top of the GitHub release page (`bash/release_notes.sh`), so add the section before running `tag.sh` (`xx publish`). To see the page before releasing: `xx "release notes preview" vX.Y.Z`.

The longer story of every change, with the reasons: [CHANGES.md](CHANGES.md).

## v2.0.4

- **`gits --help`: the env vars are a list of blocks, not a table.** A table is as wide as its longest value: one url or path made every row wrap in a terminal and the columns were gone. Now each variable has its own block, with its description in the same place:

  ```text
  GITS_RELEASES:
    where 'gits --update' takes releases from (url or directory)
      default       : >https://github.com/stopsopa/gits/releases<
      shell         : ><
      used by gits  : >https://github.com/stopsopa/gits/releases<
  ```

  Every value is between `>` and `<` (empty: `><`), so spaces at its ends are visible. To see one variable: `gits --help | grep -A 4 '^GITS_RELEASES:'`.
- Not changed: the variables, their defaults, what they mean, their order.
- Changed with it: `shell` is `><` also for a variable which is not defined (was `(not defined)`), no default is `><` (was `(none)`), and "REQUIRED" is the first word of the description of `GITS_SOURCE`.
- **The env file: `.git/.env`, else `.env`, wins over the shell.** At every start gits reads `<root of the repository>/.git/.env`, and only when there is no such file `<root of the repository>/.env` (outside of a repository: `./.env`). Only the variables of gits are taken from it, and what the file defines wins over what the shell exports: a variable from `~/.zshrc` can be changed in one project, or switched off with an empty value (`GITS_START=`). Lines are `NAME=value`, nothing is expanded.
- **A `.env` tracked by git is not read** (when it has a variable of gits), and gits says so: such a file arrives with `git clone`, and a lifecycle variable is a script gits runs. Use `.git/.env`.
- **Every command says in its first line which file was imported**: `/path/project/.git/.env found and imported: GITS_SOURCE`. Nothing when no file changed anything. On stderr for `gits find`, `list`, `url`, `isinsync` (their stdout is data) and `gits --env`; not printed by `gits --version`; `gits --help` has it as `Here: ...` and shows a line `env file` in the block of each variable the file defines.
- **`gits --env` / `gits --env export`** print the value gits uses after the env file was applied, e.g. `GITS_SOURCE=git@github.com:owner/storage.git`. stdout is still only these lines (`eval "$(gits --env export)"`); new is one line on stderr, `# ...`, which says where the values came from.
- Not changed: the variables, their defaults, their meaning. A machine without an env file behaves as before.

## v1.0.0

- **All variables are `GITS_*`** (was `GITSTORAGE*`): `GITS_SOURCE`, `GITS_SHELL`, `GITS_ENCRYPTION_SOCKET`, `GITS_TEMPLATE`, and in the config `GITS_TARGETDIR`, `GITS_LIST`. The old names are still read when the new one is not defined; `gits migrate` renames the two variables inside a config.
- **Lifecycle events**: your scripts run between the stages of every command. `GITS_<COMMAND>_<EVENT>`, `GITS_<COMMAND>_ALL`, `GITS_ALL` hold the path of a script, in the environment or in `.git/gits.sh`. `gits events` lists them, `gits events --examples <directory>` writes an example of each. See `LIFECYCLE.md`.
- **`gits add` in a terminal**: shows the found files as a list to tick, with a second box to mark a file as encrypted (`SOURCE:e:TARGET`). `ctrl+enter` writes (also `ctrl+j`, `ctrl+s`).
- **`find ... | gits add [-e]`**: paths of files from stdin, one per line, added without the list.
- **`gits diff`**: ends with the absolute paths of the local files which differ.
- **`gits pull --yes`**: takes the stored config first, so a list changed on another machine is used in the same run.
- **`gits --help`**: lists every env var gits reacts to: its value in the shell, the default, the value in use.
- **`gits isinsync`** without `GITS_SOURCE` exits with 2 (error) instead of 1.
