# TransmissionSwift

**A native Transmission remote control for macOS.** A lightweight, SwiftUI-based alternative to Transmission Remote GUI (transgui) for managing a remote Transmission BitTorrent daemon.

[![Release](https://img.shields.io/github/v/release/jvacek/TransmissionSwift?display_name=release&logo=github)](https://github.com/jvacek/TransmissionSwift/releases)
[![Build](https://img.shields.io/github/actions/workflow/status/jvacek/TransmissionSwift/ci.yml?branch=main&logo=github)](https://github.com/jvacek/TransmissionSwift/actions)
[![Stars](https://img.shields.io/github/stars/jvacek/TransmissionSwift?logo=github)](https://github.com/jvacek/TransmissionSwift)
[![macOS](https://img.shields.io/badge/macOS-26+-lightgrey?logo=apple&logoColor=white)](https://developer.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-6-orange?logo=swift&logoColor=white)](https://developer.apple.com/swift/)
<!--[![Downloads](https://img.shields.io/github/downloads/jvacek/TransmissionSwift/latest/total?logo=github)](https://github.com/jvacek/TransmissionSwift/releases)-->

<img src="imgs/icon.png" alt="TransmissionSwift app icon" width="256">

## Transmission remote control for macOS

TransmissionSwift is a native macOS Transmission remote client. It connects to a
remote Transmission BitTorrent daemon over RPC, so you can manage your torrents
from your Mac without a browser or a web UI — a modern replacement for
Transmission Remote GUI (transgui).

There's a [remote setup guide](https://transmissionswift.jvacek.eu/guides/remote-transmission-macos/),
an [FAQ](https://transmissionswift.jvacek.eu/faq/) and a
[comparison with Transmission Remote GUI](https://transmissionswift.jvacek.eu/comparison/)
on the project site.

<details>
<summary>Features</summary>

- Manage active torrents
  - Start/pause
  - Delete, with or without data
  - Verify
  - Update tracker
  - Set priority, set files as unwanted
  - Change download location
- Add new torrents
  - via .torrent files (drag+drop, or register handler for .torrent files)
  - magnet links or torrent URLs via UI
- Change server settings
  - Enable slow mode
  - Networking config
  - Seeding config
- Combining filters in the sidebar
- Managing torrent labels and assigning colour coding to them
- Path mapping via custom URI patterns
  - Open your files with whatever app you want
  - A few ready presets to open in Cyberduck, reveal in Finder (mounted or not), Open in default app, View in Swizzin web
- App self-updating via Sparkle
- Automatable via Shortcuts.app, Spotlight and Siri
  - Get servers and torrents, and open a torrent from Spotlight
  - Add torrents from files, magnet links or URLs (start paused, choose destination, labels, priority)
  - Pause/resume torrents, remove (with or without data), verify, re-announce
  - Get server and torrent stats, and free space
  - Toggle slow (turtle) mode; set server and per-torrent speed limits

</details>

It is written in Swift and SwiftUI, compiling down to a ~4MB app with minimal resource use.

![TransmissionSwift main window showing a list of torrents](imgs/main.png)

## Install

Two routes, and you only need one of them.

**With Homebrew** (no Gatekeeper step):

```shell
brew install --cask jvacek/tap/transmission-swift
```

That is the whole install. The cask puts the universal build in Applications and
clears the quarantine flag, so macOS opens it without a prompt. The app keeps
itself up to date after that.

**With the download** (unsigned, so macOS makes you approve it once on first
launch): follow the steps under [How to open it](#how-to-open-it).

## How to open it

1. [Download latest unsigned release](https://github.com/jvacek/TransmissionSwift/releases)
1. Find in your downloads, and unzip
1. Try to open the unsigned app (it will fail). **Do not move to trash**, just select "Done"
    <details>
    <summary>Screenshot</summary>
    <img src="imgs/security_bypass/step1.png" alt="macOS Gatekeeper blocking the unsigned TransmissionSwift app on first launch" width="600">
    </details>
1. Follow [instructions here](https://support.apple.com/en-gb/guide/mac-help/mh40616/mac) to bypass the verification (duplicated below for the lazy)
    <details>
    <summary>Screenshot + Instructions</summary>
    <img src="imgs/security_bypass/step2.png" alt="macOS Privacy & Security settings with Open Anyway button" width="600">

    > 1. On your Mac, choose Apple menu > System Settings, then click Privacy & Security in the sidebar. (You may need to scroll down.)
    > 2. Go to Security, then click Open.
    > 3. Click Open Anyway.
    >    This button is available for about an hour after you try to open the app.
    > 4. Enter your login password, then click OK.
    </details>
1. Open again

Alternatively, you can open the project in Xcode and build it from there.

## What's being planned

1. iCloud Sync for settings (Not until I get a Dev licence)
1. Desktop Widgets (Not until I get a dev licence)
1. iPhone Version

## Contributing

I will prioritise reviewing any contributions that help overall stability,
performance, and the above mentioned plans.

Please familiarise yourself with the [architecture](ARCHITECTURE.md) and then
feel free to do your thing.

## Licence

TransmissionSwift is licensed under the [Mozilla Public License 2.0](LICENSE).

MPL is file-level copyleft: you may fork, modify and redistribute it, including
as a Mac App Store build, but any file that already carries the licence notice
and that you change has to be published under MPL-2.0 with its source. Files you
add yourself are yours to license however you like.

Forking is welcome. If the change is useful upstream, send it as a pull request
here instead, so it does not have to be reconciled later and the release keeps
it. No CLA is required; sign off your commits (`git commit -s`).
