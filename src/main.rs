mod cli;
mod commands;
mod config;
mod crypt;
#[cfg(feature = "combined")]
mod embedded;
mod envfile;
mod events;
mod menu;
mod ops;
mod socket;
mod update;
mod util;

use std::path::PathBuf;

use util::{env_any, env_named, red, yellow};

// the pushed tag for a release, "dev" for every other build (build.rs)
pub const VERSION: &str = env!("GITS_BUILD_VERSION");

// How this binary introduces itself (--version, first line of --help): "gits" is the regular
// one, "gits_combined" the one with the encryption compiled in (compile_combined.sh)
pub const NAME: &str = if cfg!(feature = "combined") { "gits_combined" } else { "gits" };

// Said after the version, so that both binaries say which one they are
pub const KIND: &str = if cfg!(feature = "combined") {
    "(combined: the encryption is compiled in)"
} else {
    "(regular: encryption through the socket GITS_ENCRYPTION_SOCKET)"
};

pub const ENV_SOURCE: &str = "GITS_SOURCE";

// what every command needs
pub struct Ctx {
    // directory gits was started in
    pub cwd: PathBuf,
    // GITS_SOURCE: the storage repository
    pub source: String,
    // GITS_ENCRYPTION_SOCKET
    pub socket: Option<String>,
    // GITS_TEMPLATE
    pub template: Option<String>,
}

struct Var {
    name: &'static str,
    default: &'static str,
    required: bool,
    // what happens when there is neither a value nor a default
    unset: &'static str,
    about: &'static str,
}

const VARS: [Var; 8] = [
    Var {
        name: ENV_SOURCE,
        default: "",
        required: true,
        unset: "MISSING (required)",
        about: "REQUIRED. The storage: git repository where files are kept, e.g. git@github.com:stopsopa/gitstorage.git",
    },
    Var {
        name: config::ENV_SHELL,
        default: config::DEFAULT_SHELL,
        required: false,
        unset: "",
        about: "shell which executes .git/gits.sh (the config is a shell script) and the scripts of events",
    },
    Var {
        name: socket::ENV_SOCKET,
        default: "",
        required: false,
        unset: "(not used: elements SOURCE:e:TARGET can't be handled)",
        about: "unix socket of the encoder process. Not defined: :e: is ignored, files are stored as they are",
    },
    Var {
        name: crypt::ENV_DETECT,
        default: "",
        required: false,
        unset: "(built-in: files of https://github.com/stopsopa/encrypt, '#ssenc1 ...' + '#slot ...')",
        about: "script which tells whether a stored file is an encrypted one: <script> <file>, exit code 0 yes \
                (what it prints is shown by 'gits crypt status'), 1 no",
    },
    Var {
        name: commands::ENV_TEMPLATE,
        default: "",
        required: false,
        unset: "(built-in template)",
        about: "url or file: template of .git/gits.sh for 'gits init' (default: built-in)",
    },
    Var {
        name: ops::ENV_PULL_TO_SYNC,
        default: "",
        required: false,
        unset: "(not used: a fresh clone in a directory with a random name, removed at the end)",
        about: "directory (absolute or ~/...) where the clone of the storage is kept between runs: \
                only what is new is fetched instead of cloning everything every time",
    },
    Var {
        name: update::ENV_RELEASES,
        default: update::RELEASES,
        required: false,
        unset: "",
        about: "where 'gits --update' takes releases from (url or directory)",
    },
    Var {
        name: update::ENV_CONFIRM,
        default: "true",
        required: false,
        unset: "",
        about: "false: 'gits --update' doesn't ask before replacing the binary",
    },
];

/**
 * The value of a variable exactly as it is in the environment (spaces at the ends too), empty
 * when it is not defined: the line "shell" of the list of env vars.
 */
fn in_shell(name: &str) -> String {
    // what the shell had before the env file was applied
    match envfile::shell_os(name) {
        None => String::new(),
        Some(value) => value.to_string_lossy().into_owned(),
    }
}

