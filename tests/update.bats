#!/usr/bin/env bats
# update / install / auto-update / uninstall flows, with dnf, systemd and the desktop faked.

load helpers

@test "update on a fresh machine builds and installs the latest version" {
  command -v rpmbuild >/dev/null || skip "rpmbuild not installed"
  run agrpm 'cmd_update'
  echo "$output"
  [ "$status" -eq 0 ]
  [[ $output == *"installed: none, latest: $TEST_VERSION"* ]]
  grep -q "^dnf install -y $T/cache/rpms/$(native_arch)/antigravity-$TEST_VERSION-1\..*\.rpm$" "$T/calls.log"
  [ "$(cat "$T/installed")" = "$TEST_VERSION" ]
}

@test "update does nothing when the installed version is current" {
  echo "$TEST_VERSION" > "$T/installed"
  run agrpm 'cmd_update auto'
  [ "$status" -eq 0 ]
  [[ $output == *"already up to date"* ]]
  ! grep -q '^dnf' "$T/calls.log" 2>/dev/null
  ! grep -q '^GET .*Antigravity\.deb' "$T/curl.log"
}

@test "update reuses a package built earlier" {
  echo 1.0.0 > "$T/installed"
  cached_rpm
  run agrpm 'cmd_update'
  [ "$status" -eq 0 ]
  [[ $output == *"using the package built earlier"* ]]
  ! grep -q '^GET .*Antigravity\.deb' "$T/curl.log"
  [ "$(cat "$T/installed")" = "$TEST_VERSION" ]
}

@test "after installing, older cached packages are removed" {
  echo 1.0.0 > "$T/installed"
  cached_rpm 1.1.0
  cached_rpm
  run agrpm 'cmd_update'
  [ "$status" -eq 0 ]
  [ ! -e "$T/cache/rpms/$(native_arch)/antigravity-1.1.0-1.fc99.$(native_arch).rpm" ]
  [ -e "$T/cache/rpms/$(native_arch)/antigravity-$TEST_VERSION-1.fc99.$(native_arch).rpm" ]
}

@test "a lower version than the installed one is refused unless forced" {
  echo 9.0.0 > "$T/installed"
  cached_rpm
  run agrpm 'cmd_update auto'
  [ "$status" -eq 1 ]
  [[ $output == *"older than the installed 9.0.0"* ]]
  ! grep -q '^dnf' "$T/calls.log" 2>/dev/null
  run agrpm 'cmd_update force'
  [ "$status" -eq 0 ]
  [ "$(cat "$T/installed")" = "$TEST_VERSION" ]
}

@test "a manual update refuses to replace the app while it is open" {
  echo 1.0.0 > "$T/installed"
  echo 99 > "$T/app-running"
  cached_rpm
  run agrpm 'cmd_update'
  [ "$status" -eq 1 ]
  [[ $output == *"Antigravity is running"* ]]
  ! grep -q '^dnf' "$T/calls.log" 2>/dev/null
}

@test "the timer's update waits for the app to close, then installs" {
  echo 1.0.0 > "$T/installed"
  echo 2 > "$T/app-running" # open for two checks, then closed
  cached_rpm
  run agrpm 'cmd_update auto'
  echo "$output"
  [ "$status" -eq 0 ]
  run calls
  [[ ${lines[0]} == "notify Antigravity $TEST_VERSION is ready"* ]]
  [ "${lines[1]}" = "sleep 30" ]
  [[ ${lines[2]} == "dnf install -y "* ]]
  [ "${lines[3]}" = "notify Antigravity updated to $TEST_VERSION" ]
}

@test "the timer gives up waiting after WAIT_FOR_QUIT_HOURS and keeps the package" {
  echo 1.0.0 > "$T/installed"
  echo 99 > "$T/app-running"
  cached_rpm
  run agrpm 'WAIT_FOR_QUIT_HOURS=0; cmd_update auto'
  [ "$status" -eq 0 ]
  [[ $output == *"will retry next run"* ]]
  ! grep -q '^dnf' "$T/calls.log"
  [ "$(cat "$T/installed")" = 1.0.0 ]
}

