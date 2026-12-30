--[[
Copyright (c) 2009, Hendrik "Nevcairiel" Leppkes < h.leppkes@gmail.com >
All rights reserved.
]]

local Mapster = LibStub("AceAddon-3.0"):GetAddon("Mapster")
local L = LibStub("AceLocale-3.0"):GetLocale("Mapster")

local MODNAME = "InstanceMaps"
local Maps = Mapster:NewModule(MODNAME, "AceHook-3.0")

local AceGUI = LibStub("AceGUI-3.0")
local data = {
	["instances|classic"] = {680, 687, 749, 871, 873, 874, 875, 876, 879, 880, 882, 884, 886, 887, 888, 889, 890, 891, 892, 938, 939, 940},
	["instances|bc"] = {722, 833, 834, 835, 836, 837, 838, 839, 840, 841, 842, 843, 844, 845, 848, 849},
	["instances|wrath"] = {520, 521, 522, 523, 524, 525, 526, 528, 530, 533, 534, 536, 542, 601, 602, 603},
	["raids|classic"] = {877, 881, 885, 893, 964},
	["raids|bc"] = {846, 847, 861, 862, 863, 864, 865, 866, 867},
	["raids|wrath"] = {527, 529, 531, 532, 535, 543, 604, 609, 718},
	["bgs|all"] = {401, 443, 461, 482, 512, 540, 860, 915, 916, 932, 957},
	["instances|sirus"] = {917, 924, 931, 954, 990},
}

local options
local function getOptions()
	if not options then
		options = {
			type = "group",
			name = L["Instance Maps"],
			arg = MODNAME,
			args = {
				intro = {
					order = 1,
					type = "description",
					name = L["The Instance Maps module allows you to view the Instance and Battleground Maps provided by the game without being in the instance yourself."],
				},
				enabled = {
					order = 2,
					type = "toggle",
					name = L["Enable Instance Maps"],
					get = function() return Mapster:GetModuleEnabled(MODNAME) end,
					set = function(info, value) Mapster:SetModuleEnabled(MODNAME, value) end,
				},
			},
		}
	end

	return options
end

local categories = {
	{"instances|classic", L["Classic Instances"]},
	{"raids|classic", L["Classic Raids"]},
	{"instances|bc", L["Burning Crusade Instances"]},
	{"raids|bc", L["Burning Crusade Raids"]},
	{"instances|wrath", L["Wrath Instances"]},
	{"raids|wrath", L["Wrath Raids"]},
	{"instances|sirus", L["Instance Maps"].." (Sirus)"},
	{"bgs|all", L["Battlegrounds"]},
}

function Maps:OnInitialize()
	self:SetEnabledState(Mapster:GetModuleEnabled(MODNAME))
	Mapster:RegisterModuleOptions(MODNAME, getOptions, L["Instance Maps"])
end