enum Row {
    // a line between groups of variables
    Title(&'static str),
    // name | what it is for (empty: nothing to say) | default | the value gits uses | printed in red
    Var(String, &'static str, String, String, bool),
}

/**
 * Every env var gits reacts to: the ones with a meaning of their own, the old names, the
 * variables of other programs gits looks at, and one variable per lifecycle event.
 */
fn env_rows() -> Vec<Row> {
    let mut rows = vec![Row::Title("gits itself")];

    for v in VARS.iter() {
        let named = env_named(v.name);
        let used = match &named {
            Some((value, from)) if from == v.name => value.clone(),
            Some((value, from)) => format!("{value} (from {from})"),
            None if !v.default.is_empty() => v.default.to_string(),
            None => v.unset.to_string(),
        };
        rows.push(Row::Var(
            v.name.to_string(),
            v.about,
            v.default.to_string(),
            used,
            v.required && named.is_none(),
        ));
    }

    rows.push(Row::Title(
        "names from before the rename, read only when the new one is not defined",
    ));
    for v in VARS.iter() {
        let Some(old) = util::old_name(v.name) else {
            continue;
        };
        let used = match (util::env(v.name), util::env(old)) {
            (Some(_), Some(_)) => format!("(ignored: {} is defined)", v.name),
            (None, Some(value)) => format!("{value} (as {})", v.name),
            (_, None) => "(not used)".to_string(),
        };
        rows.push(Row::Var(old.to_string(), "", String::new(), used, false));
    }

    rows.push(Row::Title("of other programs, gits looks at them too"));
    rows.push(Row::Var(
        "HOME".to_string(),
        "",
        String::new(),
        match util::home() {
            Some(home) => home.display().to_string(),
            None => "(none: ~/ in paths is not expanded)".to_string(),
        },
        false,
    ));
    rows.push(Row::Var(
        "NO_COLOR".to_string(),
        "",
        String::new(),
        // defined with any value, also an empty one
        if std::env::var_os("NO_COLOR").is_some() {
            "no colors".to_string()
        } else {
            "colors, when the output is a terminal".to_string()
        },
        false,
    ));

    rows.push(Row::Title(
        "lifecycle events: the value is the path of a script (see: gits events, LIFECYCLE.md)",
    ));
    let nested = util::env(events::ENV_RUNNING).is_some();
    rows.push(Row::Var(
        events::ENV_RUNNING.to_string(),
        "",
        String::new(),
        if nested {
            "no script of any event runs".to_string()
        } else {
            "(scripts of events run)".to_string()
        },
        false,
    ));
    rows.push(Row::Var(
        events::ENV_START.to_string(),
        "",
        String::new(),
        match util::env(events::ENV_START) {
            Some(_) if nested => format!("(ignored: {} is defined)", events::ENV_RUNNING),
            Some(value) => util::expand_tilde(&value).display().to_string(),
            None => "(no script)".to_string(),
        },
        false,
    ));
    rows.push(Row::Var(
        events::ENV_EXIT.to_string(),
        "",
        String::new(),
        match util::env(events::ENV_EXIT) {
            Some(_) if nested => format!("(ignored: {} is defined)", events::ENV_RUNNING),
            Some(value) => util::expand_tilde(&value).display().to_string(),
            None => "(no script)".to_string(),
        },
        false,
    ));
    for (name, replaceable) in events::variables() {
        let default = if replaceable {
            "built-in: events/defaults/FIND.sh"
        } else {
            ""
        };
        let used = match util::env(&name) {
            Some(_) if nested => format!("(ignored: {} is defined)", events::ENV_RUNNING),
            // the path as gits will look for it: ~/ expanded
            Some(value) => util::expand_tilde(&value).display().to_string(),
            None if replaceable => "the built-in script".to_string(),
            None => "(no script)".to_string(),
        };
        rows.push(Row::Var(name, "", default.to_string(), used, false));
    }
    rows
}

/**
 * A value as a word of a shell: as it is when it has only characters which mean nothing to
 * a shell, in single quotes otherwise ("~" is quoted too: eval would expand it).
 */
fn shell_word(value: &str) -> String {
    let plain = !value.is_empty()
        && value
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || "_@%+=:,./-".contains(c));
    if plain {
        return value.to_string();
    }
    format!("'{}'", value.replace('\'', "'\\''"))
}

/**
 * gits --env: the variables which are defined in the environment AND change something, with the
 * value gits uses (spaces at the ends removed). Not listed: a variable which is not defined or
 * empty (the same for gits), one with the value of its default, an old name when the new one
 * is defined (ignored). In the order of the list of --help.
 */
fn env_set() -> Vec<(String, String)> {
    let mut out = Vec::new();

    for v in VARS.iter() {
        // under the name it was found: the new one, else the one from before the rename
        if let Some((value, from)) = env_named(v.name) {
            if value != v.default {
                out.push((from, value));
            }
        }
    }

    let mut names = vec![
        events::ENV_RUNNING.to_string(),
        events::ENV_START.to_string(),
        events::ENV_EXIT.to_string(),
    ];
    names.extend(events::variables().into_iter().map(|(name, _)| name));
    for name in names {
        if let Some(value) = util::env(&name) {
            out.push((name, value));
        }
    }
    out
}

// one line per variable: NAME=value, or export NAME=value. For eval "$(gits --env export)"
fn env_lines(export: bool) -> String {
    let prefix = if export { "export " } else { "" };
    env_set()
        .iter()
        .map(|(name, value)| format!("{prefix}{name}={}\n", shell_word(value)))
        .collect()
}

// text broken into lines of at most `width` characters, at spaces
fn wrap(text: &str, width: usize) -> Vec<String> {
    let mut lines = Vec::new();
    let mut line = String::new();
    for word in text.split_whitespace() {
        if !line.is_empty() && line.chars().count() + 1 + word.chars().count() > width {
            lines.push(std::mem::take(&mut line));
        }
        if !line.is_empty() {
            line.push(' ');
        }
        line.push_str(word);
    }
    if !line.is_empty() {
        lines.push(line);
    }
    lines
}

/**
 * The env vars as a record list, one block for each variable (a table is as wide as its
 * longest value: one url makes every row wrap in a terminal):
 *
 *   NAME:
 *     what it is for (only the variables which have a description)
 *       default       : >...<
 *       shell         : >...<     exactly as it is in the shell, before the env file
 *       .git/.env     : >...<     only when an env file was found: the line is named after
 *                                 that file (".git/.env" or ".env", padded like the others)
 *                                 and every variable has it (><: the file doesn't define it)
 *       used by gits  : >...<
 *
 * A value is never cut and never wrapped here: the terminal wraps it when it has to.
 */
fn env_list() -> String {
    let mut out = String::new();
    for row in &env_rows() {
        match row {
            Row::Title(title) => out.push_str(&format!("# {title}\n\n")),
            Row::Var(name, about, default, used, missing) => {
                let mut block = format!("{name}:\n");
                for line in wrap(about, 84) {
                    block.push_str(&format!("  {line}\n"));
                }
                block.push_str(&format!("    default       : >{default}<\n"));
                block.push_str(&format!("    shell         : >{}<\n", in_shell(name)));
                // an env file was found: every variable has a line named after that file
                if let Some(label) = envfile::label() {
                    block.push_str(&format!(
                        "    {label:<13} : >{}<\n",
                        envfile::file_value(name).unwrap_or_default()
                    ));
                }
                block.push_str(&format!("    used by gits  : >{used}<"));
                if *missing {
                    out.push_str(&red(&block));
                } else {
                    out.push_str(&block);
                }
                out.push_str("\n\n");
            }
        }
    }
    // no empty line after the last block
    out.pop();
    out
}

fn help() -> String {
    #[allow(non_snake_case)]
    let LIST_MODES: String = commands::list_modes()
        .iter()
        .map(|mode| {
            let default = if mode == commands::LIST_MODE_DEFAULT {
                "   (default: the search of gits state)"
            } else {
                ""
            };
            format!("                          {mode}{default}\n")
        })
        .collect();
    let mut out = format!(
        r#"
{NAME} {VERSION} {KIND}

Keeps files which don't belong to the repository of a project (.env, local configs, dotfiles)
in one private git repository, the storage. Each project describes its files in .git/gits.sh:

    GITS_TARGETDIR="git@github.com:owner__repo.git"     # directory of the project in the storage
    GITS_LIST=(
        "gits.sh::$GITS_TARGETDIR/gits.sh"              # "SOURCE::TARGET"    stored as it is
        "../.env:e:$GITS_TARGETDIR/.env"                # "SOURCE:e:TARGET"   stored encrypted
        "~/.zshrc::$GITS_TARGETDIR/.zshrc"
    )

    SOURCE  file on this machine: absolute, starting with ~/, or relative to .git
    TARGET  path in the storage

In any directory:

  gits state            find all projects below the current directory (.git/gits.sh, .git/gitstorage-config.sh)
                        and say for each whether its files are in sync with the storage.
                        Prints 'cd "<project>"' + 'gits diff' for each, ready to paste.
  gits find             only list the directories of those projects, one per line
  gits list             the same projects with absolute paths, one per line and nothing else,
                        for pipes: gits list | /bin/bash script.sh
                        Works without GITS_SOURCE. Runs no lifecycle scripts besides the search.
  gits list --mode <variable>
                        which variable provides the script of the search (not defined: the
                        built-in search, events/defaults/FIND.sh):
{LIST_MODES}  gits migrate all      .git/gitstorage-config.sh -> .git/gits.sh in all projects below the current directory

In the root of a project (the directory with .git):

  gits init             create .git/gits.sh: from the storage when it has one for this project,
                        else from the template
  gits diff             what differs between local files and the storage (git diff). Exit code 1 when not in sync
  gits isinsync         the same check, only the exit code: 0 in sync, 1 not in sync, 2 error
  gits push --yes       local files -> storage (commit and push). Without --yes nothing is changed
                        Lists orphans: files stored in GITS_TARGETDIR which are not on the list any more
  gits pull --yes       storage -> local files (they are overwritten). Without --yes nothing is changed
  gits url              web address of the directory of this project in the storage
  gits add [-e] <file|directory> ...
                        register files in .git/gits.sh (only the config is changed).
                        In a terminal the found files are listed first: tick which ones to add
                        and which of them as encrypted, ctrl+enter writes them.
                        Without the list, everything found: echo "" | gits add ...
                        (the list is shown only when stdin is a terminal)
                        Paths can also come from stdin, one file per line, no list then:
                          find . -name '.env*' | gits add
                          find config -type f | gits add -e
                        -e: register the files as encrypted elements, SOURCE:e:TARGET instead
                        of SOURCE::TARGET: push encrypts such a file before it is stored, pull
                        and diff decrypt it (see "Encryption" below). With the list -e
                        only ticks the box "enc" of every row at the start
  gits move <old remote> <new remote>
                        print the procedure of renaming the directory in the storage after
                        the remote 'origin' of the project changed
  gits migrate          .git/gitstorage-config.sh -> .git/gits.sh (also done automatically when needed)

Encryption (elements SOURCE:e:TARGET):

  gits never encrypts by itself: it sends requests to the encoder process listening on the
  unix socket GITS_ENCRYPTION_SOCKET. Which key encrypts is the business of that process.

  GITS_ENCRYPTION_SOCKET not defined, or nobody answers on that socket:
                        ':e:' is ignored, files are transported as they are (like '::').
                        Only a file which is already stored encrypted is an error.
                        push and pull list the ':e:' files first, and in a terminal they wait:
                        Enter goes on without encryption, Esc stops. Without a terminal
                        (stdin is not one) there is only the warning.
                        A config without ':e:' elements: nothing of this is said or asked.
  GITS_ENCRYPTION_SOCKET defined:
                        push encrypts, pull and diff decrypt. A ':e:' file which is still
                        stored plain is used as it is, and encrypted by the next push.

  The form of what is already in the storage (only the storage is changed: one commit, one push):

  gits crypt status            every ':e:' file: stored encrypted (and the keys which open it:
                               fingerprints of ssh keys), plain, or not stored yet. Needs no socket
  gits crypt encrypt --yes     ':e:' files stored plain -> encrypted
  gits crypt decrypt --yes     files stored encrypted -> plain; the rest is left as it is
  gits crypt rekey --yes       files stored encrypted -> the new keys of the encoder process
                               (it has to be started with them), everything is encrypted again
  gits crypt rekey --rewrap-only --yes
                               only the key lines at the top of each file change

    scope, after the verb:
      (nothing)    the ':e:' elements of this project (.git/gits.sh)
      all          the ':e:' elements of every project below the current directory
      --storage    every file of the storage which is encrypted, whatever config it belongs to,
                   also projects which are not on this machine (not for encrypt)
    Without --yes: only the list of files which would change, exit code 1.
    A file is an encrypted one when it is text and starts with the lines '#ssenc1 ...' + '#slot ...'.

  GITS_ENCRYPTION_DETECT=<script>
                        another format behind the socket: the script says whether a stored file
                        is an encrypted one, in place of the rule above. gits then knows nothing
                        about the format. Executed for one file: <script> <absolute path>
                          exit code 0   encrypted; the lines it prints are shown by
                                        'gits crypt status' in [...]
                          exit code 1   not encrypted
                          other         an error, gits stops

Everything which needs the storage clones it to a directory with a random name in the current
directory and removes it at the end.

The tool itself:

  gits --help
  gits --version
  gits --env               the env vars of gits which are defined and change something (not
                           defined, empty or equal to the default: not listed), one per line:
                           NAME=value, with the value gits uses after the env file was applied
  gits --env export        the same as: export NAME=value
                           both can be given to a shell: eval "$(gits --env export)"
                           stdout has only these lines; one line on stderr, starting with
                           '# ', says which env file the values came from
  gits --update            update to the latest release
  gits --update <tag>      install the given release (also an older one), e.g. v0.1.0
  gits --update --check    only say whether there is something newer, change nothing

Lifecycle events: your scripts run between the stages of every command (see LIFECYCLE.md)

  gits events              every event of every command, and which ones have a script right now
  gits events --examples <directory>
                           write an example script of every event (with everything it gets
                           documented at its top) into the directory

  GITS_START=<script>      not an event of a command: the script runs once, as the first thing
                           of a command which has events (before its event START). gits waits
                           for it, a failure stops the command. $1 START, $2 command

  GITS_EXIT=<script>       not an event of a command: the script runs as the last thing of
                           every start of gits (also after an error, Ctrl+C, kill; not kill -9),
                           like "trap ... EXIT" of a shell. $1 EXIT, $2 command, $3 exit code

Env file: at every start gits reads <root of the repository>/.git/.env, and only when
there is no such file <root of the repository>/.env (outside of a repository: ./.env). The
first file which exists is the one. Only the variables of gits are taken from it (lines
NAME=value, nothing is expanded), and what the file defines wins over the shell. An empty
value (GITS_START=) switches off what the shell exports. A .env which is tracked by git is
not read: use .git/.env. A command says in its first line which file was imported.

  Here: {ENV_FILE}

Environment variables (default: what gits uses when nothing is defined, shell: what is
defined in this shell, used by gits: what this run works with; values are between > and <).
When an env file was found, every variable has one more line, named after that file
(.git/.env or .env): what the file defines for it.
A value which is empty or only spaces counts as not defined (besides NO_COLOR):

"#,
        ENV_FILE = envfile::describe()
    );
    out.push_str(&env_list());
    if env_any(ENV_SOURCE).is_none() {
        out.push('\n');
        out.push_str(&red(&format!(
            "  {ENV_SOURCE} is not defined: only --help, --version and --update work without it.\n  Add to ~/.zshrc or ~/.bashrc:\n\n    export {ENV_SOURCE}=\"git@github.com:<owner>/<storage repository>.git\"\n"
        )));
    }
    out
}

/**
 * Every variable an env file can define (src/envfile.rs): the ones of gits itself, their names
 * from before the rename, the two keys of gits_combined, GITS_START, GITS_EXIT and one for
 * every lifecycle event. Not GITS_EVENT_RUNNING: gits defines it for the scripts it starts,
 * a file must not take that mark away. Not HOME and NO_COLOR: they are not variables of gits.
 */
fn env_file_names() -> Vec<String> {
    let mut names: Vec<String> = Vec::new();
    for v in VARS.iter() {
        names.push(v.name.to_string());
        if let Some(old) = util::old_name(v.name) {
            names.push(old.to_string());
        }
    }
    // src/embedded.rs (only compiled into gits_combined): the plain gits takes them from the
    // file too, so both binaries say the same about one file
    names.push("GITS_ENCRYPTION_SSH_PUBLIC_KEY".to_string());
    names.push("GITS_ENCRYPTION_REKEY_SSH_KEY".to_string());
    names.push(events::ENV_START.to_string());
    names.push(events::ENV_EXIT.to_string());
    names.extend(events::variables().into_iter().map(|(name, _)| name));
    names
}

/**
 * The first line of a command: which env file was imported and which variables came from it
 * (nothing when no file changed anything). On stdout, besides the commands whose stdout is
 * data for another program (find, list: paths; url: the address; isinsync: nothing): there it
 * goes to stderr. --version, --env and --help don't come here.
 */
fn env_file_line(command: &str) {
    let Some(line) = envfile::summary() else {
        return;
    };
    match command {
        "find" | "list" | "url" | "isinsync" => eprintln!("{line}"),
        _ => println!("{line}"),
    }
}

// the command itself, between the events START and END
fn dispatch(
    command: &str,
    rest: &[String],
    yes: bool,
    encrypt: bool,
    cwd: PathBuf,
) -> Result<i32, String> {
    events::start(command, &cwd)?;
    events::fire("START", &[], &[])?;

    if command == "update" {
        return update::run(rest);
    }

    // checked before anything else: nothing (besides help, version, events and update) works without the storage
    let Some(source) = env_any(ENV_SOURCE) else {
        return Err(format!(
            "env var {ENV_SOURCE} is not defined or empty, it has to point to the storage repository, e.g.:\n\n  export {ENV_SOURCE}=\"git@github.com:<owner>/<storage repository>.git\"\n\nsee: gits --help"
        ));
    };

    let ctx = Ctx {
        cwd,
        source,
        // the socket, or the mark that this binary encrypts by itself (gits_combined)
        socket: socket::from_env(),
        template: env_any(commands::ENV_TEMPLATE),
    };

    match command {
        "state" => ops::state(&ctx),
        "find" => commands::find(&ctx),
        "diff" => ops::diff(&ctx),
        "isinsync" => ops::isinsync(&ctx),
        "push" => ops::push(&ctx, yes),
        "pull" => ops::pull(&ctx, yes),
        "url" => ops::url(&ctx),
        "crypt" => crypt::run(&ctx, rest, yes),
        "init" => commands::init(&ctx),
        "add" => commands::add(&ctx, rest, encrypt, yes),
        "move" => commands::mv(&ctx, rest),
        "migrate" => commands::migrate(&ctx, rest),
        other => Err(format!("unknown command >{other}<, see: gits --help")),
    }
}

fn run() -> i32 {
    let args: Vec<String> = std::env::args().skip(1).collect();

    let first = args.first().map(|s| s.as_str()).unwrap_or("--help");

    match first {
        "--help" | "-h" | "help" => {
            println!("{}", help());
            return 0;
        }
        "--version" => {
            // stdout is exactly "gits <version>" in BOTH binaries, and nothing else: "gits --update"
            // of every gits which is already installed executes the downloaded binary and
            // accepts it only when its stdout is exactly that line. Which of the two binaries
            // it is goes to stderr: a person in a terminal sees both lines
            println!("gits {VERSION}");
            eprintln!("{NAME} {KIND}");
            return 0;
        }
        "--env" => {
            let export = match args.get(1).map(|s| s.as_str()) {
                None => false,
                Some("export") if args.len() == 2 => true,
                _ => {
                    eprintln!(
                        "{}",
                        red("gits error: --env takes nothing or 'export': gits --env, gits --env export")
                    );
                    return 1;
                }
            };
            // stdout has only the lines (made for eval): where they came from goes to stderr
            eprintln!("# {}", envfile::describe());
            print!("{}", env_lines(export));
            return 0;
        }
        "events" => {
            env_file_line(first);
            return match events::run(&args[1..]) {
                Ok(code) => code,
                Err(e) => {
                    eprintln!("{}", red(&format!("gits error: {e}")));
                    1
                }
            };
        }
        "list" => {
            env_file_line(first);
            let result = std::env::current_dir()
                .map_err(|e| format!("can't read current directory: {e}"))
                .and_then(|cwd| commands::list(&cwd, &args[1..]));
            return match result {
                Ok(code) => code,
                Err(e) => {
                    eprintln!("{}", red(&format!("gits error: {e}")));
                    1
                }
            };
        }
        _ => {}
    }

    let mut yes = false;
    let mut encrypt = false;
    let mut positional: Vec<String> = Vec::new();
    // --update has arguments of its own (--check, a tag)
    let is_update = first == "--update";
    if is_update {
        positional.push("update".to_string());
        positional.extend(args[1..].iter().cloned());
    } else {
        for arg in &args {
            match arg.as_str() {
                "--yes" => yes = true,
                "-e" | "--encrypt" => encrypt = true,
                // gits crypt has flags of its own
                "--storage" | "--rewrap-only" if first == "crypt" => positional.push(arg.clone()),
                flag if flag.starts_with('-') && flag.len() > 1 => {
                    eprintln!(
                        "{}",
                        red(&format!(
                            "gits error: unsupported flag {flag}, see: gits --help"
                        ))
                    );
                    return 1;
                }
                _ => positional.push(arg.clone()),
            }
        }
    }
    let command = positional.first().cloned().unwrap_or_default();
    let rest = &positional[1.min(positional.len())..];

    let cwd = match std::env::current_dir() {
        Ok(d) => d,
        Err(e) => {
            eprintln!(
                "{}",
                red(&format!("gits error: can't read current directory: {e}"))
            );
            return 1;
        }
    };

    env_file_line(&command);

    events::init(&command, &cwd, &args);

    let code = match dispatch(&command, rest, yes, encrypt, cwd) {
        Ok(code) => code,
        Err(e) => {
            eprintln!("{}", red(&format!("gits error: {e}")));
            events::fire_quietly(
                "ERROR",
                std::slice::from_ref(&e),
                &[("GITS_EVENT_ERROR", e.clone())],
            );
            // isinsync: 1 means "not in sync", an error must not look like it
            if command == "isinsync" {
                2
            } else {
                1
            }
        }
    };

    // everything temporary is removed by now (also after Ctrl+C: then the exit code is 130)
    let code = if util::interrupted() { 130 } else { code };
    events::fire_quietly(
        "END",
        &[code.to_string()],
        &[("GITS_EVENT_EXIT_CODE", code.to_string())],
    );
    code
}

/**
 * gits ... | head -n 1: the reader closes the pipe, the next println! panics ("failed printing
 * to stdout: Broken pipe"). That is not an error to report: the panic goes on as before (what
 * it unwinds is the same), only its message and the hint about RUST_BACKTRACE are not printed.
 */
fn quiet_broken_pipe() {
    let default = std::panic::take_hook();
    std::panic::set_hook(Box::new(move |info| {
        let payload = info.payload();
        let message = payload
            .downcast_ref::<String>()
            .map(|s| s.as_str())
            .or_else(|| payload.downcast_ref::<&str>().copied())
            .unwrap_or("");
        if message.contains("failed printing to stdout") {
            return;
        }
        default(info);
    }));
}

fn main() {
    // the first thing: before any code reads an env var (and before any thread)
    envfile::load(&env_file_names());
    quiet_broken_pipe();
    util::install_signal_handlers();
    // run() has returned: everything temporary is already removed
    let code = run();
    // like "trap ... EXIT": whatever was started and however it ended
    let args: Vec<String> = std::env::args().skip(1).collect();
    let command = match args.first().map(|s| s.as_str()) {
        Some("--update") => "update".to_string(),
        _ => args
            .iter()
            .find(|a| !a.starts_with('-'))
            .cloned()
            .unwrap_or_default(),
    };
    if let Ok(cwd) = std::env::current_dir() {
        let code = if util::interrupted() { 130 } else { code };
        events::exit(&command, &cwd, code);
    }
    if util::interrupted() {
        eprintln!("{}", yellow("gits: interrupted"));
        std::process::exit(130);
    }
    std::process::exit(code);
}
