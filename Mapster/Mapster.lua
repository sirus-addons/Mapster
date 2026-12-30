--[[
Copyright (c) 2009, Hendrik "Nevcairiel" Leppkes < h.leppkes@gmail.com >
All rights reserved.
]]

local Mapster = LibStub("AceAddon-3.0"):NewAddon("Mapster", "AceEvent-3.0", "AceHook-3.0")

local LibWindow = LibStub("LibWindow-1.1")
local L = LibStub("AceLocale-3.0"):GetLocale("Mapster")

local defaults = {
	profile = {
		strata = "HIGH",
		hideMapButton = false,
		arrowScale = 0.88,
		questObjectives = 2,
		modules = {
			['*'] = true,
		},
		x = 0,
		y = 0,
		point = "CENTER",
		scale = 0.75,
		poiScale = 0.8,
		ejScale = 0.8,
		alpha = 1,
		hideBorder = false,
		disableMouse = false,
		miniMap = false,
		mini = {
			x = 0,
			y = 0,
			point = "CENTER",
			scale = 1,
			alpha = 0.9,
			hideBorder = true,
			disableMouse = true,
		}
	}
}

-- Variables that are changed on "mini" mode
local miniList = { x = true, y = true, point = true, scale = true, alpha = true, hideBorder = true, disableMouse = true }

local db_
local db = setmetatable({}, {
	__index = function(t, k)
		if Mapster.miniMap and miniList[k] then
			return db_.mini[k]
		else
			return db_[k]
		end
	end,
	__newindex = function(t, k, v)
		if Mapster.miniMap and miniList[k] then
			db_.mini[k] = v
		else
			db_[k] = v
		end
	end
})

function Mapster:OnInitialize()
	self.db = LibStub("AceDB-3.0"):New("MapsterDB", defaults, true)
	db_ = self.db.profile

	self.db.RegisterCallback(self, "OnProfileChanged", "Refresh")
	self.db.RegisterCallback(self, "OnProfileCopied", "Refresh")
	self.db.RegisterCallback(self, "OnProfileReset", "Refresh")

	self.miniMap = db_.miniMap

	self:SetupOptions()
end

local mapFrames = {}
local questModes = {
	[0] = L["Hide Completely"],
	[1] = L["Only WorldMap Blobs"],
	[2] = L["Blobs & Panels"],
}

function Mapster:GetModuleEnabled(module)
	return db.modules[module]
end

function Mapster:SetModuleEnabled(module, value)
	if db.modules[module] == value then return end
	db.modules[module] = value
	if value then self:EnableModule(module) else self:DisableModule(module) end
	self:QueueMaps()
end

function Mapster:NotifyModules(method, ...)
	for _, module in self:IterateModules() do
		if module:IsEnabled() and module[method] then module[method](module, ...) end
	end
end

function Mapster:QueueMaps()
	for map in pairs(mapFrames) do
		if map:IsShown() then self:QueueMap(map) end
	end
	if BattlefieldMinimap and BattlefieldMinimap:IsShown() then
		self:NotifyModules("UpdateMap", BattlefieldMinimap)
	end
end

local function updateMap(frame)
	frame:SetScript("OnUpdate", nil)
	local map = frame:GetParent()
	if not map:IsVisible() or not Mapster:IsEnabled() then return end
	if InCombatLockdown() and map:IsProtected() then return end
	if map == WorldMapFrame then
		if Mapster.layoutPending then Mapster:ApplyLayout() end
		if not InCombatLockdown() then Mapster:UpdatePins() end
	end
	Mapster:NotifyModules("UpdateMap", map)
end

function Mapster:QueueMap(map)
	local frame = mapFrames[map]
	if frame then frame:SetScript("OnUpdate", updateMap) end
end

function Mapster:ScheduleLayout()
	self.layoutPending = true
	self:QueueMap(WorldMapFrame)
end

