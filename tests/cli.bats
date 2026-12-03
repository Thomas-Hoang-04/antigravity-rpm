#!/usr/bin/env bats
# The command line itself, run as a separate process. Only commands that stop before
# touching the network or the system are run here.

load helpers

script_version() { sed -n 's/^VERSION=\([0-9.]*\).*/\1/p' "$SCRIPT"; }

@test "version prints the script's VERSION" {
  run "$SCRIPT" version
  [ "$status" -eq 0 ]
  [ "$output" = "antigravity-rpm $(script_version)" ]
  run "$SCRIPT" --version
  [ "$output" = "antigravity-rpm $(script_version)" ]
}

@test "no command prints the usage and fails" {
  run "$SCRIPT"
  [ "$status" -eq 1 ]
  [[ $output == *"antigravity-rpm install"* ]]
  [[ $output == *"antigravity-rpm build [--arch A] [DIR]"* ]]
}

@test "root commands ask for root when run without a terminal" {
  [ "$(id -u)" -ne 0 ] || skip "running as root"
  for cmd in "update" "install" "uninstall" "auto-update on" "auto-update off"; do
    # shellcheck disable=SC2086 # split "auto-update on" into two arguments
    run "$SCRIPT" $cmd </dev/null
    [ "$status" -eq 1 ]
    [[ $output == *"needs root"* ]]
  done
}

@test "build rejects an unknown platform and an unknown option" {
  run "$SCRIPT" build --arch riscv64
  [ "$status" -eq 1 ]
  [[ $output == *"x86_64 and aarch64 only, not 'riscv64'"* ]]
  run "$SCRIPT" build --arch
  [ "$status" -eq 1 ]
  [[ $output == *"--arch needs x86_64 or aarch64"* ]]
  run "$SCRIPT" build --bogus
  [ "$status" -eq 1 ]
  [[ $output == *"unknown option --bogus"* ]]
}

@test "auto-update without on/off reports the timer state" {
  run "$SCRIPT" auto-update
  [ "$status" -eq 0 ]
  [[ $output == "auto-update: on" || $output == "auto-update: off" ]]
}
