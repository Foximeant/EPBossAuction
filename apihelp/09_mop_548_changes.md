# WoW 5.4.8 (build 18414) — отличия от API 3.3.5 для EPBA

Назначение: подготовка EPBA к переходу на клиент 5.4.8 (Interface 50400). Файл дополняет 00–08 (они описывают 3.3.5).

## Источники и уровень достоверности

- **[КОД]** — проверено поиском по оригинальным файлам интерфейса 5.4.8 (репозиторий goldpaw/WoW_UI_Source_MoP, «Version 5.4.8 (18414)»: FrameXML, SharedXML, AddOns, 301 lua-файл). Тот же тип источника, что у 01–08.
- **[ВИКИ]** — warcraft.wiki.gg: Patch 5.0.4/API changes, страницы API GetNumGroupMembers / GetNumSubgroupMembers / GetNumRaidMembers / RegisterAddonMessagePrefix, Patch 5.4.8.
- **[ПАМЯТЬ]** — не проверено ни в коде, ни на вики; проверять в игре.
- **[ИГРА]** — нужна проверка в клиенте командой `/run print(type(Имя))` или визуально.

Ограничение метода (то же, что в 00_README): «имя не найдено в коде 5.4.8» ≠ «функции нет в движке». Интерфейс Blizzard не вызывает, например, `hooksecurefunc`, `SendAddonMessage`, `GetAddOnMetadata`, `CHAT_MSG_ADDON`, а они в клиенте есть. Раздел 4 — подсказка, что искать, а не список удалённого. Достоверно удалённое — раздел 3 и таблица раздела 2.

Не изучено: цепочка изменений 3.3.5→4.3.4 по вики (взят только diff 4.3.4→5.0.4), изменения 5.1–5.4 по вики, поведение Sirus-клиента 5.4.8 (кастомные функции сервера).

## 1. TOC

- Для 5.4.8 номер интерфейса `50400` [КОД/ВИКИ: Patch 5.4.8, Interface .toc 50400].
- В `EPBossAuction.toc` сейчас `## Interface: 30300, 50400`. Два числа через запятую клиент 5.x, скорее всего, не разбирает как список (поддержка списков появилась позже) [ПАМЯТЬ/ИГРА]. Проверить: как клиент пометит аддон (актуален / «устарел»). Устаревший аддон загружается только при включённой галочке «Загружать устаревшие аддоны».

## 2. Что ломается в EPBA (точные места в коде)

| В EPBA (3.3.5) | В 5.4.8 | Места в EPBA | Замена | Статус |
|---|---|---|---|---|
| `GetNumRaidMembers()` | удалена в 5.0.4 | attendance.lua:261, attendance_ui.lua:822, bis_share.lua:98-99, core.lua:540,860,882, favorites.lua:129, lootmaster.lua:362, reserve.lua:106 | `GetNumGroupMembers()` — число игроков в группе **или рейде**, 0 вне группы; для «в рейде?» — `IsInRaid()` | ВИКИ+КОД |
| `GetNumPartyMembers()` | удалена в 5.0.4 | bis_share.lua:99, core.lua:547,867, favorites.lua:129, reserve.lua:107 | `GetNumSubgroupMembers()` (другие игроки подгруппы, без вас) или `IsInGroup()` | ВИКИ+КОД |
| `IsRaidLeader()` | удалена | comm.lua:416 | `UnitIsGroupLeader("player")` | КОД |
| `IsRaidOfficer()` | удалена | comm.lua:416 | `UnitIsGroupAssistant("player")` (лидера не включает — оставлять `or UnitIsGroupLeader`) | КОД |
| `LootSlotIsItem(slot)` | удалена | lootmaster.lua:327 | `LootSlotHasItem(slot)`; тип слота — `GetLootSlotType(slot)` | КОД (LootFrame.lua:112,267) |
| `GetMasterLootCandidate(i)` | **два аргумента**: `GetMasterLootCandidate(slot, i)`, возвращает `name, class, className` | lootmaster.lua:211 (BuildCandidates) | передавать слот; индекс 1..`MAX_RAID_MEMBERS` (=40) | КОД (LootFrame.lua:764) |
| `GiveMasterLoot(slot, index)` | та же форма | lootmaster.lua | индекс брать из `GetMasterLootCandidate(slot, i)` | КОД (LootFrame.lua:837) |
| событие `RAID_ROSTER_UPDATE` | удалено | events.lua:19 | `GROUP_ROSTER_UPDATE` (уже зарегистрировано) | КОД |
| событие `PARTY_MEMBERS_CHANGED` | удалено | events.lua:20 | `GROUP_ROSTER_UPDATE` | КОД |
| `CHAT_MSG_ADDON` без регистрации префикса | с 4.1 приёмник должен вызвать `RegisterAddonMessagePrefix(prefix)` (префикс до 16 символов; в 4.1 появился лимит 64 префиксов на сервере) | core.lua:32 (`EPBAUC`, вызова регистрации нет) | `if RegisterAddonMessagePrefix then RegisterAddonMessagePrefix(auction.prefix) end` при ADDON_LOADED | ВИКИ; принимается ли без регистрации на Sirus — [ИГРА] |
| лимит `SendAddonMessage` | текст до 255 символов, префикс в лимит больше не входит (4.1+) | diag.lua:42 (комментарий «префикс + \t + текст») | запас получается консервативным, менять не обязательно | ВИКИ |