local function setPinScale(pin, scale)
	if not pin.SetScalingLimits or not pin.ApplyCurrentScale then return end
	local original = Mapster.pinSizes[pin]
	if not original or pin.startScale ~= original.appliedStart or pin.endScale ~= original.appliedEnd then
		original = { factor = pin.scaleFactor, start = pin.startScale, finish = pin.endScale }
		Mapster.pinSizes[pin] = original
	end
	if scale == 1 then
		pin:SetScalingLimits(original.factor, original.start, original.finish)
		Mapster.pinSizes[pin] = nil
	else
		pin:SetScalingLimits(original.factor or 1, (original.start or 1) * scale, (original.finish or 1) * scale)
		original.appliedStart, original.appliedEnd = pin.startScale, pin.endScale
	end
	pin:ApplyCurrentScale()
end

function Mapster:UpdatePins()
	local map = WorldMapFrame
	for pin in map:EnumeratePinsByTemplate("GroupMembersPinTemplate") do
		local provider = pin.dataProvider
		if provider and provider.SetUnitPinSize then
			local sizes = provider:GetUnitPinSizesTable()
			if not self.playerSizes[provider] then self.playerSizes[provider] = sizes.player end
			local size = self.playerSizes[provider] * db.arrowScale
			if sizes.player ~= size then provider:SetUnitPinSize("player", size) end
		end
	end
	for pin in map:EnumeratePinsByTemplate("EncounterJournalPinTemplate") do
		setPinScale(pin, db.ejScale)
	end
	for _, template in ipairs({"QuestPinTemplate", "QuestBlobPinTemplate"}) do
		for pin in map:EnumeratePinsByTemplate(template) do
			if template == "QuestPinTemplate" then setPinScale(pin, db.poiScale) end
			if db.questObjectives == 0 then
				if pin:IsShown() then
					self.hiddenPins[pin] = true
					pin:Hide()
				end
			elseif self.hiddenPins[pin] then
				self.hiddenPins[pin] = nil
				pin:Show()
			end
		end
	end
end

function Mapster:SetQuestMode(mode)
	db.questObjectives = mode
	self.adjustPanel = true
	self:ScheduleLayout()
end

local function selectMode(button)
	Mapster:SetQuestMode(button.value)
end

local function initializeModes()
	for i = 0, 2 do
		local info = UIDropDownMenu_CreateInfo()
		info.value, info.text, info.func = i, questModes[i], selectMode
		info.checked = i == db.questObjectives
		UIDropDownMenu_AddButton(info)
	end
end

local function liftControl(control, strata, level)
	if control and control:GetFrameStrata() == strata and control:GetFrameLevel() < level
		and not (InCombatLockdown() and control:IsProtected()) then
		control:SetFrameLevel(level)
	end
end

local mapControls = {}

function Mapster:RegisterMapControl(control)
	mapControls[control] = true
	self.controlsChanged = true
end

local function updateControlLevels(map)
	local border = map.BorderFrame
	local level = math.max(map:GetFrameLevel(), map.ScrollContainer:GetFrameLevel()) + 2
	local strata = map:GetFrameStrata()
	liftControl(border.CloseButton, strata, level)
	liftControl(border.MaximizeMinimizeFrame, strata, level)
	liftControl(border.Tutorial, strata, level)
	for control in pairs(mapControls) do liftControl(control, strata, level) end
	Mapster.controlsChanged = nil
	if map.overlayFrames then
		for _, overlay in ipairs(map.overlayFrames) do
			if overlay:IsMouseEnabled() then liftControl(overlay, strata, level) end
		end
	end
end

function Mapster:UpdateControls()
	local map = WorldMapFrame
	local hidden = db.hideBorder and not map:IsMouseOver()
	if hidden == self.elementsHidden then return end
	self.elementsHidden = hidden
	local alpha = hidden and 0 or 1
	map.BorderFrame:SetAlpha(alpha)
	if map.BorderFrame.Bg then map.BorderFrame.Bg:SetAlpha(alpha) end
	if map.NavBar then map.NavBar:SetAlpha(alpha) end
	self.optionsButton:SetShown(not hidden and not db.hideMapButton)
	self.selector:SetShown(not hidden)
	self.drag:SetShown(not hidden)
	self:NotifyModules("BorderVisibilityChanged", not hidden)
