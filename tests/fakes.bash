# shellcheck shell=bash
# Sourced after antigravity-rpm inside each test: replaces everything that would
# touch the network, root-owned paths, dnf, systemd or the desktop with fakes that
# work inside $T, the test's temp dir.
#   $FAKE_NET/<host>/<path>   what https://<host>/<path> serves (see fixtures.py)
#   $T/installed              the installed antigravity version (absent = none)
#   $T/app-running            how many more checks report the app as open
#   $T/calls.log              every dnf / systemctl / notify / sleep call, in order
#   $T/curl.log               every request, as "GET <url>" or "HEAD <url>"
# shellcheck disable=SC2034 # the variables below are the script's own globals

CACHE="$T/cache"
LOCK="$T/lock"
SELF="$T/bin/antigravity-rpm"
UNIT_DIR="$T/units"
NO_AUTO_FILE="$T/etc/no-auto-update"
NET_WAIT_MIN=2
mkdir -p "$T/bin" "$UNIT_DIR"

log_call() { echo "$*" >> "$T/calls.log"; }

curl() {
  local url="" out="" head=0
  while [ $# -gt 0 ]; do
    case $1 in
      -o) out=$2; shift ;;
      -I) head=1 ;;
      https://*) url=$1 ;;
    esac
    shift
  done
  if [ "$head" = 1 ]; then echo "HEAD $url"; else echo "GET $url"; fi >> "$T/curl.log"
  local f="$FAKE_NET/${url#https://}"
  [ -f "$f" ] || { echo "curl: (22) The requested URL returned error: 404" >&2; return 22; }
  [ "$head" = 1 ] && return 0
  if [ -n "$out" ]; then cp "$f" "$out"; else cat "$f"; fi
}

installed_version() { cat "$T/installed" 2>/dev/null || echo none; }

# Package queries answer from $T/installed; anything else goes to the real rpm.
rpm() {
  if [ "${1:-}" = -q ] && [ "${!#}" = "$PKG" ]; then
    [ -f "$T/installed" ] || return 1
    echo "$PKG-$(cat "$T/installed")-1"
    return 0
  fi
  command rpm "$@"
}

app_running() {
  local n; n=$(cat "$T/app-running" 2>/dev/null || echo 0)
  [ "$n" -gt 0 ] || return 1
  echo $((n - 1)) > "$T/app-running"
}

dnf() {
  log_call "dnf $*"
  local file=${!#}
  case $1 in
    install|reinstall) file=${file##*/}; file=${file#"$PKG"-}; echo "${file%%-*}" > "$T/installed" ;;
    remove) rm -f "$T/installed" ;;
  esac
}

systemctl() {
  log_call "systemctl $*"
  case $1 in
    is-enabled) [ -f "$T/timer-enabled" ] ;;
    enable) touch "$T/timer-enabled" ;;
    disable) rm -f "$T/timer-enabled" ;;
  esac
}

notify() { log_call "notify $*"; }
sleep() { log_call "sleep $*"; }
install_tools() { log_call "install_tools"; }
check_desktop() { log_call "check_desktop"; }
