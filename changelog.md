# Changelog

Special shoutout to my new sponsors! Thank you very much. [Feel free to join them ;)](https://transmissionswift.jvacek.eu/donate/)

## 0.9.3

22nd December 2026

- Checking a skipped file on a finished, stopped torrent now resumes it, so the file actually downloads (Thanks @dmikhalsky)

## 0.9.2

16th December 2026

- Privacy: crash reports no longer include server addresses or tracker URLs
  - Versions up to 0.9.1 could send them, despite the app saying otherwise. This only affects you if you turned crash reports on
- Fix a crash when choosing another .torrent with fewer files in the Add Torrent sheet
- Refresh less often while the window is hidden, and catch up as soon as it's visible again
- Crash reports include window and display sizes, to track down a crash at launch on macOS 27

## 0.9.1

13th December 2026

- Rewrite strings to support translations
  - Simplified Chinese translation (Thanks @ntbowen)
- Install with Homebrew: `brew install --cask jvacek/tap/transmission-swift`
- The sidebar and inspector toolbar toggles follow the app language
- The torrent list no longer rebuilds every visible cell once a minute to age the relative dates
- Crash and Hang report improvements
  - App hangs are grouped by where they happen, instead of all landing in one report
  - The CPU figure attached to reports counts the app's running threads, so it no longer reads 0%

## 0.9.0

29th November 2026

- Inspector
  - Tracker cards have an actions menu
  - Rename, Set Location and Edit Labels are icon buttons now
  - Last Activity no longer flickers on every poll (thanks @dmikhalsky!)
- Torrent list
  - Relative dates age on their own
  - Anything under a minute reads "Just now"
- Settings
  - Refresh intervals are named by what they refresh: Full torrent list, Incremental changes, Free space, each with a line under it
- Support localisation
  - Sizes, speeds, durations, progress and ratios format the local way ("1,25", "47 %")
  - Names, labels and tags sort as Finder does, so Č comes after C rather than after Z
- Other
  - Simplify the help text on the path when adding a new torrent
  - Duplicating a server reports when its stored password couldn't be copied
  - Spotlight entries refresh whenever the server list changes
  - "Reannounce to Trackers" is spelled the same in the menu, the context menu and Shortcuts
  - Stabilise text, English (UK) throughout

## 0.8.2

27th November 2026

- Fix crash-loop on launch when a window is restored into a display it no longer fits
  - Just a note: This issue was raised via the opt-in crash reports. Thank you for turning it on, whoever in Romania with an M1 Max you are.

## 0.8.1

24th November 2026

- Add some extra context to the crash reports so they're a bit more meaningful.

## 0.8.0

14th November 2026

- Requires macOS 26.1 or later
- Connections
  - Reconnects on its own after a daemon restart, sleep or network change, with a Reconnecting label
  - Shows an error when a server can't be reached, instead of connecting forever
  - Actions and open sheets no longer go to the previous server after switching
- Torrent list
  - Drag torrents out as magnet links, and type a name to jump to one
  - Set priority from the Torrent menu, and see re-check progress while a torrent verifies
  - Resume and Pause are only enabled when they would change something
  - Stopped, finished and errored torrents show under Paused, and torrents waiting to verify under Checking
  - Finder-like look: system row height, flat tag pills, and a header and status bar that blend into the window
  - Fixed a stale Active count, quick header clicks not flipping the sort, and tag colours after a light/dark switch
- Inspector
  - Now a native column like Xcode's, with its tabs at the top and resizing that works
  - The file list works with the keyboard and VoiceOver, and sorts from a Sort By menu
  - The Peers tab fits the column, Rename sits next to the name in Metadata, and the empty Options tab is gone
- Window
  - Search from a magnifier button (click or ⌘F), and the server switcher shows the server's name
  - No more clipped sidebar and inspector on narrow windows
  - Closing and reopening the window keeps the torrent list, and clears the Dock badge while it's closed
- Settings
  - Servers are listed like mappings and edited in their own sheet, with address and port checks and a way to remove the saved password
  - Asks before removing a server or mapping. Removing a server also deletes its password and its Spotlight entries
  - A damaged server list is kept as a copy, and the app tells you where
- Sheets
  - Every sheet has the same title and buttons, and Cancel really cancels
  - Editing labels on several torrents only adds or removes the labels you changed
- Less work while idle and smoother sorting on large lists

## 0.7.3

11th November 2026

- Choose which files a `.torrent` downloads when adding it, with per-file priority
  - Filter the file list
  - Bulk prio/download changes
- Add URL support to Magnet's add tab.
- Add some menu actions and keyboard shortcuts
  - resume, pause, start/stop selected and all, remove, remove with data, copy magnet link, copy name, edit labels, set location, rename, find, inspector and sidebar toggles
- Improve GeoIP DB handling, cutting down RAM usage by ~90 MB

## 0.7.2

3rd Nov 2026

- Modify trackers from torrent inspector (add, remove, move, change)

## 0.7.1

25th Oct 2026

- Fix Inspector's file progress and tracker stats not updating
- Add an incremental refresh interval, move the full refresh default to 15 seconds
- Show a country flag next to each peer in the torrent inspector
  - Local lookups against cached DB
  - Refresh toggle in settings

## 0.7.0

9th Oct 2026

- Add App Intents support
  - Adds TransmissionSwift to Shortcuts.app
    - Get server stats
    - Manage torrents (adding, removing, verifying, re-announcing)
    - Change speed limits server/torrent-wide
  - Allows control from Spotlight and non-AI Siri
- Fix definiton of "Active" status
- Add opt-in for crash reporting
- Fix Favicon cache behaviour to an actual request cache
- Move file mappings to Application settings as app-wide entries
  - Each mapping can apply to all servers, all local servers, all remote servers, or only selected ones
  - Existing per-server mappings are migrated on first launch; identical ones merge into one entry scoped to the servers they were on, or all servers
- Add donation link to the status bar
  - Add option to hide it (and also the bug report link)
- Major refactor behind the scenes
- Thin down the release binaries

## 0.6.4

3rd Oct 2026

- Add option to remove .torrent files after deletion
- Persist the .torrent delete option from settings and have the add sheet read from it

## 0.6.3

3rd Oct 2026

- Label the universal binary release
- Separate appcasts for universal and arm64 releases
  - **If you used the auto-updater from an arm64 release, it installed the universal over it, just FYI**

## 0.6.2

1st Oct 2026

- Fix in-app updates failing to install on sandboxed builds (Sparkle's Installer XPC service was never enabled).
  - Note: **versions ≤ 0.6.1 must update to this release manually once**; automatic updates resume after that.

## 0.6.1

25th septh 2026

- Implement torrent renaming

## 0.6.0

24th septh 2026

- Split settings page into two: Application and server settings
- Implement server settings
- Fix UI bugs in settings pages

## 0.5.6

24th Sept 2026

- Add a button and menu item to open a new github issue with the versions pre-filled
- Fix the seedcount column
- Preserve inspector closed/open state
- Fix the "Hide this column" function

## 0.5.5

23 Sept 2026

- Group the items in the column menu
- Add a bunch of new columns
  - Dates & Time (existing: Added)
    - Completed
    - Started
    - Last Active
    - Download Time
    - Seeding Time
  - Totals (new group)
    - Total DL
    - Total UL
    - Remaining
    - Size When Done
  - Limits (new group)
    - DL Limit
    - UL Limit
    - Ratio Limit
    - Idle Limit
    - Peer Limit

## 0.5.4

20th September 2026

- Fix torrent-table column restore logic
- Fix missed sentinel value in ratio column
- Fix "Known folders" in Set Location modal
- Add "Known folders" dropdown to the "Add torrent" modal
- Move known folders to drop-down
- Try simplify UX for the relative path in set location field
- Handle Add exceptions

## 0.5.3

- Fix the signature of the thinned ARM-only release

## 0.5.2

- Add "Set Location" to change a torrent's download location on the daemon (single + bulk via the table context menu, inspector, and toolbar), with a "Move data" option and a full-path preview
- Paths in "Set Location" are relative to the daemon's default download dir (or absolute from `/`); `..`/`.` are resolved, and known folders are suggested
- Add favicons to tracker inspector
- Wire up the RPC for comment, creator, dateCreated, isPrivate, downloadedEver, uploadedEver, activityDate, magnetLink.
- Add the above to the torrent inspector
- Add server stats under the (i) popover

## 0.5.1

25th August 2026

- Redesign Torrent add menu
- Make CMD+O open the Add torrent sheet
- Fix colours that wouldn't change when triggering dark/light modes
- Show active speed limits on the bottom status bar
- Remove turtle mode toggle from the top nav
- Move turtle mode toggle closer to the limits

## 0.5.0

24th August 2026

- Redesign of the settings page
- Implement RPC calls for controlling the daemon's config (via settings)
  - Speed controls
  - Seeding controld
  - Networking + Port checking
  - Blocklist Updating
- Big reorg in the source

## 0.4.1

24th August 2026

- Add support for setting torrent priorities
- Add support for setting file-level priorities
- Add a "no label" section under labels
- Fix a bug where if filtering on a torrent/label/folder, removing the last instance of aforementioned would get you stuck in a filter impossible to get out of.

## 0.4.0

24th August 2026

- **Implement file mapping via URI patterns**
  - Presets for Locally hosted daemons, Cyberduck, Swizzin files, SSHFS/rsync
  - Works via URIs so you can choose whatever protocol you want
  - Option to override the default app that would receive the URI (e.g. to VLC for http:// or sftp:// addresses)
  - Placeholder substitution system so you can make your mappings dynamic
    - Options for encoding your credentials for HTTP basic auth
    - Help with explanations available next to the placeholder dropdown
- Allow duplicating server profiles
- Redesign the file list in the inspector
- Add action for updating the tracker

## 0.3.0

23rd August 2026

- Allow multiple tags to be set on a torrent
- Add colour-coding to the tags
- Adjust background colour of progress bar

## 0.2.2

23rd August 2026

- Change build version numbering to allow multiple releases on same day
- Simplify release flow

## 0.2.1

23rd August 2026

- Fix favicons not fetching
- Show entire changelog in sparkle

## 0.2.0

23rd August 2026

- Major rewrite of the main table to NSTableView directly instead of using the SwiftUI table due to perf and stability
- Fetching favicons for trackers for the sidebar
- Testing suite improvements
- Links in tracker messages are clickable in inspector
- Add snapshot feature to help with troubleshooting
- Do a quick refresh after start/pause to get a quicker refresh on the rows
- Add Apple Silicon-only builds
- Add little about view + page

## 0.1.0

11th July 2026

This is basically the first stable release. These are some of the things that work at this point:

- Adding torrents
  - Using torrent file, or magnet link
  - Handling .torrent file registrations
  - Drag and drop
  - Add paused
  - Set priority and destination folder
  - Add Label
- Filtering torrents
  - Select multiple criteria for subfilter
  - Favicons on torrent lists
  - Download paths relative to default path
  - Collapsable sections
- Store multiple servers
- Free space check
- Turtle mode
- Torrent list
  - Search
  - Start/stop torrents
  - Torrent inspector
    - View details only
  - Verify local data
  - Delete (with or without data)