Что в EPBA уже работает без изменений:

- `GetRaidRosterInfo(i)` — те же 11 возвращаемых значений [КОД: Blizzard_RaidUI.lua:301]. Работает только в рейде.
- `GetLootMethod()` — `method, partyIndex, raidIndex` [КОД: PartyMemberFrame.lua:129, UnitPopup.lua:284].
- `GetLootSlotInfo(slot)` — теперь 8 значений (`texture, item, quantity, quality, locked, isQuestItem, questId, isActive`); EPBA читает первые 4 [КОД: LootFrame.lua:113].
- Шаблоны EPBA (UIPanelButtonTemplate, UIPanelScrollFrameTemplate, UIDropDownMenuTemplate, UICheckButtonTemplate, InputBoxTemplate, GameTooltipTemplate) — все есть в 5.4.8 [КОД]. Дочерние `$parentLeft/Middle/Right/Text/Button` у UIDropDownMenuTemplate те же (theme.lua:256).
- `UIPanelButtonTemplate2` в 5.4.8 нет [КОД] — EPBA его не использует. Кнопка 5.4.8: текстуры `Left/Middle/Right` задаются через `parentKey`, шаблон сам вызывает `self.Left:SetTexture(...)` в OnMouseDown/OnMouseUp/OnShow. `SkinButton` скрывает регионы через `HideDefaultTextures` (alpha 0 + Hide); `SetTexture` не показывает скрытый регион, поэтому должно работать [ИГРА: проверить внешний вид кнопок].
- Методы `SetBackdrop`, `SetBackdropColor`, `SetMinResize` и `SetTexture(r,g,b,a)` работают [КОД: используются самим интерфейсом 5.4.8, например LootFrame.lua `Bg:SetTexture(0, 0, 0, 0)`].
- `ToggleDropDownMenu(level, value, dropDownFrame, anchorName, xOffset, yOffset, menuList, button, autoHideDelay)` — добавлен последний необязательный аргумент [КОД: UIDropDownMenu.lua:745].
- Есть в коде 5.4.8: `CanEditOfficerNote`, `GetGuildRosterInfo`, `IsGuildLeader`, `GuildRoster`, `GUILD_ROSTER_UPDATE`, `ChatEdit_InsertLink`, `SetItemRef`, `ChatFrame_AddMessageEventFilter`, `UnitGUID`, `GetPlayerInfoByGUID`, `LOOT_OPENED`, `LOOT_CLOSED`, `LOOT_SLOT_CLEARED`, `UPDATE_MASTER_LOOT_LIST`, `PARTY_LOOT_METHOD_CHANGED`, `PARTY_CONVERTED_TO_RAID`.
- Шимы `IsInRaid/IsInGroup` в core.lua:43-50 в 5.4.8 не установятся (функции есть нативно), их тела вызывали бы удалённые функции — это нормально.

Классы (важно для вкладок BiS и посещаемости):

- В 5.4.8 одиннадцать классов: добавлен `MONK` (`CLASS_SORT_ORDER`, `RAID_CLASS_COLORS`, `CLASS_ICON_TCOORDS` в Constants.lua) [КОД].
- attendance_sync.lua:54-57 (`CLASS_CODES`) не знает MONK — монах кодируется как `"?"` (attendance_sync.lua:122).
- bis.lua:49-85 (`auction.bisClasses`) содержит 10 классов без монаха.
- Порядок специализаций друида в MoP — Баланс, Сила зверя, Страж, Исцеление (4 шт.), в 3.3.5 — три (Баланс, Сила зверя, Исцеление) [ПАМЯТЬ]. Хранимый `spec` у списков BiS для друида-целителя (3 в 3.3.5) в MoP будет означать стража. Проверить через `GetSpecializationInfoForClassID` [ИГРА].

