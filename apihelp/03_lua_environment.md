# WoW 3.3.5 — Lua-окружение (что реально используется в интерфейсе)

Источник: файлы интерфейса клиента WoW 3.3.x (`## Interface: 30300`, репозиторий wowgaming/3.3.5-interface-files). Данные извлечены автоматически из FrameXML и встроенных Blizzard_* аддонов.

## Базовые функции Lua 5.1

- `assert` ×28 — `assert(event and filter);` (ChatFrame.lua)
- `error` ×110 — `error("Unhandled invite type: "..tostring(mode));` (BNConversations.lua)
- `getfenv` ×5 — `local _G = getfenv(0)` (Blizzard_CombatLog.lua)
- `getmetatable` ×54 — `local meta = getmetatable(LOCAL_Restricted_Prototype);` (RestrictedExecution.lua)
- `ipairs` ×80 — `for index, achievementID in ipairs(achievementList) do` (Blizzard_AchievementUI.lua)
- `loadstring` ×2 — `local func,err = loadstring("return " .. msg);` (Dump.lua)
- `newproxy` ×10 — `local LOCAL_Restricted_Prototype = newproxy(true);` (RestrictedExecution.lua)
- `next` ×6 — `local idx, val = next(PT, k);` (RestrictedExecution.lua)
- `pairs` ×221 — `local iter = pairs(val);` (Dump.lua)
- `pcall` ×11 — `local ok, err = pcall(LOCAL_PrintHandler, ...);` (RestrictedEnvironment.lua)
- `rawget` ×5 — `handler = rawget(self, actionType);` (SecureTemplates.lua)
- `select` ×208 — `amount, overkill, school, resisted, blocked, absorbed, critical, glancing, crushing = select(4, ...);` (Blizzard_CombatLog.lua)
- `setfenv` ×2 — `setfenv(def, {});` (RestrictedExecution.lua)
- `setmetatable` ×19 — `local unitExistsCache = setmetatable({},` (SecureStateDriver.lua)
- `tonumber` ×130 — `local hour, minute = tonumber(date("%H")), tonumber(date("%M"));` (GameTime.lua)
- `tostring` ×47 — `local channel = tostring(toastData);` (BNet.lua)
- `type` ×123 — `local valType = type(val);` (Dump.lua)
- `unpack` ×25 — `local shoppingTooltip1, shoppingTooltip2, shoppingTooltip3 = unpack(self.shoppingTooltips);` (GameTooltip.lua)

## Псевдонимы стандартной библиотеки, добавленные WoW (глобальные)