end

function Mapster:ApplyLayout()
	local map = WorldMapFrame
	if InCombatLockdown() or self.moving or self.scaling then return end
	self.layoutPending = nil
	local mini = map:IsMinimized()
	if self.lastMode ~= nil and self.lastMode ~= mini then db_.miniMap = mini end
	self.lastMode, self.miniMap = mini, mini
	self.bordersVisible = not db.hideBorder
	map:SetFrameStrata(db.strata)
	updateControlLevels(map)
	map:SetMovable(true)
	map:SetClampedToScreen(true)
	if map.BlackoutFrame then map.BlackoutFrame:Hide() end
	if PlayerMovementFrameFader then
		PlayerMovementFrameFader.RemoveFrame(map)
		PlayerMovementFrameFader.AddDeferredFrame(map, db.alpha * .5, db.alpha, .5, function()
			return GetCVarBool("mapFade") and not map:IsMouseOver()
		end)
	end
	map:SetAlpha(db.alpha)
	map:EnableMouse(not db.disableMouse)
	map.ScrollContainer:EnableMouse(not db.disableMouse)
	map.ScrollContainer:EnableMouseWheel(not db.disableMouse)
	if self.adjustPanel and map:IsMinimized() and map.SetQuestLogPanelShown then
		self.adjustPanel = nil
		map:SetQuestLogPanelShown(db.questObjectives == 2)
		map:UpdateSpacerFrameAnchoring()
		map.SidePanelToggle:Refresh()
	end
	LibWindow.RestorePosition(map)
	UIDropDownMenu_SetSelectedValue(self.selector, db.questObjectives)
	UIDropDownMenu_SetText(self.selector, questModes[db.questObjectives])
	self.elementsHidden = nil
	self:UpdateControls()
	self:NotifyModules("UpdateMapsize", self.miniMap)
end

local function startMoving()
	if InCombatLockdown() or Mapster.scaling then return end
	Mapster.moving = true
	WorldMapFrame:StartMoving()
end

local function stopMoving()
	if not Mapster.moving then return end
	Mapster.moving = nil
	WorldMapFrame:StopMovingOrSizing()
	LibWindow.SavePosition(WorldMapFrame)
	Mapster:ScheduleLayout()
end

function Mapster:SetupWorldMap(map)
	LibWindow.RegisterConfig(map, db)
	self:SetupMapButton()
	local drag = CreateFrame("Frame", nil, map)
	self.drag = drag
	drag:SetPoint("TOPLEFT", map, "TOPLEFT", 90, 0)
	drag:SetPoint("TOPRIGHT", map, "TOPRIGHT", -170, 0)
	drag:SetHeight(22)
	drag:SetFrameLevel(map.BorderFrame:GetFrameLevel() + 5)
	drag:EnableMouse(true)
	drag:RegisterForDrag("LeftButton")
	drag:SetScript("OnDragStart", startMoving)
	drag:SetScript("OnDragStop", stopMoving)
	drag:SetScript("OnHide", stopMoving)
	local selector = CreateFrame("Frame", "MapsterQuestObjectivesDropDown", map, "UIDropDownMenuTemplate")
	self.selector = selector
	selector:SetPoint("BOTTOMRIGHT", map.ScrollContainer, "BOTTOMRIGHT", -20, 0)
	selector:SetFrameLevel(map.ScrollContainer:GetFrameLevel() + 20)
	UIDropDownMenu_Initialize(selector, initializeModes)
	UIDropDownMenu_SetWidth(selector, 150)
	for _, method in ipairs({"SynchronizeDisplayState", "SetDisplayState", "UpdateMaximizedSize"}) do
		hooksecurefunc(map, method, function() self:ScheduleLayout() end)
	end
	for _, method in ipairs({"HandleUserActionToggleQuestLog", "HandleUserActionOpenQuestLog", "HandleUserActionToggleSidePanel"}) do
		if map[method] then
			hooksecurefunc(map, method, function() self.adjustPanel = nil end)
		end
	end
	self:RegisterMapControl(drag)
	self:RegisterMapControl(self.optionsButton)
	self:RegisterMapControl(selector)
	local lastLevel, lastScrollLevel
	map:HookScript("OnShow", function() lastLevel = nil end)
	map:HookScript("OnUpdate", function()
		if not self:IsEnabled() then return end
		local level, scrollLevel = map:GetFrameLevel(), map.ScrollContainer:GetFrameLevel()
		if level ~= lastLevel or scrollLevel ~= lastScrollLevel or self.controlsChanged then
			lastLevel, lastScrollLevel = level, scrollLevel
			updateControlLevels(map)
		end
		if not self.layoutPending and not InCombatLockdown() then
			self:UpdateControls()
		end
	end)
	self:ScheduleLayout()
