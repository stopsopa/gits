GITS_SOURCE=git@github.com:stopsopa/gitstorage.git
    defined in the ~/.bashrc or ~/.zshrc
    (was: GITSTORAGESOURCE)

GITS_TARGETDIR="git@github.com:stopsopa__gitstorage.git"
    # normally exist in .git/gits.sh, together with GITS_LIST
    (was: GITSTORAGETARGETDIR, GITSTORAGELIST, in .git/gitstorage-config.sh)

GITS_TEMPLATE="https://"
    (was: GITSTORAGETEMPLATE)

GITS_SHELL="/bin/bash"
    (was: GITSTORAGETESHELL)

GITS_ENCRYPTION_SOCKET=""
    unix socket of the encoder process. Not defined: ':e:' is ignored, files are transported
    as they are (an error only when a file is already stored encrypted). See: gits crypt
    (was: GITSTORAGETENCRYPTIONSOCKET)

GITS_ENCRYPTION_DETECT=""
    script which says whether a stored file is an encrypted one: <script> <file>, exit code
    0 yes (what it prints is shown by gits crypt status), 1 no. Not defined: the built-in rule,
    the files of https://github.com/stopsopa/encrypt. See examples/base64_md5

GITS_ENCRYPTION_SSH_PUBLIC_KEY="SHA256:..."
    only the binary gits_combined (compile_combined.sh, the encryption compiled in), and only
    when GITS_ENCRYPTION_SOCKET is not defined: the key it encrypts ':e:' files with by itself.
    Fingerprint of a key loaded in the ssh-agent (ssh-add -l), or the path of its .pub file.
    See README.md, chapter gits_combined

GITS_ENCRYPTION_REKEY_SSH_KEY=""
    only gits_combined: the key stored files get by: gits crypt rekey. The same form

GITS_<COMMAND>_<EVENT>="~/.gits/events/script.sh"
GITS_<COMMAND>_ALL="~/.gits/events/script.sh"
GITS_ALL="~/.gits/events/script.sh"
    lifecycle scripts, in the environment or in .git/gits.sh
    see LIFECYCLE.md, list of all of them: gits events

GITS_START="~/.gits/events/start.sh"
    script which runs once, as the first thing of a command which has lifecycle events.
    gits waits for it, a failure stops the command. Only from the environment. See LIFECYCLE.md

GITS_EXIT="~/.gits/events/exit.sh"
    script which runs as the last thing of every start of gits, however it ends
    (like trap EXIT of a shell), only from the environment. See LIFECYCLE.md

All of the above are given to every lifecycle script (the first five with the values gits uses),
together with GITS_EVENT_* - see LIFECYCLE.md, chapter Reference.

The old names (GITSTORAGE...) are still read when the new one is not defined.

The full list of what gits reacts to, with the value of each in your shell, its default and
the value gits ends up using: gits --help

Only the ones which are defined and differ from the default, as NAME=value or export NAME=value
(for eval "$(gits --env export)"): gits --env, gits --env export
