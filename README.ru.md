<div align="center">

<img src="docs/icon.png" width="128" alt="Иконка XCodeShade">

# XCodeShade

**Меняйте темы редактора Xcode из строки меню.<br>Одна тема для светлого оформления, другая для тёмного, и обе в двух кликах.**

[![Релиз](https://img.shields.io/github/v/release/skerjie/XCodeShade)](https://github.com/skerjie/XCodeShade/releases/latest)
[![CI](https://github.com/skerjie/XCodeShade/actions/workflows/ci.yml/badge.svg)](https://github.com/skerjie/XCodeShade/actions/workflows/ci.yml)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-blue)
[![Лицензия MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)

[English](README.md) · **Русский**

[Установка](#установка) · [Как пользоваться](#как-пользоваться) · [Как это работает](#как-это-работает) · [Сборка](#сборка)

<img src="docs/panel-light.png" width="340" alt="Панель в светлом оформлении: слоты Light и Dark с примером кода, поиск и список тем">
&nbsp;
<img src="docs/panel-dark.png" width="340" alt="Та же панель в тёмном оформлении, используется слот Dark">

</div>

> Интерфейс приложения на английском, поэтому названия кнопок здесь приведены как в нём.

## Зачем

Xcode уже умеет хранить одну тему для светлого оформления и другую для тёмного. Но быстро до
них не добраться: чтобы сменить тему, нужно открыть настройки, найти темы и отвлечься от кода,
на который вы смотрите.

XCodeShade держит обе темы в строке меню и показывает, как выглядят ваши темы, ещё до выбора.

## Возможности

- **Оба слота перед глазами.** Light и Dark показывают свою тему на примере кода, а тот, который
  Xcode использует сейчас, отмечен.
- **Цвета прямо в списке.** У каждого файла темы видны фон и цвета синтаксиса.
- **Изменения применяются сразу.** Xcode не нужно перезапускать, а панель остаётся открытой,
  чтобы можно было перебирать темы подряд.
- **Следует за системой.** Когда macOS переключается между светлым и тёмным оформлением, меняется
  и тема, если только в самом Xcode не закреплено одно оформление.
- **Удобно с клавиатуры.** Поиск доступен сразу после открытия панели, выбрать и применить тему
  можно без мыши.
- **Не мешает.** Нет иконки в Dock и аналитики, запуск при входе в систему включается по желанию.

### Работает со старыми и новыми Xcode

<img src="docs/xcode-27.png" align="right" width="300" alt="Панель с Xcode 27.3: две свои темы и сетка пресетов">

В Xcode 27 система тем стала другой. XCodeShade поддерживает обе и сам выбирает нужную для
активной версии Xcode.

| | Xcode 26 и более ранние | Xcode 27 и новее |
| --- | --- | --- |
| Встроенные | файлы `.xccolortheme` | пресеты, например Sunrise |
| Свои | `.xccolortheme` | `.xcworkspacecolortheme` |

У пресетов нет предпросмотра цветов: их цвета есть только внутри Xcode.

<br clear="right">

### Объясняет, что не так

<img src="docs/notice.png" align="right" width="300" alt="Сообщение в панели: Xcode всегда тёмный, поэтому светлая тема не появится">

Если тема не может появиться, панель говорит почему и что с этим делать:

- в Xcode закреплено светлое или тёмное оформление
- файл выбранной темы удалён или переименован
- классические темы сначала нужно импортировать в Xcode 27 или новее
- Xcode не найден

<br clear="right">

## Установка

Нужны **macOS 14 или новее** и **Xcode**. Приложение работает на Apple Silicon и Intel.

### Скачать

1. Скачайте **XCodeShade.zip** из
   [последнего релиза](https://github.com/skerjie/XCodeShade/releases/latest) и распакуйте.
2. Перенесите **XCodeShade.app** в папку **«Программы»**.
3. Откройте приложение. При первом запуске окно покажет, где его искать: в строке меню, без
   иконки в Dock.

Приложение подписано сертификатом Developer ID и нотаризовано Apple, поэтому macOS задаст только
обычный вопрос о программе, загруженной из интернета.

### Homebrew

Этот репозиторий сам служит источником (tap) для Homebrew:

```bash
brew tap skerjie/xcodeshade https://github.com/skerjie/XCodeShade
brew install --cask skerjie/xcodeshade/xcodeshade
```

### Обновление

Когда выходит новая версия, в панели появляется строка с кнопкой **Download**. Замените приложение
в «Программах» новым или выполните `brew upgrade --cask xcodeshade`, если ставили через Homebrew.

### Удаление

Выключите **Launch at Login** в настройках приложения, закройте его и перенесите в Корзину или
выполните `brew uninstall --cask xcodeshade`. Выбранные темы в Xcode сохранятся.

## Как пользоваться

1. Нажмите на иконку в строке меню. Слот, который Xcode использует сейчас, уже выбран.
2. Нажмите на тему. Xcode изменится сразу.
3. Чтобы задать тему для другого оформления, сначала нажмите на другую карточку, затем на тему.
   Она появится, когда macOS сменит оформление.

Или нажмите на тему правой кнопкой и выберите **Use for Light** (для светлого), **Use for Dark**
(для тёмного) или **Use for Both** (для обоих).

| Клавиша | Действие |
| --- | --- |
| Любой текст | Поиск тем |
| <kbd>↑</kbd> <kbd>↓</kbd> | Перемещение по списку |
| <kbd>↩</kbd> | Применить выделенную тему |
| <kbd>⌘1</kbd> / <kbd>⌘2</kbd> | Выбор для Light / Dark |
| <kbd>⌘,</kbd> | Настройки |
| <kbd>Esc</kbd> | Очистить поиск, затем закрыть панель |

### Как добавить свои темы

В XCodeShade откройте **Settings → Custom themes → Show in Finder**, положите туда файлы тем и
нажмите **Refresh** в строке **Theme list**. Если Xcode не видит новый файл, перезапустите его.

Xcode 27 и новее нужны файлы `.xcworkspacecolortheme`. Классические `.xccolortheme` сначала
импортируйте в самом Xcode: **Settings → Appearance → Choose → Import…**, затем нажмите **Refresh**.

### Что-то не работает?

В XCodeShade нажмите **Settings → Diagnostics → Copy** и вставьте результат в
[новый issue](https://github.com/skerjie/XCodeShade/issues/new). В нём версия Xcode и настройки тем.

## Как это работает

XCodeShade записывает настройки самого Xcode в домене `com.apple.dt.Xcode`. Какие именно ключи,
зависит от Xcode, на который указывает `xcode-select`, или от самого нового из установленных, если
он указывает на Command Line Tools.

Xcode 27 и новее хранят оба слота в одном значении JSON, `DVTWorkspaceThemeSettings`, и применяют
его изменение сразу. В панели видны встроенные пресеты и ваши файлы `.xcworkspacecolortheme`.
Классические темы `.xccolortheme` сначала нужно импортировать в Xcode
(Settings → Appearance → Choose → Import…).

Более старые версии Xcode используют эти ключи:

| Ключ | Значение |
| --- | --- |
| `XCFontAndColorCurrentTheme` | тема для светлого оформления |
| `XCFontAndColorCurrentDarkTheme` | тема для тёмного оформления |
| `DVTFontAndColorCurrentTheme` | тема, которая используется сейчас |
| `IDEAppearance` | ненадолго меняется и возвращается обратно, чтобы запущенный Xcode перечитал тему |

Встроенные темы старых версий читаются из самого Xcode, свои темы из папки
`~/Library/Developer/Xcode/UserData/FontAndColorThemes`.

Из App Sandbox нельзя получить доступ к настройкам другого приложения, поэтому песочница отключена
и выпустить приложение в Mac App Store нельзя.

Если в настройках Xcode закреплено светлое или тёмное оформление, Xcode не следует за системой, и
переключение слотов ничего не меняет. XCodeShade сохраняет этот выбор и не сбрасывает его.

## Конфиденциальность

При запуске и раз в сутки приложение спрашивает у GitHub API, нет ли новой версии, и, если она
есть, показывает в панели строку с кнопкой Download. Её можно скрыть до следующей версии. Больше
ничего с вашего Mac не отправляется, а при любой ошибке проверки приложение просто молчит.
Автоматической установки и аналитики нет.

## Сборка

Нужны Xcode 27 и [Tuist](https://tuist.dev).

```bash
tuist generate
xcodebuild -project XCodeShade.xcodeproj -scheme XCodeShade -configuration Debug -destination 'platform=macOS' build
xcodebuild -project XCodeShade.xcodeproj -scheme XCodeShade -configuration Debug -destination 'platform=macOS' -derivedDataPath Derived/Test test
```

В проекте указана команда подписи автора. Чтобы собрать без неё, добавьте к командам `xcodebuild`
параметры `CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=`, как это делает
[CI](.github/workflows/ci.yml). Launch at Login в такой сборке не работает.

`.xcodeproj` и `.xcworkspace` создаёт Tuist из `Project.swift`. После добавления файлов или
изменения настроек проекта создайте их заново.

`./scripts/release.sh` готовит подписанную и нотаризованную сборку с прикреплённым билетом
нотаризации. Для него нужен сертификат Developer ID. Однократная настройка notarytool описана в
начале скрипта.

## Лицензия

MIT, см. [LICENSE](LICENSE).
