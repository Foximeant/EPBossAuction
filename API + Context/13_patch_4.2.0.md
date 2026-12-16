# Патч 4.2.0 — что вошло

Один выпуск, в котором: переход на клиент Mists of Pandaria 5.4.8, разделение аддона на ядро и модули (отдельные папки аддонов), упрощение синхронизации ставок и выбор темы оформления (форма и палитра). Ветка — `panda`. Клиент 3.3.5 больше не поддерживается; последняя версия для него — `4.0.0` (фраза в `farewell.lua`). Текст для игроков — запись `["4.2.0"]` в `changelog.lua` (окно «Что нового?»).

Метки: **[код]** — проверено по коду в репозитории; **[тест]** — проверено `tests/smoke_548.lua` на заглушках WoW API; **[не проверено]** — в игре не запускалось (список проверок — `12_ingame_checklist.md`).

## 1. Что заметят игроки

- Аддон работает на клиенте 5.4.8.
- Вкладки Attendance, «Статистика», «Резерв» (редактор), «BiS-листы» и «Шахматы» теперь отдельные аддоны. После обновления ядра они появляются, только когда игрок поставит соответствующий модуль через лаунчер. Данные в `EPBossAuctionDB` не теряются и подхватываются после установки. [тест]
- Окно «Модули» (`/epba modules` или кнопка «Модули» в «Настройках»): список модулей, статус (установлен / не установлен / не загружен и причина), название папки. [тест: окно создаётся; внешний вид — не проверено]
- Один раз за сессию, через 8 секунд после входа в мир, в чат выводится строка о неустановленных модулях: для тех, у кого остались данные такого модуля (посещаемость, журнал выдач, BiS-листы), и для офицеров (модули Attendance, Stats, Reserve). Повторно по тому же модулю не показывается (`EPBossAuctionDB.moduleNotice`). [тест]
- Оформление: в «Настройках» выбираются форма окон (скруглённая или квадратная) и палитра (Тёмная, Midnight, Warcraft); изменение применяется после перезагрузки интерфейса (предлагается кнопкой). По умолчанию — скруглённая и тёмная. [тест: `tests/theme_test.lua`; внешний вид — не проверено]
- Монах поддержан в посещаемости и в BiS-листах; у друида в BiS четыре специализации (добавлен «Страж»). [тест]

## 2. Что важно ЛМ и офицерам

- Окно выдачи добычи (`lootmaster.lua`, остаётся в ядре): список кандидатов теперь у каждого слота свой — `lootCandidates[слот][имя] = индекс`; выдача идёт `GiveMasterLoot(слот, индекс)`. [тест]
- Журнал выдач и массовых начислений (`EPBossAuctionDB.lootLog`) ведёт ядро (`lootlog.lua`) независимо от модуля «Статистика»; модуль только читает и показывает. [тест]
- Резерв: данные, запрет ставок на зарезервированное, рассылка списка рейду и синхронизация между офицерами — в ядре (`reserve.lua`). Редактор (вкладка «Резерв») — модуль `EPBossAuction_Reserve`. [код]
- Ставки: версий данных больше нет. Клиент принимает `SYNC2` только от текущего ЛМ (`sender == auction.lastLM`) и заменяет ими локальный список целиком. Недошедшее чинится повторным `HELLO` (вход в игру, смена ЛМ, `GROUP_ROSTER_UPDATE`). Команды `CHECK_VERSION` и `VERSIONS` не отправляются; третье поле `SYNC2` (бывший номер версии) не используется; ключ `EPBossAuctionDB.versions` стирается при сохранении. [код]

## 3. Изменения в коде

### 3.1. Порт на клиент 5.4.8

| Было (3.3.5) | Стало (5.4.8) | Где |
|---|---|---|
| `GetNumRaidMembers()` | `auction:GetRaidCount()` = `IsInRaid()` и `GetNumGroupMembers()` | `core.lua`, `attendance.lua`, `attendance_ui.lua`, `bis_share.lua`, `favorites.lua`, `lootmaster.lua`, `reserve.lua`, `diag.lua` |
| `GetNumPartyMembers()` | `auction:GetPartyCount()` = `GetNumSubgroupMembers()` вне рейда | те же файлы |
| `IsRaidLeader()` / `IsRaidOfficer()` | `auction:IsRaidLeaderOrAssistant()` (`UnitIsGroupLeader` или `UnitIsGroupAssistant`: у лидера `UnitIsGroupAssistant` возвращает false) | `comm.lua`, `core.lua` |
| шимы `IsInRaid`/`IsInGroup` (`auction.apiShims`) | удалены, используются родные функции клиента | `core.lua`, `diag.lua` |
| `LootSlotIsItem(slot)` | `LootSlotHasItem(slot)` | `lootmaster.lua` |
| `GetMasterLootCandidate(i)` | `GetMasterLootCandidate(slot, i)`; кандидаты по слотам | `lootmaster.lua` |
| события `RAID_ROSTER_UPDATE`, `PARTY_MEMBERS_CHANGED` | только `GROUP_ROSTER_UPDATE` | `events.lua`, `diag.lua` |
| приём `CHAT_MSG_ADDON` без регистрации | `RegisterAddonMessagePrefix(auction.prefix)` при загрузке | `events.lua` |
| 10 классов | 11, добавлен `MONK` (код `a` в `CLASS_CODES` синхронизации посещаемости; класс в BiS) | `attendance_sync.lua`, `bis.lua`, `bis_ui.lua` |

