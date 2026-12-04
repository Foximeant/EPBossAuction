# WoW 3.3.5 — Lua-функции Blizzard UI (определены в FrameXML), которыми можно пользоваться из аддонов

Источник: файлы интерфейса клиента WoW 3.3.x (`## Interface: 30300`, репозиторий wowgaming/3.3.5-interface-files). Данные извлечены автоматически из FrameXML и встроенных Blizzard_* аддонов.

Это не функции движка, а Lua-код интерфейса: сигнатуры берутся из оригинальных файлов. Использовать их в аддоне допустимо (они глобальные), но на Sirus интерфейс может быть изменён.

## UIDropDownMenu.lua

- `UIDropDownMenuDelegate_OnAttributeChanged(self, attribute, value)`
- `UIDropDownMenu_InitializeHelper(frame)`
- `UIDropDownMenu_Initialize(frame, initFunction, displayMode, level, menuList)`
- `UIDropDownMenu_OnUpdate(self, elapsed)`
- `UIDropDownMenu_StartCounting(frame)`
- `UIDropDownMenu_StopCounting(frame)`
- `UIDropDownMenu_CreateInfo()`
- `UIDropDownMenu_CreateFrames(level, index)`
- `UIDropDownMenu_AddButton(info, level)`
- `UIDropDownMenu_Refresh(frame, useValue, dropdownLevel)`
- `UIDropDownMenu_SetSelectedName(frame, name, useValue)`
- `UIDropDownMenu_SetSelectedValue(frame, value, useValue)`
- `UIDropDownMenu_SetSelectedID(frame, id, useValue)`
- `UIDropDownMenu_GetSelectedName(frame)`
- `UIDropDownMenu_GetSelectedID(frame)`
- `UIDropDownMenu_GetSelectedValue(frame)`
- `UIDropDownMenuButton_OnClick(self)`
- `HideDropDownMenu(level)`
- `ToggleDropDownMenu(level, value, dropDownFrame, anchorName, xOffset, yOffset, menuList, button)`
- `CloseDropDownMenus(level)`
- `UIDropDownMenu_OnHide(self)`
- `UIDropDownMenu_SetWidth(frame, width, padding)`
- `UIDropDownMenu_SetButtonWidth(frame, width)`
- `UIDropDownMenu_SetText(frame, text)`
- `UIDropDownMenu_GetText(frame)`
- `UIDropDownMenu_ClearAll(frame)`
- `UIDropDownMenu_JustifyText(frame, justification)`
- `UIDropDownMenu_SetAnchor(dropdown, xOffset, yOffset, point, relativeTo, relativePoint)`
- `UIDropDownMenu_GetCurrentDropDown()`
- `UIDropDownMenuButton_GetChecked(self)`
- `UIDropDownMenuButton_GetName(self)`
- `UIDropDownMenuButton_OpenColorPicker(self, button)`
- `UIDropDownMenu_DisableButton(level, id)`
- `UIDropDownMenu_EnableButton(level, id)`
- `UIDropDownMenu_SetButtonText(level, id, text, colorCode)`
- `UIDropDownMenu_DisableDropDown(dropDown)`
- `UIDropDownMenu_EnableDropDown(dropDown)`
- `UIDropDownMenu_IsEnabled(dropDown)`
- `UIDropDownMenu_GetValue(id)`
- `OpenColorPicker(info)`
- `ColorPicker_GetPreviousValues()`

## UIPanelTemplates.lua

- `PanelTemplates_Tab_OnClick(self, frame)`
- `PanelTemplates_SetTab(frame, id)`
- `PanelTemplates_GetSelectedTab(frame)`
- `PanelTemplates_UpdateTabs(frame)`
- `PanelTemplates_GetTabWidth(tab)`
- `PanelTemplates_TabResize(tab, padding, absoluteSize, maxWidth, absoluteTextSize)`
- `PanelTemplates_SetNumTabs(frame, numTabs)`
- `PanelTemplates_DisableTab(frame, index)`
- `PanelTemplates_EnableTab(frame, index)`
- `PanelTemplates_DeselectTab(tab)`
- `PanelTemplates_SelectTab(tab)`
- `PanelTemplates_SetDisabledTabState(tab)`
- `ScrollFrameTemplate_OnMouseWheel(self, value, scrollBar)`
- `FauxScrollFrame_Update(frame, numItems, numToDisplay, valueStep, button, smallWidth, bigWidth, highlig…)`
- `FauxScrollFrame_OnVerticalScroll(self, value, itemHeight, updateFunction)`
- `FauxScrollFrame_GetOffset(frame)`
- `FauxScrollFrame_SetOffset(frame, offset)`
- `ScrollFrame_OnLoad(self)`
- `ScrollFrame_OnScrollRangeChanged(self, xrange, yrange)`
- `ScrollingEdit_OnTextChanged(self, scrollFrame)`
- `ScrollingEdit_OnCursorChanged(self, x, y, w, h)`
- `ScrollingEdit_OnUpdate(self, elapsed, scrollFrame)`
- `EditBox_HandleTabbing(self, tabList)`
- `EditBox_ClearFocus(self)`
- `EditBox_SetFocus(self)`
- `EditBox_HighlightText(self)`
- `EditBox_ClearHighlight(self)`
- `DynamicScrollFrame_CreateButtons(self, buttonTemplate, minButtonHeight, buttonFunc, positionFunc)`
- `DynamicScrollFrame_OnVerticalScroll(self, offset)`
- `DynamicScrollFrame_Update(self, scrollValue, isScrollUpdate)`
- `DynamicScrollFrame_UnlockAllHighlights(self)`

