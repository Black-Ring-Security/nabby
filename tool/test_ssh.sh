#!/usr/bin/env bash
# Run the SSH integration tests against a disposable loopback-only OpenSSH
# daemon. This never uses the user's SSH config, keys or authorized_keys.
set -euo pipefail
umask 077

sshd_bin="$(command -v sshd || true)"
if [[ ! -x "$sshd_bin" ]] || ! command -v ssh-keygen >/dev/null; then
  echo "Install OpenSSH server and client tools to run the loopback tests." >&2
  exit 1
fi
work="$(mktemp -d "$HOME/.nabby-test.XXXXXXXX")"
daemon_pid=""
cleanup_nabby_test() {
  if [[ -n "$daemon_pid" ]]; then
    kill "$daemon_pid" 2>/dev/null || true
    wait "$daemon_pid" 2>/dev/null || true
  fi
  rm -rf -- "$work"
}
trap cleanup_nabby_test EXIT

ssh-keygen -q -t ed25519 -N "" -f "$work/host"
ssh-keygen -q -t ed25519 -N "" -f "$work/user_key"
# This test-only key matches the encrypted RSA fixture in ssh_integration_test.
ssh-keygen -q -t rsa -b 2048 -N "pass123" -f "$work/user_rsa"
cat "$work/user_key.pub" "$work/user_rsa.pub" > "$work/authorized_keys"
cat > "$work/sshd_config" <<EOF
ListenAddress 127.0.0.1
Port 2222
HostKey "$work/host"
PidFile "$work/sshd.pid"
AuthorizedKeysFile "$work/authorized_keys"
AllowUsers $(id -un)
AuthenticationMethods publickey
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitOpen 127.0.0.1:2222
AllowTcpForwarding local
AllowAgentForwarding no
X11Forwarding no
Subsystem sftp internal-sftp
EOF
"$sshd_bin" -t -f "$work/sshd_config"
"$sshd_bin" -D -e -f "$work/sshd_config" 2>"$work/sshd.log" &
daemon_pid="$!"
for i in {1..100}; do
  if [[ -s "$work/sshd.pid" ]]; then break; fi
  if ! kill -0 "$daemon_pid" 2>/dev/null; then break; fi
  sleep 0.05
done
if [[ ! -s "$work/sshd.pid" ]]; then
  cat "$work/sshd.log" >&2
  exit 1
fi
export NABBY_TEST_DIR="$work"
export NABBY_TEST_HOSTKEY="ssh-ed25519 $(ssh-keygen -l -f "$work/host.pub" | awk '{print $2}')"
export NABBY_TEST_FINGERPRINT="$(ssh-keygen -l -E sha256 -f "$work/user_key.pub" | awk '{print $2}')"
export USER="$(id -un)"
flutter test --no-pub -j 1 -r expanded test/ssh_integration_test.dart "$@" || {
  cat "$work/sshd.log" >&2
  exit 1
}
