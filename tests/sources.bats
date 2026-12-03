#!/usr/bin/env bats
# latest_release: where each platform gets its version, download and checksum from.

load helpers

FEED_HOST=antigravity-hub-auto-updater-974169037036.us-central1.run.app
BUCKET_URL=https://storage.googleapis.com/antigravity-public/antigravity-hub

@test "x86_64: version, .deb URL and SHA-512 come from the update feed" {
  run agrpm 'set_platform x86_64; latest_release'
  [ "$status" -eq 0 ]
  IFS=$'\t' read -r version url sha <<<"$output"
  [ "$version" = "$TEST_VERSION" ]
  [ "$url" = "$BUCKET_URL/$TEST_VERSION-424242/linux-x64/Antigravity.deb" ]
  [ "$sha" = "$(sha512sum "$FAKE_NET/${url#https://}" | cut -d' ' -f1 | "$PY" -I -c \
    'import base64, sys; print(base64.b64encode(bytes.fromhex(sys.stdin.read().strip())).decode())')" ]
}

@test "x86_64: a download URL outside Google's bucket is refused" {
  sed -i 's|storage.googleapis.com|evil.example.com|' "$FAKE_NET/$FEED_HOST/manifest/latest-x64-linux.yml"
  run agrpm 'set_platform x86_64; latest_release'
  [ "$status" -eq 1 ]
  [[ $output == *"unexpected download URL"* ]]
}

@test "x86_64: a feed without a .deb checksum is refused" {
  publish "$TEST_VERSION" --no-deb
  run agrpm 'set_platform x86_64; latest_release'
  [ "$status" -eq 1 ]
}

@test "x86_64: a feed with a malformed version is refused" {
  sed -i 's|^version: .*|version: latest|' "$FAKE_NET/$FEED_HOST/manifest/latest-x64-linux.yml"
  run agrpm 'set_platform x86_64; latest_release'
  [ "$status" -eq 1 ]
  [[ $output == *"no usable version"* ]]
}

@test "x86_64: an unreachable feed fails without falling back to the unchecked release list" {
  rm "$FAKE_NET/$FEED_HOST/manifest/latest-x64-linux.yml"
  run agrpm 'set_platform x86_64; latest_release'
  [ "$status" -eq 1 ]
  [[ $output == *"could not read the update feed"* ]]
  ! grep -q '/releases$' "$T/curl.log"
}

@test "aarch64: the newest release from the list, linux-arm .deb, no checksum" {
  run agrpm 'set_platform aarch64; latest_release'
  [ "$status" -eq 0 ]
  IFS=$'\t' read -r version url sha <<<"$output"
  [ "$version" = "$TEST_VERSION" ]
  [ "$url" = "$BUCKET_URL/$TEST_VERSION-424242/linux-arm/Antigravity.deb" ]
  [ -z "$sha" ]
}

@test "aarch64: falls back to the tarball when there is no .deb" {
  publish "$TEST_VERSION" --no-deb
  run agrpm 'set_platform aarch64; latest_release'
  [ "$status" -eq 0 ]
  [[ $output == *"/linux-arm/Antigravity.tar.gz"* ]]
}

@test "aarch64: a release without any ARM build is refused" {
  rm -r "$FAKE_NET"/storage.googleapis.com/antigravity-public/antigravity-hub/*/linux-arm
  run agrpm 'set_platform aarch64; latest_release'
  [ "$status" -eq 1 ]
  [[ $output == *"no linux-arm build of Antigravity $TEST_VERSION"* ]]
}