## StaticPopup.lua

- `ChatChannelPasswordHandler(self, data)`
- `StaticPopup_FindVisible(which, data)`
- `StaticPopup_Resize(dialog, which)`
- `StaticPopup_Show(which, text_arg1, text_arg2, data)`
- `StaticPopup_Hide(which, data)`
- `StaticPopup_OnUpdate(dialog, elapsed)`
- `StaticPopup_EditBoxOnEnterPressed(self)`
- `StaticPopup_EditBoxOnEscapePressed(self)`
- `StaticPopup_EditBoxOnTextChanged(self, userInput)`
- `StaticPopup_OnShow(self)`
- `StaticPopup_OnHide(self)`
- `StaticPopup_OnClick(dialog, index)`
- `StaticPopup_OnKeyDown(self, key)`
- `StaticPopup_Visible(which)`
- `StaticPopup_EscapePressed()`
- `StaticPopup_SetUpPosition(dialog)`
- `StaticPopup_CollapseTable()`
- `StaticPopupSpecial_Show(frame)`
- `StaticPopupSpecial_Hide(frame)`
- `StaticPopup_IsLastDisplayedFrame(frame)`
- `StaticPopup_OnEvent(self)`
- `StaticPopup_HideExclusive()`

## ItemRef.lua

- `SetItemRef(link, text, button, chatFrame)`
- `GetFixedLink(text)`

## GameTooltip.lua

- `GameTooltip_UnitColor(unit)`
- `GameTooltip_SetDefaultAnchor(tooltip, parent)`
- `GameTooltip_OnLoad(self)`
- `GameTooltip_OnTooltipAddMoney(self, cost, maxcost)`
- `SetTooltipMoney(frame, money, type, prefixText, suffixText)`
- `GameTooltip_ClearMoney(self)`
- `GameTooltip_ClearStatusBars(self)`
- `GameTooltip_OnHide(self)`
- `GameTooltip_OnUpdate(self, elapsed)`
- `GameTooltip_AddNewbieTip(frame, normalText, r, g, b, newbieText, noNormalText)`
- `GameTooltip_ShowCompareItem(self, shift)`
- `GameTooltip_ShowStatusBar(self, min, max, value, text)`
- `GameTooltip_Hide()`
- `GameTooltip_HideResetCursor()`

## LootFrame.lua

- `LootFrame_OnLoad(self)`
- `LootFrame_OnEvent(self, event, ...)`
- `LootFrame_UpdateButton(index)`
- `LootFrame_Update()`
- `LootFrame_PageDown()`
- `LootFrame_PageUp()`
- `LootFrame_Show(self)`
- `LootFrame_OnShow(self)`
- `LootFrame_OnHide()`
- `LootButton_OnClick(self, button)`
- `LootItem_OnEnter(self)`
- `GroupLootDropDown_OnLoad(self)`
- `GroupLootDropDown_Initialize()`
- `GroupLootDropDown_GiveLoot(self)`
- `GroupLootFrame_OpenNewFrame(id, rollTime)`
- `GroupLootFrame_EnableLootButton(button)`
- `GroupLootFrame_DisableLootButton(button)`
- `GroupLootFrame_OnShow(self)`
- `GroupLootFrame_OnHide(self)`
- `GroupLootFrame_OnEvent(self, event, ...)`
- `GroupLootFrame_OnUpdate(self, elapsed)`

## RaidFrame.lua

