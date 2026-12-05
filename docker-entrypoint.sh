#!/bin/sh
set -e

# Allow `docker run image -printtoconsole -regtest` (flags only) to mean bitcoind.
if [ "${1#-}" != "$1" ]; then
  set -- bitcoind "$@"
fi

# For Bitcoin Core binaries, make sure the data dir is owned by the bitcoin
# user, then drop root privileges.
case "$1" in
  bitcoind|bitcoin-cli|bitcoin-tx|bitcoin-util|bitcoin-wallet|bitcoin)
    if [ "$(id -u)" = "0" ]; then
      mkdir -p "$BITCOIN_DATA"
      # Only walk the (potentially huge) data dir when ownership is wrong.
      if [ "$(stat -c %u "$BITCOIN_DATA")" != "$(id -u bitcoin)" ]; then
        chown -R bitcoin:bitcoin "$BITCOIN_DATA"
      fi
      exec gosu bitcoin "$@"
    fi
    ;;
esac

exec "$@"
