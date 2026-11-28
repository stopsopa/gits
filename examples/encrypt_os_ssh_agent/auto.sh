
_SHELL="$(ps -p $$ -o comm=)"; # bash || sh || zsh
_SHELL="$(basename ${_SHELL//-/})"
case ${_SHELL} in
  zsh)
    _DIR="$( cd "$( dirname "${(%):-%x}" )" && pwd -P )"
    ;;
  sh)
    _DIR="$( cd "$( dirname "${0}" )" && pwd -P )"
    ;;
  *)
    _DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd -P )"
    ;;
esac

# _DIR="examples/encrypt_os_ssh_agent"

cd "${_DIR}"

/bin/bash reset_setup.sh

/bin/bash encrypt.sh

ssh-add keys/key keys/key2

ssh-add -l
# check if key is there

/bin/bash keys.sh

ssh-keygen -lf keys/key.pub

(cd repoa && /bin/bash ../gits.sh diff)

/bin/bash keys.sh

/bin/bash start.sh; echo "exit code $?"

ls tmp

cat server.log

function ask { (echo "${1}"; sleep 0.3) | nc -U tmp/ssenc.sock; }

mkdir -p tmp/hand

# absolute: the server resolves paths against the directory it was started in
H="${_DIR}/tmp/hand"

printf "API_KEY=by-hand\nDB_PASSWORD=secret\n" > "${H}/plain.txt"

ask "encode \"${H}/plain.txt\" \"${H}/encrypted.txt\""

cat "${H}/encrypted.txt"

ask "decode \"${H}/encrypted.txt\" \"${H}/back.txt\""

diff "${H}/plain.txt" "${H}/back.txt" && echo identical

# check that diff for sure if it is true

head -c 100 /dev/urandom > "${H}/plain.bin"

ask "encode \"${H}/plain.bin\" \"${H}/encrypted.bin\""

head -1 "${H}/encrypted.bin"

ask "decode \"${H}/plain.txt\" \"${H}/x.txt\""

ask "hello"

ask "rekey \"${H}/encrypted.txt\" \"${H}/rekeyed.txt\""

tail -8 server.log

rm -rf tmp/hand

/bin/bash stop.sh

ls tmp

/bin/bash stop.sh

/bin/bash gits.sh state

(cd repoa && /bin/bash ../gits.sh push --yes)

(cd repob && /bin/bash ../gits.sh push --yes)

/bin/bash gits.sh state

cat "gits_source/git@github.com:demo__repoa.git/.env"

cat "gits_source/git@github.com:demo__repoa.git/config/local.json"

cat repoa/.env

(cd repoa && /bin/bash ../gits.sh isinsync; echo "exit code $?")

echo "API_KEY=changed" > repoa/.env

(cd repoa && /bin/bash ../gits.sh diff)

(cd repoa && /bin/bash ../gits.sh pull --yes)

cat repoa/.env

ls tmp

cat server.log

/bin/bash reset_setup.sh

ssh-add keys/key keys/key2

# < /dev/null: without a terminal there is only the warning, no waiting for Enter
(cd repoa && GITS_ENCRYPTION_SOCKET= /bin/bash ../gits.sh push --yes < /dev/null)

cat "gits_source/git@github.com:demo__repoa.git/.env"

(cd repoa && GITS_ENCRYPTION_SOCKET= /bin/bash ../gits.sh diff)

(cd repoa && /bin/bash ../gits.sh diff)

(cd repoa && /bin/bash ../gits.sh crypt status)

(cd repoa && /bin/bash ../gits.sh crypt encrypt)

(cd repoa && /bin/bash ../gits.sh crypt encrypt --yes)

(cd repob && /bin/bash ../gits.sh push --yes)

/bin/bash gits.sh crypt status all

ssh-keygen -lf keys/key.pub

head -n 1 "gits_source/git@github.com:demo__repob.git/secrets/token.txt"

head -n 1 "gits_source/git@github.com:demo__repob.git/secrets/cert.bin"

(cd repoa && GITS_ENCRYPTION_SOCKET= /bin/bash ../gits.sh diff)

/bin/bash gits.sh crypt decrypt --storage

/bin/bash gits.sh crypt decrypt --storage --yes

cat "gits_source/git@github.com:demo__repoa.git/.env"

cmp repob/secrets/cert.bin "gits_source/git@github.com:demo__repob.git/secrets/cert.bin" && echo identical

git -C gits_source log --oneline

(cd repoa && GITS_ENCRYPTION_SOCKET= /bin/bash ../gits.sh diff)

KEY="$(ssh-keygen -lf keys/key.pub | cut -d " " -f 2)"

KEY2="$(ssh-keygen -lf keys/key2.pub | cut -d " " -f 2)"

echo "${KEY}"

echo "${KEY2}"

GITS_ENCRYPTION_SSH_KEY="${KEY2}" /bin/bash gits.sh crypt encrypt all --yes

/bin/bash gits.sh crypt status --storage

ssh-keygen -lf keys/key2.pub

(cd repoa && /bin/bash ../gits.sh diff)

(cd repoa && GITS_ENCRYPTION_SSH_KEY="${KEY2}" /bin/bash ../gits.sh diff)

/bin/bash reset_setup.sh

ssh-add keys/key keys/key2

(cd repoa && /bin/bash ../gits.sh push --yes)

(cd repob && /bin/bash ../gits.sh push --yes)

/bin/bash gits.sh crypt status all

/bin/bash gits.sh crypt rekey --storage --yes

GITS_ENCRYPTION_REKEY_SSH_KEY="${KEY2}" /bin/bash gits.sh crypt rekey --storage

GITS_ENCRYPTION_REKEY_SSH_KEY="${KEY2}" /bin/bash gits.sh crypt rekey --storage --yes

/bin/bash gits.sh crypt status --storage

(cd repoa && /bin/bash ../gits.sh diff)

(cd repoa && GITS_ENCRYPTION_SSH_KEY="${KEY2}" /bin/bash ../gits.sh diff)

git -C gits_source log --oneline | head -n 1

(cd repoa && GITS_ENCRYPTION_SSH_KEY="${KEY2}" GITS_ENCRYPTION_REKEY_SSH_KEY="${KEY}" /bin/bash ../gits.sh crypt rekey --rewrap-only --yes)

git -C gits_source show --stat HEAD

(cd repoa && /bin/bash ../gits.sh diff)

/bin/bash gits.sh crypt status --storage

(cd repoa && GITS_ENCRYPTION_SSH_KEY="SHA256:nosuchkey" /bin/bash ../gits.sh diff; echo "exit code $?")

ls tmp

ssh-add -d keys/key.pub

(cd repoa && /bin/bash ../gits.sh diff)

ssh-add keys/key

(cd repoa && /bin/bash ../gits.sh diff)

ssh-add -d keys/key.pub keys/key2.pub

ssh-add -l

/bin/bash stop.sh