- `RaidFrame_OnLoad(self)`
- `RaidFrame_OnEvent(self, event, ...)`
- `RaidFrame_Update()`
- `RaidOptionsFrame_UpdatePartyFrames()`
- `RaidInfoFrame_Update(scrollToSelected)`
- `RaidInfoScrollFrame_OnLoad(self)`
- `RaidInfoInstance_OnMouseDown(self)`
- `RaidInfoInstance_OnMouseUp(self)`
- `RaidInfoInstance_OnClick(self)`
- `RaidInfoInstance_OnEnter(self)`
- `RaidInfoFrame_UpdateSelectedIndex()`
- `RaidInfoExtendButton_OnClick(self)`

## RaidWarning.lua

- `RaidNotice_FadeInit(slotFrame)`
- `RaidNotice_AddMessage(noticeFrame, textString, colorInfo)`
- `RaidNotice_SetSlot(slotFrame, textString, colorInfo, minHeight)`
- `RaidNotice_OnUpdate(noticeFrame, elapsedTime)`
- `RaidNotice_UpdateSlot(slotFrame, timings, elapsedTime)`
- `RaidWarningFrame_OnLoad(self)`
- `RaidWarningFrame_OnEvent(self, event, message)`
- `RaidBossEmoteFrame_OnLoad(self)`
- `RaidBossEmoteFrame_OnEvent(self, event, ...)`

## Cooldown.lua

- `CooldownFrame_SetTimer(self, start, duration, enable)`

## OptionsPanelTemplates.lua

- `BlizzardOptionsPanel_Slider_Disable(slider)`
- `BlizzardOptionsPanel_Slider_Enable(slider)`
- `BlizzardOptionsPanel_Slider_Refresh(slider)`
- `BlizzardOptionsPanel_Slider_OnValueChanged(self, value)`
- `BlizzardOptionsPanel_CheckButton_Disable(checkBox)`
- `BlizzardOptionsPanel_CheckButton_Enable(checkBox, isWhite)`
- `BlizzardOptionsPanel_CheckButton_OnClick(checkButton)`
- `BlizzardOptionsPanel_CheckButton_SetNewValue(checkButton)`
- `BlizzardOptionsPanel_CheckButton_Refresh(checkButton)`
- `BlizzardOptionsPanel_DropDown_Refresh(dropDown)`
- `BlizzardOptionsPanel_SetCVarSafe(cvar, value, event)`
- `BlizzardOptionsPanel_GetCVarSafe(cvar)`
- `BlizzardOptionsPanel_GetCVarDefaultSafe(cvar)`
- `BlizzardOptionsPanel_GetCVarMinSafe(cvar)`
- `BlizzardOptionsPanel_GetCVarMaxSafe(cvar)`
- `BlizzardOptionsPanel_OkayControl(control)`
- `BlizzardOptionsPanel_CancelControl(control)`
- `BlizzardOptionsPanel_DefaultControl(control)`
- `BlizzardOptionsPanel_RefreshControl(control)`
- `BlizzardOptionsPanel_Okay(self)`
- `BlizzardOptionsPanel_Cancel(self)`
- `BlizzardOptionsPanel_Default(self)`
- `BlizzardOptionsPanel_Refresh(self)`
- `BlizzardOptionsPanel_OnLoad(frame, okay, cancel, default, refresh)`
- `BlizzardOptionsPanel_OnEvent(frame, event, ...)`
- `BlizzardOptionsPanel_RegisterControl(control, parentFrame)`
- `BlizzardOptionsPanel_SetupControl(control)`
- `BlizzardOptionsPanel_SetupDependentControl(dependency, control)`

## HybridScrollFrame.lua

- `HybridScrollFrame_OnLoad(self)`
- `HybridScrollFrame_OnValueChanged(self, value)`
- `HybridScrollFrame_UpdateButtonStates(self, currValue)`
- `HybridScrollFrame_OnMouseWheel(self, delta, stepSize)`
- `HybridScrollFrameScrollButton_OnUpdate(self, elapsed)`
- `HybridScrollFrameScrollButton_OnClick(self, button, down)`
- `HybridScrollFrame_Update(self, totalHeight, displayedHeight)`
- `HybridScrollFrame_GetOffset(self)`
- `HybridScrollFrameScrollChild_OnLoad(self)`
- `HybridScrollFrame_ExpandButton(self, offset, height)`
- `HybridScrollFrame_CollapseButton(self)`
- `HybridScrollFrame_SetOffset(self, offset)`
- `HybridScrollFrame_CreateButtons(self, buttonTemplate, initialOffsetX, initialOffsetY, initialPoint, initialRela…)`

## UIParent.lua

