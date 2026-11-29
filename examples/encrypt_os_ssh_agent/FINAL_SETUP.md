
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

# add to ~/.zshrc & ~/.bashrc
# or 
vi ~/.any_shell_common.sh
export GITS_SOURCE=git@github.com:stopsopa/xxxxxxxxx.git
# https://stopsopa.github.io/encrypt/encryptor/#enc=%23ssenc1+lines+ws%3D1+pad%3D16%0A%23slot+pw+argon2id+m%3D65536%2Ct%3D3%2Cp%3D4+B99Ud3kBZxOXdv5uZZZM-w+6f23ZvNyZyst631nuE_dAl1st5bTiB6vbwzVwVX1jJ_I2DRkycosuxrl7fVoseMc%0AN6aGsIEf0LwZ65vovNwnWgCYCQEcUssvLrYMYSjDFmJUe7PU2gfxF3vdExwr6qaiqR_YHC8lU5KA_o5nAr4PYM4Aonoq1FvbRFTo0sKQh28

export GITS_PULL_TO_SYNC="~/.ssenc/GITS_PULL_TO_SYNC"
export GITS_ENCRYPTION_SOCKET="~/.ssenc/ssenc.sock"
export GITS_SOCKET_SERVER_LOG="~/.ssenc/server.log"
export SSENC_BINARY="$(whereis ssenc | awk '{print $2}')"
  # but actually expand that directly, don't run ssh-keygen in ~/.zshrc or ~/.bashrc
echo "SSENC_BINARY >${SSENC_BINARY}<" # inspect just in case
export GITS_START="~/.ssenc/start.sh"
export GITS_EXIT="~/.ssenc/stop.sh"
export GITS_ENCRYPTION_SSH_PUBLIC_KEY="$(ssh-keygen -lf keys/key2.pub | cut -d " " -f 2)"
  # but actually expand that directly, don't run ssh-keygen in ~/.zshrc or ~/.bashrc



```