Внешний аддон EPGP: мост epgp.lua использует API внешнего аддона (`IncEPBy`, `CanIncEPBy`, `IncMassEPBy`…). Совместимость его версии с 5.4.8 здесь не проверялась.

## 3. Подтверждённые замены и удаления (3.3.5 → 5.x)

Источник: Patch 5.0.4 API changes [ВИКИ] + наличие в коде 5.4.8 [КОД].

| Тема | Было | Стало |
|---|---|---|
| Состав группы | `GetNumRaidMembers`, `GetRealNumRaidMembers` | `GetNumGroupMembers([LE_PARTY_CATEGORY_HOME \| LE_PARTY_CATEGORY_INSTANCE])`, `IsInRaid([category])`, `IsInGroup([category])` |
| Подгруппа | `GetNumPartyMembers`, `GetRealNumPartyMembers` | `GetNumSubgroupMembers([category])` |
| Лидер/помощник | `IsRaidLeader`, `IsPartyLeader`, `UnitIsPartyLeader` / `IsRaidOfficer`, `UnitIsRaidOfficer` | `UnitIsGroupLeader(unit)` / `UnitIsGroupAssistant(unit)` |
| Индексы группы | `GetPartyLeaderIndex`, `GetPartyMember` | юниты `party1..4`, `raid1..40` |
| События состава | `RAID_ROSTER_UPDATE`, `PARTY_MEMBERS_CHANGED` | `GROUP_ROSTER_UPDATE` |
| Лут | `LootSlotIsItem`, `LootSlotIsCoin` | `LootSlotHasItem`, `GetLootSlotType` |
| Сложность подземелий | `GetDungeonDifficulty`, `SetDungeonDifficulty`, `GetRaidDifficulty`, `SetRaidDifficulty` | `GetDungeonDifficultyID`, `GetRaidDifficultyID` (есть в коде 5.4.8); `GetInstanceInfo` возвращает `mapID` восьмым значением [ВИКИ] |
| Таланты | `GetActiveTalentGroup`, `GetNumTalentTabs`, `GetTalentTabInfo`, `LearnTalent` и др. | `GetSpecialization`, `GetSpecializationInfo`, `GetActiveSpecGroup` и др.; событие `PLAYER_SPECIALIZATION_CHANGED` (есть в коде) |
| Групповые роли | — | `UnitGroupRolesAssigned(unit)` (есть в коде) |
| Имена между реалмами | `Имя` | на связанных реалмах `Имя-Реалм` [ВИКИ]. В EPBA уже есть `StripRealm` |
| Аддон-сообщения | `SendAddonMessage` без регистрации | + `RegisterAddonMessagePrefix` (с 4.1.0), тип «OFFICER» [ВИКИ] |
| CVar | — | в 5.4.8 часть CVar нельзя менять из аддона в бою [ВИКИ: Patch 5.4.8]. EPBA `SetCVar` не вызывает |

Новое в коде 5.4.8, что может пригодиться: `SetShown`, `SetEnabled`, `RegisterUnitEvent`, `IsEncounterInProgress`, `MAX_RAID_MEMBERS = 40`. События `ENCOUNTER_START/ENCOUNTER_END/BOSS_KILL` в коде интерфейса 5.4.8 не найдены — наличие проверять в игре [ИГРА] (нужно для автоопределения килла босса в посещаемости).

## 4. Механическое сравнение справочника 3.3.5 с кодом 5.4.8

Считается так: имя из 01–07 ищется как токен в коде интерфейса 5.4.8. Не найдено = «удалено ИЛИ интерфейс его больше не вызывает». Итоги: функций 1702 → не найдено 165; событий 575 → 36; шаблонов 550 → 46; методов 352 → 9; констант 190 → 10.

### Функции (165)

