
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

```sh

# install binaries for this 
# and the encryption project 

GITS_VERSION="v2.0.0 find version up to date"
GITS_VERSION="v2.0.0"
wget -O gits \
  https://github.com/stopsopa/gits/releases/download/${GITS_VERSION}/gits-darwin-arm64
mkdir -p ~/.gits
mv gits ~/.gits/
chmod 755 ~/.gits/gits
~/.gits/gits --help
# then ~/.zshrc & ~/.bashrc https://github.com/stopsopa/gits#install:~:text=Add%20two%20lines%20to%20the%20startup
source ~/.zshrc
gits --help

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