- `UIParent_OnLoad(self)`
- `UIParentLoadAddOn(name)`
- `AuctionFrame_LoadUI()`
- `BattlefieldMinimap_LoadUI()`
- `ClassTrainerFrame_LoadUI()`
- `CombatLog_LoadUI()`
- `GuildBankFrame_LoadUI()`
- `InspectFrame_LoadUI()`
- `KeyBindingFrame_LoadUI()`
- `MacroFrame_LoadUI()`
- `MacroFrame_SaveMacro()`
- `RaidFrame_LoadUI()`
- `TalentFrame_LoadUI()`
- `TradeSkillFrame_LoadUI()`
- `GMSurveyFrame_LoadUI()`
- `ItemSocketingFrame_LoadUI()`
- `BarberShopFrame_LoadUI()`
- `AchievementFrame_LoadUI()`
- `TimeManager_LoadUI()`
- `TokenFrame_LoadUI()`
- `GlyphFrame_LoadUI()`
- `Calendar_LoadUI()`
- `GMChatFrame_LoadUI(...)`
- `Arena_LoadUI()`
- `ShowMacroFrame()`
- `InspectAchievements(unit)`
- `ToggleAchievementFrame(stats)`
- `ToggleTalentFrame()`
- `ToggleGlyphFrame()`
- `OpenGlyphFrame()`
- `ToggleBattlefieldMinimap()`
- `ToggleTimeManager()`
- `ToggleCalendar()`
- `ToggleLFDParentFrame()`
- `ToggleLFRParentFrame()`
- `ToggleHelpFrame()`
- `InspectUnit(unit)`
- `UIParent_OnEvent(self, event, ...)`
- `UpdateMenuBarTop()`
- `UIParent_ManageFramePosition(index, value, yOffsetFrames, xOffsetFrames, hasBottomLeft, hasBottomRight, hasP…)`
- `UIParent_ManageFramePositions()`
- `ToggleFrame(frame)`
- `ShowUIPanel(frame, force)`
- `HideUIPanel(frame, skipSetPoint)`
- `HideParentPanel(self)`
- `GetUIPanel(key)`
- `GetUIPanelWidth(frame)`
- `GetMaxUIPanelsWidth()`
- `CanShowRightUIPanel(frame)`
- `CanShowCenterUIPanel(frame)`
- `CanShowUIPanels(leftFrame, centerFrame, rightFrame)`
- `CanOpenPanels()`
- `CloseChildWindows()`
- `CloseSpecialWindows()`
- `CloseWindows(ignoreCenter, frameToIgnore)`
- `CloseAllWindows_WithExceptions()`
- `CloseAllWindows(ignoreCenter)`
- `CloseMenus()`
- `UpdateUIPanelPositions(currentFrame)`
- `IsOptionFrameOpen()`
- `LowerFrameLevel(frame)`
- `RaiseFrameLevel(frame)`
- `ValidateFramePosition(frame, offscreenPadding, returnOffscreen)`
- `SecondsToTime(seconds, noSeconds, notAbbreviated, maxCount)`
- `SecondsToTimeAbbrev(seconds)`
- `RecentTimeDate(year, month, day, hour)`
- `UIFrameFade(frame, fadeInfo)`
- `UIFrameFadeIn(frame, timeToFade, startAlpha, endAlpha)`
- `UIFrameFadeOut(frame, timeToFade, startAlpha, endAlpha)`
- `UIFrameFadeRemoveFrame(frame)`
- `UIFrameFlashRemoveFrame(frame)`
- `UIFrameFade_OnUpdate(self, elapsed)`
- `UIFrameIsFading(frame)`
- `UIFrameFlash(frame, fadeInTime, fadeOutTime, flashDuration, showWhenDone, flashInHoldTime, f…)`
- `UIFrameFlash_OnUpdate(self, elapsed)`
- `UIFrameIsFlashing(frame)`
- `UIFrameFlashStop(frame)`
- `SetButtonPulse(button, duration, pulseRate)`
- `ButtonPulse_OnUpdate(elapsed)`
- `ButtonPulse_StopPulse(button)`
- `UIDoFramesIntersect(frame1, frame2)`
- `BuildListString(...)`
- `BuildColoredListString(...)`
- `BuildNewLineListString(...)`
- `BuildMultilineTooltip(globalStringName, tooltip, r, g, b)`
- `tDeleteItem(table, item)`
- `tContains(table, item)`
- `CopyTable(settings)`
- `MouseIsOver(region, topOffset, bottomOffset, leftOffset, rightOffset)`
- `SetDesaturation(texture, desaturation)`
- `GetMaterialTextColors(material)`
- `Model_OnLoad(self)`
- `Model_RotateLeft(model, rotationIncrement)`
- `Model_RotateRight(model, rotationIncrement)`
- `Model_OnUpdate(self, elapsedTime, rotationsPerSecond)`
- `ToggleGameMenu()`
- `GetScreenHeightScale()`
- `GetScreenWidthScale()`
- `ShowInspectCursor()`
- `CursorUpdate(self)`
- `CursorOnUpdate(self)`
- `AnimateTexCoords(texture, textureWidth, textureHeight, frameWidth, frameHeight, numFrames, elaps…)`
- `GetBindingText(name, prefix, returnAbbr)`
- `GetBindingFromClick(input)`
- `RealPartyIsFull()`
- `CanGroupInvite()`
- `UnitHasMana(unit)`
- `RaiseFrameLevelByTwo(frame)`
- `ShowResurrectRequest(offerer)`
- `RefreshAuras(frame, unit, numAuras, suffix, checkCVar, showBuffs)`
- `RefreshBuffs(frame, unit, numBuffs, suffix, checkCVar)`
- `RefreshDebuffs(frame, unit, numDebuffs, suffix, checkCVar)`
- `GetQuestDifficultyColor(level)`
- `GetDungeonNameWithDifficulty(name, difficultyName)`
- `AnimatedShine_Start(shine, r, g, b)`
- `AnimatedShine_Stop(shine)`
- `AnimatedShine_OnUpdate(elapsed)`
- `AutoCastShine_OnLoad(self)`
- `AutoCastShine_AutoCastStart(button, r, g, b)`
- `AutoCastShine_AutoCastStop(button)`
- `AutoCastShine_OnUpdate(self, elapsed)`
- `ConsolePrint(...)`
- `GetTexCoordsByGrid(xOffset, yOffset, textureWidth, textureHeight, gridWidth, gridHeight)`
- `LFD_IsEmpowered()`
- `LFR_IsEmpowered()`
- `GetLFGMode()`
- `BetterDate(formatString, timeVal)`

