# WoW 5.4.8 — Lua-окружение (что реально используется в интерфейсе)

Источник: оригинальные файлы интерфейса клиента 5.4.8 (build 18414, `## Interface: 50400`; репозиторий Gethe/wow-ui-source, тег 5.4.8; сверено с goldpaw/WoW_UI_Source_MoP). Данные извлечены автоматически из FrameXML, SharedXML и 45 встроенных Blizzard_* аддонов.

Клиент использует Lua 5.1 (не LuaJIT): `#t`, `unpack`, `table.getn` через `getn`, нет `goto`, нет `//` и битовых операторов (есть библиотека `bit`).

## Базовые функции Lua 5.1

- `assert` ×49 — `assert(button);` (ActionButton.lua)
- `error` ×125 — `error("Invalid script id");` (SecureHandlers.lua)
- `getfenv` ×5 — `for k,v in pairs(getfenv(0)) do` (Dump.lua)
- `getmetatable` ×59 — `if (getmetatable(ret)) then` (RestrictedInfrastructure.lua)
- `ipairs` ×69 — `for k, v in ipairs(subTypes) do` (ChatConfigFrame.lua)
- `loadstring` ×3 — `local func,err = loadstring("return " .. msg);` (Dump.lua)
- `newproxy` ×8 — `local dproxy = newproxy(true);` (RestrictedExecution.lua)
- `next` ×8 — `local idx, val = next(PT, k);` (RestrictedInfrastructure.lua)
- `pairs` ×286 — `for k, v in pairs(list) do` (ChatFrame.lua)
- `pcall` ×12 — `pcall(category.okay, category);` (InterfaceOptionsFrame.lua)
- `rawget` ×5 — `handler = rawget(self, actionType);` (SecureTemplates.lua)
- `select` ×232 — `local key = select(i, ...)` (SecureGroupHeaders.lua)
- `setfenv` ×5 — `setfenv(def, {});` (RestrictedExecution.lua)
- `setmetatable` ×23 — `setmetatable(result, meta);` (RestrictedExecution.lua)
- `tonumber` ×177 — `S[2] = tonumber(TTL) or 0;` (SecureHoverDriver.lua)
- `tostring` ×56 — `amount = tostring(amount);` (Blizzard_StoreUISecure.lua)
- `type` ×150 — `local valType = type(val);` (Dump.lua)
- `unpack` ×60 — `return unpack(LOCAL_ToStringAllTemp);` (RestrictedInfrastructure.lua)
- `collectgarbage` ×3 — `collectgarbage();` (PaperDollFrame.lua)

## Псевдонимы и расширения WoW (глобальные)

