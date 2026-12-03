# antigravity-rpm

[![Tests](https://github.com/Thomas-Hoang-04/antigravity-rpm/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/Thomas-Hoang-04/antigravity-rpm/actions/workflows/ci.yml)
[![Release](https://github.com/Thomas-Hoang-04/antigravity-rpm/actions/workflows/release.yml/badge.svg)](https://github.com/Thomas-Hoang-04/antigravity-rpm/actions/workflows/release.yml)
[![GitHub Release](https://img.shields.io/github/v/release/Thomas-Hoang-04/antigravity-rpm)](https://github.com/Thomas-Hoang-04/antigravity-rpm/releases/latest)
[![SemVer 2.0.0](https://img.shields.io/badge/semver-2.0.0-blue)](https://semver.org/spec/v2.0.0.html)

Installs and keeps up to date the **Antigravity app** (Google's agent desktop
app — not the Antigravity IDE) on Fedora/RHEL as a normal RPM. One
self-contained script: the RPM spec, desktop entry, AppStream metadata and
systemd units are embedded.

## Install (any Fedora machine, Antigravity installed or not)

Download the script and its checksum from the
[latest release](https://github.com/Thomas-Hoang-04/antigravity-rpm/releases/latest),
check it, then run it:

```bash
curl -fLO https://github.com/Thomas-Hoang-04/antigravity-rpm/releases/latest/download/antigravity-rpm
curl -fLO https://github.com/Thomas-Hoang-04/antigravity-rpm/releases/latest/download/SHA256SUMS
sha256sum -c SHA256SUMS
chmod +x antigravity-rpm
sudo ./antigravity-rpm install
```

With wget instead of curl:

```bash
wget https://github.com/Thomas-Hoang-04/antigravity-rpm/releases/latest/download/antigravity-rpm
wget https://github.com/Thomas-Hoang-04/antigravity-rpm/releases/latest/download/SHA256SUMS
sha256sum -c SHA256SUMS
chmod +x antigravity-rpm
sudo ./antigravity-rpm install
```

`sha256sum -c` must print `antigravity-rpm: OK`; if it does not, delete the file
and download it again. To pin a version, replace `latest/download` with
`download/vX.Y.Z` (for example `download/v1.0.0`).

`install` then:

1. installs the build tools
   (`rpm-build binutils desktop-file-utils ImageMagick …`) and copies itself to
   `/usr/local/bin/antigravity-rpm`;
2. downloads the latest Antigravity, builds
   `antigravity-<ver>-1.<dist>.<arch>.rpm` and installs it with `dnf` — a
   regular package (`dnf list installed antigravity`, `dnf remove antigravity`
   work as usual). On a machine that already has it, it upgrades instead (if the
   app is open, the upgrade waits in the background until you quit it);
3. turns on the daily auto-update timer;
4. checks the desktop integration and prints it:

```
  ok    rpm package: antigravity-2.37.0-1.fc45.x86_64
  ok    command: /usr/bin/antigravity
  ok    app menu entry: /usr/share/applications/antigravity.desktop
  ok    icon: hicolor antigravity.png
  ok    antigravity:// sign-in handler registered
  ok    software center entry (AppStream)
```

### What the package contains

| Path                                                      | Purpose                                                                                                                                                     |
| --------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `/opt/antigravity/`                                       | Google's app, unchanged except `resources/package-type` (removed so the in-app updater does not try `dpkg`)                                                 |
| `/usr/bin/antigravity`                                    | command                                                                                                                                                     |
| `/usr/share/applications/antigravity.desktop`             | app menu entry, `antigravity://` handler for sign-in; `StartupWMClass=antigravity` matches the window's Wayland app id, so the taskbar shows the right icon |
| `/usr/share/icons/hicolor/{16…512}/apps/antigravity.png`  | icons in 9 sizes                                                                                                                                            |
| `/usr/share/metainfo/com.google.antigravity.metainfo.xml` | lists it in KDE Discover / GNOME Software                                                                                                                   |

Icon, desktop and MIME caches are refreshed by Fedora's own RPM file triggers,
exactly as for any other package; the menu updates without logging out.

## Auto-update

A **system** timer (`antigravity-rpm-update.timer`) runs:

- about 2 minutes after every boot (if the network is not up yet — e.g. laptop
  Wi-Fi that connects only after login — it retries every minute for 30 min),
- daily at midnight while the machine stays on (`Persistent=true` catches up a
  missed run at the next boot).

Each run reads the app's own update feed
(`antigravity-hub-auto-updater…/manifest/latest-x64-linux.yml`), downloads
Google's `.deb`, verifies it against the feed's SHA-512, checks the version
inside `app.asar`, builds the RPM and installs it with `dnf`. If Antigravity is
open, you get a notification and it installs as soon as you quit (waits up to 24
h). Downgrades are refused unless `--force`.

### Platforms

The script detects the platform from rpm's architecture
(`rpm --eval '%{_arch}'`) and picks Google's matching build:

| Platform | Version from                                  | Download                                                 | Integrity                                    |
| -------- | --------------------------------------------- | -------------------------------------------------------- | -------------------------------------------- |
| x86_64   | the app's update feed `latest-x64-linux.yml`  | `linux-x64/Antigravity.deb`                              | SHA-512 from the feed                        |
| aarch64  | the `/releases` list (Google has no ARM feed) | `linux-arm/Antigravity.deb`, or the `.tar.gz` if missing | HTTPS only; Google publishes no ARM checksum |

On both, it checks that the app's binaries really are built for this CPU before
packaging them. Other platforms stop with an error: Google has no Linux build
for them. To build for another machine, e.g. an ARM laptop:
`antigravity-rpm build --arch aarch64`.

Built packages are cached in `/var/cache/antigravity-rpm/rpms` (only the latest
is kept). A build needs ~1.5 GB free in `/var/cache` temporarily.

## Commands

| Command                                    | Root |                                                                                                                                         |
| ------------------------------------------ | ---- | --------------------------------------------------------------------------------------------------------------------------------------- |
| `antigravity-rpm install`                  | yes  | set up everything (see above); safe to re-run                                                                                           |
| `antigravity-rpm uninstall`                | yes  | `dnf remove` the app, remove the timer, cache and this script; keeps `~/.config/Antigravity`, `~/.antigravity`, `~/.gemini/antigravity` |
| `antigravity-rpm check`                    | no   | platform, installed vs latest; exit 100 = update available                                                                              |
| `antigravity-rpm update [--wait\|--force]` | yes  | build + install latest now (`--wait`: wait for the app to close)                                                                        |
| `antigravity-rpm build [--arch A] [DIR]`   | no   | only build the RPM into `DIR` (default `./dist`); `--arch x86_64\|aarch64` builds for another platform                                  |
| `antigravity-rpm auto-update on\|off`      | yes  | turn the timer on/off (`install` respects an earlier `off`)                                                                             |
| `antigravity-rpm status`                   | no   | platform, versions, desktop integration, next run, last run log                                                                         |
| `antigravity-rpm version`                  | no   | the script's own version                                                                                                                |

Logs: `journalctl -u antigravity-rpm-update.service`. Script version:
`antigravity-rpm version`. Run now:
`sudo systemctl start antigravity-rpm-update.service`.

## Updating the script itself

The timer updates Antigravity, not this script. To move to a newer script
release, download and check it as in
[Install](#install-any-fedora-machine-antigravity-installed-or-not), then run
`sudo ./antigravity-rpm install` again: it replaces
`/usr/local/bin/antigravity-rpm` and keeps your settings. Changes per version
are in [CHANGELOG.md](CHANGELOG.md).

## Testing

The tests are [bats](https://github.com/bats-core/bats-core) files in `tests/`.
They need no network and no root: `tests/fixtures.py` builds a small fake
Antigravity release (feed, release list, `.deb` and tarball for both platforms),
and `tests/fakes.bash` stands in for `curl`, `dnf`, `systemctl` and
notifications. Package builds use the real `rpmbuild`.

```bash
sudo dnf install bats ShellCheck rpm-build binutils desktop-file-utils ImageMagick appstream
bats tests/
```

`.github/workflows/ci.yml` runs them in a Fedora container on an x86_64 and an
aarch64 runner for every push that changes more than docs, for every pull
request, and before every release.

## Releasing

Add a `## [X.Y.Z] - YYYY-MM-DD` section to `CHANGELOG.md`, set `VERSION=X.Y.Z`
in `antigravity-rpm`, commit, and push a `vX.Y.Z` tag:

```bash
git tag v1.0.0 && git push origin v1.0.0
```

`.github/workflows/release.yml` runs the tests on both platforms, then creates
the release `vX.Y.Z` with that changelog section as its notes and attaches
`antigravity-rpm` and `SHA256SUMS`. It fails without releasing if `VERSION` does
not match the tag or the changelog has no section for it.

## Acknowledgements

Inspired by
[claude-desktop-rpm](https://github.com/ajithakdev/claude-desktop-rpm) by
[ajithakdev](https://github.com/ajithakdev), which does the same for Anthropic's
Claude Desktop. This project borrows its approach: one self-contained script
that installs the vendor's own Linux build only after verifying it, and keeps it
up to date with a systemd timer. Thank you!

## Notes

The packages are unsigned; `dnf` installs local RPMs without a GPG check by
default (`localpkg_gpgcheck=0`).
