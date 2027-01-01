# Mundart Diktat

Schweizerdeutsch reden, Hochdeutsch schreiben. A small Mac menu bar app: hold a key, speak Swiss German,
release, and High German text appears where your cursor is.

- **Private.** Speech recognition runs on your Mac. The app makes no network calls, and recordings only exist in memory.
- **Swiss spelling.** Always ss, never ß.
- **Your own words.** Keep a list of names and places the model should know.
- **German and English interface.**

> **Status: early.** There is no finished download yet, so you build it yourself.
> We have not measured how well it understands free dictation in different dialects.

## Build it

You need a Mac with macOS 14 or newer and Apple's Command Line Tools (`xcode-select --install`).

```bash
scripts/build-app.sh       # builds whisper.cpp and the app
scripts/convert-model.sh   # downloads the speech model (1.6 GB) and converts it
open "build/Mundart Diktat.app"
```

The setup window asks for three things:

1. **Microphone**, to hear you while you hold the key.
2. **Accessibility**, to notice the held key and to insert the text.
3. **Speech model.** Choose `build/converted/swiss-german-turbo-q5_0.bin`. The `q8_0` file is larger and may be a little more accurate.

After a rebuild, macOS may treat the app as a new one. If the key stops working, remove the app from
System Settings > Privacy & Security > Accessibility and allow it again.

## Use it

Hold the **right Option key**, speak, release. You can pick another key in the menu.
If you press any other key while holding, the recording is thrown away, so shortcuts and characters like @ still work.

The app pastes the text and then puts your old clipboard content back.
If the text landed in the wrong place, choose **Copy last text** in the menu.

## What to expect

The [speech model](https://huggingface.co/gcoli/whisper-large-v3-turbo-swiss-german-mit) is by gcoli.
In its author's test on read Swiss German sentences, 25.9 % of words differed from the reference text,
compared with 28.5 % for the normal Whisper model. Some of these differences are only another way to say the same thing in High German.
It writes High German, not dialect.

## Compare models

`mundart-cli` transcribes recordings and shows how long it took:

```bash
swift run -c release mundart-cli --model build/converted/swiss-german-turbo-q5_0.bin recording.wav
```

`scripts/convert-model.sh gschribe` downloads and converts the larger [Gschribe model](https://huggingface.co/WenjaDebug/whisper-large-v3-schweizerdeutsch)
as an alternative. Any other Whisper model in whisper.cpp's format works too, both here and in the app.

## Develop

`swift test` runs the tests. If your Command Line Tools cannot run them, use Xcode.

| Folder | Content |
| --- | --- |
| `Sources/MundartCore` | Spelling, word list, silence check, key handling, clipboard. No Mac interface, fully tested |
| `Sources/MundartEngine` | Speech recognition with whisper.cpp |
| `Sources/MundartDiktat` | The menu bar app |
| `Sources/mundart-cli` | The command line tool |

Did it mishear you? Open an issue with what you said, what you got and roughly where your dialect is from.
Please leave out anything private.

## Related

- [Gschribe](https://github.com/WenjaDebug/schweizerdeutsch-whisper): its own Swiss German model, with a web app and a dictation tool.
- [Handy](https://github.com/cjpais/Handy): offline dictation for many languages on Mac, Windows and Linux.

## Licence

[MIT](LICENSE). Other people's work is listed in [THIRD-PARTY.md](THIRD-PARTY.md).