- `abs` ×23 — `return abs(sin(elapsed*360));` (VehicleSeatIndicator.lua)
- `ceil` ×81 — `timeleft = ceil(timeleft);` (StaticPopup.lua)
- `cos` ×4 — `cosTable[degree] = cos(degree);` (SparkleFrame.lua)
- `floor` ×133 — `value = floor(value + 0.5);` (GraphicsQualityLevels.lua)
- `forceinsecure` ×5 — `forceinsecure();` (RestrictedFrames.lua)
- `format` ×478 — `text = format("%.2F", text);` (PaperDollFrame.lua)
- `geterrorhandler` ×3 — `local func = geterrorhandler();` (RestrictedFrames.lua)
- `getn` ×19 — `if ( getn(group) > 1 ) then` (FloatingChatFrame.lua)
- `gsub` ×69 — `arg1 = gsub(arg1, "%%", "%%%%");` (ChatFrame.lua)
- `issecure` ×28 — `if ( issecure() ) then` (ActionButton.lua)
- `log10` ×1 — `local maxDigits = ceil(log10(maxValue));` (UnitPowerBarAlt.lua)
- `max` ×130 — `leftTab = max(leftTab, 1);` (FloatingChatFrame.lua)
- `min` ×94 — `local change = min(10, diff);` (CharacterFrame.lua)
- `mod` ×79 — `if mod(index, 2) == 0 then` (Blizzard_ReforgingUI.lua)
- `random` ×4 — `return (select(random(select("#", ...)), ...));` (ChatFrame.lua)
- `scrub` ×5 — `return scrub(CallRestrictedClosure("self,...",` (RestrictedFrames.lua)
- `securecall` ×74 — `securecall("CloseMenus");` (Bindings.xml)
- `seterrorhandler` ×1 — `seterrorhandler(_ERRORMESSAGE);` (BasicControls.xml)
- `sin` ×4 — `return abs(sin(elapsed*360));` (VehicleSeatIndicator.lua)
- `sort` ×1 — `sort(list, TextEmoteSort);` (ChatFrame.lua)
- `sqrt` ×3 — `local l = sqrt((dx * dx) + (dy * dy));` (TaxiFrame.lua)
- `strfind` ×25 — `i = strfind(tempName, "-");` (UIParent.lua)
- `strjoin` ×2 — `ConsoleAddMessage(strjoin(" ", tostringall(...)));` (UIParent.lua)
- `strlen` ×68 — `if(strlen(name) <= 0) then` (ChatFrame.lua)
- `strlenutf8` ×4 — `if 255 >= strlenutf8(text) then` (Blizzard_TradeSkillUI.xml)
- `strlower` ×90 — `[strlower(RAID_TARGET_1)] = 1,` (ChatFrame.lua)
- `strmatch` ×43 — `second = strmatch(msg, "(%d+)");` (ChatFrame.lua)
- `strsplit` ×30 — `local _, index = strsplit(":", link);` (ItemRef.lua)
- `strsub` ×120 — `namelink = strsub(link, 8);` (ItemRef.lua)
- `strtrim` ×22 — `if ( strtrim(text) == "" ) then` (Blizzard_Calendar.lua)
- `strupper` ×86 — `command = strupper(command);` (ChatFrame.lua)
- `time` ×10 — `frame.endTime = time() + duration;` (LootFrame.lua)
- `tinsert` ×200 — `tinsert(targetList, aura);` (SecureGroupHeaders.lua)
- `tremove` ×55 — `tremove(tempButtonLocs, i);` (StaticPopup.lua)
- `tostringall` ×3 — `function tostringall(...)` (RestrictedInfrastructure.lua)
- `wipe` ×36 — `wipe(itemDisplayTable);` (EquipmentFlyout.lua)
- `date` ×10 — `local dateInfo = date("*t");` (Blizzard_TimeManager.lua)
- `debugstack` ×1 — `local stack = debugstack(DEBUGLOCALS_LEVEL);` (Blizzard_DebugTools.lua)

## Библиотеки (string / table / math / bit / os …)

- `bit.band` ×25 — `if (bit.band(buffmask, mask ) > 0) then` (BuffFrame.lua)
- `bit.bor` ×17 — `COMBATLOG_FILTER_ME = bit.bor(` (Constants.lua)
- `bit.lshift` ×3 — `mask = bit.lshift(mask, 1);` (BuffFrame.lua)
- `bit.rshift` ×2 — `mid = bit.rshift(min + max, 1);` (QuestLogFrame.lua)
- `math.abs` ×5 — `scrollHeight = math.abs(offset - largeButtonTop);` (HybridScrollFrame.lua)
- `math.ceil` ×21 — `local percentXP = math.ceil(currXP/nextXP*100);` (MainMenuBar.lua)
- `math.floor` ×46 — `value = math.floor(value);` (UIParent.lua)
- `math.fmod` ×1 — `elseif ( math.fmod(metas, 2) == 0 ) then` (Blizzard_AchievementUI.lua)
- `math.max` ×9 — `maxQuality = math.max(itemQuality, maxQuality);` (ContainerFrame.lua)
- `math.min` ×5 — `local frameWidth = math.min(600, math.max(fileNameWidth, questionWidth));` (MacOptionsFrame.lua)
- `math.sin` ×2 — `self:SetAlpha(math.sin(pulseInterval) / 2.5 + 0.2)` (FriendsFrame.xml)
- `string.find` ×14 — `enableSendButton = string.find(text, "@");` (RecruitAFriendFrame.lua)
- `string.format` ×128 — `return string.format('"%s"', val);` (Blizzard_DebugTools.lua)
- `string.gmatch` ×5 — `for tag in string.gmatch(msg, "%b{}") do` (ChatFrame.lua)
- `string.gsub` ×34 — `text = string.gsub(text, "\"", "");` (Blizzard_MacroUI.lua)
- `string.len` ×2 — `if (string.len(searchString) > MIN_REPEAT_CHARACTERS) then` (UIPanelTemplates.lua)
- `string.lower` ×5 — `secureDropdown.unit = string.lower(unit);` (SecureTemplates.lua)
- `string.match` ×16 — `playerName = string.match(message, str);` (WorldStateFrame.lua)
- `string.rep` ×3 — `local indent = string.rep(" ",4)` (GameTooltip.lua)
- `string.sub` ×13 — `retString = string.sub(decimal, 1, -3);` (UIParent.lua)
- `string.trim` ×1 — `local _, petID = C_PetJournal.FindPetIDByName(string.trim(pet));` (ChatFrame.lua)
- `string.upper` ×1 — `environmentalType = string.upper(environmentalType);` (Blizzard_CombatLog.lua)
- `table.concat` ×2 — `local specName = table.concat(specs, PLAYER_LIST_DELIMITER);` (SpellBookFrame.lua)
- `table.insert` ×19 — `table.insert(funcSyms, k);` (Dump.lua)
- `table.remove` ×3 — `table.remove(DELAYED_ACHIEVEMENT_ALERTS, 1);` (AlertFrames.lua)
- `table.sort` ×17 — `table.sort(itemDisplayTable);` (EquipmentFlyout.lua)
- `table.wipe` ×21 — `table.wipe(tempButtonLocs);` (StaticPopup.lua)

