/**
 * The env file: variables of gits defined for one project, which win over what the shell
 * exports (so a variable exported once in ~/.zshrc can be changed, or switched off with an
 * empty value, in one project).
 *
 * Where it is looked for, the first file which exists is the one, the other is not looked at:
 *
 *   1. <base>/.git/.env     never cloned and never pushed: private to one clone
 *   2. <base>/.env
 *
 * <base> is the root of the repository gits was started in (found by walking up from the
 * current directory until a .git, without starting git; GIT_CEILING_DIRECTORIES is respected
 * like git does). A .git which is a file ("gitdir: <path>", a linked worktree or a submodule):
 * the first candidate is <that path>/.env. Outside of a repository: only ./.env.
 *
 * Only the variables gits itself reads are taken, everything else in the file is ignored.
 * Nothing is expanded: no shell reads the file.
 *
 * A <base>/.env which is tracked by git and has a variable of gits in it is NOT read: it
 * arrives with git clone / git pull, and gits has variables which are scripts it runs
 * (lifecycle events), so a repository of somebody else could run anything here.
 *
 * load() is the first thing main() does: the values of the file are put into the environment
 * of the process (std::env::set_var), so all the code which reads env vars, and every child
 * process, sees them. What the shell had before is remembered for --help and --env.
 *
 * Usage:
 *
 *   envfile::load(&names);            // once, first line of main()
 *   envfile::summary()                // "<file> found and imported: A, B", or the refusal
 *   envfile::describe()               // the same, and "no env file ..." / "found, nothing in it ..."
 *   envfile::shell_os("GITS_SOURCE")  // the value the shell had, before the file
 *   envfile::file_value("GITS_SOURCE")
 */
use std::collections::HashMap;
use std::ffi::OsString;
use std::path::{Path, PathBuf};
use std::sync::OnceLock;

struct Loaded {
    // how the file which was read is called in --help: ".git/.env" or ".env"
    label: Option<&'static str>,
    // the file which was read (also one with nothing of gits in it)
    file: Option<PathBuf>,
    // variables of gits found in it, in the order of the file
    values: Vec<(String, String)>,
    // what the shell had before, for the variables the file replaced
    shell: HashMap<String, Option<OsString>>,
    // a tracked .env: the message
    refused: Option<String>,
}

static LOADED: OnceLock<Loaded> = OnceLock::new();

/**
 * The text of an env file as (name, value) pairs, in the order of the file. A name which is
 * there twice: the last value counts (at the place of the first one).
 *
 *   # a comment
 *   NAME=plain value            # a comment after a value without quotes
 *   export NAME="double \"quoted\""
 *   NAME='single $quoted #value'
 *   NAME=
 *
 * Lines which are not NAME=value are skipped.
 */
pub fn parse(text: &str) -> Vec<(String, String)> {
    let mut out: Vec<(String, String)> = Vec::new();
    for line in text.lines() {
        let mut line = line.trim();
        if line.is_empty() || line.starts_with('#') {
            continue;
        }
        if let Some(rest) = line.strip_prefix("export") {
            if rest.starts_with(' ') || rest.starts_with('\t') {
                line = rest.trim_start();
            }
        }
        let Some((name, raw)) = line.split_once('=') else {
            continue;
        };
        let valid = !name.is_empty()
            && !name.starts_with(|c: char| c.is_ascii_digit())
            && name.chars().all(|c| c.is_ascii_alphanumeric() || c == '_');
        if !valid {
            continue;
        }
        let Some(value) = value(raw) else {
            continue;
        };
        match out.iter_mut().find(|(n, _)| n == name) {
            Some(found) => found.1 = value,
            None => out.push((name.to_string(), value)),
        }
    }
    out
}

// what is after "=": None when a quote is not closed (not a line of NAME=value)
fn value(raw: &str) -> Option<String> {
    let start = raw.trim_start();
    if let Some(rest) = start.strip_prefix('"') {
        let mut out = String::new();
        let mut chars = rest.chars();
        while let Some(c) = chars.next() {
            match c {
                '"' => return Some(out),
                '\\' => match chars.next() {
                    Some('"') => out.push('"'),
                    Some('\\') => out.push('\\'),
                    Some(other) => {
                        out.push('\\');
                        out.push(other);
                    }
                    None => return None,
                },
                other => out.push(other),
            }
        }
        return None;
    }
    if let Some(rest) = start.strip_prefix('\'') {
        return rest.find('\'').map(|end| rest[..end].to_string());
    }
    // without quotes: ends at " #" (a comment), spaces around are removed
    let end = raw
        .char_indices()
        .find(|(i, c)| *c == '#' && (*i == 0 || raw[..*i].ends_with([' ', '\t'])))
        .map(|(i, _)| i)
        .unwrap_or(raw.len());
    Some(raw[..end].trim().to_string())
}