@test "a second run while one is in progress steps aside (timer) or fails (manual)" {
  exec 8>"$T/lock"
  flock 8
  run agrpm 'cmd_update auto'
  [ "$status" -eq 0 ]
  [[ $output == *"another antigravity-rpm run is in progress"* ]]
  run agrpm 'cmd_update'
  [ "$status" -eq 1 ]
  exec 8>&-
}

@test "the timer waits for the network, a manual run does not" {
  rm -rf "$FAKE_NET"
  run agrpm 'cmd_update auto'
  [ "$status" -eq 1 ]
  [[ $output == *"retrying every minute"* ]]
  [ "$(grep -c '^sleep 60$' "$T/calls.log")" -eq 2 ] # NET_WAIT_MIN=2 in the fakes
  rm -f "$T/calls.log"
  run agrpm 'cmd_update'
  [ "$status" -eq 1 ]
  ! grep -q '^sleep' "$T/calls.log" 2>/dev/null
}

@test "install on a fresh machine: tools, app, then the timer, then the desktop check" {
  fake_self
  run agrpm 'cmd_install'
  echo "$output"
  [ "$status" -eq 0 ]
  [[ $output == *"not installed yet"* ]]
  order=$(grep -n -e '^install_tools' -e '^self update' -e '^systemctl enable' -e '^check_desktop' "$T/calls.log" | cut -d: -f2- | cut -d' ' -f1-2)
  [ "$order" = "$(printf 'install_tools\nself update\nsystemctl enable\ncheck_desktop')" ]
  grep -qx "ExecStart=$T/bin/antigravity-rpm update --auto" "$T/units/antigravity-rpm-update.service"
  grep -qx 'OnBootSec=2min' "$T/units/antigravity-rpm-update.timer"
  grep -qx 'OnCalendar=daily' "$T/units/antigravity-rpm-update.timer"
  grep -qx 'Persistent=true' "$T/units/antigravity-rpm-update.timer"
}

@test "install leaves auto-update off if it was turned off" {
  fake_self
  mkdir -p "$T/etc" && touch "$T/etc/no-auto-update"
  run agrpm 'cmd_install'
  [ "$status" -eq 0 ]
  [[ $output == *"auto-update stays off"* ]]
  ! grep -q '^systemctl enable' "$T/calls.log"
}

@test "install with the app open hands the update to the background service" {
  fake_self
  echo 1.0.0 > "$T/installed"
  echo 99 > "$T/app-running"
  run agrpm 'cmd_install'
  [ "$status" -eq 0 ]
  ! grep -q '^self update' "$T/calls.log"
  grep -qx 'systemctl start --no-block antigravity-rpm-update.service' "$T/calls.log"
}

@test "install reports a failed app install but still turns the timer on" {
  fake_self 1
  run agrpm 'cmd_install'
  [ "$status" -eq 1 ]
  [[ $output == *"installing the app failed"* ]]
  grep -q '^systemctl enable' "$T/calls.log"
}

@test "auto-update off removes the units and remembers the choice" {
  fake_self
  agrpm 'enable_timer' >/dev/null
  [ -f "$T/units/antigravity-rpm-update.timer" ]
  run agrpm 'disable_timer'
  [ "$status" -eq 0 ]
  [ ! -e "$T/units/antigravity-rpm-update.timer" ]
  [ ! -e "$T/units/antigravity-rpm-update.service" ]
  [ -e "$T/etc/no-auto-update" ]
}

@test "uninstall refuses while the app is open" {
  echo "$TEST_VERSION" > "$T/installed"
  echo 99 > "$T/app-running"
  run agrpm 'cmd_uninstall'
  [ "$status" -eq 1 ]
  ! grep -q '^dnf remove' "$T/calls.log" 2>/dev/null
}

@test "uninstall removes the app, timer, cache and script but not user data" {
  fake_self
  echo "$TEST_VERSION" > "$T/installed"
  cached_rpm
  run agrpm 'cmd_uninstall'
  echo "$output"
  [ "$status" -eq 0 ]
  grep -qx 'dnf remove antigravity' "$T/calls.log"
  [ ! -e "$T/installed" ] && [ ! -e "$T/cache" ] && [ ! -e "$T/bin/antigravity-rpm" ]
  [[ $output == *"are kept"* ]]
}
