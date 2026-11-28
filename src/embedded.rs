/**
 * Only in the binary "gits_combined" (cargo feature "combined", built by compile_combined.sh):
 * the library of https://github.com/stopsopa/encrypt (crate "ssenc") is compiled in, so an
 * element SOURCE:e:TARGET is encrypted by a function call. No encoder process, no socket,
 * nothing to start and stop. See examples/encrypt_os_ssh_agent/RUST_SERVER.md
 *
 * It does what the encoder process of examples/encrypt_os_ssh_agent/server.ts does, with the
 * same variables:
 *
 *   GITS_ENCRYPTION_SSH_PUBLIC_KEY   which key: the fingerprint (SHA256:...) of a key loaded in
 *                                    the ssh-agent (SSH_AUTH_SOCK), or the path of a public
 *                                    key file (*.pub) of such a key
 *   GITS_ENCRYPTION_REKEY_SSH_KEY    the same for the key files get by "gits crypt rekey"
 *
 * The private key never leaves the ssh-agent: the library asks it for a signature.
 *
 * Used only when GITS_ENCRYPTION_SOCKET is not defined: a socket always wins (socket.rs).
 */
use std::fs;
use std::path::Path;

use ssenc::{EncryptOptions, Key, Mode, RekeyOptions};

use crate::socket::EncError;
use crate::util::{env, expand_tilde};

pub const ENV_KEY: &str = "GITS_ENCRYPTION_SSH_PUBLIC_KEY";
pub const ENV_REKEY: &str = "GITS_ENCRYPTION_REKEY_SSH_KEY";

fn error(kind: &str, message: String) -> EncError {
    EncError {
        kind: kind.to_string(),
        message,
    }
}

// errors of the library keep their kind (USAGE | AUTH | MALFORMED | ENV): gits decides by it,
// e.g. MALFORMED = the stored file is not encrypted at all
fn lib(e: ssenc::Error) -> EncError {
    error(e.kind.as_str(), e.message)
}

// value of one of the two variables -> key of the library
fn key(name: &str, value: &str) -> Result<Key, EncError> {
    if value.starts_with("SHA256:") {
        return Ok(Key::ssh_fingerprint(value));
    }
    let path = expand_tilde(value);
    let text = fs::read_to_string(&path).map_err(|e| {
        error(
            "USAGE",
            format!(
                "{name}=>{value}< is neither a fingerprint (SHA256:...) nor a public key file which can be read: {e}"
            ),
        )
    })?;
    Ok(Key::ssh_public_key(text))
}

fn read(path: &Path) -> Result<Vec<u8>, EncError> {
    fs::read(path).map_err(|e| error("USAGE", format!("can't read >{}<: {e}", path.display())))
}

// A new file moved into its place: never a half written file under the final name
fn write(path: &Path, data: &[u8]) -> Result<(), EncError> {
    let mut name = path.file_name().unwrap_or_default().to_os_string();
    name.push(format!(".gits-{}.tmp", std::process::id()));
    let tmp = path.with_file_name(name);
    fs::write(&tmp, data)
        .and_then(|_| fs::rename(&tmp, path))
        .map_err(|e| {
            let _ = fs::remove_file(&tmp);
            error("USAGE", format!("can't write >{}<: {e}", path.display()))
        })
}

pub struct Embedded {
    key: Key,
}

impl Embedded {
    // None: GITS_ENCRYPTION_SSH_PUBLIC_KEY is not defined, this binary has nothing to encrypt with
    pub fn available() -> bool {
        env(ENV_KEY).is_some()
    }

    pub fn new() -> Result<Self, String> {
        let value = env(ENV_KEY).ok_or_else(|| format!("env var {ENV_KEY} is not defined"))?;
        Ok(Embedded {
            key: key(ENV_KEY, &value).map_err(|e| e.to_string())?,
        })
    }

    pub fn encode(&mut self, plain: &Path, encrypted: &Path) -> Result<(), EncError> {
        let input = read(plain)?;
        let mut opts = EncryptOptions {
            mode: Some(Mode::Auto),
            ..Default::default()
        };
        // An encrypted file which is already there is reused: its data key and key lines are
        // kept, so lines which did not change stay byte for byte the same (and a file with no
        // change gives the same file: nothing to commit). The same rule as "ssenc encrypt".
        let mut previous = false;
        if let Ok(existing) = fs::read(encrypted) {
            if existing.starts_with(b"#ssenc1 ") {
                opts.previous = Some(existing);
                previous = true;
            }
        }
        let out = ssenc::encrypt(&input, std::slice::from_ref(&self.key), &opts).map_err(|e| {
            if previous && e.kind == ssenc::ErrorKind::Auth {
                error(
                    "AUTH",
                    format!(
                        "the existing encrypted file >{}< cannot be opened with this key",
                        encrypted.display()
                    ),
                )
            } else {
                lib(e)
            }
        })?;
        write(encrypted, out.as_bytes())
    }

    pub fn decode(&mut self, encrypted: &Path, plain: &Path) -> Result<(), EncError> {
        let out = ssenc::decrypt(&read(encrypted)?, &self.key).map_err(lib)?;
        write(plain, &out)
    }

    // rewrap: only the key lines at the top change, the rest stays byte for byte
    pub fn rekey(&mut self, encrypted: &Path, output: &Path, rewrap: bool) -> Result<(), EncError> {
        let value = env(ENV_REKEY).ok_or_else(|| {
            error(
                "USAGE",
                format!(
                    "rekey: env var {ENV_REKEY} is not defined, it has to name the key the stored files will have afterwards"
                ),
            )
        })?;
        let new_key = key(ENV_REKEY, &value)?;
        let opts = RekeyOptions {
            rotate_data_key: !rewrap,
            kdf: None,
        };
        let out = ssenc::rekey(&read(encrypted)?, &self.key, &[new_key], &opts).map_err(lib)?;
        write(output, out.as_bytes())
    }
}
