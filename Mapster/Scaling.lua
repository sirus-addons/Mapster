--[[
Copyright (c) 2009, Hendrik "Nevcairiel" Leppkes < h.leppkes@gmail.com >
All rights reserved.

Initial implementation provided by yssaril
]]

local Mapster = LibStub("AceAddon-3.0"):GetAddon("Mapster")

local MODNAME= "Scale"
local Scale = Mapster:NewModule(MODNAME)

local LibWindow = LibStub("LibWindow-1.1")

local scaler, mousetracker
local SOS = { --Scaler Original State
	dist = 0,
	x = 0,
	y = 0,
	left = 0,
	top = 0,
	scale = 1,
}

local GetScaleDistance, OnUpdate

function Scale:OnInitialize()
	self:SetEnabledState(Mapster:GetModuleEnabled(MODNAME))
end

local function stopScaling(frame)
	if not Mapster.scaling then return end
	Mapster.scaling = nil
	frame:SetScript("OnUpdate", nil)
	LibWindow.SavePosition(WorldMapFrame)
	Mapster:ScheduleLayout()
end

function Scale:OnEnable()
	self:MapAvailable(WorldMapFrame)
end

function Scale:MapAvailable(map)
	if not map or map ~= WorldMapFrame then return end
	if not scaler then
		mousetracker = CreateFrame("Frame", nil, map)
		mousetracker:SetFrameLevel(map.BorderFrame:GetFrameLevel() + 8)
		mousetracker:SetSize(20, 20)
		Mapster:RegisterMapControl(mousetracker)
		scaler = mousetracker:CreateTexture(nil, "OVERLAY")
		scaler:SetAllPoints(mousetracker)
		scaler:SetTexture([[Interface\BUTTONS\UI-AutoCastableOverlay]])
		scaler:SetTexCoord(0.619, 0.760, 0.612, 0.762)
		scaler:SetDesaturated(true)

		mousetracker:EnableMouse(true)
		mousetracker:SetScript("OnEnter", function()
			scaler:SetDesaturated(false)
		end)
		mousetracker:SetScript("OnLeave", function()
			scaler:SetDesaturated(true)
		end)
		mousetracker:SetScript("OnMouseUp", stopScaling)
		mousetracker:SetScript("OnHide", stopScaling)
		mousetracker:SetScript("OnMouseDown", function(t, button)
			if button ~= "LeftButton" or InCombatLockdown() or Mapster.moving then return end
			SOS.left, SOS.top = WorldMapFrame:GetLeft(), WorldMapFrame:GetTop()
			SOS.scale = WorldMapFrame:GetScale()
			SOS.x, SOS.y = SOS.left, SOS.top-(UIParent:GetHeight()/SOS.scale)
			SOS.EFscale = WorldMapFrame:GetEffectiveScale()
			SOS.dist = GetScaleDistance()
			if SOS.dist < 1 then return end
			Mapster.scaling = true
			t:SetScript("OnUpdate", OnUpdate)
		end)
	end
	self:UpdateMapsize()
	scaler:Show()
	mousetracker:SetShown(not Mapster.elementsHidden)
end

function Scale:UpdateMapsize()
	if not mousetracker or Mapster.scaling then return end
	local map = WorldMapFrame
	local inset = map:IsMinimized() and not map:IsSidePanelShown() and 37 or 1
	mousetracker:ClearAllPoints()
	mousetracker:SetPoint("BOTTOMRIGHT", map, "BOTTOMRIGHT", -2, inset)
end

function Scale:OnDisable()
	if scaler then
		scaler:Hide()
		mousetracker:Hide()
	end
end

function GetScaleDistance() -- distance from cursor to TopLeft :)
	local left, top = SOS.left, SOS.top
	local scale = SOS.EFscale

	local x, y = GetCursorPosition()
	x = x/scale - left
	y = top - y/scale

	return math.sqrt(x*x+y*y)
end

function OnUpdate(self)
	if InCombatLockdown() or not IsMouseButtonDown("LeftButton") then
		stopScaling(self)
		return
	end
	local scale = math.max(0.1, math.min(2, GetScaleDistance() / SOS.dist * SOS.scale))
	WorldMapFrame:SetScale(scale)

	local s = SOS.scale/WorldMapFrame:GetScale()
	local x = SOS.x*s
	local y = SOS.y*s
	WorldMapFrame:ClearAllPoints()
	WorldMapFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, y)
end

function Scale:BorderVisibilityChanged(visible)
	if mousetracker and not Mapster.scaling then mousetracker:SetShown(visible) end
end
