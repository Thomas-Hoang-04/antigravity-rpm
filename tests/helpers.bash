# shellcheck shell=bash
# Loaded by every test file (load helpers).

REPO_ROOT=$(cd "$BATS_TEST_DIRNAME/.." && pwd)
SCRIPT=$REPO_ROOT/antigravity-rpm
TEST_VERSION=1.2.3 # the version the fake network publishes
PY=/usr/bin/python3; [ -x "$PY" ] || PY=python3

# Each test gets its own temp dir ($T) and a fresh fake release of $TEST_VERSION.
setup() {
  T=$BATS_TEST_TMPDIR
  FAKE_NET=$T/net
  export T FAKE_NET
  publish "$TEST_VERSION"
}

# publish VERSION [fixtures.py options]: (re)build the fake network.
publish() {
  rm -rf "$FAKE_NET"
  "$PY" -I "$REPO_ROOT/tests/fixtures.py" "$FAKE_NET" "$@"
}

# Runs bash code with the script's functions loaded and the system replaced by
# fakes (tests/fakes.bash). Use with bats' run:  run agrpm 'cmd_check'
agrpm() {
  bash -c 'source "$1"; source "$2"; eval "$3"' agrpm "$SCRIPT" "$REPO_ROOT/tests/fakes.bash" "$1"
}

calls() { cat "$T/calls.log" 2>/dev/null || true; }
native_arch() { rpm --eval '%{_arch}'; }

# A stand-in for the installed copy of the script that "install" runs as "$SELF update".
fake_self() {
  mkdir -p "$T/bin"
  cat > "$T/bin/antigravity-rpm" <<EOF
#!/bin/sh
echo "self \$*" >> "$T/calls.log"
echo "$TEST_VERSION" > "$T/installed"
exit ${1:-0}
EOF
  chmod +x "$T/bin/antigravity-rpm"
}

# A built package in the cache, so update flows skip rpmbuild.
cached_rpm() {
  local dir; dir="$T/cache/rpms/$(native_arch)"
  mkdir -p "$dir"
  touch "$dir/antigravity-${1:-$TEST_VERSION}-1.fc99.$(native_arch).rpm"
}
