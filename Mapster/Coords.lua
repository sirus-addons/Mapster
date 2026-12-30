--[[
Copyright (c) 2009, Hendrik "Nevcairiel" Leppkes < h.leppkes@gmail.com >
All rights reserved.
]]

local Mapster = LibStub("AceAddon-3.0"):GetAddon("Mapster")
local L = LibStub("AceLocale-3.0"):GetLocale("Mapster")

local MODNAME = "Coords"
local Coords = Mapster:NewModule(MODNAME)

local nativeCoords, originalAlpha
local display, cursortext, playertext
local texttemplate, text = "%%s: %%.%df, %%.%df"

local MouseXY, OnUpdate

local db
local defaults = { 
	profile = {
		accuracy = 1,
	}
}

local optGetter, optSetter
do
	local mod = Coords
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
			name = L["Coordinates"],
			arg = MODNAME,
			get = optGetter,
			set = optSetter,
			args = {
				intro = {
					order = 1,
					type = "description",
					name = L["The Coordinates module adds a display of your current location, and the coordinates of your mouse cursor to the World Map frame."],
				},
				enabled = {
					order = 2,
					type = "toggle",
					name = L["Enable Coordinates"],
					get = function() return Mapster:GetModuleEnabled(MODNAME) end,
					set = function(info, value) Mapster:SetModuleEnabled(MODNAME, value) end,
				},
				accuracydesc = {
					order = 3,
					type = "description",
					name = "\n" .. L["You can control the accuracy of the coordinates, e.g. if you need very exact coordinates you can set this to 2."],
				},
				accuracy = {
					order = 4,
					type = "range",
					name = L["Accuracy"],
					min = 0, max = 2, step = 1,
				},
			},
		}
	end

	return options
end

function Coords:OnInitialize()
	self.db = Mapster.db:RegisterNamespace(MODNAME, defaults)
	db = self.db.profile

	self:SetEnabledState(Mapster:GetModuleEnabled(MODNAME))
	Mapster:RegisterModuleOptions(MODNAME, getOptions, L["Coordinates"])
end

function Coords:OnEnable()
	self:MapAvailable(WorldMapFrame)
end

function Coords:MapAvailable(map)
	if not map or map ~= WorldMapFrame then return end
	if not display then
		display = CreateFrame("Frame", "Mapster_CoordsFrame", WorldMapFrame)
		display:SetSize(430, 20)
		display:SetPoint("BOTTOM", map.ScrollContainer, "BOTTOM", 0, 34)
		display:SetFrameLevel(map.ScrollContainer:GetFrameLevel() + 21)
		Mapster:RegisterMapControl(display)
		cursortext = display:CreateFontString(nil, "ARTWORK", "GameFontNormal")
		playertext = display:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	end
	for _, overlay in ipairs(map.overlayFrames or {}) do
		if overlay.PlayerCoords and overlay.CursorCoords then
			if not nativeCoords then nativeCoords, originalAlpha = overlay, overlay:GetAlpha() end
			overlay:SetAlpha(0)
			break
		end
	end
	cursortext:SetPoint("LEFT", display, "CENTER", 8, 0)
	playertext:SetPoint("RIGHT", display, "CENTER", -8, 0)
	display:SetScript("OnUpdate", OnUpdate)
	display:SetShown(not Mapster.elementsHidden)

	self:Refresh()
end

function Coords:OnDisable()
	if display then
		display:SetScript("OnUpdate", nil)
		display:Hide()
	end
	if nativeCoords then
		nativeCoords:SetAlpha(originalAlpha)
		nativeCoords = nil
	end
end

function Coords:Refresh()
	db = self.db.profile
	if not self:IsEnabled() then return end

	local acc = math.max(0, math.min(2, math.floor(tonumber(db.accuracy) or 1)))
	text = texttemplate:format(acc, acc)
end

function Coords:BorderVisibilityChanged(visible)
	if not display then return end
	if visible then
		display:Show()
	else
		display:Hide()
	end
end

function MouseXY()
	local scroll = WorldMapFrame.ScrollContainer
	if not scroll:IsMouseOver() then return end
	local cx, cy = scroll:GetNormalizedCursorPosition()
	if not cx or not cy then return end
	if cx < 0 or cx > 1 or cy < 0 or cy > 1 then
		return
	end

	return cx, cy
end

local cursor, player = L["Cursor"], L["Player"]
function OnUpdate(frame, elapsed)
	frame.elapsed = (frame.elapsed or 0) + elapsed
	if frame.elapsed < 0.05 then return end
	frame.elapsed = 0
	local mapID = WorldMapFrame:GetMapID()
	local cx, cy = MouseXY()
	local position = mapID and C_Map.GetPlayerMapPosition(mapID, "player")
	local px, py
	if position then px, py = position:GetXY() end

	if cx then
		cursortext:SetFormattedText(text, cursor, 100 * cx, 100 * cy)
	else
		cursortext:SetText("")
	end

	if not px or not py or (px == 0 and py == 0) or px < 0 or py < 0 or px > 1 or py > 1 then
		playertext:SetText("")
	else
		playertext:SetFormattedText(text, player, 100 * px, 100 * py)
	end
end