/**
 * The root of the repository `cwd` is in, and its git directory. Walks up until a .git is
 * found, like git: a directory of GIT_CEILING_DIRECTORIES is never entered on the way up.
 */
fn repository(cwd: &Path) -> Option<(PathBuf, PathBuf)> {
    let ceilings: Vec<PathBuf> = std::env::var("GIT_CEILING_DIRECTORIES")
        .unwrap_or_default()
        .split(':')
        .filter(|c| !c.is_empty())
        .map(|c| PathBuf::from(c.trim_end_matches('/')))
        .collect();
    let mut dir = cwd.to_path_buf();
    loop {
        let git = dir.join(".git");
        if git.is_dir() {
            return Some((dir, git));
        }
        if git.is_file() {
            // a linked worktree or a submodule: "gitdir: <path>"
            let text = std::fs::read_to_string(&git).ok()?;
            let path = text.lines().next()?.strip_prefix("gitdir:")?.trim();
            let path = PathBuf::from(path);
            let path = if path.is_absolute() { path } else { dir.join(path) };
            return Some((dir, path));
        }
        let parent = dir.parent()?.to_path_buf();
        if ceilings.iter().any(|c| *c == parent) {
            return None;
        }
        dir = parent;
    }
}

fn tracked(base: &Path) -> bool {
    std::process::Command::new("git")
        .current_dir(base)
        .args(["ls-files", "--error-unmatch", "--", ".env"])
        .stdin(std::process::Stdio::null())
        .stdout(std::process::Stdio::null())
        .stderr(std::process::Stdio::null())
        .status()
        .map(|s| s.success())
        .unwrap_or(false)
}

fn find(cwd: &Path, names: &[String]) -> Loaded {
    let mut loaded = Loaded {
        file: None,
        label: None,
        values: Vec::new(),
        shell: HashMap::new(),
        refused: None,
    };
    // (file, the one a clone could deliver, its name in --help)
    let candidates: Vec<(PathBuf, Option<PathBuf>, &'static str)> = match repository(cwd) {
        Some((base, git)) => vec![(git.join(".env"), None, ".git/.env"), (base.join(".env"), Some(base), ".env")],
        None => vec![(cwd.join(".env"), None, ".env")],
    };
    for (file, base, label) in candidates {
        if !file.is_file() {
            continue;
        }
        let Ok(text) = std::fs::read_to_string(&file) else {
            continue;
        };
        let values: Vec<(String, String)> = parse(&text)
            .into_iter()
            .filter(|(name, _)| names.iter().any(|n| n == name))
            .collect();
        if let Some(base) = base {
            // git is started only when the file really has something of gits
            if !values.is_empty() && tracked(&base) {
                loaded.refused = Some(format!(
                    "{} is tracked by git: it is NOT read (a file which comes with a clone must not configure gits). Use .git/.env",
                    file.display()
                ));
                return loaded;
            }
        }
        loaded.file = Some(file);
        loaded.label = Some(label);
        loaded.values = values;
        return loaded;
    }
    loaded
}

/**
 * names: the variables gits reads. Called once, the first line of main(), before any code
 * reads an env var and before any thread is started.
 */
pub fn load(names: &[String]) {
    let mut loaded = match std::env::current_dir() {
        Ok(cwd) => find(&cwd, names),
        Err(_) => Loaded {
            file: None,
            label: None,
            values: Vec::new(),
            shell: HashMap::new(),
            refused: None,
        },
    };
    for (name, value) in &loaded.values {
        loaded.shell.insert(name.clone(), std::env::var_os(name));
        std::env::set_var(name, value);
    }
    let _ = LOADED.set(loaded);
}