end

function Mapster:AttachMap(map)
	if not map or mapFrames[map] or not map.EnumeratePinsByTemplate then return end
	mapFrames[map] = CreateFrame("Frame", nil, map)
	if map == WorldMapFrame then self:SetupWorldMap(map) end
	local function queue() self:QueueMap(map) end
	for _, method in ipairs({"AcquirePin", "OnMapChanged", "OnCanvasScaleChanged", "OnFrameSizeChanged", "RefreshAllDataProviders"}) do
		hooksecurefunc(map, method, queue)
	end
	map:HookScript("OnShow", function()
		if map == WorldMapFrame then
			self.pendingZone = nil
			self.playerMap = C_Map.GetBestMapForUnit("player")
			if db.questObjectives ~= 2 then self.adjustPanel = true end
			self:ScheduleLayout()
		end
		queue()
	end)
	self:NotifyModules("MapAvailable", map)
	queue()
end

function Mapster:ADDON_LOADED(event, name)
	if name == "Blizzard_WorldMap" then
		self:AttachMap(WorldMapFrame)
	elseif name == "Blizzard_BattlefieldMap" then
		self:AttachMap(BattlefieldMapFrame)
	elseif name == "Blizzard_BattlefieldMinimap" and BattlefieldMinimap then
		self:NotifyModules("MapAvailable", BattlefieldMinimap)
		self:QueueMaps()
	end
end

function Mapster:ZONE_CHANGED_NEW_AREA()
	local target = C_Map.GetBestMapForUnit("player")
	if not target then return end
	local map = WorldMapFrame
	local previous = self.pendingZone or self.playerMap
	self.pendingZone = nil
	if map and map:IsVisible() and previous and map:GetMapID() == previous then
		if InCombatLockdown() then
			self.pendingZone = previous
		elseif previous ~= target then
			map:SetMapID(target)
		end
	end
	self.playerMap = target
end

function Mapster:PLAYER_REGEN_ENABLED()
	if self.pendingZone then self:ZONE_CHANGED_NEW_AREA() end
	self:ScheduleLayout()
	self:QueueMaps()
end

function Mapster:OnEnable()
	self:RegisterEvent("ADDON_LOADED")
	self:RegisterEvent("ZONE_CHANGED_NEW_AREA")
	self:RegisterEvent("PLAYER_REGEN_ENABLED")
	self:RegisterEvent("DISPLAY_SIZE_CHANGED", "ScheduleLayout")
	self:RegisterEvent("UI_SCALE_CHANGED", "ScheduleLayout")
	self.pinSizes, self.playerSizes, self.hiddenPins = {}, {}, {}
	self:AttachMap(WorldMapFrame)
	self:AttachMap(BattlefieldMapFrame)
	self:ScheduleLayout()
end

function Mapster:Refresh(event)
	db_ = self.db.profile
	if event then self.adjustPanel = true end
	for name, module in self:IterateModules() do
		if self:GetModuleEnabled(name) and not module:IsEnabled() then
			self:EnableModule(name)
		elseif not self:GetModuleEnabled(name) and module:IsEnabled() then
			self:DisableModule(name)
		end
		if module.Refresh then module:Refresh() end
	end
	self:ScheduleLayout()
	self:QueueMaps()
end
