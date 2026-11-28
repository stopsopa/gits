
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