Справка по причинам и цепочке изменений API (3.3.5 → 4.3.4 → 5.4.8) — `История порта/09_mop_548_changes.md`, `10_api_chain_335_434_548.md`. Справочники по API 5.4.8 — `01`–`08`.

### 3.2. Разделение на ядро и модули

Раскладка репозитория:

```
EPBossAuction/              ядро
EPBossAuction_Attendance/   attendance.lua, attendance_sync.lua, attendance_ui.lua, module.lua
EPBossAuction_Stats/        stats.lua, stats_ui.lua, module.lua
EPBossAuction_Reserve/      reserve_ui.lua, module.lua
EPBossAuction_BiS/          bis.lua, bis_ui.lua, bis_share.lua, module.lua
EPBossAuction_Chess/        chess_engine.lua, chess_game.lua, chess_ui.lua, chess_comm.lua, module.lua, media/chess, CHESS_TESTING.md
tests/                      chess_engine_test.lua, smoke_548.lua (в игру не попадают)
```

Новые файлы ядра:

| Файл | Назначение |
|---|---|
| `util.lua` | `Utf8Prefix`, `SplitUtf8`, `StripRealm`, `auction:Say`, `auction:HasOfficerAccess()`, `auction:QueueSend`, `auction.uiHelpers` (раньше жили в `attendance.lua`, `attendance_sync.lua`, `attendance_ui.lua`) |
| `module.lua` | `RegisterModule`, `MODULE_API` (=1), `RegisterCallback`/`Fire`, `knownModules`, `CheckModuleNotice`, окно «Модули» |
| `tabs.lua` | реестр вкладок (`RegisterTab`, `CreateTabs`, `ShowMainTab`, `UpdateMainTabs`); вкладки «Ставки» и «Настройки» (раньше менеджер вкладок был внутри `attendance_ui.lua`) |
| `lootlog.lua` | `GetLootLog`, `StatsAddRecord`, `LootJournalAddMass`, `ClearLootLog` (раньше в `stats.lua`) |

Переименования общих функций (прежние имена удалены): `AttendanceSay` → `Say`; `CanRecordAttendance` и `HasAttendanceAccess` → `HasOfficerAccess`; `AttQueueSend` → `QueueSend`.

Контракт модуля (подробно — шапка `EPBossAuction/module.lua` и раздел «Репозиторий и модули» в `DEVELOPER_GUIDE.md`):

- Последний файл в `.toc` модуля — `module.lua` с `EPBossAuction:RegisterModule(key, def)`; `def`: `api` (должен равняться `MODULE_API`, иначе модуль не загружается и пишет в чат, что обновить), `title`, `version`, `defaults`, `onLoad(db)`, `onSave(db)`, `callbacks`, `tabs`.
- События ядра для модулей: `SAVE_DATA`, `LOOTLOG_CHANGED`, `COMBAT_START`, `COMBAT_END`, `PLAYER_LOGOUT`, `WORLD_ENTER_SYNC`, `WINDOW_RESIZED`, `MODULE_LOADED`.
- Ядро не вызывает функции модулей напрямую; модуль не вызывает функции другого модуля.
- `.toc` модуля: `Dependencies: EPBossAuction`, свой `X-Sirus-Update` на свою папку, `Interface: 50400`.
- Данные модулей — в той же `EPBossAuctionDB` (своих SavedVariables нет); `SaveData` ядра пишет только свои ключи.

Данные: секции настроек `attendance` и `stats` убраны из `auction.defaults` ядра, их добавляют модули через `defaults`. Новый ключ базы — `moduleNotice`.

### 3.3. Диагностика (`/epba diag`)

Проверки под 5.4.8 (`IsInRaid`/`IsInGroup` против `GetNumGroupMembers`), список API (`diag.API_USED`) обновлён, добавлена строка «Модули (API N)» со списком загруженных модулей и причинами отказов, проверка данных посещаемости пропускается, если модуль не установлен.

### 3.4. Тесты и CI

- `tests/smoke_548.lua`: ядро и модули по их `.toc` на заглушках WoW API; сценарии «только ядро», «все модули», «каждый модуль с одним ядром», «модуль зарегистрирован раньше загрузки данных»; проверки порта (группы, лидер/помощник, кандидаты по слотам, события, префикс, монах), реестра вкладок, прав доступа, сохранения данных без модуля, подсказки о модулях, несовместимого API, упавшего `onLoad`.
- `tests/chess_engine_test.lua`: правила шахмат (путь к движку — `EPBossAuction_Chess/chess_engine.lua`).
- `tests/theme_test.lua`: темы оформления на заглушках (см. 3.5).
- `.github/workflows/chess-lua-check.yml`: проверка текстур шахмат по `EPBossAuction_Chess/media/chess`; синтаксис всех Lua-файлов (`EPBossAuction`, `EPBossAuction_*`, `tests`) на Lua 5.1; тесты шахмат, оформления и дымовой тест.

