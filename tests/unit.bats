#!/usr/bin/env bats
# Small pieces: syntax, lint, version compare, platform detection, ELF and asar readers,
# the generated desktop entry and AppStream file.

load helpers

@test "the script parses" {
  bash -n "$SCRIPT"
}

@test "shellcheck finds no warnings" {
  command -v shellcheck >/dev/null || skip "shellcheck not installed"
  run shellcheck -S warning "$SCRIPT" "$REPO_ROOT"/scripts/*.sh "$REPO_ROOT"/tests/*.bash
  echo "$output"
  [ "$status" -eq 0 ]
}

@test "newer compares versions numerically" {
  run agrpm 'newer 1.10.0 1.9.0 && newer 2.0.0 1.99.99 && ! newer 1.9.0 1.10.0 && ! newer 1.0.0 1.0.0'
  [ "$status" -eq 0 ]
}

@test "valid_version accepts dotted numbers only" {
  run agrpm 'valid_version 2.37.0 && valid_version 10.1 && ! valid_version "2.37 0" && ! valid_version v2.37.0 && ! valid_version ""'
  [ "$status" -eq 0 ]
}

@test "the platform is detected from rpm's architecture" {
  run agrpm 'echo "$RPM_ARCH $NATIVE_ARCH"'
  [ "$output" = "$(native_arch) $(native_arch)" ]
}

@test "x86_64 uses the linux-x64 build and the update feed" {
  run agrpm 'set_platform x86_64; echo "$GOOGLE_ARCH|$FEED|$ELF_MACHINE"; platform_info'
  [ "${lines[0]}" = "x64|latest-x64-linux.yml|62" ]
  [[ ${lines[1]} == *"linux-x64 build, SHA-512 from the update feed"* ]]
}

@test "aarch64 uses the linux-arm build and no feed" {
  run agrpm 'set_platform aarch64; echo "$GOOGLE_ARCH|$FEED|$ELF_MACHINE"; platform_info'
  [ "${lines[0]}" = "arm||183" ]
  [[ ${lines[1]} == *"linux-arm build, no published checksum"* ]]
}

@test "other platforms are refused" {
  run agrpm 'set_platform riscv64'
  [ "$status" -eq 1 ]
  [[ $output == *"x86_64 and aarch64 only, not 'riscv64'"* ]]
}

@test "elf_machine reads the CPU of a binary" {
  printf '\177ELF\002\001\001\000\000\000\000\000\000\000\000\000\003\000\076\000' > "$T/x86"
  printf '\177ELF\002\001\001\000\000\000\000\000\000\000\000\000\003\000\267\000' > "$T/arm"
  printf '#!/bin/sh\necho hi\n' > "$T/script"
  run agrpm 'elf_machine "$T/x86"; elf_machine "$T/arm"; elf_machine "$T/script"; machine_name 62; machine_name 183'
  [ "$output" = "$(printf '62\n183\nnone\nx86_64\naarch64')" ]
}

@test "check_binaries_platform refuses binaries for another CPU" {
  tar -xzf "$FAKE_NET"/storage.googleapis.com/antigravity-public/antigravity-hub/*/linux-arm/Antigravity.tar.gz -C "$T"
  run agrpm 'set_platform aarch64; check_binaries_platform "$T/Antigravity-arm"'
  [ "$status" -eq 0 ]
  run agrpm 'set_platform x86_64; check_binaries_platform "$T/Antigravity-arm"'
  [ "$status" -eq 1 ]
  [[ $output == *"antigravity is built for aarch64, not x86_64"* ]]
}

@test "asar_info reads the version and extracts the icon" {
  tar -xzf "$FAKE_NET"/storage.googleapis.com/antigravity-public/antigravity-hub/*/linux-x64/Antigravity.tar.gz -C "$T"
  run agrpm 'asar_info "$T/Antigravity-x64/resources/app.asar" "$T/icon.png"'
  [ "$output" = "$TEST_VERSION" ]
  [ "$(head -c4 "$T/icon.png" | od -An -c | tr -d ' ')" = '211PNG' ]
}

@test "the desktop entry is valid and matches the app's Wayland id" {
  run agrpm 'write_desktop > "$T/antigravity.desktop"'
  grep -qx 'StartupWMClass=antigravity' "$T/antigravity.desktop"
  grep -qx 'MimeType=x-scheme-handler/antigravity;' "$T/antigravity.desktop"
  command -v desktop-file-validate >/dev/null || skip "desktop-file-validate not installed"
  desktop-file-validate "$T/antigravity.desktop"
}

@test "the AppStream file is valid" {
  agrpm 'write_metainfo 9.8.7' > "$T/m.xml"
  grep -q '<release version="9.8.7"' "$T/m.xml"
  "$PY" -I -c 'import sys, xml.dom.minidom as m; m.parse(sys.argv[1])' "$T/m.xml"
  command -v appstreamcli >/dev/null || skip "appstreamcli not installed"
  appstreamcli validate --no-net "$T/m.xml"
}
