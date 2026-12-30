--[[
Copyright (c) 2009, Hendrik "Nevcairiel" Leppkes < h.leppkes@gmail.com >
All rights reserved.
]]

local Mapster = LibStub("AceAddon-3.0"):GetAddon("Mapster")
local L = LibStub("AceLocale-3.0"):GetLocale("Mapster")

local MODNAME = "BattleMap"
local BattleMap = Mapster:NewModule(MODNAME, "AceEvent-3.0")
local FogClear

local db
local defaults = { 
	profile = {
		hideTextures = false,
	}
}

local optGetter, optSetter
do
	local mod = BattleMap
	function optGetter(info)
		local key = info[#info]
		return db[key]
	end

	function optSetter(info, value)
		local key = info[#info]
		db[key] = value
		mod:Refresh()
	end
end

local options
local function getOptions()
	if not options then
		options = {
			type = "group",
			name = L["BattleMap"],
			arg = MODNAME,
			get = optGetter,
			set = optSetter,
			args = {
				intro = {
					order = 1,
					type = "description",
					name = L["The BattleMap module allows you to change the style of the BattlefieldMinimap, removing unnecessary textures or PvP Objectives."],
				},
				enabled = {
					order = 2,
					type = "toggle",
					name = L["Enable BattleMap"],
					get = function() return Mapster:GetModuleEnabled(MODNAME) end,
					set = function(info, value) Mapster:SetModuleEnabled(MODNAME, value) end,
				},
				texturesdesc = {
					order = 3,
					type = "description",
					name = "\n" .. L["Hide the surrounding textures around the BattleMap, only leaving you with the pure map overlays."],
				},
				hideTextures = {
					order = 4,
					type = "toggle",
					name = L["Hide Textures"],
				},
			},
		}
	end

	return options
end

function BattleMap:OnInitialize()
	self.db = Mapster.db:RegisterNamespace(MODNAME, defaults)
	db = self.db.profile

	self:SetEnabledState(Mapster:GetModuleEnabled(MODNAME))
	Mapster:RegisterModuleOptions(MODNAME, getOptions, L["BattleMap"])

	FogClear = Mapster:GetModule("FogClear", true)
end

local hidden = {}

local function hideRegion(region, hide)
	if not region then return end
	if hide then
		if region:IsShown() then
			hidden[region] = true
			region:Hide()
		end
	elseif hidden[region] then
		hidden[region] = nil
		region:Show()
	end
end

function BattleMap:UpdateMap(map)
	if map == BattlefieldMapFrame then
		if map.BorderFrame.CloseButton then
			for _, edge in ipairs({"TopLeft", "TopRight", "BottomLeft", "BottomRight", "Top", "Bottom", "Left", "Right"}) do
				hideRegion(map.BorderFrame[edge], true)
			end
		else
			hideRegion(map.BorderFrame, true)
		end
		local hide = db.hideTextures and FogClear:RealHasOverlays(map)
		for layer in map.detailLayerPool:EnumerateActive() do
			hideRegion(layer, hide)
		end
	elseif map == BattlefieldMinimap then
		hideRegion(BattlefieldMinimapCorner, true)
		hideRegion(BattlefieldMinimapBackground, true)
		hideRegion(BattlefieldMinimapCloseButton, true)
		hideRegion(BattlefieldMinimapTab, true)
		local hide = db.hideTextures and FogClear:RealHasOverlays(map)
		for i = 1, 12 do hideRegion(_G["BattlefieldMinimap"..i], hide) end
	end
end

function BattleMap:MapAvailable(map)
	if map == BattlefieldMinimap then
		if BattlefieldMinimap_Update and not self.hooked then
			self.hooked = true
			hooksecurefunc("BattlefieldMinimap_Update", function()
				if self:IsEnabled() then self:UpdateMap(map) end
			end)
		end
		self:UpdateMap(map)
	end
end

function BattleMap:OnEnable()
	if BattlefieldMinimap then self:MapAvailable(BattlefieldMinimap) end
	self:Refresh()
end

function BattleMap:OnDisable()
	for region in pairs(hidden) do
		if region ~= BattlefieldMinimapTab or BattlefieldMinimap:IsShown() then region:Show() end
	end
	wipe(hidden)
end

function BattleMap:Refresh()
	db = self.db.profile
	if not self:IsEnabled() then return end
	Mapster:QueueMaps()
end
