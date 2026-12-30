--[[
Copyright (c) 2009, Hendrik "Nevcairiel" Leppkes < h.leppkes@gmail.com >
All rights reserved.
]]

local Mapster = LibStub("AceAddon-3.0"):GetAddon("Mapster")
local L = LibStub("AceLocale-3.0"):GetLocale("Mapster")

local MODNAME = "GroupIcons"
local GroupIcons = Mapster:NewModule(MODNAME, "AceEvent-3.0", "AceHook-3.0")

local UnitClass = UnitClass
local GetRaidRosterInfo = GetRaidRosterInfo
local UnitAffectingCombat = UnitAffectingCombat
local UnitIsDeadOrGhost = UnitIsDeadOrGhost

--Artwork taken from Cartographer
local path = "Interface\\AddOns\\Mapster\\Artwork\\"


local options
local function getOptions()
	if not options then
		options = {
			order = 20,
			type = "group",
			name = L["Group Icons"],
			arg = MODNAME,
			args = {
				intro = {
					order = 1,
					type = "description",
					name = L["The Group Icons module converts the player icons on the World Map and the Zone/Battlefield map to more meaningful icons, showing their class and (in raids) their sub-group."],
				},
				enabled = {
					order = 2,
					type = "toggle",
					name = L["Enable Group Icons"],
					get = function() return Mapster:GetModuleEnabled(MODNAME) end,
					set = function(info, value) Mapster:SetModuleEnabled(MODNAME, value) end,
				},
			}
		}
	end

	return options
end

function GroupIcons:OnInitialize()
	self:SetEnabledState(Mapster:GetModuleEnabled(MODNAME))
	Mapster:RegisterModuleOptions(MODNAME, getOptions, L["Group Icons"])
end

local trackers = {}
local originals = {}

local function isInactive(unit)
	if GetIsPVPInactive then return GetIsPVPInactive(unit, GetTime()) end
	return PlayerIsPVPInactive and PlayerIsPVPInactive(unit)
end

local function updateIcon(tex, unit, raid)
	local _, class = UnitClass(unit)
	local color = (CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS)[class]
	local subgroup = raid and select(3, GetRaidRosterInfo(tonumber(unit:sub(5))))
	tex:SetTexture(path .. (subgroup and "Group"..subgroup or "Normal"))
	if GetTime() % 1 < 0.5 then
		if UnitAffectingCombat(unit) then
			tex:SetVertexColor(0.8, 0, 0)
			return
		elseif UnitIsDeadOrGhost(unit) then
			tex:SetVertexColor(0.2, 0.2, 0.2)
			return
		elseif isInactive(unit) then
			tex:SetVertexColor(0.5, 0.2, 0.8)
			return
		end
	end
	if color then
		tex:SetVertexColor(color.r, color.g, color.b)
	else
		tex:SetVertexColor(0.8, 0.8, 0.8)
	end
end

local function updateIcons(frame, elapsed)
	frame.elapsed = frame.elapsed + elapsed
	if frame.elapsed < 0.1 then return end
	frame.elapsed = 0
	local raid = IsInRaid()
	local count = raid and GetNumGroupMembers() or GetNumSubgroupMembers()
	local prefix = raid and "raid" or "party"
	local map = frame.map
	local mapID = map.GetMapID and map:GetMapID()
	local shown = 0
	if mapID then
		local pin = frame:GetParent()
		local sizes = pin.dataProvider:GetUnitPinSizesTable()
		local scale = map:GetCanvasScale()
		local size = sizes[prefix] or 0
		if size > 0 and scale > 0 then
			for i = 1, count do
				local unit = prefix..i
				local position = UnitExists(unit) and not UnitIsUnit(unit, "player") and C_Map.GetPlayerMapPosition(mapID, unit)
				if position then
					local x, y = position:GetXY()
					if x and y and x > 0 and y > 0 and x <= 1 and y <= 1 then
						shown = shown + 1
						local tex = frame.icons[shown] or frame:CreateTexture(nil, "OVERLAY")
						frame.icons[shown] = tex
						tex:ClearAllPoints()
						tex:SetPoint("CENTER", frame, "TOPLEFT", frame:GetWidth() * x, -frame:GetHeight() * y)
						tex:SetSize(size * 1.25 / scale, size * 1.25 / scale)
						updateIcon(tex, unit, raid)
						tex:Show()
					end
				end
			end
		end
	elseif map == BattlefieldMinimap then
		for i = 1, count do
			local button = _G[(raid and "BattlefieldMinimapRaid" or "BattlefieldMinimapParty")..i]
			local tex = button and button.icon
			if tex and button:IsShown() then
				if not originals[tex] then originals[tex] = {tex:GetTexture(), tex:GetVertexColor()} end
				updateIcon(tex, prefix..i, raid)
			end
		end
	end
	for i = shown + 1, #frame.icons do frame.icons[i]:Hide() end
end

function GroupIcons:UpdateMap(map)
	local parent
	if map.EnumeratePinsByTemplate then
		for pin in map:EnumeratePinsByTemplate("GroupMembersPinTemplate") do
			if pin.dataProvider then parent = pin break end
		end
	elseif map == BattlefieldMinimap then
		parent = map
	end
	if not parent then return end
	local tracker = trackers[map]
	if not tracker then
		tracker = CreateFrame("Frame", nil, parent)
		tracker.map, tracker.icons = map, {}
		tracker:SetAllPoints(parent)
		tracker:SetScript("OnUpdate", updateIcons)
		trackers[map] = tracker
	elseif tracker:GetParent() ~= parent then
		tracker:SetParent(parent)
		tracker:ClearAllPoints()
		tracker:SetAllPoints(parent)
	end
	tracker.elapsed = 1
	tracker:Show()
end

function GroupIcons:MapAvailable(map)
	if map == BattlefieldMinimap then self:UpdateMap(map) end
end

function GroupIcons:OnEnable()
	if BattlefieldMinimap then self:UpdateMap(BattlefieldMinimap) end
	Mapster:QueueMaps()
end

function GroupIcons:OnDisable()
	for _, tracker in pairs(trackers) do tracker:Hide() end
	for tex, state in pairs(originals) do
		tex:SetTexture(state[1])
		tex:SetVertexColor(state[2], state[3], state[4])
	end
	wipe(originals)
end
