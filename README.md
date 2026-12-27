<div align="center">

<img src="docs/images/icon.png" width="128" alt="Audeal's icon: a small radio with a blue dial">

# Audeal

**Experience YouTube Music on the Mac as it should be.**

A fast, reliable music player written in Swift that works without a browser.

![macOS 15 or later](https://img.shields.io/badge/macOS-15%20or%20later-2563bb) ![Swift 6](https://img.shields.io/badge/Swift-6-2563bb) [![MIT License](https://img.shields.io/badge/license-MIT-2563bb)](LICENSE)

[Get Audeal](#get-audeal) · [First steps](#first-steps) · [Features](#features) · [Privacy](#privacy) · [Report a bug](https://github.com/bohdansusaiev/audeal/issues)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/dark-album.png">
  <img src="docs/images/light-album.png" width="900" alt="Audeal's window: the sidebar, a soundtrack album, and Up Next on the right with the playing song in blue">
</picture>

</div>

## Why Audeal

YouTube Music doesn't have a Mac app, so listening means keeping a browser tab open somewhere. Audeal is a normal Mac
window instead.

Back takes you to the spot you scrolled to. Media keys, Control Center, AirPlay and widgets all work. When you hide the
window, the music plays on and Audeal stops drawing it.

## Get Audeal

Audeal used to be called **Fonola**, and the version you can download today, 1.0, still has that name and the old icon.
The next one will be Audeal.

You need a Mac with **macOS 15 or later**. The glass look needs macOS 26.

**With [Homebrew](https://brew.sh)**, in Terminal:

```sh
brew install --cask bohdansusaiev/tap/fonola
```

**Or download it** from the [latest release](https://github.com/bohdansusaiev/audeal/releases/latest): `apple-silicon`
for a Mac with an M chip, `intel` for an older one. Open the file and drag the app to Applications.

macOS will refuse to open the downloaded app the first time. Apple only checks apps from paid developer accounts, and
Audeal doesn't have one yet. Go to **System Settings › Privacy & Security**, scroll down and click **Open Anyway**. You
only do this once. Homebrew users don't see this, because the install removes macOS's download mark from the app.

<details>
<summary><b>Build it yourself</b></summary>

You need [Xcode](https://apps.apple.com/app/xcode/id497799835) 26 or later.

```sh
git clone https://github.com/bohdansusaiev/audeal.git
cd audeal
./scripts/package.sh --open
```

The app ends up in `dist`.
</details>

## First steps

1. Click **Sign In**. Google's own sign-in page opens, and after that your playlists and likes are in the sidebar. You
   can skip this if you only want to search.
2. Press <kbd>⌘</kbd> <kbd>F</kbd>, type a song or an artist, and click what you want to hear.
3. Closing the window doesn't stop the music. Click Audeal in the Dock to get the window back. There's also a menu bar
   player, off by default: **Show Audeal in the menu bar** in Settings.
4. <kbd>⌘</kbd> <kbd>,</kbd> opens Settings, where you can change the theme, move the player and choose what the sidebar
   shows.

## Features

| Listen | Browse | On your Mac |
| --- | --- | --- |
| Your playlists, likes, albums and artists | Home, new releases, charts and search as you type | A floating mini player, and a menu bar player if you want one |
| Synced lyrics | Back and Forward with a two-finger swipe | Media keys, Control Center and AirPlay |
| Up Next, Autoplay and radio | Make and edit playlists | Desktop widgets |
| Podcasts that go on where you stopped, at their own speed | Follow podcasts and see new episodes | 15 seconds back and 30 on, in every player |
| Downloads for offline listening | Comments and related songs | A Dock icon that can move with the music |
| A sleep timer | Light and dark, with the player at the bottom or the side | Runs in macOS's sandbox |

<table>
  <tr>
    <td width="50%"><img src="docs/images/dark-artist.png" alt="An artist's page, with their top songs, latest video and videos"></td>
    <td width="50%"><img src="docs/images/dark-now.png" alt="Now Playing, with the cover's colours filling the window"></td>
  </tr>
  <tr>
    <td align="center">An artist's page</td>
    <td align="center">Now Playing</td>
  </tr>
</table>

## Privacy

Your Google session is stored in the macOS Keychain and goes to Google and YouTube, nowhere else. Signing out deletes it
from your Mac. Audeal has no analytics and no server.

Lyrics come from [LRCLIB](https://lrclib.net). To find them, Audeal sends it the song's title, artist, album and length,
and nothing about you. It also asks GitHub whether there's a new version.

The app runs in macOS's sandbox, so it can reach the internet and your Music folder but not the rest of your files.

## Keyboard shortcuts

| Shortcut | What it does |
| --- | --- |
| <kbd>Space</kbd> | Play or pause |
| <kbd>⌘</kbd> <kbd>→</kbd> / <kbd>⌘</kbd> <kbd>←</kbd> | Next / previous song |
| <kbd>⌘</kbd> <kbd>F</kbd> | Search |
| <kbd>⌘</kbd> <kbd>[</kbd> / <kbd>⌘</kbd> <kbd>]</kbd> | Back / forward |
| <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>N</kbd> | Now Playing |
| <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>M</kbd> | Mini player |

## Questions

<details>
<summary><b>Do I need YouTube Premium?</b></summary>

No, except for songs that YouTube only plays for Premium members.
</details>

<details>
<summary><b>Is this an official app?</b></summary>

No. YouTube and Google have nothing to do with it.
</details>

## Credits

Audeal is based on [ytms](https://github.com/kasvith/ytms) by Kasun Vithanage, and began as a fork of it. Thank you, Kasun!

Released under the [MIT License](LICENSE). YouTube Music is a trademark of Google LLC.