## 5.4.8 и соседние версии

Колонка «в коде 5.4.8» — найдено ли имя в интерфейсе 5.4.8 (по тексту, поэтому «нет» не доказывает отсутствие в движке). Колонка «чего нет в 5.4.8» — имена из более поздних (или более ранних) версий, которыми не надо пользоваться.

| Нужно | в коде 5.4.8 | Чего нет в 5.4.8 / замечание |
|---|---|---|
| Группа: `IsInRaid`, `IsInGroup`, `GetNumGroupMembers`, `GetNumSubgroupMembers` | есть (`IsInRaid`) | `GetNumRaidMembers`, `GetNumPartyMembers`, `IsRaidLeader` (удалены в 5.0.4) |
| Лидер/помощник: `UnitIsGroupLeader`, `UnitIsGroupAssistant` | есть (`UnitIsGroupAssistant`) | `IsRaidLeader`, `IsRaidOfficer` |
| Событие состава группы `GROUP_ROSTER_UPDATE` | есть (`GROUP_ROSTER_UPDATE`) | `RAID_ROSTER_UPDATE`, `PARTY_MEMBERS_CHANGED` |
| Таймеры | нет (`C_Timer`) | `C_Timer.After`, `C_Timer.NewTimer` (появились позже); используйте `OnUpdate` с накоплением `elapsed` |
| Миксины | нет (`Mixin`) | `Mixin`, `CreateFromMixins` |
| Заливка текстуры цветом | нет (`SetColorTexture`) | `tex:SetColorTexture(r,g,b,a)` (нужен `tex:SetTexture(r,g,b,a)`) |
| Фон рамки | есть (`SetBackdrop`) | `BackdropTemplate` (нужен в поздних версиях; в 5.4.8 `SetBackdrop` работает на любой рамке) |
| Время сервера | нет (`GetServerTime`) | `GetServerTime()` (есть `GetTime()`, `time()`, `GetGameTime()`) |
| Размер окна | есть (`SetMinResize`) | `SetResizeBounds` (в 5.4.8 `SetMinResize`/`SetMaxResize`) |
| Видимость и доступность | есть (`SetShown`) | — |
| Доступность кнопки | есть (`SetEnabled`) | — |
| События юнита | есть (`RegisterUnitEvent`) | — |
| Мастер-лут | есть (`IsMasterLooter`) | — |
| История лута | есть (`C_LootHistory`) | — |
| Бой с боссом | есть (`IsEncounterInProgress`) | — |
| Аддон-сообщения | нет (`C_ChatInfo`) | `C_ChatInfo.SendAddonMessage`, `C_ChatInfo.RegisterAddonMessagePrefix` (позже); в 5.4.8 глобальные `SendAddonMessage` и `RegisterAddonMessagePrefix` |
| Контейнеры | нет (`C_Container`) | `C_Container.*` (позже); в 5.4.8 глобальные `GetContainerItemInfo` и др. |
| Предметы | нет (`C_Item`) | `C_Item.*` (позже); в 5.4.8 `GetItemInfo` |
| Enum | нет (`Enum`) | `Enum.*` (позже) |

Проверено вне кода (по справочным данным, не по исходникам интерфейса):

- `SendAddonMessage(prefix, text, type, target)`: с 4.1.0 приём требует `RegisterAddonMessagePrefix(prefix)`; текст до 255 символов, префикс в лимит не входит; событие `CHAT_MSG_ADDON` (prefix, message, channel, sender).
- Глобалы `this`, `event`, `arg1…` в обработчиках отсутствуют с 4.0.1: только параметры `(self, event, ...)`.
- `getglobal` и `setglobal` удалены в 4.0.1: используйте `_G["Имя"]`.
