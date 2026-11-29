# two setups, one result

gits keeps the files of a project which don't belong to its repository (`.env`, local configs)
in one private git repository, the storage. A file marked `:e:` is stored there encrypted, with
an ssh key which stays in the ssh-agent of your terminal.

gits can be installed in two ways. Both store exactly the same encrypted files, so a storage
written by one is read by the other, and you can switch later. They differ in **who does the
encryption**:

|                      | regular `gits`                                                       | `gits_combined`                         |
| -------------------- | -------------------------------------------------------------------- | --------------------------------------- |
| who encrypts         | a separate program, `ssenc`, from the project [encrypt](https://github.com/stopsopa/encrypt) | gits itself: the code of encrypt is compiled into the binary |
| how gits reaches it  | a small server (`server.ts`, Node.js) on a unix socket; gits starts it before each command (`start.sh`) and stops it after (`stop.sh`) | a function call inside the same process |
| to install           | gits, `ssenc`, `start.sh`, `stop.sh`, `server.ts`, Node.js >= 22.18  | one binary                              |
| variables to define  | the storage, the key, the socket, `SSENC_BINARY`, `GITS_START`, `GITS_EXIT` | the storage, the key              |
| the private key      | in the ssh-agent, never in a file gits reads                          | the same                                |

**The regular setup** is gits standing alone: it knows nothing about encryption. It sends one
line of text to a socket ("encode this file into that file") and waits for the reply. Everything
behind the socket is replaceable: the server, the encryptor, even the whole idea of how files
are encrypted. More parts to install and to keep running, but each one can be inspected, logged
and swapped on its own.

**The combined setup** is one special binary which does all of it by itself. Nothing to start,
nothing to stop, no Node.js, no second project to install. Less to go wrong, but the encryption
is fixed: it is always encrypt (`ssenc`).

Not sure which: take `gits_combined`. Take the regular one when you want your own encryptor
behind the socket, or want to see every request in a log.

Pictures of both: [DIAGRAM.md](DIAGRAM.md) (regular) and
[DIAGRAM_COMBINED_BINARY.md](DIAGRAM_COMBINED_BINARY.md) (combined).

# common things


```sh

# NOTE: in case of any errors use `gits --env` to extract how prod gits is configure for work

# for encryption it is important to load key


# then we have to add to ssh-add
ssh-add -L
ssh-add ~/.ssh/gits_encryption
ssh-add -L
ssh-add -l 
ssh-add -d ~/.ssh/gits_encryption.pub  # to remove for testing

# If key is not available then error will be thrown:
$ gits diff
server.ts error: the server replied >error ENV key SHA256:uyxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxRk is not loaded in ssh-agent (check: ssh-add -l)<
/Users/xxxx/.gits/start.sh error: encryption through GITS_ENCRYPTION_SOCKET=>/Users/xxxx/.gits/ssenc.sock< doesn't work (is the key loaded? ssh-add -l). The log of the server: >/Users/xxxx/.gits/server.log< (GITS_SERVER_DEBUG=>true<, "true" switches it on)
gits error: GITS_START: script >/Users/xxxx/.gits/start.sh< ended with exit code 1
```

# using regular gits binary 
(with socket for encryption and server)

gits stands alone here and doesn't encrypt. Along the way there are three more parts: the
encryptor (`ssenc`), a server which calls it (`server.ts`), and the socket gits talks to the
server through. `start.sh` and `stop.sh` start and stop the server around every gits command.
So this section installs two binaries and three scripts, and defines a variable for each part.

```sh

# install binaries for this 
# and the encryption project 

GITS_VERSION="v2.0.3 find version up to date"
GITS_VERSION="v2.0.3"
wget -O gits \
  https://github.com/stopsopa/gits/releases/download/${GITS_VERSION}/gits-darwin-arm64
mkdir -p ~/.gits
mv gits ~/.gits/
chmod 755 ~/.gits/gits
~/.gits/gits --version
# then ~/.zshrc & ~/.bashrc https://github.com/stopsopa/gits#install:~:text=Add%20two%20lines%20to%20the%20startup
source ~/.zshrc
gits --version

ENCRYPT_VERSION="v0.1.0 find version up to date"
ENCRYPT_VERSION="v0.1.0"
wget -O ssenc \
  https://github.com/stopsopa/encrypt/releases/download/${ENCRYPT_VERSION}/ssenc-darwin-arm64
mkdir -p ~/.ssenc
mv ssenc ~/.ssenc/
chmod 755 ~/.ssenc/ssenc  
~/.ssenc/ssenc --version
# then ~/.zshrc & ~/.bashrc https://github.com/stopsopa/encrypt#install-1:~:text=Add%20one%20line%20to%20the%20startup
source ~/.zshrc
ssenc --help

# the server which gits talks to: start.sh, stop.sh, server.ts (needs Node.js >= 22.18)
# all three have to be in the same directory: ~/.gits/, next to the gits binary
mkdir -p ~/.gits
wget -O ~/.gits/start.sh \
  https://raw.githubusercontent.com/stopsopa/gits/main/examples/encrypt_os_ssh_agent/prod/start.sh
wget -O ~/.gits/stop.sh \
  https://raw.githubusercontent.com/stopsopa/gits/main/examples/encrypt_os_ssh_agent/prod/stop.sh
wget -O ~/.gits/server.ts \
  https://raw.githubusercontent.com/stopsopa/gits/main/examples/encrypt_os_ssh_agent/prod/server.ts
ls -la ~/.gits/

# add to ~/.zshrc & ~/.bashrc
# or 
vi ~/.any_shell_common.sh
export GITS_SOURCE=git@github.com:stopsopa/xxxxxxxxx.git
# https://stopsopa.github.io/encrypt/encryptor/#enc=%23ssenc1+lines+ws%3D1+pad%3D16%0A%23slot+pw+argon2id+m%3D65536%2Ct%3D3%2Cp%3D4+B99Ud3kBZxOXdv5uZZZM-w+6f23ZvNyZyst631nuE_dAl1st5bTiB6vbwzVwVX1jJ_I2DRkycosuxrl7fVoseMc%0A__u9W-_r8o9neispfjZHmJlvEnsz10nJueKTlZ4Kg7bihnukc3Wy0bdJl-lABUx9ZsgBOq19eyXXKw_Qbg1Fd7UNPpyI_SvEwhNaPyR9c8Q

export GITS_PULL_TO_SYNC="~/.gits/GITS_PULL_TO_SYNC"
export GITS_ENCRYPTION_SOCKET="~/.gits/ssenc.sock"
export GITS_SOCKET_SERVER_LOG="~/.gits/server.log"
export GITS_SERVER_DEBUG="false" # "true": the server writes its log to GITS_SOCKET_SERVER_LOG
export SSENC_BINARY="$(whereis ssenc | awk '{print $2}')"
  # but actually expand that directly, don't run ssh-keygen in ~/.zshrc or ~/.bashrc
echo "SSENC_BINARY >${SSENC_BINARY}<" # inspect just in case
export GITS_START="~/.gits/start.sh"
export GITS_EXIT="~/.gits/stop.sh"
  # but actually expand that directly, don't run ssh-keygen in ~/.zshrc or ~/.bashrc

# generate or just reuse key
ssh-keygen -t ed25519 -C "gits-encryption" -f ~/.ssh/gits_encryption
ssh-keygen -lf ~/.ssh/gits_encryption.pub 

export GITS_ENCRYPTION_SSH_PUBLIC_KEY="$(ssh-keygen -lf ~/.ssh/gits_encryption.pub | cut -d " " -f 2)"
echo "export GITS_ENCRYPTION_SSH_PUBLIC_KEY=\"${GITS_ENCRYPTION_SSH_PUBLIC_KEY}\""
  # WARNING: put some comments around to explain what key is that

```

# using combined
(gits_combined: the encryption is compiled in, no socket, no server, no ssenc binary, no Node.js)

The opposite of the section above: one special binary, `gits_combined`, with the encryptor
inside. There is no server, no socket and nothing to start or stop, so this section is the
section above with most of it removed: one download, and the six variables which belonged to
the server are gone.

```sh

# install the binary
# the file of the release is gits_combined-..., installed under the name "gits"

GITS_VERSION="v2.0.3 find version up to date"
GITS_VERSION="v2.0.3"
wget -O gits \
  https://github.com/stopsopa/gits/releases/download/${GITS_VERSION}/gits_combined-darwin-arm64
mkdir -p ~/.gits
mv gits ~/.gits/
chmod 755 ~/.gits/gits
~/.gits/gits --version
# then ~/.zshrc & ~/.bashrc https://github.com/stopsopa/gits#install:~:text=Add%20two%20lines%20to%20the%20startup
source ~/.zshrc
gits --version
  # "gits --update" of this binary downloads gits_combined again, not the regular one

# not needed here, compared with the regular binary:
#   the ssenc binary (~/.ssenc/), start.sh, stop.sh, server.ts
#   GITS_ENCRYPTION_SOCKET, GITS_SOCKET_SERVER_LOG, GITS_SERVER_DEBUG, SSENC_BINARY, GITS_START, GITS_EXIT
#
# WARNING: GITS_ENCRYPTION_SOCKET must NOT be defined. When it is, gits_combined does not
# encrypt by itself: it asks the server on that socket, like the regular binary.
# Coming from the regular setup: remove these exports, open a new terminal, and check:
gits --env

# add to ~/.zshrc & ~/.bashrc
# or 
vi ~/.any_shell_common.sh

# we don't need to set all of these (commented), wee need the rest
  export PATH="${HOME}/.gits:${PATH}"
  export GITS_SOURCE=git@github.com:stopsopa/gitstorage.git
  export GITS_PULL_TO_SYNC="~/.gits/GITS_PULL_TO_SYNC"
  # export GITS_ENCRYPTION_SOCKET="~/.gits/ssenc.sock"
  # export GITS_SOCKET_SERVER_LOG="~/.gits/server.log"
  # export GITS_SERVER_DEBUG="true"
  # export SSENC_BINARY="/Users/szdz/.ssenc/ssenc"
  # export GITS_START="~/.gits/start.sh"
  # export GITS_EXIT="~/.gits/stop.sh"
  export GITS_ENCRYPTION_SSH_PUBLIC_KEY="SHA256:xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"

export GITS_SOURCE=git@github.com:stopsopa/xxxxxxxxx.git
# https://stopsopa.github.io/encrypt/encryptor/#enc=%23ssenc1+lines+ws%3D1+pad%3D16%0A%23slot+pw+argon2id+m%3D65536%2Ct%3D3%2Cp%3D4+B99Ud3kBZxOXdv5uZZZM-w+6f23ZvNyZyst631nuE_dAl1st5bTiB6vbwzVwVX1jJ_I2DRkycosuxrl7fVoseMc%0A__u9W-_r8o9neispfjZHmJlvEnsz10nJueKTlZ4Kg7bihnukc3Wy0bdJl-lABUx9ZsgBOq19eyXXKw_Qbg1Fd7UNPpyI_SvEwhNaPyR9c8Q

export GITS_PULL_TO_SYNC="~/.gits/GITS_PULL_TO_SYNC"

# generate or just reuse key
ssh-keygen -t ed25519 -C "gits-encryption" -f ~/.ssh/gits_encryption
ssh-keygen -lf ~/.ssh/gits_encryption.pub 

export GITS_ENCRYPTION_SSH_PUBLIC_KEY="$(ssh-keygen -lf ~/.ssh/gits_encryption.pub | cut -d " " -f 2)"
echo "export GITS_ENCRYPTION_SSH_PUBLIC_KEY=\"${GITS_ENCRYPTION_SSH_PUBLIC_KEY}\""
  # WARNING: put some comments around to explain what key is that
  # here this variable is read by gits itself: it is what switches the encryption on.
  # Not defined (and no socket): ':e:' is ignored, files are stored as they are

# the key has to be loaded, the same as in "common things": ssh-add ~/.ssh/gits_encryption
# If key is not available then error will be thrown by gits itself (there is no start.sh):
$ gits diff
#   ... error ENV key SHA256:... is not loaded in ssh-agent (check: ssh-add -l)

```

# rekey
(all files of the storage get another key, without being decrypted in the storage; works the same with both binaries)

```sh

# generate the new key
ssh-keygen -t ed25519 -C "gits-encryption" -f ~/.ssh/gits_encryption2

# both keys have to be loaded: the old one opens the files, the new one closes them
ssh-add ~/.ssh/gits_encryption ~/.ssh/gits_encryption2
ssh-add -l

# the state before: which key each stored file is encrypted with
gits crypt status --storage
# compare with the fingerprints of the two keys
ssh-keygen -lf ~/.ssh/gits_encryption.pub | cut -d " " -f 2    # the old key: this one is in the list above
ssh-keygen -lf ~/.ssh/gits_encryption2.pub | cut -d " " -f 2   # the new key: not there yet

# the new key is given with GITS_ENCRYPTION_REKEY_SSH_KEY, only for this one command
# (GITS_ENCRYPTION_SSH_PUBLIC_KEY stays the old key: it opens what is stored)

# first without --yes: only the list of what would change
GITS_ENCRYPTION_REKEY_SSH_KEY="$(ssh-keygen -lf ~/.ssh/gits_encryption2.pub | cut -d " " -f 2)" gits crypt rekey --storage

# then for real: one commit, one push
GITS_ENCRYPTION_REKEY_SSH_KEY="$(ssh-keygen -lf ~/.ssh/gits_encryption2.pub | cut -d " " -f 2)" gits crypt rekey --storage --yes

# from now on only the new key opens the storage: gits with the old key fails.
# Change the export in ~/.zshrc & ~/.bashrc (or ~/.any_shell_common.sh) to the new fingerprint:
echo "export GITS_ENCRYPTION_SSH_PUBLIC_KEY=\"$(ssh-keygen -lf ~/.ssh/gits_encryption2.pub | cut -d " " -f 2)\""
source ~/.zshrc

# the state after: every file has the new key
gits crypt status --storage
gits diff

# the old key is not needed in the agent any more
ssh-add -d ~/.ssh/gits_encryption.pub

# WARNING: a rekey doesn't clean the history of the storage: old commits stay readable with the
# old key. Keep ~/.ssh/gits_encryption until you are sure you will not need an old commit.
# WARNING: every other machine which uses this storage needs the new key and the new export too.

```
