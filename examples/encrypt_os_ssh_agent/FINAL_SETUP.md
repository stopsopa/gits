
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


```
