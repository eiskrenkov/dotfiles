#!/bin/bash
# Installs ~/.ssh/id_rsa from 1Password if it's missing, and saves its passphrase
# in the macOS Keychain so ssh and git signing work without prompts.
#
# 1Password returns the private key unencrypted, so it is piped straight into
# openssl and only ever reaches the disk encrypted with the passphrase.
set -euo pipefail

[ "$(uname)" = Darwin ] || exit 0

item="op://Personal/gaurwofcpc4i2v66bg7nszmr3a"
key="$HOME/.ssh/id_rsa"

KEY_PASSPHRASE="$(op read "$item/Passphrase")"
[ -n "$KEY_PASSPHRASE" ] || { echo "Empty passphrase in 1Password" >&2; exit 1; }

umask 077
mkdir -p "$HOME/.ssh"
tmp="$(mktemp -d "$HOME/.ssh/setup.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT

# Hands the passphrase to ssh-keygen and ssh-add without a prompt
printf '#!/bin/sh\nprintf "%%s\\n" "$KEY_PASSPHRASE"\n' > "$tmp/askpass"
chmod 700 "$tmp/askpass"
export KEY_PASSPHRASE SSH_ASKPASS="$tmp/askpass" SSH_ASKPASS_REQUIRE=force

if [ ! -e "$key" ]; then
  op read "$item/private key" |
    /usr/bin/openssl pkcs8 -topk8 -v2 aes-256-cbc -passout env:KEY_PASSPHRASE -out "$tmp/id_rsa"
  # Re-encrypt in OpenSSH's own format, which is harder to brute-force
  /usr/bin/ssh-keygen -q -p -f "$tmp/id_rsa" > /dev/null
  mv "$tmp/id_rsa" "$key"
fi

# Also checks the passphrase: ssh-add would keep retrying a wrong one forever
/usr/bin/ssh-keygen -y -f "$key" > "$tmp/id_rsa.pub"
[ -e "$key.pub" ] || mv "$tmp/id_rsa.pub" "$key.pub"

SSH_AUTH_SOCK="$(launchctl getenv SSH_AUTH_SOCK)" \
  /usr/bin/ssh-add --apple-use-keychain "$key"
