---@type string, Essences
local addonName, Private = ...

table.insert(Private.LoginFnQueue, function()
	local LibEditMode = LibStub("LibEditMode")
	local LibSharedMedia = LibStub("LibSharedMedia-3.0")

	local devaSpecId = 1467
	local presSpecId = 1468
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
	frame.availableEssenceBursts = 0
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
	frame.colorEssenceBurst = HexStringToTable(EssencesSaved.Settings.EssenceBurstColor)

	function frame:IsSpender(spellId)
		return spellId == 356995 -- disintegrate
			or spellId == 357211 -- pyre
			or spellId == 364343 -- echo
			or spellId == 395160 -- eruption
	end

	function frame:IsEssenceBurst(spellId)
		return spellId == 359618 -- deva essence burst
			or spellId == 361519 -- explain this
			or spellId == 369299 -- pres essence burst
			or spellId == 392268 -- aug essence burst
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

	function frame:ToggleGlow(show)
		if not EssencesSaved.Settings.ShowGlow then
			glow:Hide()

			for i = 1, 6 do
				self:GetStatusBarAtIndex(i).Border
					:SetBackdropBorderColor(normalBorderR, normalBorderG, normalBorderB, normalBorderA)
			end

			return
		end

		if EssencesSaved.Settings.EssenceBurstIndicator == Private.Enum.EssenceBurstIndicator.Border then
			glow:Hide()

			local r, g, b, a = normalBorderR, normalBorderG, normalBorderB, normalBorderA

			if show then
				r, g, b, a =
					self.colorEssenceBurstBorder.r,
					self.colorEssenceBurstBorder.g,
					self.colorEssenceBurstBorder.b,
					self.colorEssenceBurstBorder.a
			end

			for i = 1, 6 do
				self:GetStatusBarAtIndex(i).Border:SetBackdropBorderColor(r, g, b, a)
			end

			return
		end

		glow:SetShown(show)
	end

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

		if EssencesSaved.Settings.UseColors then
			if currentPower == maxPower then
				r, g, b, a = self.colorCap.r, self.colorCap.g, self.colorCap.b, self.colorCap.a
			elseif currentPower >= maxPower - 1 then
				r, g, b, a = self.colorNearlyCap.r, self.colorNearlyCap.g, self.colorNearlyCap.b, self.colorNearlyCap.a
			elseif currentPower < spenderCost then
				a = self.availableEssenceBursts > 0 and 1 or 0.5
			end
		end

		if EssencesSaved.Settings.ChangeColorOnEssenceBurst and self.availableEssenceBursts > 0 then
			r, g, b, a =
				self.colorEssenceBurst.r,
				self.colorEssenceBurst.g,
				self.colorEssenceBurst.b,
				self.colorEssenceBurst.a
		end

		if (EssencesSaved.Settings.ShowCantCastOpacity or EssencesSaved.Settings.UseColors) and currentPower < spenderCost then
			a = self.availableEssenceBursts > 0 and 1 or 0.5
		end

		for i = 1, 6 do
			local statusBar = self:GetStatusBarAtIndex(i)
			local barR, barG, barB, barA = r, g, b, a

			if EssencesSaved.Settings.ShowRecharging and i == currentPower + 1 and i <= maxPower then
				local dark = 1 - EssencesSaved.Settings.RechargingDarkness
				barR, barG, barB = r * dark, g * dark, b * dark
			end

			statusBar:SetStatusBarColor(barR, barG, barB, barA)
			statusBar.Background:SetShown(EssencesSaved.Settings.ShowBackground)

			if EssencesSaved.Settings.ShowBackground then
				local bright = EssencesSaved.Settings.BackgroundBrightness
				statusBar.Background:SetVertexColor(r * bright, g * bright, b * bright, a)
			end
		end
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

	function frame:Relayout()
		local cdvWidth = parentFrame:GetWidth()

		if cdvWidth <= 2 then
			return
		end

		local maxPower = self:GetMaxPower()

		if maxPower == 0 then
			return
		end

		frame:SetSize(
			math.max(EssencesSaved.Settings.MinWidth, cdvWidth),
			EssencesSaved.Settings.BarHeight - 2
		)
		frame:ClearAllPoints()
		frame:SetPoint(
			"BOTTOM",
			parentFrame,
			"TOP",
			EssencesSaved.Settings.OffsetX,
			EssencesSaved.Settings.OffsetY
		)

		local widthToDistribute = math.floor(math.max(cdvWidth + 0.5, EssencesSaved.Settings.MinWidth))
		local totalBarSpace = widthToDistribute - (maxPower - 1) * EssencesSaved.Settings.Gap
		local individualBarWidth = math.floor(totalBarSpace / maxPower)
		local extraPixels = totalBarSpace % maxPower
		local currentPower = self:GetCurrentPower()

		for i = 1, 6 do
			local statusBar = self:GetStatusBarAtIndex(i)

			if i > maxPower then
				statusBar:Hide()
			else
				statusBar:ClearAllPoints()

				if i == 1 then
					statusBar:SetPoint("LEFT", self, "LEFT", 0, 0)
				else
					local previousStatusBar = self:GetStatusBarAtIndex(i - 1)
					statusBar:SetPoint("LEFT", previousStatusBar, "RIGHT", EssencesSaved.Settings.Gap, 0)
				end

				local width = individualBarWidth + (i <= extraPixels and 1 or 0)
				statusBar:SetSize(width, EssencesSaved.Settings.BarHeight)
				statusBar:SetMinMaxValues(0, 1)
				statusBar:SetValue(i <= currentPower and 1 or 0)
				statusBar:Show()
			end
		end

		self:UpdateBarColors(currentPower)
		self:Show()
	end

	function frame:CountActiveEssenceBursts()
		local active = 0


		for spellID, overlays in pairs(SpellActivationOverlayFrame.overlaysInUse) do
			if self:IsEssenceBurst(spellID) then
				for _, overlay in pairs(overlays) do
					if overlay:IsShown() then
						active = active + 1
					end
				end
			end
		end

		return active
	end

	local function RegisterEvents()
		local tracksEssenceBursts = EssencesSaved.Settings.ShowGlow
			or EssencesSaved.Settings.ShowCantCastOpacity
			or (EssencesSaved.Settings.UseColors and frame.specId ~= presSpecId)
			or EssencesSaved.Settings.ChangeColorOnEssenceBurst

		if tracksEssenceBursts and not C_CVar.GetCVarBool("displaySpellActivationOverlays") then
			print(
				string.format(
					"[%s] unable to show essence burst highlights as the cvar '%s' is disabled. Run '/console %s 1' to enable, then /reload.",
					addonName, "displaySpellActivationOverlays", "displaySpellActivationOverlays"
				)
			)

			tracksEssenceBursts = false
		end

		if tracksEssenceBursts then
			frame:RegisterEvent("SPELL_ACTIVATION_OVERLAY_SHOW")
			frame:RegisterEvent("SPELL_ACTIVATION_OVERLAY_HIDE")
		else
			frame:UnregisterEvent("SPELL_ACTIVATION_OVERLAY_SHOW")
			frame:UnregisterEvent("SPELL_ACTIVATION_OVERLAY_HIDE")
			frame.availableEssenceBursts = 0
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
		if
			key == Private.Settings.Keys.ShowGlow
			or key == Private.Settings.Keys.EssenceBurstIndicator
			or key == Private.Settings.Keys.ChangeColorOnEssenceBurst
			or key == Private.Settings.Keys.UseColors
			or key == Private.Settings.Keys.ShowCantCastOpacity
			or key == Private.Settings.Keys.ShowRecharging
		then
			RegisterEvents()
			frame:UpdateBarColors(frame:GetCurrentPower())
		elseif key == Private.Settings.Keys.EssenceBurstBorderColor then
			frame.colorEssenceBurstBorder = HexStringToTable(value)
			frame:ToggleGlow(frame.availableEssenceBursts > 0)
		elseif key == Private.Settings.Keys.EssenceBurstColor then
			frame.colorEssenceBurst = HexStringToTable(value)
			frame:UpdateBarColors(frame:GetCurrentPower())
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

	do
		local rechargeRate = 0.2
		local nextRechargeRateUpdate = 0

		-- called from OnUpdate, so throttled
		function frame:GetRechargeRate()
			local now = GetTime()

			if now < nextRechargeRateUpdate then
				return rechargeRate
			end

			nextRechargeRateUpdate = now + 0.5
			local info = C_Spell.GetSpellInfo(361227)
			rechargeRate = info and 1 / (info.castTime / 2000) or 0.2

			return rechargeRate
		end
	end

	local prevPower = 0
	local prevPartial = 0

	---@param self StatusBar
	---@param elapsed number
	local function OnUpdate(self, elapsed)
		local actual = frame:GetPartialPower()

		if actual > prevPartial then
			prevPartial = actual
		else
			actual = prevPartial
		end

		local smooth = math.min(1, self:GetValue() + elapsed * frame:GetRechargeRate())

		self:SetValue(math.max(smooth, actual))
	end

	function frame:RecountEssencesAfterOverlayHide()
		local nextEssenceBurstCount = self:CountActiveEssenceBursts()

		if self.availableEssenceBursts ~= nextEssenceBurstCount then
			self.availableEssenceBursts = nextEssenceBurstCount
			self:ToggleGlow(nextEssenceBurstCount > 0)
			self:UpdateBarColors(self:GetCurrentPower())
		end
	end

	-- pay cost upfront of this event which fires a bunch for no reason
	local RecountEssencesAfterOverlayHideClosure = GenerateClosure(frame.RecountEssencesAfterOverlayHide, frame)

	function frame:OnEvent(event, ...)
		if event == "UNIT_POWER_FREQUENT" then
			local unit, powerType = ...

			if powerType ~= "ESSENCE" then
				return
			end

			local currentPower = self:GetCurrentPower()
			local maxPower = self:GetMaxPower()

			if currentPower > prevPower then
				prevPartial = 0
			end

			prevPower = currentPower

			for i = 1, 6 do
				local statusBar = self:GetStatusBarAtIndex(i)

				if i == currentPower + 1 and i <= maxPower then
					statusBar:SetValue(math.max(self:GetPartialPower(), prevPartial))
					statusBar:SetScript("OnUpdate", OnUpdate)
				elseif i <= currentPower then
					statusBar:SetScript("OnUpdate", nil)
					statusBar:SetValue(1)
				else
					statusBar:SetScript("OnUpdate", nil)
					statusBar:SetValue(0)
				end
			end

			self:UpdateBarColors(currentPower)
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
				if self.availableEssenceBursts == 0 and self.imminentDestructionStacks > 0 then
					local imminentDestructionDiff = GetTime() - self.lastImminentDestructionStart

					if imminentDestructionDiff > 30 then
						self.imminentDestructionStacks = 0
					else
						self.imminentDestructionStacks = self.imminentDestructionStacks - 1
					end

					self:UpdateBarColors(self:GetCurrentPower())
				end
			end
		elseif event == "SPELL_ACTIVATION_OVERLAY_SHOW" then
			local spellId = ...

			if not self:IsEssenceBurst(spellId) then
				return
			end

			local nextEssenceBurstCount = self:CountActiveEssenceBursts()

			if nextEssenceBurstCount > 0 and self.availableEssenceBursts ~= nextEssenceBurstCount then
				self.availableEssenceBursts = nextEssenceBurstCount
				self:ToggleGlow(true)
				self:UpdateBarColors(self:GetCurrentPower())
			end
		elseif event == "SPELL_ACTIVATION_OVERLAY_HIDE" then
			local spellId = ...

			-- this should only fire when resetting all spell overlay glows but fires at random times regardless
			if spellId == nil then
				self:RecountEssencesAfterOverlayHide()
			elseif self:IsEssenceBurst(spellId) then
				-- delay briefly as by the time this executes, the overlay is still animating out.
				-- 0.2s is fast enough that you won't notice the delay
				C_Timer.After(0.2, RecountEssencesAfterOverlayHideClosure)
			end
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
				local nextWidth = parentFrame:GetWidth()


				if nextWidth == frame:GetWidth() then
					return
				end

				frame:SetSize(nextWidth, EssencesSaved.Settings.BarHeight - 2)

				frame:Relayout()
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

			if key == Private.Settings.Keys.ChangeColorOnEssenceBurst then
				local function Get(_)
					return EssencesSaved.Settings.ChangeColorOnEssenceBurst
				end

				local function Set(_, value)
					if EssencesSaved.Settings.ChangeColorOnEssenceBurst ~= value then
						EssencesSaved.Settings.ChangeColorOnEssenceBurst = value
						Private.EventRegistry:TriggerEvent(Private.Enum.Events.SETTING_CHANGED, key, value)
					end
				end

				return {
					name = Private.L.Settings.ChangeColorOnEssenceBurstLabel,
					kind = Enum.EditModeSettingDisplayType.Checkbox,
					default = defaults.ChangeColorOnEssenceBurst,
					desc = Private.L.Settings.ChangeColorOnEssenceBurstTooltip,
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

			if key == Private.Settings.Keys.EssenceBurstColor then
				local function Get(_)
					return CreateColorFromHexString(EssencesSaved.Settings.EssenceBurstColor)
				end

				local function Set(_, value)
					local hex = value:GenerateHexColor()
					if EssencesSaved.Settings.EssenceBurstColor ~= hex then
						EssencesSaved.Settings.EssenceBurstColor = hex
						Private.EventRegistry:TriggerEvent(Private.Enum.Events.SETTING_CHANGED, key, hex)
					end
				end

				return {
					name = Private.L.Settings.EssenceBurstColorLabel,
					kind = LibEditMode.SettingType.ColorPicker,
					default = CreateColorFromHexString(defaults.EssenceBurstColor),
					desc = Private.L.Settings.EssenceBurstColorTooltip,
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
