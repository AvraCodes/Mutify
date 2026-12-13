<p align="center"><img src="icon/AppIcon.png" width="160" alt="Mutify icon"></p>

# Mutify

Mutify turns the sound off while an ad plays and turns it back on when the music returns. It comes in two parts:

| Part | Covers |
|---|---|
| **Mac app** (`Sources/`) | The Spotify desktop app, on whatever it plays through: Mac speakers, Bluetooth headphones, AirPlay, and Spotify Connect devices such as an Echo Dot. |
| **Browser extension** (`extension/`) | Music and video sites in Chrome and other Chromium browsers: Spotify Web Player, YouTube Music, YouTube, SoundCloud, Pandora, Deezer, Amazon Music, iHeartRadio, TuneIn, JioSaavn, Gaana and Wynk. |

## Mac app

Needs macOS 13 or later and the Xcode command-line tools.

```bash
./build.sh --install
```

This builds `Mutify.app`, runs its self-test and copies it to `/Applications`. Open it and allow it to control Spotify when macOS asks.

- The menu-bar icon only appears while an ad is muted. To reach the menu at other times (Mute Ads, Open at Login, Quit), open Mutify again from Spotlight and the icon shows for 15 seconds.
- It waits for Spotify's track-change signal instead of polling, with a 5-second backup check only while Spotify is open.
- It sets Spotify's own volume to 0 during an ad and puts your volume back afterwards, so other sound on your Mac isn't affected.

## Browser extension

1. Open `chrome://extensions` and turn on **Developer mode**.
2. Click **Load unpacked** and choose the `extension` folder.

During an ad the tab is muted and shows an **AD** badge on the Mutify icon. When the ad ends the tab is unmuted, unless you had muted it yourself.

It spots ads by YouTube's `.ad-showing` player class, or by an "Advertisement", "Ad" or "Sponsored" label in the tab title or the page's media info. Sites change their players, so a site that labels its ads differently may slip through.

Test the detection with:

```bash
node extension/test.js
```

## Limits

- Other desktop music apps (for example the Deezer or Amazon Music Mac apps) aren't covered: macOS gives no public way to see what they're playing.
- Safari isn't supported; its extensions need an Xcode project and signing.
- Muting a web player tab doesn't silence a Spotify Connect device that the tab is controlling.
