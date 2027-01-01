# Mundart Diktat

[Auf Deutsch lesen](README.de.md)

Schweizerdeutsch reden, Hochdeutsch schreiben. A small Mac menu bar app: hold a key, speak Swiss German,
release, and High German text appears where your cursor is.

- **Private.** Speech recognition runs on your Mac, and recordings only exist in memory. The app only goes online when you download a speech model.
- **Swiss spelling.** Always ss, never ß.
- **Your own words.** Keep a list of names and places the model should know.
- **German and English interface.**

> **Status: early.** We have not measured how well it understands free dictation in different dialects.

## Install it

You need a Mac with an Apple chip (M1 or newer) and macOS 14 or newer.

Finished versions appear under [Releases](https://github.com/LucaKern/mundart-diktat/releases). If there is none yet, [build the app yourself](#build-it).

1. Download `Mundart-Diktat.zip`, open it and move the app to your Applications folder.
2. Open the app. macOS says it cannot check it, because the app is not registered with Apple. Close that message.
3. Go to System Settings > Privacy & Security, scroll down and click **Open Anyway** next to Mundart Diktat.

The setup window asks for three things:

1. **Microphone**, to hear you while you hold the key.
2. **Accessibility**, to notice the held key and to insert the text.
3. **Speech model.** One click downloads gcoli Turbo (874 MB).

After an update, macOS may treat the app as a new one. If the key stops working, remove the app from
System Settings > Privacy & Security > Accessibility and allow it again.

## Use it

Hold the **right Option key**, speak, release. You can pick another key in the menu.
If you press any other key while holding, the recording is thrown away, so shortcuts and characters like @ still work.

The app pastes the text and then puts your old clipboard content back. A password copied from a password manager is not put back.
If you switch to another app before the text is ready, nothing is pasted.
In that case, or if the text landed in the wrong place, choose **Copy last text** in the menu.

Under **Speech model** in the menu you can switch between two models, or pick your own file:

| Model | Size | |
| --- | --- | --- |
| gcoli Turbo | 874 MB | fast |
| Gschribe | 1.7 GB | larger, slower |

Click a model to download it. Click again to cancel. The app checks each download before using it,
and keeps the models in `~/Library/Application Support/Mundart Diktat/models`.

## What to expect

The suggested [speech model](https://huggingface.co/gcoli/whisper-large-v3-turbo-swiss-german-mit) is by gcoli.
In its author's test on read Swiss German sentences, 25.9 % of words differed from the reference text,
compared with 28.5 % for the normal Whisper model. Some of these differences are only another way to say the same thing in High German.
It writes High German, not dialect.

## Convert and compare models

The downloads are converted copies of models on Hugging Face. To convert them yourself and add them to the app's list:

```bash
scripts/convert-model.sh            # gcoli Turbo, 1.6 GB download
scripts/convert-model.sh gschribe   # Gschribe, about 3 GB download
```

`mundart-cli` transcribes recordings and shows how long it took:

```bash
swift run -c release mundart-cli --model build/converted/swiss-german-turbo-q8_0.bin recording.wav
```

The larger model is [Gschribe](https://huggingface.co/WenjaDebug/whisper-large-v3-schweizerdeutsch).
Any other Whisper model in whisper.cpp's format works too, both here and in the app.

## Build it

You need Apple's Command Line Tools (`xcode-select --install`).

```bash
scripts/build-app.sh   # builds whisper.cpp and the app
open "build/Mundart Diktat.app"
```

## Develop

`swift test` runs the tests. If your Command Line Tools cannot run them, use Xcode.

| Folder | Content |
| --- | --- |
| `Sources/MundartCore` | Spelling, word list, silence check, key handling, clipboard, model list. No Mac interface, fully tested |
| `Sources/MundartEngine` | Speech recognition with whisper.cpp, and the model download |
| `Sources/MundartDiktat` | The menu bar app |
| `Sources/mundart-cli` | The command line tool |

Did it mishear you? Open an issue with what you said, what you got and roughly where your dialect is from.
Please leave out anything private.

## Related

- [Gschribe](https://github.com/WenjaDebug/schweizerdeutsch-whisper): its own Swiss German model, with a web app and a dictation tool.
- [Handy](https://github.com/cjpais/Handy): offline dictation for many languages on Mac, Windows and Linux.

## Licence

[MIT](LICENSE). Other people's work is listed in [THIRD-PARTY.md](THIRD-PARTY.md).
