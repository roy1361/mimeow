<img src="mimeow.png" width="140" alt="MiMeow">

# MiMeow

A little cat that follows your mouse on the Mac. Modelled on my real cat, MiMeow.

## What it does

- Runs after your mouse, then sits, and falls asleep when you rest
- Holds a pencil when you draw, and holds on with both paws when you drag a file or window
- Rolls while you scroll
- Has a bed in a bottom corner. Move the mouse there and it goes to sleep
- Walks to its bed by itself when the mouse rests. You choose after how long
- Steps aside when you watch a video, washes itself, plays with a yarn ball, then goes to bed
- A settings window with a play area to try everything: my real cats MiMeow, DaMewo and MiMei, 9 more coats, the size and the bed

## Install

You need a Mac with Apple silicon, macOS 14 or newer, and Apple's command line tools (`xcode-select --install`).

```sh
git clone https://github.com/roy1361/mimeow.git
cd mimeow
app/install.sh
```

Then look for the cat in the menu bar.

Only want to see the cat? Open `cat.html` in a browser.

### Browser extension (optional)

For small or muted videos on X, Instagram, YouTube and TikTok, MiMeow needs an extension for Brave or Chrome (tested in Brave):

1. Run `app/install.sh` first
2. Open `brave://extensions` or `chrome://extensions` and turn on **Developer mode**
3. Click **Load unpacked** and choose the `brave-extension` folder
4. Reload the tabs that were already open

## Privacy

MiMeow looks at the mouse position, clicks and scrolling. It never reads the keyboard. The extension only passes on where a video is on the page, not which video. Nothing is sent to the internet.

## Feed the babies

MiMeow and MiMei have four kittens. If you like the app, you can buy them some food with crypto:

- **Solana** (SOL or USDC on Solana): `C8r7tfYpcQd6ufzD7bAq1DomJj8VzESf9NRsJbEV4QAN`
- **Ethereum** (ETH or USDC on Ethereum or Base): `0xD75c5163024443A48270fd222e367c799a856aD4`

Please check the network before you send. Bitcoin does not work with these addresses.

## Thanks

Inspired by [Cat Cursor](https://catcursor.space). MiMeow is a separate project with its own code.

## License

[MIT](LICENSE)