local function sortNames(entries)
	local order = {}
	for id in pairs(entries) do order[#order+1] = id end
	table.sort(order, function(a, b) return entries[a] < entries[b] end)
	return order
end

function Maps:BuildLists()
	local groups, zones, parents = {}, {}, {}
	local areas, continents = {}, { [13] = true, [14] = true, [466] = true, [485] = true }
	for _, id in ipairs(GetAreaMaps()) do
		local info = C_Map.GetMapInfo(id)
		if info and info.mapType == 2 then
			continents[id] = true
		elseif info and info.mapType == 3 then
			areas[id] = info
		end
	end
	for id in pairs(continents) do
		local info = C_Map.GetMapInfo(id)
		if info and info.mapType == 2 and info.name and info.name ~= "" then
			groups[id], zones[id] = info.name, {}
			for _, zone in ipairs(C_Map.GetMapChildrenInfo(id, 3, true) or {}) do
				if zone.mapID and zone.mapType == 3 and zone.name and zone.name ~= "" then
					zones[id][zone.mapID], parents[zone.mapID] = zone.name, id
				end
			end
		end
	end
	for id, area in pairs(areas) do
		local parent = area.parentMapID
		if not parents[id] and zones[parent] and area.name and area.name ~= "" then
			zones[parent][id], parents[id] = area.name, parent
		end
	end
	for _, list in pairs(zones) do
		local names = {}
		for id, name in pairs(list) do
			if names[name] then
				local other = names[name]
				list[other] = name.." ("..other..")"
				list[id] = name.." ("..id..")"
			else
				names[name] = id
			end
		end
	end
	local order = sortNames(groups)
	for _, entry in ipairs(categories) do
		local key, label = entry[1], entry[2]
		local list = {}
		for _, id in ipairs(data[key]) do
			local info = C_Map.GetMapInfo(id)
			if info and info.mapType == 4 and info.name and info.name ~= "" then
				list[id], parents[id] = info.name, key
			end
		end
		if next(list) then
			groups[key], zones[key] = label, list
			order[#order+1] = key
		end
	end
	self.groups, self.zones, self.parents = groups, zones, parents
	self.continentDropDown:SetList(groups, order)
end

local function scaleFix(widget)
	widget.pullout.frame:SetScale(WorldMapFrame:GetScale())
end

local function makeSelector(anchor, width, callback)
	local widget = AceGUI:Create("Dropdown")
	widget.frame:SetParent(WorldMapFrame)
	widget.frame:SetFrameLevel(WorldMapFrame.ScrollContainer:GetFrameLevel() + 20)
	Mapster:RegisterMapControl(widget.frame)
	widget:SetWidth(width)
	widget:SetPulloutWidth(270)
	widget:SetPoint("BOTTOMLEFT", WorldMapFrame.ScrollContainer, "BOTTOMLEFT", anchor, 4)
	widget:SetCallback("OnValueChanged", callback)
	widget:SetCallback("OnOpened", scaleFix)
	return widget
end

function Maps:MapAvailable(map)
	if not map or map ~= WorldMapFrame then return end
	if not self.continentDropDown then
		self.continentDropDown = makeSelector(8, 193, self.ContinentSelectionChanged)
		self.zoneDropDown = makeSelector(204, 242, self.ZoneSelectionChanged)
		self:BuildLists()
	end
	self:BorderVisibilityChanged(not Mapster.elementsHidden)
	self:UpdateMap(map)
end

function Maps:OnEnable()
	self:MapAvailable(WorldMapFrame)
end

function Maps:OnDisable()
	self:BorderVisibilityChanged(false)
end

function Maps:BorderVisibilityChanged(visible)
	if not self.continentDropDown then return end
	for _, widget in ipairs({self.continentDropDown, self.zoneDropDown}) do
		if not visible then widget.pullout:Close() end
		widget.frame:SetShown(visible)
	end
end

function Maps:ShowGroup(key)
	local list = self.zones[key]
	if self.mapCont ~= key or not self.initializedList then
		self.mapCont, self.initializedList = key, true
		self.zoneDropDown.pullout:Close()
		self.zoneDropDown:SetList(list, list and sortNames(list))
		self.zoneDropDown:SetDisabled(not list or not next(list))
	end
	self.continentDropDown:SetValue(key)
	if not key then self.continentDropDown:SetText(CONTINENT) end
end

function Maps:UpdateMap(map)
	if map ~= WorldMapFrame or not self.continentDropDown then return end
	local id = map:GetMapID()
	if self.currentID == id and self.initialized then return end
	self.currentID, self.initialized = id, true
	local key = self.parents[id] or (self.groups[id] and id)
	self:ShowGroup(key)
	if self.parents[id] then
		self.zoneDropDown:SetValue(id)
	else
		self.zoneDropDown:SetValue(nil)
		self.zoneDropDown:SetText(ZONE)
	end
end

function Maps.ContinentSelectionChanged(widget, event, value)
	if not Maps.groups[value] then return end
	Maps:ShowGroup(value)
	Maps.zoneDropDown:SetValue(nil)
	Maps.zoneDropDown:SetText(ZONE)
	if type(value) == "number" then WorldMapFrame:SetMapID(value) end
end

function Maps.ZoneSelectionChanged(widget, event, value)
	local zones = Maps.zones[Maps.mapCont]
	if zones and zones[value] then
		WorldMapFrame:SetMapID(value)
		Maps.zoneDropDown:SetValue(value)
	end
end