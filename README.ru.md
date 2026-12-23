# Layout Switcher

[English](README.md) | **Русский**

Расширение GNOME Shell, которое предоставляет небольшой D-Bus API для переключения
раскладок клавиатуры (источников ввода) из скриптов, пользовательских сочетаний
клавиш или других приложений.

GNOME не предоставляет поддерживаемого способа выбрать конкретный источник ввода из
командной строки. Это расширение заполняет этот пробел: вы можете переключиться на
конкретную раскладку вместо того, чтобы перебирать их по кругу.

## Возможности

- Переключение на конкретный источник ввода по его ID
- Получение текущего активного источника ввода
- Получение списка всех настроенных источников ввода
- Работает с раскладками XKB (`us`, `ua`, `us+dvorak`, …) и движками IBus

## Требования

- GNOME Shell 50 или 51

## Установка из GNOME Extensions

Расширение доступно на официальном сайте GNOME Extensions:

**[extensions.gnome.org/extension/12025/layout-switcher](https://extensions.gnome.org/extension/12025/layout-switcher/)**

Откройте страницу, включите переключатель и подтвердите установку. Также его можно
установить через приложение **Extension Manager**, найдя по запросу «Layout Switcher».

## Быстрая установка

Либо выполните следующую команду в терминале, чтобы скачать и установить последний релиз:

```bash
curl -fsSL https://raw.githubusercontent.com/TSV-Technologies/layout_switcher_gnome_extension/main/install.sh | bash
```

Примечание: В сессии Wayland после установки необходимо выйти из системы и войти снова, чтобы GNOME Shell подхватил расширение.

### Быстрая проверка

Чтобы быстро проверить работу расширения, выполните в терминале одну из следующих команд для переключения раскладки через D-Bus:

```bash
gdbus call --session \
  --dest org.gnome.Shell.Extensions.LayoutSwitcher \
  --object-path /org/gnome/Shell/Extensions/LayoutSwitcher \
  --method org.gnome.Shell.Extensions.LayoutSwitcher.SetLayout "ru"
```

или

```bash
gdbus call --session \
  --dest org.gnome.Shell.Extensions.LayoutSwitcher \
  --object-path /org/gnome/Shell/Extensions/LayoutSwitcher \
  --method org.gnome.Shell.Extensions.LayoutSwitcher.SetLayout "us"
```

## Установка

1. Скопируйте каталог расширения в локальную папку расширений. Имя каталога
   должно совпадать с UUID:

   ```sh
   cp -r layout-switcher@tsv-tech ~/.local/share/gnome-shell/extensions/
   ```

2. Перезапустите GNOME Shell:
   - **Wayland:** выйдите из сеанса и войдите снова.
   - **X11:** нажмите <kbd>Alt</kbd>+<kbd>F2</kbd>, введите `r` и нажмите <kbd>Enter</kbd>.

3. Включите расширение:

   ```sh
   gnome-extensions enable layout-switcher@tsv-tech
   ```

4. Проверьте, что оно работает:

   ```sh
   gnome-extensions info layout-switcher@tsv-tech
   ```

## D-Bus API

| Свойство    | Значение                      |
|-------------|-------------------------------|
| Шина        | Сеансовая (session)           |
| Имя на шине | `org.gnome.Shell.Extensions.LayoutSwitcher`   |
| Путь объекта | `/org/gnome/Shell/Extensions/LayoutSwitcher` |
| Интерфейс   | `org.gnome.Shell.Extensions.LayoutSwitcher`   |

### Методы

| Метод                      | Аргументы      | Возвращает      | Описание                                                           |
|----------------------------|----------------|-----------------|--------------------------------------------------------------------|
| `ListLayouts()`            | —              | `as` (string[]) | ID всех настроенных источников ввода в порядке, заданном в Settings. |
| `GetCurrentLayout()`       | —              | `s` (string)    | ID активного источника ввода или пустая строка, если его нет.      |
| `SetLayout(layout)`        | `s` (string)   | `b` (boolean)   | Активирует источник ввода с точно таким ID. Возвращает `false`, если ни один источник не совпал. |

> **Примечание:** `SetLayout` сравнивает ID **точно**. Сначала выполните `ListLayouts`,
> чтобы увидеть ID, доступные в вашей системе: `us+dvorak` — это не то же самое, что `us`.

## Примеры использования

### gdbus

Получить список настроенных раскладок:

```sh
gdbus call --session \
  --dest org.gnome.Shell.Extensions.LayoutSwitcher \
  --object-path /org/gnome/Shell/Extensions/LayoutSwitcher \
  --method org.gnome.Shell.Extensions.LayoutSwitcher.ListLayouts
```

```
(['us', 'ua', 'us+dvorak'],)
```

Получить текущую раскладку:

```sh
gdbus call --session \
  --dest org.gnome.Shell.Extensions.LayoutSwitcher \
  --object-path /org/gnome/Shell/Extensions/LayoutSwitcher \
  --method org.gnome.Shell.Extensions.LayoutSwitcher.GetCurrentLayout
```

```
('us',)
```

Переключиться на украинскую раскладку:

```sh
gdbus call --session \
  --dest org.gnome.Shell.Extensions.LayoutSwitcher \
  --object-path /org/gnome/Shell/Extensions/LayoutSwitcher \
  --method org.gnome.Shell.Extensions.LayoutSwitcher.SetLayout "ua"
```

```
(true,)
```

### busctl

`busctl` выводит результаты в формате, который проще разбирать:

```sh
busctl --user call org.gnome.Shell.Extensions.LayoutSwitcher /org/gnome/Shell/Extensions/LayoutSwitcher \
  org.gnome.Shell.Extensions.LayoutSwitcher SetLayout s "us"
```

```
b true
```

```sh
busctl --user call org.gnome.Shell.Extensions.LayoutSwitcher /org/gnome/Shell/Extensions/LayoutSwitcher \
  org.gnome.Shell.Extensions.LayoutSwitcher GetCurrentLayout
```

```
s "us"
```

### dbus-send

```sh
dbus-send --session --print-reply \
  --dest=org.gnome.Shell.Extensions.LayoutSwitcher \
  /org/gnome/Shell/Extensions/LayoutSwitcher \
  org.gnome.Shell.Extensions.LayoutSwitcher.SetLayout string:"ua"
```

### Shell-скрипт: переключение между двумя раскладками

```sh
#!/bin/sh
# toggle-layout.sh — switch between two layouts

FIRST="us"
SECOND="ua"

call() {
    busctl --user call org.gnome.Shell.Extensions.LayoutSwitcher /org/gnome/Shell/Extensions/LayoutSwitcher \
        org.gnome.Shell.Extensions.LayoutSwitcher "$@"
}

current=$(call GetCurrentLayout | cut -d'"' -f2)

if [ "$current" = "$FIRST" ]; then
    call SetLayout s "$SECOND" > /dev/null
else
    call SetLayout s "$FIRST" > /dev/null
fi
```

### Пользовательские сочетания клавиш

Назначьте сочетание клавиш на конкретную раскладку в
**Settings → Keyboard → View and Customize Shortcuts → Custom Shortcuts**:

| Название               | Команда                                                                                                         | Сочетание                      |
|------------------------|-----------------------------------------------------------------------------------------------------------------|--------------------------------|
| Английская раскладка   | `busctl --user call org.gnome.Shell.Extensions.LayoutSwitcher /org/gnome/Shell/Extensions/LayoutSwitcher org.gnome.Shell.Extensions.LayoutSwitcher SetLayout s us` | <kbd>Super</kbd>+<kbd>1</kbd> |
| Украинская раскладка   | `busctl --user call org.gnome.Shell.Extensions.LayoutSwitcher /org/gnome/Shell/Extensions/LayoutSwitcher org.gnome.Shell.Extensions.LayoutSwitcher SetLayout s ua` | <kbd>Super</kbd>+<kbd>2</kbd> |

### Автоматическая настройка горячих клавиш: `setup_layout_hotkeys.sh`

В репозитории есть скрипт, который настраивает отдельные горячие клавиши для раскладок. Сочетания по умолчанию:

| Клавиши                                         | Раскладка |
|-------------------------------------------------|-----------|
| Любой <kbd>Super</kbd> + левый <kbd>Shift</kbd>  | `us`      |
| Любой <kbd>Super</kbd> + правый <kbd>Shift</kbd> | `ru`      |

Подходит любая клавиша <kbd>Super</kbd>, поэтому сочетания работают и на ноутбуках, где <kbd>Super</kbd> только одна.
Клавиши и раскладки можно изменить и добавить до 6 сочетаний: см. [Настройка своих сочетаний](#настройка-своих-сочетаний).

GNOME не различает в сочетаниях левый и правый <kbd>Shift</kbd>, поэтому скрипт
переназначает комбинации с помощью [keyd](https://github.com/rvaiya/keyd):

1. Проверяет список сочетаний на ошибки и конфликты. Если они есть, останавливается **до каких-либо изменений**.
2. Проверяет, что расширение отвечает по D-Bus и что раскладки добавлены в систему.
3. Устанавливает `keyd` через `apt`, если его нет.
4. Записывает `/etc/keyd/default.conf`, который превращает каждое сочетание в отдельный аккорд клавиш
   (<kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>Shift</kbd>+<kbd>F11</kbd>, <kbd>F12</kbd>, …). Перед этим создаётся резервная копия существующего конфига.
5. Включает и перезапускает службу `keyd`.
6. Добавляет для каждого сочетания пользовательское сочетание клавиш GNOME, которое вызывает `SetLayout`.
   Остальные ваши пользовательские сочетания сохраняются.

Скрипт можно безопасно запускать повторно: он меняет только то, что отличается от ожидаемого состояния.

Запуск прямо из репозитория:

```bash
curl -fsSL https://raw.githubusercontent.com/TSV-Technologies/layout_switcher_gnome_extension/main/setup_layout_hotkeys.sh | bash
```

Или скачайте его, просмотрите и запустите:

```bash
curl -fsSLO https://raw.githubusercontent.com/TSV-Technologies/layout_switcher_gnome_extension/main/setup_layout_hotkeys.sh
less setup_layout_hotkeys.sh
bash setup_layout_hotkeys.sh
```

> **Требования и примечания:**
> - Запускайте от обычного пользователя, **не** через `sudo`. Скрипт сам запросит пароль, когда понадобятся права root.
> - Для установки `keyd` используется `apt`, поэтому автоматическая установка работает в Debian, Ubuntu и их производных.
>   В других дистрибутивах сначала установите `keyd` вручную.
> - Раскладки, указанные в сочетаниях, должны быть добавлены в **Settings → Keyboard → Input Sources**.
> - Скрипт **заменяет** `/etc/keyd/default.conf`. Если вы уже используете keyd, проверьте резервную копию
>   (`/etc/keyd/default.conf.bak.*`) и перенесите свои правила обратно.
> - Раскладка переключается при **отпускании** клавиш и только если между ними не нажималось ничего другого.
>   Сочетания GNOME вроде <kbd>Super</kbd>+<kbd>Shift</kbd>+<kbd>←</kbd> (перенос окна на другой монитор) продолжают работать.

### Настройка своих сочетаний

#### 1. Скачайте скрипт

Чтобы изменить сочетания, скачайте скрипт, а не запускайте его сразу из репозитория:

```bash
curl -fsSLO https://raw.githubusercontent.com/TSV-Technologies/layout_switcher_gnome_extension/main/setup_layout_hotkeys.sh
```

#### 2. Узнайте ID своих раскладок

```bash
gdbus call --session \
  --dest org.gnome.Shell.Extensions.LayoutSwitcher \
  --object-path /org/gnome/Shell/Extensions/LayoutSwitcher \
  --method org.gnome.Shell.Extensions.LayoutSwitcher.ListLayouts
```

```
(['us', 'ru', 'ua'],)
```

Используйте эти значения в точности так, как они выведены: `us`, `ru`, `ua`.

#### 3. Отредактируйте список сочетаний

Откройте скрипт в любом текстовом редакторе и найдите в начале список `HOTKEYS`:

```bash
HOTKEYS=(
    "super+leftshift   us"
    "super+rightshift  ru"
)
```

Каждая строка — одно сочетание в формате `"<клавиша>+<клавиша>  <раскладка>"`:

- **две клавиши**, соединённые `+`, без пробелов;
- **один или несколько пробелов**;
- **ID раскладки** из шага 2.

Доступные названия клавиш (регистр не важен):

| Клавиша | Любая (левая или правая) | Только левая | Только правая |
|---------|--------------------------|--------------|---------------|
| Super   | `super`                  | `leftsuper`  | `rightsuper`  |
| Shift   | `shift`                  | `leftshift`  | `rightshift`  |
| Ctrl    | `ctrl`                   | `leftctrl`   | `rightctrl`   |
| Alt     | `alt`                    | `leftalt`    | `rightalt`    |

Используйте `super`, `shift`, `ctrl` или `alt`, если неважно, с какой стороны нажата клавиша.
Используйте названия `left…` и `right…`, если важно.

#### 4. Запустите скрипт

```bash
bash setup_layout_hotkeys.sh
```

Новые сочетания начинают работать сразу. Сочетания, удалённые из списка, удаляются и из GNOME.

#### Примеры

Любой <kbd>Ctrl</kbd> + левый или правый <kbd>Shift</kbd> — для клавиатур, где <kbd>Super</kbd> неудобна:

```bash
HOTKEYS=(
    "ctrl+leftshift   us"
    "ctrl+rightshift  ru"
)
```

Три раскладки:

```bash
HOTKEYS=(
    "super+leftshift   us"
    "super+rightshift  ru"
    "super+rightalt    ua"
)
```

Любой <kbd>Alt</kbd> + любой <kbd>Shift</kbd> включает английскую, а правый <kbd>Ctrl</kbd> + правый <kbd>Shift</kbd> — немецкую:

```bash
HOTKEYS=(
    "alt+shift              us"
    "rightctrl+rightshift   de"
)
```

#### Правила и проверка конфликтов

Скрипт проверяет список до каких-либо изменений. Если правило нарушено, он выводит, что не так,
и останавливается. Система остаётся в прежнем состоянии.

| Правило | Пример ошибки |
|---------|---------------|
| От 1 до 6 сочетаний | 7 строк в `HOTKEYS` |
| Ровно две клавиши в сочетании | `"super+alt+shift us"` |
| Только названия из таблицы выше | `"super+capslock us"` |
| Две клавиши должны быть разными | `"shift+leftshift us"`: обе могут означать левый <kbd>Shift</kbd> |
| Два сочетания не должны совпадать по клавишам | `"super+shift us"` и `"super+leftshift ru"`: <kbd>Super</kbd>+левый <kbd>Shift</kbd> подходит под оба |
| Внутренний аккорд не должен быть занят другим сочетанием GNOME | Другое сочетание уже использует <kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>Shift</kbd>+<kbd>F11</kbd> |

Пример вывода при конфликте:

```
  - Hotkey #2 ("super+leftshift ru"): conflicts with hotkey #1: both react to Left Super + Left Shift, Right Super + Left Shift.
[ERROR] The hotkey configuration has errors (see above). Fix the HOTKEYS list at the top of the script and run it again.
```

Скрипт только **предупреждает**, не останавливаясь, если:

- раскладка из списка не добавлена в **Settings → Keyboard → Input Sources**;
- в GNOME заданы параметры XKB для переключения раскладок (`grp:…`), которые могут реагировать на те же клавиши.
  Уберите их в **GNOME Tweaks → Keyboard → Additional Layout Options**.

#### Удаление сочетаний

1. Удалите записи «Layout Switcher: …» в **Settings → Keyboard → View and Customize Shortcuts → Custom Shortcuts**.
2. Восстановите прежний конфиг keyd или удалите наш, затем перезапустите keyd:

   ```bash
   sudo rm /etc/keyd/default.conf
   sudo systemctl restart keyd
   ```

### Python

```python
from gi.repository import Gio, GLib

proxy = Gio.DBusProxy.new_for_bus_sync(
    Gio.BusType.SESSION,
    Gio.DBusProxyFlags.NONE,
    None,
    "org.gnome.Shell.Extensions.LayoutSwitcher",
    "/org/gnome/Shell/Extensions/LayoutSwitcher",
    "org.gnome.Shell.Extensions.LayoutSwitcher",
    None,
)

print(proxy.call_sync("ListLayouts", None, Gio.DBusCallFlags.NONE, -1, None).unpack()[0])

ok = proxy.call_sync(
    "SetLayout", GLib.Variant("(s)", ("ua",)), Gio.DBusCallFlags.NONE, -1, None
).unpack()[0]
print("Switched" if ok else "Layout not found")
```

## Устранение неполадок

**`The name org.gnome.Shell.Extensions.LayoutSwitcher was not provided by any .service files`**
Расширение не запущено. Проверьте `gnome-extensions info layout-switcher@tsv-tech`
и убедитесь, что его состояние — `ACTIVE`.

**`SetLayout` возвращает `false`**
Ни один настроенный источник ввода не имеет точно такого ID. Выполните `ListLayouts`
и используйте одно из возвращённых значений. Чтобы добавить раскладку, перейдите в
**Settings → Keyboard → Input Sources**.

**Просмотр ошибок**

```sh
journalctl -f -o cat /usr/bin/gnome-shell
```

## Структура проекта

```
layout-switcher@tsv-tech/
├── extension.js              # Entry point: enable() / disable()
├── layoutSwitcherService.js  # D-Bus service and input source logic
└── metadata.json
```

Вспомогательные скрипты в репозитории:

```
install.sh                    # Installs the latest release from GitHub
setup_layout_hotkeys.sh       # Sets up Super+Left/Right Shift hotkeys via keyd
```

## Примечание о безопасности

API доступен на **сеансовой** шине, поэтому любой процесс, запущенный от имени вашего
пользователя, может переключать раскладки. Он не может читать нажатия клавиш или
изменять какие-либо другие настройки.