- `abs` ×11 — `local xMultiplier, yMultiplier = abs(xOffsetMult), abs(yOffsetMult);` (SecureTemplates.lua)
- `ceil` ×56 — `button.numLines = ceil(button.hiddenDescription:GetHeight() / ACHIEVEMENTUI_FONTHEIGHT);` (Blizzard_AchievementUI.lua)
- `cos` ×5 — `cosTable[degree] = cos(degree);` (SparkleFrame.lua)
- `date` ×8 — `_ScriptErrorsFrame.times[index] = date();` (Blizzard_DebugTools.lua)
- `debugstack` ×1 — `local stack = debugstack(DEBUGLOCALS_LEVEL);` (Blizzard_DebugTools.lua)
- `floor` ×84 — `local currentMod = floor(BATTLEFIELD_SHUTDOWN_TIMER/threshold);` (BattlefieldFrame.lua)
- `forceinsecure` ×5 — `forceinsecure();` (Dump.lua)
- `format` ×395 — `string = format(ARENA_COMPLETE_MESSAGE, SecondsToTime(ceil(BATTLEFIELD_SHUTDOWN_TIMER/threshold) * threshold));` (BattlefieldFrame.lua)
- `geterrorhandler` ×2 — `local func = geterrorhandler();` (RestrictedEnvironment.lua)
- `getn` ×18 — `numPulloutEntries = getn(RAID_SUBGROUP_LISTS[filterID]);` (Blizzard_RaidUI.lua)
- `gsub` ×67 — `local id, found = gsub(arg1, "raid([0-9]+)", "%1");` (Blizzard_RaidUI.lua)
- `issecure` ×25 — `local secure = issecure();` (UIDropDownMenu.lua)
- `max` ×63 — `maxWidth = max(maxWidth, button:GetFontString():GetWidth()+30);` (AutoComplete.lua)
- `min` ×69 — `local numReturns = min(totalReturns, AUTOCOMPLETE_MAX_BUTTONS);` (AutoComplete.lua)
- `mod` ×56 — `local nextNum = mod(selectedIndex - 1, numReturns);` (AutoComplete.lua)
- `random` ×7 — `PVPBannerFrameStandardEmblem.id = random(MAX_TEAM_EMBLEMS);` (ArenaRegistrarFrame.lua)
- `scrub` ×5 — `return function(self, ...) return def(SelfScrub(self), scrub(...)) end;` (RestrictedExecution.lua)
- `securecall` ×67 — `local defaulteditbox = securecall(GetDefaultChatEditBox);` (ChatFrame.lua)
- `seterrorhandler` ×1 — `seterrorhandler(_ERRORMESSAGE);` (BasicControls.xml)
- `sin` ×7 — `sinTable[degree] = sin(degree);` (SparkleFrame.lua)
- `sort` ×1 — `sort(list, TextEmoteSort);` (ChatFrame.lua)
- `sqrt` ×3 — `local l = sqrt((dx * dx) + (dy * dy));` (TaxiFrame.lua)
- `strfind` ×27 — `local startLink = strfind(text, "|H");` (ItemRef.lua)
- `strjoin` ×2 — `DEFAULT_CHAT_FRAME:AddMessage(strjoin(" ", tostringall(...)));` (RestrictedEnvironment.lua)
- `strlen` ×62 — `local newOwnerLen = strlen(newOwner);` (ChatFrame.lua)
- `strlenutf8` ×2 — `if (self.addHighlightedText and self:GetUTF8CursorPosition() == strlenutf8(self:GetText())) then` (AutoComplete.lua)
- `strlower` ×59 — `name, rank = strlower(name), strlower(rank);` (ChatFrame.lua)
- `strmatch` ×45 — `local name, mouseButton, down = strmatch(action, "([^%s]+)%s+([^%s]+)%s*(.*)");` (ChatFrame.lua)
- `strsplit` ×22 — `local name, presenceID, lineid, chatType, chatTarget = strsplit(":", namelink);` (ItemRef.lua)
- `strsub` ×87 — `local subVal = strsub(event, 1, 5)` (Blizzard_CombatLog.lua)
- `strtrim` ×19 — `local trimmedText = strtrim(text);` (Blizzard_Calendar.lua)
- `strupper` ×57 — `command = strupper(command);` (ChatFrame.lua)
- `time` ×3 — `local timeDifference = time() - lastOnline;` (FriendsFrame.lua)
- `tinsert` ×151 — `tinsert(inviteTargets, player);` (BNConversations.lua)
- `tremove` ×39 — `local top = tremove(frameStack);` (HelpFrame.lua)
- `wipe` ×12 — `wipe(CalendarModalStack);` (Blizzard_Calendar.lua)

## Библиотеки (string / table / math / bit / os …)

