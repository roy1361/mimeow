<img src="mimeow.png" width="140" alt="MiMeow">

# MiMeow

**A free cat that follows your mouse on the Mac.** MiMeow is an open-source desktop pet for macOS, in the spirit of Neko and oneko, drawn from my real cats.

[See it move](https://heyhalo.tech/mimeow/)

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

MiMeow and MiMei have four kittens. If you like the app, you can buy them some food:

**[Buy them food on Ko-fi](https://ko-fi.com/mime0w)** (card, Apple Pay or Google Pay)

<details>
<summary>Pay with crypto</summary>

- **Solana** (SOL or USDC on Solana): `C8r7tfYpcQd6ufzD7bAq1DomJj8VzESf9NRsJbEV4QAN`
- **Ethereum** (ETH or USDC on Ethereum or Base): `0xD75c5163024443A48270fd222e367c799a856aD4`

Please check the network before you send. Bitcoin does not work with these addresses.

</details>

## A secret friend

Someone else lives in this app. Do you know his name? Type it in Settings, under **Secret code**.

## Questions

**Which Macs does it work on?** Macs with Apple silicon (M1 or newer) and macOS 14 or newer. There is no Windows version, but you can open cat.html from the GitHub project in any browser to see the cat.

**Does the cat get in the way?** You click straight through it. When you watch a video, it steps to the side, and you can hide it from the menu bar. Small or muted videos on X, Instagram, YouTube and TikTok need the optional extension for Brave or Chrome.

**Is it like Neko or oneko?** It is the same idea: a cat that chases your cursor. Neko and oneko use small pixel pictures. MiMeow has a 3D skeleton inside, so it can turn any way and moves smoothly, and it looks like three real cats.

**How do I remove it?** Choose Quit in the cat’s menu, then move MiMeow from the Applications folder to the Trash.

## Thanks

Inspired by [Cat Cursor](https://catcursor.space). MiMeow is a separate project with its own code.

## License

[MIT](LICENSE)