`AcceptArenaTeam`, `AddPreviewTalentPoints`, `AddSkillUp`, `ArenaTeamDisband`, `ArenaTeamInviteByName`, `ArenaTeamLeave`, `ArenaTeamRoster`, `ArenaTeamSetLeaderByName`, `ArenaTeamUninviteByName`, `BNGetCustomMessageTable`, `BuyPetition`, `BuySkillTier`, `CalendarMassInviteArenaTeam`, `CalendarNewArenaTeamEvent`, `CanAlterSkin`, `CanJoinBattlefieldAsGroup`, `CanQueueForWintergrasp`, `CanUseEquipmentSets`, `CancelSkillUps`, `ClickStablePet`, `CloseArenaTeamRoster`, `CloseBattlefield`, `ClosePetitionVendor`, `CollapseSkillHeader`, `CollapseTrainerSkillLine`, `CreateMiniWorldMapArrowFrame`, `CreateWorldMapArrowFrame`, `DeclineArenaTeam`, `DeclineInvite`, `EndRefund`, `ExpandSkillHeader`, `ExpandTrainerSkillLine`, `GetActiveTalentGroup`, `GetAdjustedSkillPoints`, `GetArenaCurrency`, `GetArenaTeam`, `GetArenaTeamRosterInfo`, `GetArenaTeamRosterSelection`, `GetArmorPenetration`, `GetAvailableRoles`, `GetBattlefieldInfo`, `GetBattlefieldInstanceInfo`, `GetBattlefieldPortExpiration`, `GetBattlefieldPosition`, `GetCVarMax`, `GetCVarMin`, `GetCompanionCooldown`, `GetDailyQuestsCompleted`, `GetDungeonDifficulty`, `GetExistingLocales`, `GetExpertisePercent`, `GetGroupPreviewTalentPointsSpent`, `GetHolidayBGHonorCurrencyBonuses`, `GetHonorCurrency`, `GetInspectArenaTeamData`, `GetInspectHonorData`, `GetKnownSlotFromHighestRankSlot`, `GetLFDChoiceInfo`, `GetMacroIconInfo`, `GetMacroItemIconInfo`, `GetMaxCombatRatingBonus`, `GetMaxDailyQuests`, `GetMinigameState`, `GetMinigameType`, `GetMultiCastBarOffset`, `GetNumArenaTeamMembers`, `GetNumBattlefieldPositions`, `GetNumBattlefields`, `GetNumMacroIcons`, `GetNumMacroItemIcons`, `GetNumPartyMembers`, `GetNumRaidMembers`, `GetNumSkillLines`, `GetNumStablePets`, `GetNumStableSlots`, `GetNumTalentGroups`, `GetNumTalentTabs`, `GetPartyLeaderIndex`, `GetPartyMember`, `GetPetExperience`, `GetPetHappiness`, `GetPetIcon`, `GetPetTalentTree`, `GetPetitionItemInfo`, `GetPreviousArenaSeason`, `GetQuestLogRewardArenaPoints`, `GetQuestLogRewardHonor`, `GetQuestResetTime`, `GetRaidDifficulty`, `GetRandomBGHonorCurrencyBonuses`, `GetRewardArenaPoints`, `GetRewardHonor`, `GetSelectedBattlefield`, `GetSelectedSkill`, `GetSelectedStablePet`, `GetSkillLineInfo`, `GetSpellName`, `GetSpellPenetration`, `GetTalentPrereqs`, `GetTalentTabInfo`, `GetTrackingTexture`, `GetTrainerGreetingText`, `GetTrainerServiceDescription`, `GetTrainerServiceIcon`, `GetTrainerServiceItemLink`, `GetTrainerServiceLevelReq`, `GetTrainerServiceStepReq`, `GetUnitHealthRegenRateFromSpirit`, `GetUnspentTalentPoints`, `GetWintergraspWaitTime`, `HasFilledPetition`, `HasKey`, `InitWorldMapPing`, `IsArenaTeamCaptain`, `IsAtStableMaster`, `IsBattlefieldArena`, `IsInArenaTeam`, `IsListedInLFR`, `IsPartyLeader`, `IsRaidLeader`, `IsRaidOfficer`, `IsSelectedSpell`, `IsSubZonePVPPOI`, `KBQuery_GetArticleHeaderCount`, `KBSetup_GetArticleHeaderCount`, `KBSystem_GetMOTD`, `KBSystem_GetServerNotice`, `LearnPreviewTalents`, `LearnTalent`, `LootSlotIsCoin`, `LootSlotIsItem`, `MakeMinigameMove`, `MovieRecording_GetViewportWidth`, `PositionMiniWorldMapArrowFrame`, `PositionWorldMapArrowFrame`, `RegisterForSave`, `RemoveSkillUp`, `RequestBattlefieldPositions`, `RequestBattlegroundInstanceInfo`, `ResetGroupPreviewTalentPoints`, `SetActiveTalentGroup`, `SetArenaTeamRosterSelection`, `SetDungeonDifficulty`, `SetRaidDifficulty`, `SetRaidRosterSelection`, `SetSelectedBattlefield`, `SetSelectedSkill`, `ShowMiniWorldMapArrowFrame`, `ShowWorldMapArrowFrame`, `SortArenaTeamRoster`, `SortBGList`, `TurnInArenaPetition`, `UnitAttackBothHands`, `UnitCharacterPoints`, `UnitDefense`, `UnitIsAFK`, `UnitIsDND`, `UnitIsInMyGuild`, `UnitIsPartyLeader`, `UnitIsRaidOfficer`, `UnitResistance`, `UpdateSpells`, `UpdateWorldMapArrowFrames`, `VehicleAimRequestNormAngle`