## UnitPopup.lua

- `UnitPopup_ShowMenu(dropdownMenu, which, unit, name, userData)`
- `UnitPopup_HideButtons()`
- `UnitPopup_OnUpdate(elapsed)`
- `UnitPopup_OnClick(self)`

## Blizzard_RaidUI/Blizzard_RaidUI.lua

- `RaidClassButton_OnLoad(self)`
- `RaidClassButton_Update()`
- `RaidClassButton_OnEnter(self)`
- `RaidGroupFrame_OnLoad()`
- `RaidGroupFrame_OnHide()`
- `RaidGroupFrame_OnEvent(self, event, ...)`
- `RaidGroup_ResetSlotButtons()`
- `RaidGroupFrame_Update()`
- `RaidGroupFrame_UpdateLevel(id)`
- `RaidGroupFrame_UpdateHealth(id)`
- `RaidGroupFrame_OnUpdate(elapsed)`
- `RaidGroupFrame_ReadyCheckFinished()`
- `RaidGroupButton_ShowMenu(self)`
- `RaidGroupButton_OnLoad(self)`
- `RaidGroupButton_OnDragStart(raidButton)`
- `RaidGroupButton_OnDragStop(raidButton)`
- `RaidGroupButton_OnEnter(raidbutton)`
- `RaidFrameDropDown_Initialize(self)`
- `RaidButton_OnClick(self, button)`
- `RaidPullout_OnEvent(self, event, ...)`
- `RaidPullout_ReadyCheckFinished(pulloutFrame)`
- `RaidPullout_ReadyCheckFinishFunc(pulloutButton)`
- `RaidPullout_GeneratePulloutFrame(fileName, class)`
- `RaidPullout_UpdateTarget(pullOutFrame, pullOutButton, unit, which)`
- `RaidPullout_OnUpdate(self, elapsed)`
- `RaidPullout_Update(pullOutFrame)`
- `RaidPulloutButton_OnEvent(self, event, ...)`
- `RaidPulloutButton_UpdateSwapFrames(self, unit)`
- `RaidPulloutButton_UpdateDead(button, isDead, class)`
- `RaidPulloutButton_UpdateVoice(pullOutButton)`
- `RaidPulloutButton_ShowMenu(self)`
- `RaidPulloutButton_OnLoad(self)`
- `RaidPulloutButton_OnDragStart(frame)`
- `RaidPulloutStopMoving(frame)`
- `RaidPullout_SaveFrames(pullOutFrame)`
- `RaidPullout_RenewFrames()`
- `RaidPullout_MatchName(name)`
- `RaidPullout_GetFrame(filterID)`
- `RaidPulloutDropDown_OnLoad(self)`
- `RaidPulloutDropDown_Initialize()`
- `RaidFrameReadyCheckButton_Update()`
- `RaidFrameRaidBrowserButton_Update()`