// the value exactly as the shell had it, before the file was applied
pub fn shell_os(name: &str) -> Option<OsString> {
    match LOADED.get().and_then(|l| l.shell.get(name)) {
        Some(before) => before.clone(),
        None => std::env::var_os(name),
    }
}

// ".git/.env" or ".env": the name of the env file which was read, None: no env file
pub fn label() -> Option<&'static str> {
    LOADED.get()?.label
}

// Some(""): defined empty in the file
pub fn file_value(name: &str) -> Option<String> {
    LOADED
        .get()?
        .values
        .iter()
        .find(|(n, _)| n == name)
        .map(|(_, value)| value.clone())
}

// the first line of a command: only when the file changed something, or was refused
pub fn summary() -> Option<String> {
    let loaded = LOADED.get()?;
    if let Some(refused) = &loaded.refused {
        return Some(refused.clone());
    }
    let file = loaded.file.as_ref()?;
    if loaded.values.is_empty() {
        return None;
    }
    let names: Vec<&str> = loaded.values.iter().map(|(n, _)| n.as_str()).collect();
    Some(format!(
        "{} found and imported: {}",
        file.display(),
        names.join(", ")
    ))
}

// the same, and the two cases where nothing was imported
pub fn describe() -> String {
    if let Some(text) = summary() {
        return text;
    }
    match LOADED.get().and_then(|l| l.file.as_ref()) {
        Some(file) => format!(
            "{} found, nothing in it is a variable of gits",
            file.display()
        ),
        None => "no env file (.git/.env, .env): only what the shell defines".to_string(),
    }
}

#[cfg(test)]
mod tests {
    use super::parse;

    fn pairs(text: &str) -> Vec<(String, String)> {
        parse(text)
    }

    fn one(text: &str) -> String {
        let all = parse(text);
        assert_eq!(all.len(), 1, "{text}");
        all[0].1.clone()
    }

    #[test]
    fn comments_and_lines_which_are_not_assignments() {
        let text = "# a comment\n\n   # indented\nnot a line at all\n=value\n1A=x\nA B=x\nA =x\nGITS_A=1\n";
        assert_eq!(pairs(text), vec![("GITS_A".to_string(), "1".to_string())]);
    }

    #[test]
    fn export_is_ignored() {
        assert_eq!(
            pairs("export GITS_A=1\nexport\tGITS_B=2\nexportGITS_C=3"),
            vec![
                ("GITS_A".to_string(), "1".to_string()),
                ("GITS_B".to_string(), "2".to_string()),
                ("exportGITS_C".to_string(), "3".to_string()),
            ]
        );
    }

    #[test]
    fn plain_values() {
        assert_eq!(one("A=plain value            # a comment"), "plain value");
        assert_eq!(one("A=  spaces around  "), "spaces around");
        assert_eq!(one("A=a#b"), "a#b");
        assert_eq!(one("A=${HOME}/x $(date)"), "${HOME}/x $(date)");
    }

    #[test]
    fn double_quotes() {
        assert_eq!(
            one(r#"A="/bin/bash \"my scripts/hook.sh\"""#),
            r#"/bin/bash "my scripts/hook.sh""#
        );
        assert_eq!(one(r#"A="a \\ b \n c" # comment"#), r"a \ b \n c");
        assert_eq!(one(r#"A=" kept # here ""#), " kept # here ");
        assert_eq!(one(r#"A="$HOME""#), "$HOME");
    }

    #[test]
    fn single_quotes() {
        assert_eq!(one("A='single $quoted #value'"), "single $quoted #value");
        assert_eq!(one(r"A='a \ b' # comment"), r"a \ b");
    }

    #[test]
    fn empty_values() {
        assert_eq!(one("A="), "");
        assert_eq!(one("A=   "), "");
        assert_eq!(one("A= # only a comment"), "");
        assert_eq!(one("A=\"\""), "");
        assert_eq!(one("A=''"), "");
    }

    #[test]
    fn a_quote_which_is_not_closed_is_not_a_line() {
        assert_eq!(pairs("A=\"open\nB='open\nC=ok"), vec![("C".to_string(), "ok".to_string())]);
    }

    #[test]
    fn a_name_twice_the_last_one_counts() {
        assert_eq!(
            pairs("A=1\nB=2\nA=3"),
            vec![("A".to_string(), "3".to_string()), ("B".to_string(), "2".to_string())]
        );
    }
}