Пересечение с EPBA: `GetNumPartyMembers`, `GetNumRaidMembers`, `IsRaidLeader`, `IsRaidOfficer`, `LootSlotIsItem` (все — раздел 2). `SendAddonMessage` не в списке, т.к. в 01–02 её и не было.

### События (36)

`ARENA_SEASON_WORLD_STATE`, `ARENA_TEAM_INVITE_CANCEL`, `ARENA_TEAM_INVITE_REQUEST`, `ARENA_TEAM_ROSTER_UPDATE`, `ARENA_TEAM_UPDATE`, `BN_NEW_PRESENCE`, `BN_TOON_NAME_UPDATED`, `HONOR_CURRENCY_UPDATE`, `INSPECT_TALENT_READY`, `KNOWLEDGE_BASE_SERVER_MESSAGE`, `KNOWLEDGE_BASE_SYSTEM_MOTD_UPDATE`, `KNOWN_CURRENCY_TYPES_UPDATE`, `MINIGAME_UPDATE`, `NPC_PVPQUEUE_ANYWHERE`, `PARTY_MEMBERS_CHANGED`, `PETITION_VENDOR_CLOSED`, `PETITION_VENDOR_SHOW`, `PETITION_VENDOR_UPDATE`, `PET_TALENT_UPDATE`, `PREVIEW_PET_TALENT_POINTS_CHANGED`, `RAID_ROSTER_UPDATE`, `START_MINIGAME`, `UNIT_ENERGY`, `UNIT_FOCUS`, `UNIT_HAPPINESS`, `UNIT_MANA`, `UNIT_MAXENERGY`, `UNIT_MAXFOCUS`, `UNIT_MAXHAPPINESS`, `UNIT_MAXMANA`, `UNIT_MAXRAGE`, `UNIT_MAXRUNIC_POWER`, `UNIT_PET_EXPERIENCE`, `UNIT_RAGE`, `UNIT_RUNIC_POWER`, `WORLD_MAP_NAME_UPDATE`


### XML-шаблоны (46)

`ArenaButtonTemplate`, `BattlefieldButtonTemplate`, `BonusActionButtonTemplate`, `ClassTrainerDetailScrollFrameTemplate`, `ClassTrainerListScrollFrameTemplate`, `DynamicScrollFrameTemplate`, `FocusDebuffFrameTemplate`, `FriendsFrameGuildPlayerStatusButtonTemplate`, `FriendsFrameGuildStatusButtonTemplate`, `GlyphSparkleTexture`, `GuildControlPopupFrameCheckboxTemplate`, `GuildFrameLFGButton`, `HelpFrameBulletPointTemplate`, `HelpFrameCancelButtonTemplate`, `HelpFrameDividerTemplate`, `HelpFrameViewResponseButtonTemplate`, `KnowledgeBaseArticleListItemTemplate`, `LFDDungeonReadyRewardTemplate`, `LFDDungeonReadyStatusPlayerTemplate`, `LFDRandomDungeonLootTemplate`, `LFDSearchStatusPlayerTemplate`, `LFDSearchStatusRoleIconTemplate`, `MagicResistanceFrameTemplate`, `PaperDollFrameFlyoutTexture`, `PaperDollFrameItemFlyoutButtonTemplate`, `PVPBannerFrameCustomizeTemplate`, `PVPBattlegroundButtonTemplate`, `PVPFrameLineTemplate`, `PVPQueueInfoScrollFrameTemplate`, `PVPTeamBorderTemplate`, `PVPTeamDataTemplate`, `PVPTeamDetailsFrameColumnHeaderTemplate`, `PVPTeamMemberButtonTemplate`, `PVPTeamStandardTemplate`, `QuestArenaPointsFrameTemplate`, `QuestHonorFrameTemplate`, `QuestLogRewardItemTemplate`, `QuestTimerTemplate`, `ShapeshiftButtonTemplate`, `SkillLabelTemplate`, `SkillStatusBarTemplate`, `SmallAlterateCurrencyFrameTemplate`, `TicTacToeFrameButtonTemplate`, `UIPanelButtonTemplate2`, `VehicleActionButtonTemplate`, `WorldStateScoreFrameTabButtonTemplate`


