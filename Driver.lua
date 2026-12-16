---@type string, Essences
local addonName, Private = ...

table.insert(Private.LoginFnQueue, function()
	local LibEditMode = LibStub("LibEditMode")
	local LibSharedMedia = LibStub("LibSharedMedia-3.0")

	local devaSpecId = 1467
	local presSpecId = 1468
	local augSpecId = 1473
	local normalBorderR, normalBorderG, normalBorderB, normalBorderA = 0.1, 0.1, 0.1, 1

	local parentFrame = EssentialCooldownViewer

	if C_AddOns.DoesAddOnExist("Coolinator") and C_AddOns.IsAddOnLoaded("Coolinator") and CoolinatorPrimaryGroupAnchor then
		parentFrame = CoolinatorPrimaryGroupAnchor
	end

	---@type EssencesParentFrame
	local frame = CreateFrame("Frame", "EssencesParentFrame", parentFrame)
	frame:SetRoundLayoutToNearestPixel(true)
	frame:ClearAllPoints()
	frame:SetPoint(
		"BOTTOM",
		parentFrame,
		"TOP",
		EssencesSaved.Settings.OffsetX,
		EssencesSaved.Settings.OffsetY
	)

	frame.imminentDestructionStacks = 0
	frame.specId = 0
	frame.hasEssenceBurst = false
	frame.lastImminentDestructionStart = 0

	---@param hex string
	---@return { r: number, g: number, b: number, a: number|nil }
	local function HexStringToTable(hex)
		local r, g, b, a = CreateColorFromHexString(hex):GetRGBA()

		return {
			r = r,
			g = g,
			b = b,
			a = a or 1,
		}
	end

	frame.colorBase = HexStringToTable(EssencesSaved.Settings.BaseColor)
	frame.colorCap = HexStringToTable(EssencesSaved.Settings.CapColor)
	frame.colorNearlyCap = HexStringToTable(EssencesSaved.Settings.NearlyCapColor)
	frame.colorEssenceBurstBorder = HexStringToTable(EssencesSaved.Settings.EssenceBurstBorderColor)

	local spenderSpellIdsBySpec = {
		[devaSpecId] = {
			[356995] = true, -- disintegrate
			[357211] = true, -- pyre
		},
		[presSpecId] = {
			[364343] = true, -- echo
			[356995] = true, -- disintegrate
			[355913] = true, -- emerald blossom
		},
		[augSpecId] = {
			[395160] = true, -- eruption
		},
	}

	function frame:IsSpender(spellId)
		local spenderSpellIds = spenderSpellIdsBySpec[self.specId]

		return spenderSpellIds ~= nil and spenderSpellIds[spellId] == true
	end

	function frame:GetCurrentPower()
		return UnitPower("player", Enum.PowerType.Essence)
	end

	function frame:GetMaxPower()
		return UnitPowerMax("player", Enum.PowerType.Essence)
	end

	function frame:GetPartialPower()
		return UnitPartialPower("player", Enum.PowerType.Essence) / 1000.0
	end

	function frame:IsDeepBreathLike(id)
		return id == 357210 -- deep breath
			or id == 433874 -- deep breath maneuverability
			or id == 403631 -- breath of eons
			or id == 442204 -- breath of eons maneuverability
	end

	function frame:KnowsImminentDestruction()
		return C_SpellBook.IsSpellKnown(370781, Enum.SpellBookSpellBank.Player) -- deva
			or C_SpellBook.IsSpellKnown(459537, Enum.SpellBookSpellBank.Player) -- aug
	end

	local glowDashCount = 8
	-- row y is opaque for x < y, so the sampled row sets how much of each dash spacing is lit
	local glowDashTexture = [[Interface\AddOns\Essences\Media\PixelGlowDashes.tga]]
	local glowDashTextureSize = 256

	---@param glow EssencesPixelGlowFrame
	local function LayoutGlow(glow)
		local width, height = glow:GetSize()
		local spacing = 2 * (width + height) / glowDashCount

		if not (spacing > 0) then
			return
		end

		-- LibCustomGlow's default dash length, which caps at the height of a wide and short frame, plus
		-- the line thickness its dash rects span on top of that
		local targetWidth, targetHeight = frame:GetSize()
		local length = math.min(
			math.floor((targetWidth + targetHeight) * (2 / glowDashCount - 0.1)),
			targetWidth,
			targetHeight
		) + 1
		local row = math.max(
			0,
			math.min(glowDashTextureSize - 1, math.floor(length / spacing * glowDashTextureSize + 0.5))
		)
		local v = (row + 0.5) / glowDashTextureSize

		-- u runs clockwise along the perimeter from the top-left corner in dash spacings, so each side
		-- continues the pattern where the previous one ends and dashes flow around the corners
		local topRight = width / spacing
		local bottomRight = (width + height) / spacing
		local bottomLeft = (2 * width + height) / spacing
		-- LibCustomGlow starts with a dash centered on the bottom-left corner
		local phase = (row / glowDashTextureSize / 2 - bottomLeft) % 1

		glow.Top:SetTexCoord(phase, topRight + phase, v, v)
		glow.Right:SetTexCoord(topRight + phase, v, bottomRight + phase, v, topRight + phase, v, bottomRight + phase, v)
		glow.Bottom:SetTexCoord(bottomLeft + phase, bottomRight + phase, v, v)
		glow.Left:SetTexCoord(
			glowDashCount + phase,
			v,
			bottomLeft + phase,
			v,
			glowDashCount + phase,
			v,
			bottomLeft + phase,
			v
		)
	end

	---@type EssencesPixelGlowFrame
	local glow = CreateFrame("Frame", nil, frame, "EssencesPixelGlowTemplate")
	glow:SetPoint("TOPLEFT", frame, "TOPLEFT", -1, 1)
	glow:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 1, -1)

	for _, side in ipairs({ "Top", "Right", "Bottom", "Left" }) do
		glow[side]:SetTexture(glowDashTexture, "REPEAT", "CLAMP", "NEAREST")
		glow[side]:SetVertexColor(0.95, 0.95, 0.32, 1)
	end

	glow:SetScript("OnShow", function(self)
		self:SetFrameLevel(frame:GetFrameLevel() + 8)
		LayoutGlow(self)
		self.Animation:Play()
	end)

	glow:SetScript("OnHide", function(self)
		self.Animation:Stop()
	end)

	glow:SetScript("OnSizeChanged", function(self)
		if self:IsVisible() then
			-- a running translation may keep the coords it started from
			self.Animation:Stop()
			LayoutGlow(self)
			self.Animation:Play()
		end
	end)

	do
		local borderR, borderG, borderB, borderA = normalBorderR, normalBorderG, normalBorderB, normalBorderA

		function frame:ToggleGlow(show)
			show = show and EssencesSaved.Settings.ShowGlow
			local useBorder = EssencesSaved.Settings.EssenceBurstIndicator == Private.Enum.EssenceBurstIndicator.Border

			glow:SetShown(show and not useBorder)

			local r, g, b, a = normalBorderR, normalBorderG, normalBorderB, normalBorderA

			if show and useBorder then
				r, g, b, a =
					self.colorEssenceBurstBorder.r,
					self.colorEssenceBurstBorder.g,
					self.colorEssenceBurstBorder.b,
					self.colorEssenceBurstBorder.a
			end

			if r == borderR and g == borderG and b == borderB and a == borderA then
				return
			end

			borderR, borderG, borderB, borderA = r, g, b, a

			for i = 1, 6 do
				self:GetStatusBarAtIndex(i).Border:SetBackdropBorderColor(r, g, b, a)
			end
		end
	end

	local settings = EssencesSaved.Settings
	-- set whenever a setting changes, so the diffing below only has to compare game state
	local colorsDirty = true
	local layoutDirty = true
	local paintedR, paintedG, paintedB, paintedA
	local paintedRechargingIndex = 0

	function frame:UpdateBarColors(currentPower)
		local maxPower = self:GetMaxPower()
		local spenderCost = self.specId == devaSpecId and 3 or 2

		if self.imminentDestructionStacks > 0 then
			local imminentDestructionDiff = GetTime() - self.lastImminentDestructionStart

			if imminentDestructionDiff > 30 then
				self.imminentDestructionStacks = 0
			else
				spenderCost = spenderCost - 1
			end
		end

		local r, g, b, a = self.colorBase.r, self.colorBase.g, self.colorBase.b, self.colorBase.a

		if settings.UseColors then
			if currentPower == maxPower then
				r, g, b, a = self.colorCap.r, self.colorCap.g, self.colorCap.b, self.colorCap.a
			elseif currentPower >= maxPower - 1 then
				r, g, b, a = self.colorNearlyCap.r, self.colorNearlyCap.g, self.colorNearlyCap.b, self.colorNearlyCap.a
			elseif currentPower < spenderCost then
				a = self.hasEssenceBurst and 1 or 0.5
			end
		end

		if (settings.ShowCantCastOpacity or settings.UseColors) and currentPower < spenderCost then
			a = self.hasEssenceBurst and 1 or 0.5
		end

		local rechargingIndex = settings.ShowRecharging and currentPower < maxPower and currentPower + 1 or 0
		local repaintAll = colorsDirty or r ~= paintedR or g ~= paintedG or b ~= paintedB or a ~= paintedA

		if not repaintAll and rechargingIndex == paintedRechargingIndex then
			return
		end

		for i = 1, 6 do
			if repaintAll or i == rechargingIndex or i == paintedRechargingIndex then
				local dark = i == rechargingIndex and 1 - settings.RechargingDarkness or 1

				self:GetStatusBarAtIndex(i):SetStatusBarColor(r * dark, g * dark, b * dark, a)
			end

			if repaintAll then
				local background = self:GetStatusBarAtIndex(i).Background

				if colorsDirty then
					background:SetShown(settings.ShowBackground)
				end

				if settings.ShowBackground then
					local bright = settings.BackgroundBrightness
					background:SetVertexColor(r * bright, g * bright, b * bright, a)
				end
			end
		end

		colorsDirty = false
		paintedR, paintedG, paintedB, paintedA = r, g, b, a
		paintedRechargingIndex = rechargingIndex
	end

	function frame:GetStatusBarAtIndex(i)
		if self[i] == nil then
			---@type EssencesStatusBar
			local statusBar = CreateFrame("StatusBar", "EssenceBar" .. i, self)
			statusBar:SetRoundLayoutToNearestPixel(true)
			statusBar:SetStatusBarTexture(EssencesSaved.Settings.BarTexture)
			local texture = statusBar:GetStatusBarTexture()
			texture:SetTexelSnappingBias(0)
			texture:SetSnapToPixelGrid(false)
			local r, g, b, a = self.colorBase.r, self.colorBase.g, self.colorBase.b, self.colorBase.a
			statusBar:SetStatusBarColor(r, g, b, a)

			statusBar.Border = CreateFrame("Frame", "Border", statusBar, "BackdropTemplate")
			statusBar.Border:SetAllPoints()
			statusBar.Border:SetBackdrop({
				edgeFile = "Interface\\Buttons\\WHITE8x8",
				edgeSize = 1,
			})
			statusBar.Border:SetBackdropBorderColor(0.1, 0.1, 0.1, 1)

			statusBar.Background = statusBar:CreateTexture("Background", "BACKGROUND")
			statusBar.Background:SetAllPoints()
			statusBar.Background:SetTexture(EssencesSaved.Settings.BackgroundTexture)
			statusBar.Background:SetVertexColor(
				r * EssencesSaved.Settings.BackgroundBrightness,
				g * EssencesSaved.Settings.BackgroundBrightness,
				b * EssencesSaved.Settings.BackgroundBrightness,
				1
			)
			statusBar.Background:SetShown(EssencesSaved.Settings.ShowBackground)
			statusBar.elapsed = 0

			self[i] = statusBar

			return statusBar
		end

		return self[i]
	end

	local laidOutWidth = 0
	local laidOutMaxPower = 0

	function frame:Relayout()
		local cdvWidth = parentFrame:GetWidth()

		if cdvWidth <= 2 then
			return
		end

		local maxPower = self:GetMaxPower()

		if maxPower == 0 then
			return
		end

		if layoutDirty or cdvWidth ~= laidOutWidth or maxPower ~= laidOutMaxPower then
			layoutDirty = false
			laidOutWidth = cdvWidth
			laidOutMaxPower = maxPower

			frame:SetSize(math.max(settings.MinWidth, cdvWidth), settings.BarHeight - 2)
			frame:ClearAllPoints()
			frame:SetPoint("BOTTOM", parentFrame, "TOP", settings.OffsetX, settings.OffsetY)

			local widthToDistribute = math.floor(math.max(cdvWidth + 0.5, settings.MinWidth))
			local totalBarSpace = widthToDistribute - (maxPower - 1) * settings.Gap
			local individualBarWidth = math.floor(totalBarSpace / maxPower)
			local extraPixels = totalBarSpace % maxPower

			for i = 1, 6 do
				local statusBar = self:GetStatusBarAtIndex(i)

				if i > maxPower then
					statusBar:Hide()
				else
					statusBar:ClearAllPoints()

					if i == 1 then
						statusBar:SetPoint("LEFT", self, "LEFT", 0, 0)
					else
						statusBar:SetPoint("LEFT", self:GetStatusBarAtIndex(i - 1), "RIGHT", settings.Gap, 0)
					end

					statusBar:SetSize(individualBarWidth + (i <= extraPixels and 1 or 0), settings.BarHeight)
					statusBar:Show()
				end
			end
		end

		self:UpdatePower()
		self:Show()
	end

	function frame:UpdateEssenceBurst()
		local hasEssenceBurst = false

		for spellId in pairs(spenderSpellIdsBySpec[self.specId] or {}) do
			if C_SpellActivationOverlay.IsSpellOverlayed(spellId) then
				hasEssenceBurst = true
				break
			end
		end

		if self.hasEssenceBurst ~= hasEssenceBurst then
			self.hasEssenceBurst = hasEssenceBurst
			self:ToggleGlow(hasEssenceBurst)
			self:UpdateBarColors(self:GetCurrentPower())
		end
	end

	local function RegisterEvents()
		local tracksEssenceBursts = EssencesSaved.Settings.ShowGlow
			or EssencesSaved.Settings.ShowCantCastOpacity
			or EssencesSaved.Settings.UseColors

		if tracksEssenceBursts then
			frame:RegisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW")
			frame:RegisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE")
			frame:UpdateEssenceBurst()
		else
			frame:UnregisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW")
			frame:UnregisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE")

			if frame.hasEssenceBurst then
				frame.hasEssenceBurst = false
				frame:ToggleGlow(false)
				frame:UpdateBarColors(frame:GetCurrentPower())
			end
		end

		if
			(EssencesSaved.Settings.UseColors or EssencesSaved.Settings.ShowCantCastOpacity)
			and frame.specId ~= presSpecId
		then
			frame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
		else
			frame:UnregisterEvent("UNIT_SPELLCAST_SUCCEEDED")
		end
	end

	Private.EventRegistry:RegisterCallback(Private.Enum.Events.SETTING_CHANGED, function(self, key, value)
		colorsDirty = true
		layoutDirty = true

		if
			key == Private.Settings.Keys.ShowGlow
			or key == Private.Settings.Keys.EssenceBurstIndicator
			or key == Private.Settings.Keys.UseColors
			or key == Private.Settings.Keys.ShowCantCastOpacity
			or key == Private.Settings.Keys.ShowRecharging
		then
			RegisterEvents()
			frame:ToggleGlow(frame.hasEssenceBurst)
			frame:UpdateBarColors(frame:GetCurrentPower())
		elseif key == Private.Settings.Keys.EssenceBurstBorderColor then
			frame.colorEssenceBurstBorder = HexStringToTable(value)
			frame:ToggleGlow(frame.hasEssenceBurst)
		elseif key == Private.Settings.Keys.BaseColor then
			frame.colorBase = HexStringToTable(value)
			frame:UpdateBarColors(frame:GetCurrentPower())
		elseif key == Private.Settings.Keys.CapColor then
			frame.colorCap = HexStringToTable(value)
			frame:UpdateBarColors(frame:GetCurrentPower())
		elseif key == Private.Settings.Keys.NearlyCapColor then
			frame.colorNearlyCap = HexStringToTable(value)
			frame:UpdateBarColors(frame:GetCurrentPower())
		elseif
			key == Private.Settings.Keys.ShowBackground
			or key == Private.Settings.Keys.BackgroundBrightness
			or key == Private.Settings.Keys.RechargingDarkness
		then
			frame:UpdateBarColors(frame:GetCurrentPower())
		elseif
			key == Private.Settings.Keys.OffsetX
			or key == Private.Settings.Keys.OffsetY
			or key == Private.Settings.Keys.BarHeight
			or key == Private.Settings.Keys.Gap
			or key == Private.Settings.Keys.MinWidth
		then
			frame:Relayout()
		elseif key == Private.Settings.Keys.BarTexture then
			for i = 1, 6 do
				frame:GetStatusBarAtIndex(i):SetStatusBarTexture(value)
			end
		elseif key == Private.Settings.Keys.BackgroundTexture then
			for i = 1, 6 do
				frame:GetStatusBarAtIndex(i).Background:SetTexture(value)
			end
		elseif key == Private.Settings.Keys.Preset then
			local presetValues = Private.Settings.GetPresetValues(value)

			for fieldName, fieldValue in pairs(presetValues) do
				EssencesSaved.Settings[fieldName] = fieldValue
				Private.EventRegistry:TriggerEvent(
					Private.Enum.Events.SETTING_CHANGED,
					Private.Settings.Keys[fieldName],
					fieldValue
				)
			end

			LibEditMode:RefreshFrameSettings(frame)
		end
	end, frame)

	function frame:GetRechargeRate()
		local info = C_Spell.GetSpellInfo(361227)

		return info and 1 / (info.castTime / 2000) or 0.2
	end

	do
		local prevPower = 0
		-- partial power resets to 0 shortly after spending although the recharge continues, so this holds
		-- the progress made up to the last reset
		local carriedProgress = 0
		local immediate = Enum.StatusBarInterpolation.Immediate
		local elapsedTime = Enum.StatusBarTimerDirection.ElapsedTime
		local remainingTime = Enum.StatusBarTimerDirection.RemainingTime

		-- Every bar is always driven by a timer, as SetValue on a bar with an active timer is undocumented:
		-- an expired duration renders full when showing elapsed time and empty when showing remaining time.
		local expiredDuration = C_DurationUtil.CreateDuration()
		expiredDuration:SetTimeSpan(GetTime() - 1, GetTime())

		---@type table<number, number|nil> nil while recharging
		local settledDirections = {}

		local rechargeDuration = C_DurationUtil.CreateDuration()
		local rechargeStart = 0
		local rechargeRate = 0
		---@type EssencesStatusBar|nil
		local rechargingBar = nil
		---@type FunctionContainer|nil
		local rechargeTicker = nil

		---@param now number
		---@return number
		local function GetDisplayedProgress(now)
			return math.min(1, (now - rechargeStart) * rechargeRate)
		end

		---@param progress number
		---@param now number
		local function StartRecharge(progress, now)
			rechargeRate = frame:GetRechargeRate()
			rechargeStart = now - progress / rechargeRate
			rechargeDuration:SetTimeFromStart(rechargeStart, 1 / rechargeRate)
			rechargingBar:SetTimerDuration(rechargeDuration, immediate, elapsedTime)
		end

		-- The client animates the bar, this only corrects it once haste changes or the actual progress is
		-- ahead, e.g. through talents increasing the recharge rate.
		local function SyncRecharge()
			local now = GetTime()
			local displayed = GetDisplayedProgress(now)
			local actual = math.min(1, carriedProgress + frame:GetPartialPower())

			if actual > displayed + 0.005 or frame:GetRechargeRate() ~= rechargeRate then
				StartRecharge(math.max(displayed, actual), now)
			end
		end

		function frame:UpdatePower()
			local currentPower = self:GetCurrentPower()
			local maxPower = self:GetMaxPower()
			local isSameRecharge = rechargeTicker ~= nil and currentPower <= prevPower

			prevPower = currentPower

			for i = 1, 6 do
				local direction = nil

				if i <= currentPower then
					direction = elapsedTime
				elseif i > currentPower + 1 or i > maxPower then
					direction = remainingTime
				end

				if direction ~= nil and direction ~= settledDirections[i] then
					self:GetStatusBarAtIndex(i):SetTimerDuration(expiredDuration, immediate, direction)
				end

				settledDirections[i] = direction
			end

			if currentPower < maxPower then
				local now = GetTime()
				local partial = self:GetPartialPower()
				local displayed = isSameRecharge and GetDisplayedProgress(now) or 0

				if partial == 0 or not isSameRecharge then
					carriedProgress = displayed
				end

				rechargingBar = self:GetStatusBarAtIndex(currentPower + 1)
				StartRecharge(math.min(1, math.max(displayed, carriedProgress + partial)), now)

				if rechargeTicker == nil then
					rechargeTicker = C_Timer.NewTicker(0.2, SyncRecharge)
				end
			elseif rechargeTicker ~= nil then
				rechargeTicker:Cancel()
				rechargeTicker = nil
			end

			self:UpdateBarColors(currentPower)
		end
	end

	function frame:OnEvent(event, ...)
		if event == "UNIT_POWER_FREQUENT" then
			local unit, powerType = ...

			if powerType ~= "ESSENCE" then
				return
			end

			self:UpdatePower()
		elseif event == "SPELLS_CHANGED" then
			local nextSpecId = PlayerUtil.GetCurrentSpecID()
			local specChanged = nextSpecId ~= self.specId

			self.specId = nextSpecId
			RegisterEvents()

			if specChanged and self.imminentDestructionStacks > 0 then
				self.imminentDestructionStacks = 0
				self.lastImminentDestructionStart = 0
				self:UpdateBarColors(self:GetCurrentPower())
			end
		elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
			local spellId = select(3, ...)

			if self:IsDeepBreathLike(spellId) and self:KnowsImminentDestruction() then
				local now = GetTime()
				local previousStart = self.lastImminentDestructionStart
				self.lastImminentDestructionStart = now + 1

				if self.specId == devaSpecId then
					local imminentDestructionDiff = now - previousStart

					if imminentDestructionDiff > 30 then
						self.imminentDestructionStacks = 0
					end

					self.imminentDestructionStacks = math.min(self.imminentDestructionStacks + 4, 8)
				else
					self.imminentDestructionStacks = 6
				end

				self:UpdateBarColors(self:GetCurrentPower())
			elseif self:IsSpender(spellId) then
				if not self.hasEssenceBurst and self.imminentDestructionStacks > 0 then
					local imminentDestructionDiff = GetTime() - self.lastImminentDestructionStart

					if imminentDestructionDiff > 30 then
						self.imminentDestructionStacks = 0
					else
						self.imminentDestructionStacks = self.imminentDestructionStacks - 1
					end

					self:UpdateBarColors(self:GetCurrentPower())
				end
			end
		elseif event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" or event == "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE" then
			self:UpdateEssenceBurst()
		elseif event == "PLAYER_DEAD" then
			if self.imminentDestructionStacks > 0 then
				self.imminentDestructionStacks = 0
				self.lastImminentDestructionStart = 0
				self:UpdateBarColors(self:GetCurrentPower())
			end
		elseif event == "PLAYER_CAN_GLIDE_CHANGED" then
			if EssencesSaved.Settings.HideWhileSkyriding and not InCombatLockdown() then
				local canGlide = ...

				self:SetShown(not canGlide)
			end
		elseif event == "FIRST_FRAME_RENDERED" then
			parentFrame:HookScript("OnSizeChanged", function()
				if parentFrame:GetWidth() ~= laidOutWidth then
					frame:Relayout()
				end
			end)

			self:Relayout()
		elseif event == "UNIT_MAXPOWER" then
			local unit, powerType = ...

			if powerType == "ESSENCE" then
				self:Relayout()
			end
		end
	end

	frame:RegisterUnitEvent("UNIT_POWER_FREQUENT", "player")
	frame:RegisterUnitEvent("UNIT_MAXPOWER", "player")
	frame:RegisterEvent("SPELLS_CHANGED")
	frame:RegisterEvent("FIRST_FRAME_RENDERED")
	frame:RegisterEvent("PLAYER_CAN_GLIDE_CHANGED")
	frame:RegisterEvent("PLAYER_DEAD")
	frame:SetScript("OnEvent", frame.OnEvent)
	frame:SetScript("OnHide", function()
		frame:Relayout()
	end)

	do
		local function CreateSetting(key, defaults)
			if key == Private.Settings.Keys.Preset then
				local function Generator(_, rootDescription)
					for id, label in pairs(Private.L.Settings.PresetLabels) do
						local function IsEnabled()
							return false -- write-only; no persisted "current preset"
						end

						local function SetProxy()
							Private.EventRegistry:TriggerEvent(
								Private.Enum.Events.SETTING_CHANGED,
								Private.Settings.Keys.Preset,
								id
							)
						end

						rootDescription:CreateRadio(label, IsEnabled, SetProxy)
					end
				end

				---@type LibEditModeDropdown
				return {
					name = Private.L.Settings.PresetLabel,
					kind = Enum.EditModeSettingDisplayType.Dropdown,
					default = Private.Enum.Preset.Xephyris,
					desc = Private.L.Settings.PresetTooltip,
					generator = Generator,
					set = function() end,
				}
			end

			if key == Private.Settings.Keys.ShowGlow then
				local function Get(_)
					return EssencesSaved.Settings.ShowGlow
				end

				local function Set(_, value)
					if EssencesSaved.Settings.ShowGlow ~= value then
						EssencesSaved.Settings.ShowGlow = value
						Private.EventRegistry:TriggerEvent(Private.Enum.Events.SETTING_CHANGED, key, value)
					end
				end

				---@type LibEditModeCheckbox
				return {
					name = Private.L.Settings.ShowGlowLabel,
					kind = Enum.EditModeSettingDisplayType.Checkbox,
					default = defaults.ShowGlow,
					desc = Private.L.Settings.ShowGlowTooltip,
					get = Get,
					set = Set,
				}
			end

			if key == Private.Settings.Keys.UseColors then
				local function Get(_)
					return EssencesSaved.Settings.UseColors
				end

				local function Set(_, value)
					if EssencesSaved.Settings.UseColors ~= value then
						EssencesSaved.Settings.UseColors = value
						Private.EventRegistry:TriggerEvent(Private.Enum.Events.SETTING_CHANGED, key, value)
					end
				end

				---@type LibEditModeCheckbox
				return {
					name = Private.L.Settings.UseColorsLabel,
					kind = Enum.EditModeSettingDisplayType.Checkbox,
					default = defaults.UseColors,
					desc = Private.L.Settings.UseColorsTooltip,
					get = Get,
					set = Set,
				}
			end

			if key == Private.Settings.Keys.ShowBackground then
				local function Get(_)
					return EssencesSaved.Settings.ShowBackground
				end

				local function Set(_, value)
					if EssencesSaved.Settings.ShowBackground ~= value then
						EssencesSaved.Settings.ShowBackground = value
						Private.EventRegistry:TriggerEvent(Private.Enum.Events.SETTING_CHANGED, key, value)
					end
				end

				---@type LibEditModeCheckbox
				return {
					name = Private.L.Settings.ShowBackgroundLabel,
					kind = Enum.EditModeSettingDisplayType.Checkbox,
					default = defaults.ShowBackground,
					desc = Private.L.Settings.ShowBackgroundTooltip,
					get = Get,
					set = Set,
				}
			end

			if key == Private.Settings.Keys.ShowCantCastOpacity then
				local function Get(_)
					return EssencesSaved.Settings.ShowCantCastOpacity
				end

				local function Set(_, value)
					if EssencesSaved.Settings.ShowCantCastOpacity ~= value then
						EssencesSaved.Settings.ShowCantCastOpacity = value
						Private.EventRegistry:TriggerEvent(Private.Enum.Events.SETTING_CHANGED, key, value)
					end
				end

				---@type LibEditModeCheckbox
				return {
					name = Private.L.Settings.ShowCantCastOpacityLabel,
					kind = Enum.EditModeSettingDisplayType.Checkbox,
					default = defaults.ShowCantCastOpacity,
					desc = Private.L.Settings.ShowCantCastOpacityTooltip,
					get = Get,
					set = Set,
				}
			end

			if key == Private.Settings.Keys.EssenceBurstIndicator then
				local function Generator(_, rootDescription)
					for id, label in pairs(Private.L.Settings.EssenceBurstIndicatorLabels) do
						local function IsEnabled()
							return EssencesSaved.Settings.EssenceBurstIndicator == id
						end

						local function SetProxy()
							if EssencesSaved.Settings.EssenceBurstIndicator ~= id then
								EssencesSaved.Settings.EssenceBurstIndicator = id
								Private.EventRegistry:TriggerEvent(
									Private.Enum.Events.SETTING_CHANGED,
									Private.Settings.Keys.EssenceBurstIndicator,
									id
								)
							end
						end

						rootDescription:CreateRadio(label, IsEnabled, SetProxy)
					end
				end

				---@type LibEditModeDropdown
				return {
					name = Private.L.Settings.EssenceBurstIndicatorLabel,
					kind = Enum.EditModeSettingDisplayType.Dropdown,
					default = defaults.EssenceBurstIndicator,
					desc = Private.L.Settings.EssenceBurstIndicatorTooltip,
					generator = Generator,
					set = function() end,
				}
			end

			if key == Private.Settings.Keys.EssenceBurstBorderColor then
				local function Get(_)
					return CreateColorFromHexString(EssencesSaved.Settings.EssenceBurstBorderColor)
				end

				local function Set(_, value)
					local hex = value:GenerateHexColor()

					if EssencesSaved.Settings.EssenceBurstBorderColor ~= hex then
						EssencesSaved.Settings.EssenceBurstBorderColor = hex
						Private.EventRegistry:TriggerEvent(Private.Enum.Events.SETTING_CHANGED, key, hex)
					end
				end

				---@type LibEditModeColorPicker
				return {
					name = Private.L.Settings.EssenceBurstBorderColorLabel,
					kind = LibEditMode.SettingType.ColorPicker,
					default = CreateColorFromHexString(defaults.EssenceBurstBorderColor),
					desc = Private.L.Settings.EssenceBurstBorderColorTooltip,
					get = Get,
					set = Set,
				}
			end

			if key == Private.Settings.Keys.ShowRecharging then
				local function Get(_)
					return EssencesSaved.Settings.ShowRecharging
				end

				local function Set(_, value)
					if EssencesSaved.Settings.ShowRecharging ~= value then
						EssencesSaved.Settings.ShowRecharging = value
						Private.EventRegistry:TriggerEvent(Private.Enum.Events.SETTING_CHANGED, key, value)
					end
				end

				---@type LibEditModeCheckbox
				return {
					name = Private.L.Settings.ShowRechargingLabel,
					kind = Enum.EditModeSettingDisplayType.Checkbox,
					default = defaults.ShowRecharging,
					desc = Private.L.Settings.ShowRechargingTooltip,
					get = Get,
					set = Set,
				}
			end

			if key == Private.Settings.Keys.HideWhileSkyriding then
				local function Get(_)
					return EssencesSaved.Settings.HideWhileSkyriding
				end

				local function Set(_, value)
					if EssencesSaved.Settings.HideWhileSkyriding ~= value then
						EssencesSaved.Settings.HideWhileSkyriding = value
						Private.EventRegistry:TriggerEvent(Private.Enum.Events.SETTING_CHANGED, key, value)
					end
				end

				---@type LibEditModeCheckbox
				return {
					name = Private.L.Settings.HideWhileSkyridingLabel,
					kind = Enum.EditModeSettingDisplayType.Checkbox,
					default = defaults.HideWhileSkyriding,
					desc = Private.L.Settings.HideWhileSkyridingTooltip,
					get = Get,
					set = Set,
				}
			end

			if key == Private.Settings.Keys.RechargingDarkness then
				local sliderSettings = Private.Settings.GetSliderSettingsForKey(key)

				local function Get(_)
					return EssencesSaved.Settings.RechargingDarkness
				end

				local function Set(_, value)
					if EssencesSaved.Settings.RechargingDarkness ~= value then
						EssencesSaved.Settings.RechargingDarkness = value
						Private.EventRegistry:TriggerEvent(Private.Enum.Events.SETTING_CHANGED, key, value)
					end
				end

				---@type LibEditModeSlider
				return {
					name = Private.L.Settings.RechargingDarknessLabel,
					kind = Enum.EditModeSettingDisplayType.Slider,
					default = defaults.RechargingDarkness,
					desc = Private.L.Settings.RechargingDarknessTooltip,
					get = Get,
					set = Set,
					minValue = sliderSettings.min,
					maxValue = sliderSettings.max,
					valueStep = sliderSettings.step,
				}
			end

			if key == Private.Settings.Keys.BaseColor then
				local function Get(_)
					return CreateColorFromHexString(EssencesSaved.Settings.BaseColor)
				end

				local function Set(_, value)
					local hex = value:GenerateHexColor()

					if EssencesSaved.Settings.BaseColor ~= hex then
						EssencesSaved.Settings.BaseColor = hex
						Private.EventRegistry:TriggerEvent(Private.Enum.Events.SETTING_CHANGED, key, hex)
					end
				end

				---@type LibEditModeColorPicker
				return {
					name = Private.L.Settings.BaseColorLabel,
					kind = LibEditMode.SettingType.ColorPicker,
					default = CreateColorFromHexString(defaults.BaseColor),
					desc = Private.L.Settings.BaseColorTooltip,
					get = Get,
					set = Set,
				}
			end

			if key == Private.Settings.Keys.CapColor then
				local function Get(_)
					return CreateColorFromHexString(EssencesSaved.Settings.CapColor)
				end

				local function Set(_, value)
					local hex = value:GenerateHexColor()

					if EssencesSaved.Settings.CapColor ~= hex then
						EssencesSaved.Settings.CapColor = hex
						Private.EventRegistry:TriggerEvent(Private.Enum.Events.SETTING_CHANGED, key, hex)
					end
				end

				---@type LibEditModeColorPicker
				return {
					name = Private.L.Settings.CapColorLabel,
					kind = LibEditMode.SettingType.ColorPicker,
					default = CreateColorFromHexString(defaults.CapColor),
					desc = Private.L.Settings.CapColorTooltip,
					get = Get,
					set = Set,
				}
			end

			if key == Private.Settings.Keys.NearlyCapColor then
				local function Get(_)
					return CreateColorFromHexString(EssencesSaved.Settings.NearlyCapColor)
				end

				local function Set(_, value)
					local hex = value:GenerateHexColor()

					if EssencesSaved.Settings.NearlyCapColor ~= hex then
						EssencesSaved.Settings.NearlyCapColor = hex
						Private.EventRegistry:TriggerEvent(Private.Enum.Events.SETTING_CHANGED, key, hex)
					end
				end

				---@type LibEditModeColorPicker
				return {
					name = Private.L.Settings.NearlyCapColorLabel,
					kind = LibEditMode.SettingType.ColorPicker,
					default = CreateColorFromHexString(defaults.NearlyCapColor),
					desc = Private.L.Settings.NearlyCapColorTooltip,
					get = Get,
					set = Set,
				}
			end

			if key == Private.Settings.Keys.OffsetX then
				local sliderSettings = Private.Settings.GetSliderSettingsForKey(key)

				local function Get(_)
					return EssencesSaved.Settings.OffsetX
				end

				local function Set(_, value)
					if EssencesSaved.Settings.OffsetX ~= value then
						EssencesSaved.Settings.OffsetX = value
						Private.EventRegistry:TriggerEvent(Private.Enum.Events.SETTING_CHANGED, key, value)
					end
				end

				---@type LibEditModeSlider
				return {
					name = Private.L.Settings.OffsetXLabel,
					kind = Enum.EditModeSettingDisplayType.Slider,
					default = defaults.OffsetX,
					desc = Private.L.Settings.OffsetXTooltip,
					get = Get,
					set = Set,
					minValue = sliderSettings.min,
					maxValue = sliderSettings.max,
					valueStep = sliderSettings.step,
				}
			end

			if key == Private.Settings.Keys.OffsetY then
				local sliderSettings = Private.Settings.GetSliderSettingsForKey(key)

				local function Get(_)
					return EssencesSaved.Settings.OffsetY
				end

				local function Set(_, value)
					if EssencesSaved.Settings.OffsetY ~= value then
						EssencesSaved.Settings.OffsetY = value
						Private.EventRegistry:TriggerEvent(Private.Enum.Events.SETTING_CHANGED, key, value)
					end
				end

				---@type LibEditModeSlider
				return {
					name = Private.L.Settings.OffsetYLabel,
					kind = Enum.EditModeSettingDisplayType.Slider,
					default = defaults.OffsetY,
					desc = Private.L.Settings.OffsetYTooltip,
					get = Get,
					set = Set,
					minValue = sliderSettings.min,
					maxValue = sliderSettings.max,
					valueStep = sliderSettings.step,
				}
			end

			if key == Private.Settings.Keys.BarHeight then
				local sliderSettings = Private.Settings.GetSliderSettingsForKey(key)

				local function Get(_)
					return EssencesSaved.Settings.BarHeight
				end

				local function Set(_, value)
					if EssencesSaved.Settings.BarHeight ~= value then
						EssencesSaved.Settings.BarHeight = value
						Private.EventRegistry:TriggerEvent(Private.Enum.Events.SETTING_CHANGED, key, value)
					end
				end

				---@type LibEditModeSlider
				return {
					name = Private.L.Settings.BarHeightLabel,
					kind = Enum.EditModeSettingDisplayType.Slider,
					default = defaults.BarHeight,
					desc = Private.L.Settings.BarHeightTooltip,
					get = Get,
					set = Set,
					minValue = sliderSettings.min,
					maxValue = sliderSettings.max,
					valueStep = sliderSettings.step,
				}
			end

			if key == Private.Settings.Keys.Gap then
				local sliderSettings = Private.Settings.GetSliderSettingsForKey(key)

				local function Get(_)
					return EssencesSaved.Settings.Gap
				end

				local function Set(_, value)
					if EssencesSaved.Settings.Gap ~= value then
						EssencesSaved.Settings.Gap = value
						Private.EventRegistry:TriggerEvent(Private.Enum.Events.SETTING_CHANGED, key, value)
					end
				end

				---@type LibEditModeSlider
				return {
					name = Private.L.Settings.GapLabel,
					kind = Enum.EditModeSettingDisplayType.Slider,
					default = defaults.Gap,
					desc = Private.L.Settings.GapTooltip,
					get = Get,
					set = Set,
					minValue = sliderSettings.min,
					maxValue = sliderSettings.max,
					valueStep = sliderSettings.step,
				}
			end

			if key == Private.Settings.Keys.BackgroundBrightness then
				local sliderSettings = Private.Settings.GetSliderSettingsForKey(key)

				local function Get(_)
					return EssencesSaved.Settings.BackgroundBrightness
				end

				local function Set(_, value)
					if EssencesSaved.Settings.BackgroundBrightness ~= value then
						EssencesSaved.Settings.BackgroundBrightness = value
						Private.EventRegistry:TriggerEvent(Private.Enum.Events.SETTING_CHANGED, key, value)
					end
				end

				---@type LibEditModeSlider
				return {
					name = Private.L.Settings.BackgroundBrightnessLabel,
					kind = Enum.EditModeSettingDisplayType.Slider,
					default = defaults.BackgroundBrightness,
					desc = Private.L.Settings.BackgroundBrightnessTooltip,
					get = Get,
					set = Set,
					minValue = sliderSettings.min,
					maxValue = sliderSettings.max,
					valueStep = sliderSettings.step,
				}
			end

			if key == Private.Settings.Keys.MinWidth then
				local sliderSettings = Private.Settings.GetSliderSettingsForKey(key)

				local function Get(_)
					return EssencesSaved.Settings.MinWidth
				end

				local function Set(_, value)
					if EssencesSaved.Settings.MinWidth ~= value then
						EssencesSaved.Settings.MinWidth = value
						Private.EventRegistry:TriggerEvent(Private.Enum.Events.SETTING_CHANGED, key, value)
					end
				end

				---@type LibEditModeSlider
				return {
					name = Private.L.Settings.MinWidthLabel,
					kind = Enum.EditModeSettingDisplayType.Slider,
					default = defaults.MinWidth,
					desc = Private.L.Settings.MinWidthTooltip,
					get = Get,
					set = Set,
					minValue = sliderSettings.min,
					maxValue = sliderSettings.max,
					valueStep = sliderSettings.step,
				}
			end

			if key == Private.Settings.Keys.BarTexture then
				local function Generator(_, rootDescription)
					for name, path in pairs(LibSharedMedia:HashTable(LibSharedMedia.MediaType.STATUSBAR)) do
						local function IsEnabled()
							return EssencesSaved.Settings.BarTexture == path
						end

						local function SetProxy()
							if EssencesSaved.Settings.BarTexture ~= path then
								EssencesSaved.Settings.BarTexture = path
								Private.EventRegistry:TriggerEvent(
									Private.Enum.Events.SETTING_CHANGED,
									Private.Settings.Keys.BarTexture,
									path
								)
							end
						end

						rootDescription:CreateRadio(name, IsEnabled, SetProxy)
					end
				end

				local function Set(_, value)
					if EssencesSaved.Settings.BarTexture ~= value then
						EssencesSaved.Settings.BarTexture = value
						Private.EventRegistry:TriggerEvent(Private.Enum.Events.SETTING_CHANGED, key, value)
					end
				end

				---@type LibEditModeDropdown
				return {
					name = Private.L.Settings.BarTextureLabel,
					kind = Enum.EditModeSettingDisplayType.Dropdown,
					default = defaults.BarTexture,
					desc = Private.L.Settings.BarTextureTooltip,
					generator = Generator,
					set = Set,
				}
			end

			if key == Private.Settings.Keys.BackgroundTexture then
				local function Generator(_, rootDescription)
					for name, path in pairs(LibSharedMedia:HashTable(LibSharedMedia.MediaType.BACKGROUND)) do
						local function IsEnabled()
							return EssencesSaved.Settings.BackgroundTexture == path
						end

						local function SetProxy()
							if EssencesSaved.Settings.BackgroundTexture ~= path then
								EssencesSaved.Settings.BackgroundTexture = path
								Private.EventRegistry:TriggerEvent(
									Private.Enum.Events.SETTING_CHANGED,
									Private.Settings.Keys.BackgroundTexture,
									path
								)
							end
						end

						rootDescription:CreateRadio(name, IsEnabled, SetProxy)
					end
				end

				local function Set(_, value)
					if EssencesSaved.Settings.BackgroundTexture ~= value then
						EssencesSaved.Settings.BackgroundTexture = value
						Private.EventRegistry:TriggerEvent(Private.Enum.Events.SETTING_CHANGED, key, value)
					end
				end

				---@type LibEditModeDropdown
				return {
					name = Private.L.Settings.BackgroundTextureLabel,
					kind = Enum.EditModeSettingDisplayType.Dropdown,
					default = defaults.BackgroundTexture,
					desc = Private.L.Settings.BackgroundTextureTooltip,
					generator = Generator,
					set = Set,
				}
			end

			error(string.format("CreateSetting: no widget defined for key '%s'", key or "nil"))
		end

		LibEditMode:AddFrame(
			frame,
			function() end, -- position dragging not used; offsets are managed via settings sliders
			{ point = "CENTER", x = 0, y = 0 },
			addonName
		)

		local sel = LibEditMode.frameSelections[frame]
		-- sel:SetScript("OnMouseDown", nil)
		sel:SetScript("OnDragStart", nil)
		sel:SetScript("OnDragStop", nil)

		local displayOrder = Private.Settings.GetDisplayOrder()
		local defaults = Private.Settings.GetDefaultSettings()
		local settings = {}

		for i = 1, #displayOrder do
			table.insert(settings, CreateSetting(displayOrder[i], defaults))
		end

		LibEditMode:AddFrameSettings(frame, settings)
	end

	RegisterEvents()
end)
