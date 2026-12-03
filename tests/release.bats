#!/usr/bin/env bats
# Release bookkeeping: VERSION, CHANGELOG.md and the release-notes extraction.

load helpers

NOTES=$BATS_TEST_DIRNAME/../scripts/release-notes.sh

script_version() { sed -n 's/^VERSION=\([0-9.]*\).*/\1/p' "$SCRIPT"; }

@test "VERSION is X.Y.Z" {
  [[ $(script_version) =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
}

@test "CHANGELOG.md has a dated section for the current VERSION" {
  grep -Eq "^## \[$(script_version)\] - [0-9]{4}-[0-9]{2}-[0-9]{2}$" "$REPO_ROOT/CHANGELOG.md"
  run "$NOTES" "$(script_version)"
  [ "$status" -eq 0 ]
  [ -n "$output" ]
}

@test "release notes are one version's section, without links or blank edges" {
  cat > "$T/CHANGELOG.md" <<'EOF'
# Changelog

## [Unreleased]

- not yet

## [1.1.0] - 2026-12-10

### Fixed

- newer fix

## [1.0.0] - 2026-12-03

First release.

### Added

- the thing

[Unreleased]: https://example.com/compare/v1.1.0...HEAD
[1.1.0]: https://example.com/v1.1.0
[1.0.0]: https://example.com/v1.0.0
EOF
  run "$NOTES" 1.0.0 "$T/CHANGELOG.md"
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf 'First release.\n\n### Added\n\n- the thing')" ]
  run "$NOTES" v1.1.0 "$T/CHANGELOG.md" # a tag works too
  [ "$output" = "$(printf '### Fixed\n\n- newer fix')" ]
}

@test "release notes fail for a version without a section" {
  run "$NOTES" 9.9.9
  [ "$status" -eq 1 ]
  [[ $output == *"no '## [9.9.9]' section"* ]]
}

@test "release notes fail for an empty section" {
  printf '## [2.0.0] - 2026-12-12\n\n## [1.0.0] - 2026-12-03\n\n- x\n' > "$T/CHANGELOG.md"
  run "$NOTES" 2.0.0 "$T/CHANGELOG.md"
  [ "$status" -eq 1 ]
}