### Методы виджетов (9)
`AllowAttributeChanges`, `DrawQuestBlob`, `GetFieldSize`, `ReplaceIconTexture`, `SetPlayerTextureHeight`, `SetPlayerTextureWidth`, `SetSequenceTime`, `SetSpell`, `StopAnimating`. EPBA их не использует.

### Константы (10)
`SPELL_POWER_HAPPINESS`, `ACHIEVEMENT_FLAGS_STATISTIC`, `ACHIEVEMENT_FLAGS_HIDDEN`, `ACHIEVEMENT_CRITERIA_PROGRESS_BAR`, `ACHIEVEMENT_CRITERIA_HIDDEN`, `NUM_ACHIEVEMENT_CRITERIA_FLAGS`, `NUM_WORLDMAP_DETAIL_TILES`, `NUM_WORLDMAP_DETAIL_TILE_ROWS`, `NUM_WORLDMAP_DETAIL_TILE_COLS`, `TOTEM_PRIORITIES`. Для EPBA важнее обратное: в 5.4.8 добавился класс `MONK` во все таблицы классов.

## 5. Проверка в игре (клиент 5.4.8)

```
/run print(type(GetNumGroupMembers), type(IsInRaid), type(UnitIsGroupLeader), type(UnitIsGroupAssistant))
/run print(type(GetNumRaidMembers), type(LootSlotIsItem), type(IsRaidLeader))      -- ожидаем nil
/run print(type(RegisterAddonMessagePrefix), type(SendAddonMessage), type(hooksecurefunc), type(GetAddOnMetadata), type(GetItemIcon))
/run print(GetBuildInfo())                                                       -- ожидаем 5.4.8, 18414
/run print(MAX_RAID_MEMBERS, #CLASS_SORT_ORDER)                                  -- 40, 11
/run print(type(LootSlotHasItem), type(GetLootSlotType), type(IsEncounterInProgress))
/run local f=CreateFrame("Frame"); print(pcall(f.RegisterEvent, f, "RAID_ROSTER_UPDATE")) -- можно ли регистрировать удалённое событие
/run print(pcall(RegisterAddonMessagePrefix, "EPBAUC"))
```

Плюс: открыть окно добычи мастер-лутером и проверить, что `GetMasterLootCandidate(slot, i)` возвращает имена; принять `EPBAUC`-сообщение с другого клиента без регистрации и с регистрацией; проверить внешний вид кнопок и выпадающих списков после `SkinButton/SkinDropdown`; проверить Interface в TOC.

## 6. Предложенная прослойка совместимости (черновик, в игре не запускался)

```lua
-- compat.lua (грузить первым в .toc)
local build = select(4, GetBuildInfo())            -- tocversion: 30300 или 50400
local MOP = build and build >= 50000

local C = {}
EPBossAuctionCompat = C

C.IsMoP = MOP
C.IsInRaid  = IsInRaid  or function() return GetNumRaidMembers() > 0 end
C.IsInGroup = IsInGroup or function() return GetNumRaidMembers() > 0 or GetNumPartyMembers() > 0 end
C.NumRaid   = function() return C.IsInRaid() and (GetNumGroupMembers and GetNumGroupMembers() or GetNumRaidMembers()) or 0 end
C.NumParty  = function()
    if GetNumSubgroupMembers then return GetNumSubgroupMembers() end
    return GetNumPartyMembers()
end
C.IsLeader    = function() return UnitIsGroupLeader and UnitIsGroupLeader("player") or (IsRaidLeader and IsRaidLeader()) end
C.IsAssistant = function() return (UnitIsGroupAssistant and UnitIsGroupAssistant("player")) or (IsRaidOfficer and IsRaidOfficer()) end
C.LootSlotHasItem = LootSlotHasItem or LootSlotIsItem
C.MasterCandidate = function(slot, i)
    if MOP then return GetMasterLootCandidate(slot, i) end
    return GetMasterLootCandidate(i)
end
function C.RegisterPrefix(prefix)
    if RegisterAddonMessagePrefix then pcall(RegisterAddonMessagePrefix, prefix) end
end
```
