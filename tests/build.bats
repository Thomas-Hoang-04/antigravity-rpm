#!/usr/bin/env bats
# Builds real RPMs (rpmbuild) from the fake releases, for both platforms.

load helpers

setup() {
  T=$BATS_TEST_TMPDIR
  FAKE_NET=$T/net
  export T FAKE_NET
  command -v rpmbuild >/dev/null || skip "rpmbuild not installed"
  publish "$TEST_VERSION"
}

other_arch() { if [ "$(native_arch)" = x86_64 ]; then echo aarch64; else echo x86_64; fi; }

# build [ARCH]: latest_release + build_rpm for ARCH (default: this machine), in a fresh
# work dir; the last line of output is the RPM path.
build() {
  agrpm "set_platform ${1:-$(native_arch)}"'
    read -r v u s <<<"$(latest_release)"
    build_rpm "$v" "$u" "$s" "$(mktemp -d "$T/work.XXXXXX")" "$T/out"'
}

@test "native build: a complete, regular RPM" {
  run build
  echo "$output"
  [ "$status" -eq 0 ]
  rpm=${lines[-1]}
  [ "$(rpm -qp --qf '%{NAME} %{VERSION} %{ARCH}' "$rpm")" = "antigravity $TEST_VERSION $(native_arch)" ]

  files=$(rpm -qlp "$rpm")
  grep -qx /usr/bin/antigravity <<<"$files"
  grep -qx /opt/antigravity/antigravity <<<"$files"
  grep -qx /usr/share/applications/antigravity.desktop <<<"$files"
  grep -qx /usr/share/metainfo/com.google.antigravity.metainfo.xml <<<"$files"
  grep -qx /usr/share/icons/hicolor/512x512/apps/antigravity.png <<<"$files"
  if command -v magick >/dev/null; then
    [ "$(grep -c '/apps/antigravity.png$' <<<"$files")" -eq 9 ]
  fi
  # Removed so the in-app updater does not try dpkg; AppArmor does not apply on Fedora.
  ! grep -q 'package-type\|apparmor' <<<"$files"
  # Not setuid: Fedora allows unprivileged user namespaces.
  rpm -qlvp "$rpm" | grep -q '^-rwxr-xr-x .* /opt/antigravity/chrome-sandbox$'
  rpm -qp --requires "$rpm" | grep -qx gtk3
}

@test "the .deb is checked against the feed's SHA-512 (x86_64)" {
  [ "$(native_arch)" = x86_64 ] || skip "the feed exists for x86_64 only"
  run build
  [[ $output == *"SHA-512 matches the update feed"* ]]
  printf 'x' >> "$FAKE_NET"/storage.googleapis.com/antigravity-public/antigravity-hub/*/linux-x64/Antigravity.deb
  run build
  [ "$status" -eq 1 ]
  [[ $output == *"SHA-512 mismatch"* ]]
  [[ $output != *"building the RPM"* ]]
}

@test "cross-build for the other platform" {
  run build "$(other_arch)"
  echo "$output"
  [ "$status" -eq 0 ]
  [ "$(rpm -qp --qf '%{ARCH}' "${lines[-1]}")" = "$(other_arch)" ]
  [[ $output == *"binaries are built for $(other_arch)"* ]]
}

@test "aarch64 builds from the tarball when there is no .deb" {
  publish "$TEST_VERSION" --no-deb
  run build aarch64
  echo "$output"
  [ "$status" -eq 0 ]
  [[ $output == *"no published checksum"* ]] || [[ $output == *"publishes no checksum"* ]]
  rpm -qlp "${lines[-1]}" | grep -q '/apps/antigravity.png$'
}

@test "binaries for the wrong CPU are refused" {
  publish "$TEST_VERSION" --elf "$(other_arch)"
  run build
  [ "$status" -eq 1 ]
  [[ $output == *"is built for $(other_arch), not $(native_arch)"* ]]
}

@test "an archive whose app.asar has another version is refused" {
  publish "$TEST_VERSION" --asar-version 1.2.2
  run build
  [ "$status" -eq 1 ]
  [[ $output == *"archive contains version 1.2.2, expected $TEST_VERSION"* ]]
}

@test "cmd_build --arch writes into the given folder" {
  run agrpm "cmd_build --arch $(other_arch) \"\$T/dist\""
  echo "$output"
  [ "$status" -eq 0 ]
  ls "$T/dist/$(other_arch)/antigravity-$TEST_VERSION-1".*."$(other_arch)".rpm
  [[ $output == *"copy it to an $(other_arch) machine"* ]]
}