- `bit.band` ×15 — `if ( not ( bit.band(flags, ACHIEVEMENT_FLAGS_HAS_PROGRESS_BAR) == ACHIEVEMENT_FLAGS_HAS_PROGRESS_BAR ) ) then` (Blizzard_AchievementUI.lua)
- `bit.bor` ×13 — `exclude = bit.bor(AUTOCOMPLETE_FLAG_IN_GROUP,AUTOCOMPLETE_FLAG_BNET),` (AutoComplete.lua)
- `bit.lshift` ×1 — `local slot = location - bit.lshift(bag, ITEM_INVENTORY_BAG_BIT_OFFSET);` (EquipmentManager.lua)
- `bit.rshift` ×2 — `local bag = bit.rshift(location, ITEM_INVENTORY_BAG_BIT_OFFSET);` (EquipmentManager.lua)
- `math.abs` ×5 — `TradeSkillFrame.numAvailable = math.abs(numAvailable);` (Blizzard_TradeSkillUI.lua)
- `math.ceil` ×17 — `objectivesFrame:SetHeight(math.ceil(i/6) * ACHIEVEMENTUI_PROGRESSIVEHEIGHT);` (Blizzard_AchievementUI.lua)
- `math.floor` ×31 — `MoneyInputFrame_SetCopper(StartPrice, math.floor(startPrice / stackSize));` (Blizzard_AuctionUI.lua)
- `math.fmod` ×1 — `elseif ( math.fmod(metas, 2) == 0 ) then` (Blizzard_AchievementUI.lua)
- `math.max` ×7 — `maxQuality = math.max(itemQuality, maxQuality);` (ContainerFrame.lua)
- `math.min` ×5 — `local frameWidth = math.min(600, math.max(fileNameWidth, questionWidth));` (MacOptionsFrame.lua)
- `math.random` ×1 — `local sparkleSize = math.random(GLYPH_SPARKLE_SIZES);` (Blizzard_GlyphUI.lua)
- `math.sin` ×1 — `self:SetAlpha(math.sin(pulseInterval) / 2.5 + 0.2)` (FriendsFrame.xml)
- `string.find` ×4 — `if ( string.find(text, "@") ) then` (FriendsFrame.lua)
- `string.format` ×84 — `GameTooltip:AddLine(string.format(GAIN_EXPERIENCE, experienceGained));` (AlertFrames.lua)
- `string.gmatch` ×4 — `for tag in string.gmatch(arg1, "%b{}") do` (Blizzard_GMChatUI.lua)
- `string.gsub` ×24 — `local newText = string.gsub(editBoxText, editBox.autoCompleteRegex or AUTOCOMPLETE_SIMPLE_REGEX,` (AutoComplete.lua)
- `string.match` ×12 — `string.match(editBoxText, editBox.autoCompleteRegex or AUTOCOMPLETE_SIMPLE_REGEX)),` (AutoComplete.lua)
- `string.rep` ×1 — `local indent = string.rep(" ",4)` (GameTooltip.lua)
- `string.sub` ×3 — `if ( string.sub(self:GetName(), 1, 17) ~= "CharacterFrameTab" ) then` (CharacterFrame.lua)
- `table.insert` ×10 — `table.insert(unitMenu, 4, {` (Blizzard_CombatLog.lua)
- `table.sort` ×13 — `table.sort(rosterFrame.members, ChannelPulloutRoster_Sort);` (ChannelFrame.lua)
- `table.wipe` ×14 — `table.wipe(AnimatingFrames);` (AnimationSystem.lua)

## Известные отличия 3.3.5 от поздних версий (из истории API, НЕ извлечено из клиента — проверяйте в игре)

Это справочная заметка по памяти. Для Sirus и других серверов с модифицированным клиентом проверяйте командой `/run print(type(Имя))` (`function` / `nil`).

| Нужно | В 3.3.5 | В поздних версиях |
|---|---|---|
| Состав группы | `GetNumRaidMembers()`, `GetNumPartyMembers()`, `UnitInRaid()`, `UnitInParty()` | `IsInRaid()`, `IsInGroup()`, `GetNumGroupMembers()` |
| Таймер | `OnUpdate` + накопление `elapsed` (или AceTimer) | `C_Timer.After`, `C_Timer.NewTimer` |
| Сообщения аддонов | `SendAddonMessage(prefix, text, type, target)`, событие `CHAT_MSG_ADDON` (prefix, message, channel, sender); регистрация префикса не нужна | `C_ChatInfo.SendAddonMessage`, `RegisterAddonMessagePrefix` |
| Фон рамки | `frame:SetBackdrop(...)` работает на любой рамке | нужен `BackdropTemplate` |
| Заливка текстуры | `tex:SetTexture(r, g, b, a)` | `tex:SetColorTexture(r, g, b, a)` |
| Миксины | нет `Mixin`, `CreateFromMixins`; наследование таблицами вручную | есть |
| Время сервера | `GetTime()`, `time()`, `GetGameTime()` | `GetServerTime()` |
| Размер окна | `SetMinResize` / `SetMaxResize` | `SetResizeBounds` |

Ограничение размера сообщения `SendAddonMessage` в 3.x — 255 символов вместе с префиксом (по памяти); для больших пакетов нужна нарезка.

