# ThisGuy Ghostgram

**Русский** · [English](README.md)

Форк [ichmagmaus111/ghostgram](https://github.com/ichmagmaus111/ghostgram) на базе Telegram iOS 13.5. Полный список базовых возможностей (режим призрака, Anti-Delete, оформление, интерфейс, голос, звонки, маски камеры и ядро VLESS) смотрите в основном репозитории.

## Что добавлено в этом форке

- **Local Premium**: значок-звезда, цвета имени и профиля, выбор эмодзи-статуса из собственных наборов стикеров/эмодзи со сроком действия.
- **Подмена устройства и геолокации**: настройка модели устройства и координат GPS.
- **Уведомления через Bark**: свой сервер и ключ, тестовые пуши и диплинки `thisguy://` сразу в нужный аккаунт, чат, сообщение или тему.
- **Защита сессий и Share Extension (включается вручную)**: спаривание по P-256 ECDH с Share Extension, шифрование баз аккаунтов и Postbox через SQLCipher, шифрование `atomic-state` и `login-tokens` через AES-256-GCM и автоматическое восстановление plaintext MediaBox на iOS.
- **Ввод API при первом запуске (сборка 3777)**: `api_id` и `api_hash` не зашиты в репозиторий и IPA. На первом запуске вводятся свои ключи с [my.telegram.org](https://my.telegram.org) и хранятся локально на устройстве.
- **Дополнения интерфейса и медиа**: объединённый просмотр медиа и доработанный футер плеера, просмотр JSON сообщения, сессия Ghost Mode по таймеру, доработки VLESS и меню сообщений.

## Релизы и установка

Готовый неподписанный ARM64 IPA и `SHA256SUMS` доступны в разделе [**Releases**](https://github.com/steel-snake-sx/ThisGuy-Ghostgram/releases). Подписывается своим сертификатом через **Feather**, **ESign** или **RyukSign**.

## Сборка

### GitHub Actions

Вкладка **Actions** → **`Build ThisGuy 3777 ARM64 Unsigned IPA`** собирает неподписанный ARM64 IPA, `SHA256SUMS` и `BUILD-MANIFEST.json`.

### Локальная сборка на macOS

Требуются **macOS 27**, **Xcode 27.1**, **Python 3** и **Go 1.26.5** (Bazel 9.2.0 скачивается автоматически через `Make.py`).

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

## Лицензия

Распространяется под лицензией **GNU GPL v2.0** ([LICENSE](LICENSE)). Основано на [ichmagmaus111/ghostgram](https://github.com/ichmagmaus111/ghostgram) и [TelegramMessenger/Telegram-iOS](https://github.com/TelegramMessenger/Telegram-iOS).
