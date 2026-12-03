# Changelog

All notable changes to `antigravity-rpm` are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

To release: add a `## [X.Y.Z] - YYYY-MM-DD` section below, set `VERSION=X.Y.Z`
in `antigravity-rpm`, commit, then push the tag `vX.Y.Z`. The release workflow
publishes that section as the release notes.

## [Unreleased]

## [1.0.0] - 2026-12-03

First release.

### Added

- `install`: one command that sets up a machine. It installs the build tools,
  copies the script to `/usr/local/bin`, downloads and installs the latest
  Antigravity as a regular `antigravity` RPM with `dnf`, turns on auto-update
  and checks the desktop integration.
- `update [--wait|--force]`, `check`, `build [--arch A] [DIR]`, `status`,
  `auto-update on|off`, `uninstall` and `version` commands.
- Platform detection from rpm's own architecture (`%{_arch}`), shown by `check`,
  `status` and `update`. It supports x86_64 and aarch64 and stops with a clear
  error on anything else.
- x86_64: the version comes from the app's own update feed
  (`manifest/latest-x64-linux.yml`), and Google's `linux-x64` `.deb` is verified
  against the feed's SHA-512. If the feed cannot be reached, the run fails and
  the timer retries.
- aarch64: the version comes from the `/releases` list, and the package is
  built from Google's `linux-arm` `.deb` (or the tarball if the `.deb` is
  missing). Google publishes no checksum for these files.
- Before building, checks that the version inside `app.asar` matches, and that
  the app's binaries (`antigravity`, `chrome_crashpad_handler`,
  `language_server`) are built for the machine's CPU.
- `build --arch x86_64|aarch64` builds a package for another machine, for
  example an ARM laptop.
- System timer `antigravity-rpm-update.timer`: runs about 2 minutes after boot
  and daily at midnight, catches up missed runs, and waits up to 30 minutes for
  the network.
- If Antigravity is open, the update waits for it to close (up to 24 hours) and
  sends desktop notifications.
- The RPM installs to `/opt/antigravity` with `/usr/bin/antigravity`, a menu
  entry matching the window's Wayland app id (`StartupWMClass=antigravity`), the
  `antigravity://` sign-in handler, icons in 9 sizes and AppStream metadata for
  KDE Discover and GNOME Software.
- Refuses to install a lower version than the installed one unless `--force` is
  given.
- Test suite (`tests/`, bats) and CI on x86_64 and aarch64; a release is
  published only after the tests pass.

[Unreleased]: https://github.com/Thomas-Hoang-04/antigravity-rpm/compare/v1.0.0...HEAD
[1.0.0]: https://github.com/Thomas-Hoang-04/antigravity-rpm/releases/tag/v1.0.0
