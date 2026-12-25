# ThisGuy Ghostgram

**English** · [Русский](README.ru.md)

Fork of [ichmagmaus111/ghostgram](https://github.com/ichmagmaus111/ghostgram) on Telegram iOS 13.5. See the upstream repository for the base feature set (Ghost Mode, Anti-Delete, Appearance, Interface, Voice, Calls, Camera Masks, and VLESS core).

## What this fork adds

- **Local Premium**: star badge, name and profile colors, and an emoji status picker backed by your own sticker/emoji packs with expiration.
- **Device & geolocation overrides**: custom device model and GPS/location settings.
- **Bark notifications**: configurable Bark server and key, test pushes, and `thisguy://` deep links straight to the target account, chat, message, or topic.
- **Session & Share Extension protection (opt-in)**: P-256 ECDH pairing with the Share Extension, SQLCipher encryption for account and Postbox databases, AES-256-GCM sealing of `atomic-state` and `login-tokens`, and automatic plaintext MediaBox recovery on iOS.
- **First-launch API setup (Build 3777)**: no hardcoded `api_id` or `api_hash` in the repository or IPA. Enter your own keys from [my.telegram.org](https://my.telegram.org) on first launch; they are stored locally on the device.
- **UI & media extras**: combined media viewer and playback footer layout, message JSON viewer, timed Ghost Mode session, and VLESS / message menu refinements.

## Releases & Installation

Download the latest unsigned ARM64 IPA and `SHA256SUMS` from [**Releases**](https://github.com/steel-snake-sx/ThisGuy-Ghostgram/releases), then sign and install with your own certificate using **Feather**, **ESign**, or **RyukSign**.

## Building

### GitHub Actions

Run **`Build ThisGuy 3777 ARM64 Unsigned IPA`** in the **Actions** tab to produce the unsigned ARM64 IPA, `SHA256SUMS`, and `BUILD-MANIFEST.json`.

### Local macOS build

Requires **macOS 27**, **Xcode 27.1**, **Python 3**, and **Go 1.26.5** (Bazel 9.2.0 is downloaded automatically by `Make.py`).

```bash
git clone --recursive -j8 https://github.com/steel-snake-sx/ThisGuy-Ghostgram.git
cd ThisGuy-Ghostgram

bash Ghostgram/Features/Vless/Core/build-core.sh
cp build-system/ghostgram-configuration.example.json build-system/ghostgram-configuration.json

GG_PATCHES_ONLY=1 bash build-system/GGBuild.sh
python3 -u build-system/Make/Make.py build \
  --configurationPath=build-system/ghostgram-configuration.json \
  --configuration=release_arm64 \
  --unsignedDeviceIPA \
  --buildNumber=3777 \
  --outputBuildArtifactsPath=./out
```

## License

Licensed under **GNU GPL v2.0** ([LICENSE](LICENSE)). Built on [ichmagmaus111/ghostgram](https://github.com/ichmagmaus111/ghostgram) and [TelegramMessenger/Telegram-iOS](https://github.com/TelegramMessenger/Telegram-iOS).