### 3.5. Темы оформления (`theme.lua`)

- Настройки `general.shape` (`round` | `square`, по умолчанию `round`) и `general.palette` (`dark` | `midnight` | `warcraft`, по умолчанию `dark`) в `auction.defaults` (`core.lua`); выпадающие списки «Форма:» и «Цвета:» в `options.lua`; окно `EPBA_RELOAD_THEME` предлагает `/reload`.
- `auction:ApplyTheme()` вызывается из `events.lua` по `ADDON_LOADED` после `LoadSettings()` и до `CreateUI()`; заполняет `auction.theme.colors` на месте (новые ключи цвета: `surface`, `surfaceBorder`, `window`, `windowBorder`).
- `auction:Shape(frame)` (идемпотентно): в `round` плоский backdrop заменяется 9-slice-текстурами `media/round_fill(.tga)`/`round_edge(.tga)` (32x32, угол 8 px) и `*_s` (16x16, угол 6 px); все `Skin*`-функции вызывают `Shape` сами.
- Панели ядра (`UI.lua`, `favorites.lua`) и модулей (`attendance_ui.lua`, `bis_ui.lua`, `reserve_ui.lua`, `stats_ui.lua`) берут цвета из `auction.theme.colors`, а не константами; главное окно в `round` — плоская рамка (`window`/`windowBorder`), в `square` — прежний диалоговый backdrop.
- Тест `tests/theme_test.lua`: все палитры содержат одинаковый набор RGBA-ключей, неизвестные значения → значения по умолчанию, `colors` обновляется на месте, `Shape` в `round` и `square`. Подключён в CI отдельным шагом.

### 3.6. Документация

`DEVELOPER_GUIDE.md` (корень репозитория): «Репозиторий и модули», «Клиент 5.4.8: что поменялось в API», обновлены таблица файлов, жизненный цикл входа в игру, раздел о ставках, порядок выпуска. `API + Context/`: справочники по API 5.4.8 (`01`–`08`, исходники Blizzard UI рядом), `11_epba_context.md`, `12_ingame_checklist.md`, этот файл, архив `История порта/`.

## 4. Совместимость и миграция

- Данные: ничего конвертировать не нужно. Ключи `attendance`, `attendanceMeta`, `lootLog`, `reserves`, `bis` остаются на месте. Ключ `versions` стирается при сохранении.
- Протокол: все сетевые команды сохранены, кроме `CHECK_VERSION` и `VERSIONS`.
- Версии: ядро и модули обновляются лаунчером независимо; совместимость модуля с ядром определяет `MODULE_API`, а не номер версии.
- Игроки со старой версией: после обновления ядра вкладки модулей пропадают, пока модуль не установлен; ядро один раз подсказывает об этом в чате.

## 5. Не вошло и ограничения

- Таблицы боссов и предметов (`auction.bosses`, `auction.instances`) не менялись; если на сервере 5.4.8 другие рейды или `itemID`, их нужно обновить отдельно. **[не проверено]**
- Внешний EPGP-аддон: совместимость его версии с 5.4.8 не проверялась. **[не проверено]**
- Иконки специализаций монаха указаны по памяти; при ошибке в BiS будет знак вопроса. **[не проверено]**
- Список модулей и версий протоколов в `HELLO`/`MY_VERSION` не добавлен: сообщения модулей, которых нет у получателя, игнорируются.
- Внешний вид в игре (скруглённая и квадратная формы во всех палитрах, кнопки, выпадающие списки, колонка вкладок, сетка классов BiS, окно «Модули») и поведение лаунчера при первом обновлении не проверены. **[не проверено]**

## 6. Выпуск (чек-лист владельца)

1. Поднять `## Version:` до `4.2.0` в `EPBossAuction.toc` и во всех `EPBossAuction_*/*.toc`; `## Interface: 50400` везде.
2. Убедиться, что запись `["4.2.0"]` есть в `changelog.lua` (иначе `/epba diag` предупредит).
3. Прогнать: `find EPBossAuction EPBossAuction_* tests -name '*.lua' | xargs -n1 luac5.1 -p`, `lua5.1 tests/chess_engine_test.lua`, `lua5.1 tests/theme_test.lua`, `lua5.1 tests/smoke_548.lua`.
4. Пройти `12_ingame_checklist.md` (минимум разделы A–F, L и K).
5. Залить в репозиторий; проверить, что лаунчер видит все шесть `.toc` и `X-Sirus-Update` указывает на свои папки.
6. Сообщить игрокам: после обновления вкладки модулей нужно ставить отдельно (в лаунчере, по названию папки), данные сохранятся.
