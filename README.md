# DeepSeek Balance — виджет баланса DeepSeek в строке меню macOS

Отдельное нативное приложение для строки меню macOS (рядом с часами и зарядом).
Показывает текущий баланс DeepSeek в юанях, при желании — перевод в доллары,
а также оценку списаний за сегодня и за всё время наблюдения.

## Возможности

- Баланс прямо в строке меню: `¥110.00`.
- Поповер с деталями: общий баланс, пополненные и подарочные средства,
  доступность API, время последнего обновления.
- Списания: «сегодня» и «за всё время» — по локальной истории баланса.
- Автообновление раз в 5/10/30/60 минут и кнопка ручного обновления.
- API-ключ хранится только в Keychain macOS, в коде и в git его нет.
- Автозапуск при входе (через `SMAppService`).
- Без сторонних зависимостей: только SwiftUI, Foundation, Security, ServiceManagement.

## Как это работает

Приложение обращается к официальному эндпоинту:

```
GET https://api.deepseek.com/user/balance
Authorization: Bearer <API-ключ>
```

Ответ содержит `total_balance`, `granted_balance`, `topped_up_balance` по валютам
(обычно CNY). Отдельного API «расходы/лимиты» у DeepSeek нет, поэтому расход
считается локально: при каждом обновлении сохраняется снимок баланса, а списание —
это уменьшение баланса с поправкой на пополнения и новые подарочные средства.
Пополнения не считаются расходом. История хранится только на этом Mac:
`~/Library/Application Support/DeepSeekBalance/history.json` (до 90 дней).

Курс CNY → USD не запрашивается из сети: он задаётся вручную в настройках.
Если поле пустое, долларовый эквивалент не показывается. В строке меню всегда
показывается только исходная валюта баланса.

## Требования

- macOS 14 и новее.
- Swift 6 (Xcode 16+ или Command Line Tools с подходящим SDK).
- Для сборки не нужны сторонние пакеты.

## Сборка и запуск

```bash
./Scripts/build-app.sh          # соберёт build/DeepSeekBalance.app
open build/DeepSeekBalance.app
```

Для автозапуска при входе и работы из «Программ» перетащите
`build/DeepSeekBalance.app` в `/Applications`.

При первом запуске откройте виджет в строке меню, вставьте API-ключ
(создать: https://platform.deepseek.com/api_keys) и нажмите «Сохранить».
Ключ уйдёт только на `api.deepseek.com`.

## Настройки

Кнопка «Настройки» внизу поповера:

- **API-ключ** — сохранён в Keychain; можно заменить или удалить.
- **Курс юаня** — необязательный ручной курс `1 CNY = ? USD`.
- **Автообновление** — 5, 10, 30 или 60 минут.
- **Запускать при входе** — требует установки приложения в `/Applications`.

## Приватность и безопасность

- Ключ не хранится в исходниках, `UserDefaults`, истории или логах — только в
  Keychain macOS (generic password, `AfterFirstUnlockThisDeviceOnly`).
- Базовый URL DeepSeek зашит в коде, поэтому ключ нельзя перенаправить на
  сторонний сервер через настройки.
- История баланса не содержит ключей и лежит в Application Support с правами `0600`.
- Никакой телеметрии; сетевые запросы — только к `api.deepseek.com`, плюс
  переход по ссылке «Получить ключ» по нажатию.
- `.gitignore` исключает артефакты сборки и файлы с секретами.

## Разработка и тесты

```bash
swift build
swift test
```

Тесты покрывают расчёт списаний (уменьшение баланса, пополнения, подарочные
средства, граница дня, разные валюты).

Иконка генерируется скриптом `python3 Scripts/make-icon.py` (нужны Pillow и
`iconutil` из macOS).

### Возможные проблемы

- **`this SDK is not supported by the compiler`** — Command Line Tools и SDK
  разошлись по версиям. Установите Xcode и выполните
  `sudo xcode-select -s /Applications/Xcode.app`, либо укажите совместимый SDK:
  ```bash
  SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX15.4.sdk \
    SWIFTPM_FLAGS="--disable-sandbox --scratch-path .build" \
    ./Scripts/build-app.sh
  ```
  `SWIFTPM_FLAGS` нужен только в ограниченных окружениях (например, внутри
  песочницы), в обычном терминале его можно не задавать.
- **Keychain запрашивает доступ после пересборки** — это нормально для
  ad-hoc подписи: нажмите «Всегда разрешать», ключ останется в Keychain.
- **Не включается автозапуск** — перенесите приложение в `/Applications`.

## Структура проекта

```
Package.swift                     SwiftPM-пакет
Resources/Info.plist              LSUIElement, идентификатор, версия
Resources/AppIcon.icns            иконка приложения
Resources/icon-1024.png           исходник иконки
Scripts/build-app.sh              сборка .app-бандла и ad-hoc подпись
Scripts/make-icon.py              генерация иконки
Sources/DeepSeekBalance/
  DeepSeekBalanceApp.swift        @main, MenuBarExtra
  MenuBarView.swift               поповер: баланс, списания, настройки
  AppState.swift                  состояние, обновление, таймер, автозапуск
  DeepSeekClient.swift            запрос /user/balance и обработка ошибок
  KeychainStore.swift             Keychain macOS
  BalanceHistory.swift            локальная история снимков баланса
  Models.swift                    модели ответа, расчёт списаний, формат денег
Tests/DeepSeekBalanceTests/       тесты SpendCalculator
```

## Лицензия

MIT — см. [LICENSE](LICENSE).
