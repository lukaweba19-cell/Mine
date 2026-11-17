local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")

local player = Players.LocalPlayer

local function resolveRaknet()
	local found = nil
	pcall(function() found = raknet end)
	if type(found) ~= "table" then pcall(function() found = Raknet end) end
	if type(found) ~= "table" then pcall(function() found = RakNet end) end
	if type(found) ~= "table" then
		pcall(function()
			local g = getgenv and getgenv()
			if type(g) == "table" then found = g.raknet or g.Raknet or g.RakNet end
		end)
	end
	if type(found) ~= "table" then
		pcall(function() found = _G.raknet or _G.Raknet or _G.RakNet end)
	end
	return type(found) == "table" and found or nil
end

local function readEnabled(lib)
	lib = lib or resolveRaknet()
	if not lib then return nil end
	local fn = lib.is_enabled or lib.isEnabled or lib.IsEnabled
	if type(fn) ~= "function" then return nil end
	local ok, res = pcall(fn)
	if not ok then ok, res = pcall(function() return fn(lib) end) end
	if ok then return res and true or false end
	return nil
end

local function invokeDesync(lib, state)
	lib = lib or resolveRaknet()
	if not lib then return false end
	local fn = lib.desync or lib.Desync
	if type(fn) ~= "function" then return false end
	if pcall(function() fn(state) end) then return true end
	if pcall(function() fn(lib, state) end) then return true end
	if state and pcall(function() fn() end) then return true end
	return false
end

local function rootPart(char)
	char = char or player.Character
	if not char then return nil end
	return char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso")
end

local S = {
	on = false,
	wantOn = false,
	mode = "none",
	anchorCF = nil,
	holdConn = nil,
	reapplying = false,
	lastFix = 0,
	lastPos = nil,
	lastClock = 0,
	snapStuds = 12,
	checkEvery = 0.15,
	acc = 0,
	realChar = nil,
	fakeChar = nil,
	fakeConns = {},
	animTracks = {},
	hideReal = true,
	speed = 16,
	lastMethod = 1,
	flyActive = false,
	ghostChar = nil,
	floatOn = false,
	floatPart = nil,
	floatOrig = nil,
	floatConn = nil,
}

local gui, btn, statusLbl, flyBtn, s_speedRow, s_speedLbl, floatBtn



local function paint()
	if not btn then return end
	if S.on then
		local tag = (S.mode == "raknet") and "method 1" or (S.mode == "clone") and "method 2" or "ON"
		btn.BackgroundColor3 = Color3.fromRGB(180, 40, 50)
		if statusLbl then
			statusLbl.Text = "using " .. tag
			statusLbl.TextColor3 = Color3.fromRGB(255, 120, 120)
		end
	else
		btn.BackgroundColor3 = Color3.fromRGB(40, 40, 50)
		if statusLbl then
			statusLbl.Text = "OFF"
			statusLbl.TextColor3 = Color3.fromRGB(200, 200, 210)
		end
		S.flyActive = false
	end
	btn.Text = "DS"
	if flyBtn then
		local showFly = S.on and S.mode == "clone"
		flyBtn.Visible = showFly
		if showFly then
			flyBtn.Text = S.flyActive and "FLY ON" or "FLY"
			flyBtn.BackgroundColor3 = S.flyActive and Color3.fromRGB(180, 40, 50) or Color3.fromRGB(40, 40, 50)
		end
	end
	if s_speedRow then
		s_speedRow.Visible = S.on and S.mode == "clone"
		if s_speedLbl then
			s_speedLbl.Text = tostring(math.floor(S.speed + 0.5))
		end
	end
	if floatBtn then
		local show = S.on and S.mode == "clone"
		floatBtn.Visible = show
		if show then
			floatBtn.Text = S.floatOn and "FLOAT ON" or "FLOAT"
			floatBtn.BackgroundColor3 = S.floatOn and Color3.fromRGB(40, 120, 180) or Color3.fromRGB(40, 40, 50)
		end
	end
end

local function clearClone()
	for _, c in ipairs(S.fakeConns) do pcall(function() c:Disconnect() end) end
	S.fakeConns = {}
	for _, t in pairs(S.animTracks) do pcall(function() t:Stop(0) end) end
	S.animTracks = {}
	if S.fakeChar then
		pcall(function() S.fakeChar:Destroy() end)
		S.fakeChar = nil
	end
	if S.realChar then
		for _, v in ipairs(S.realChar:GetDescendants()) do
			if v:IsA("BasePart") then
				pcall(function() v.CanCollide = true end)
			end
		end
		local hrp = rootPart(S.realChar)
		if hrp then
			pcall(function()
				hrp.Anchored = false
				hrp.CanCollide = true
			end)
		end
		pcall(function()
			local hum = S.realChar:FindFirstChildOfClass("Humanoid")
			if hum and workspace.CurrentCamera then
				workspace.CurrentCamera.CameraSubject = hum
			end
		end)
	end
	S.realChar = nil
end


local function clearGhost()
	if S.ghostChar then
		pcall(function() S.ghostChar:Destroy() end)
		S.ghostChar = nil
	end
end

local function spawnGhost(atCF)
	clearGhost()
	local real = player.Character
	if not real or not atCF then return end
	pcall(function() real.Archivable = true end)
	local ok, ghost = pcall(function() return real:Clone() end)
	if not ok or not ghost then return end
	ghost.Name = "DesyncGhost"
	for _, v in ipairs(ghost:GetDescendants()) do
		if v:IsA("BaseScript") or v:IsA("LocalScript") or v:IsA("Script") then
			pcall(function() v:Destroy() end)
		elseif v:IsA("BasePart") then
			v.Anchored = true
			v.CanCollide = false
			v.CanQuery = false
			v.CanTouch = false
			v.Massless = true
			if v.Name == "HumanoidRootPart" then
				v.Transparency = 1
			else
				-- slight ghost look
				if v.Transparency < 1 then
					v.Transparency = math.clamp(v.Transparency + 0.35, 0, 0.85)
				end
				pcall(function()
					v.Color = Color3.new(
						math.clamp(v.Color.R * 0.7 + 0.15, 0, 1),
						math.clamp(v.Color.G * 0.7 + 0.2, 0, 1),
						math.clamp(v.Color.B * 0.7 + 0.35, 0, 1)
					)
				end)
			end
		elseif v:IsA("Decal") or v:IsA("Texture") then
			pcall(function() v.Transparency = math.clamp(v.Transparency + 0.35, 0, 0.9) end)
		elseif v:IsA("Humanoid") then
			v.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			v.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
			pcall(function() v.PlatformStand = true end)
		end
	end
	-- strip tools/acc so it stays static
	for _, v in ipairs(ghost:GetChildren()) do
		if v:IsA("Tool") or v:IsA("LocalScript") then
			pcall(function() v:Destroy() end)
		end
	end
	ghost.Parent = workspace
	local gRoot = ghost:FindFirstChild("HumanoidRootPart") or ghost:FindFirstChild("Torso")
	if gRoot then
		pcall(function() ghost:PivotTo(atCF) end)
	end
	S.ghostChar = ghost
end

local function startClone(anchorCF)
	clearClone()
	local real = player.Character
	local hrp = rootPart(real)
	if not real or not hrp then return false end
	S.realChar = real
	S.anchorCF = anchorCF or hrp.CFrame
	S.flyActive = false
	real.Archivable = true
	local fake = real:Clone()
	fake.Name = "DesyncClone"
	fake.Parent = workspace
	S.fakeChar = fake
	for _, v in ipairs(fake:GetDescendants()) do
		if v:IsA("LocalScript") or v:IsA("Script") then pcall(function() v:Destroy() end) end
		if v:IsA("BasePart") then
			v.Anchored = false
			v.CanCollide = (v.Name == "HumanoidRootPart")
			v.Massless = true
			pcall(function()
				v.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.3, 0.5)
			end)
			if v.Name == "HumanoidRootPart" then v.Transparency = 1 end
		end
	end
	-- Real body stays visible at freeze spot so you can SEE server TPs and the snap-back.
	-- Camera still follows the clone you control.
	pcall(function()
		hrp.CFrame = S.anchorCF
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero
		hrp.Anchored = true
		hrp.CanCollide = false
	end)
	for _, v in ipairs(real:GetDescendants()) do
		if v:IsA("BasePart") and v ~= hrp then
			pcall(function() v.CanCollide = false end)
		end
	end
	local fakeHum = fake:FindFirstChildOfClass("Humanoid")
	local fakeRoot = rootPart(fake)
	if not fakeHum or not fakeRoot then
		clearClone()
		return false
	end
	pcall(function()
		fakeRoot.CFrame = S.anchorCF
		workspace.CurrentCamera.CameraSubject = fakeHum
	end)
	local function loadAnim(id)
		local a = Instance.new("Animation")
		a.AnimationId = id
		return fakeHum:LoadAnimation(a)
	end
	pcall(function()
		S.animTracks.Idle = loadAnim("rbxassetid://507766388")
		S.animTracks.Walk = loadAnim("rbxassetid://507777826")
		S.animTracks.Fall = loadAnim("rbxassetid://507767968")
		if S.animTracks.Idle then S.animTracks.Idle:Play() end
	end)
	local function stopAnims()
		for _, t in pairs(S.animTracks) do
			pcall(function() if t.IsPlaying then t:Stop(0.1) end end)
		end
	end
	local Controls = nil
	pcall(function()
		local pm = require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule"))
		Controls = pm:GetControls()
	end)
	local conn = RunService.RenderStepped:Connect(function()
		if not S.on or S.mode ~= "clone" then return end
		if not fakeRoot or not fakeRoot.Parent or not fakeHum then return end
		local spd = S.speed
		pcall(function() fakeHum.WalkSpeed = spd end)
		local input = Vector3.zero
		if Controls then
			input = Controls:GetMoveVector()
		else
			if UIS:IsKeyDown(Enum.KeyCode.W) then input = input + Vector3.new(0, 0, -1) end
			if UIS:IsKeyDown(Enum.KeyCode.S) then input = input + Vector3.new(0, 0, 1) end
			if UIS:IsKeyDown(Enum.KeyCode.A) then input = input + Vector3.new(-1, 0, 0) end
			if UIS:IsKeyDown(Enum.KeyCode.D) then input = input + Vector3.new(1, 0, 0) end
		end
		local cam = workspace.CurrentCamera
		if not cam then return end
		if S.flyActive then
			pcall(function()
				fakeHum.PlatformStand = true
				fakeHum.AutoRotate = false
			end)
			-- kill angular spin
			pcall(function()
				fakeRoot.AssemblyAngularVelocity = Vector3.zero
			end)
			local move3D = (cam.CFrame.RightVector * input.X) + (cam.CFrame.LookVector * -input.Z)
			local bv = fakeRoot:FindFirstChild("FlyVelocity")
			if not bv then
				bv = Instance.new("BodyVelocity")
				bv.Name = "FlyVelocity"
				bv.MaxForce = Vector3.new(1e5, 1e5, 1e5)
				bv.P = 1250
				bv.Parent = fakeRoot
			end
			-- gyro locks upright + faces camera look (no tumbling)
			local bg = fakeRoot:FindFirstChild("FlyGyro")
			if not bg then
				bg = Instance.new("BodyGyro")
				bg.Name = "FlyGyro"
				bg.MaxTorque = Vector3.new(1e5, 1e5, 1e5)
				bg.P = 3e4
				bg.D = 500
				bg.Parent = fakeRoot
			end
			local look = cam.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			if flat.Magnitude < 0.05 then
				flat = Vector3.new(fakeRoot.CFrame.LookVector.X, 0, fakeRoot.CFrame.LookVector.Z)
			end
			if flat.Magnitude > 0.05 then
				bg.CFrame = CFrame.lookAt(fakeRoot.Position, fakeRoot.Position + flat.Unit)
			end
			if move3D.Magnitude > 0.05 then
				bv.Velocity = move3D.Unit * spd
				if S.animTracks.Fall and not S.animTracks.Fall.IsPlaying then
					stopAnims()
					pcall(function() S.animTracks.Fall:Play(0.1) end)
				end
			else
				bv.Velocity = Vector3.zero
				if S.animTracks.Idle and not S.animTracks.Idle.IsPlaying then
					stopAnims()
					pcall(function() S.animTracks.Idle:Play(0.1) end)
				end
			end
		else
			pcall(function()
				fakeHum.PlatformStand = false
				fakeHum.AutoRotate = true
			end)
			local bv = fakeRoot:FindFirstChild("FlyVelocity")
			if bv then pcall(function() bv:Destroy() end) end
			local bg = fakeRoot:FindFirstChild("FlyGyro")
			if bg then pcall(function() bg:Destroy() end) end
			local finalDir = (cam.CFrame.RightVector * input.X) + (cam.CFrame.LookVector * -input.Z)
			finalDir = Vector3.new(finalDir.X, 0, finalDir.Z)
			if finalDir.Magnitude > 0.05 then
				pcall(function() fakeHum:Move(finalDir.Unit, false) end)
				if S.animTracks.Walk and not S.animTracks.Walk.IsPlaying then
					stopAnims()
					pcall(function() S.animTracks.Walk:Play(0.1) end)
				end
			else
				pcall(function() fakeHum:Move(Vector3.zero, false) end)
				if S.animTracks.Idle and not S.animTracks.Idle.IsPlaying then
					stopAnims()
					pcall(function() S.animTracks.Idle:Play(0.1) end)
				end
			end
		end
		-- force real body on freeze every frame (fights server TPs)
		local realRoot = rootPart(S.realChar) or rootPart(player.Character)
		if realRoot and S.anchorCF then
			local dist = (realRoot.Position - S.anchorCF.Position).Magnitude
			pcall(function()
				realRoot.Anchored = true
				realRoot.AssemblyLinearVelocity = Vector3.zero
				realRoot.AssemblyAngularVelocity = Vector3.zero
				if dist > 0.2 then
					realRoot.CFrame = S.anchorCF
					if dist > 5 then
						print("[DS] real body snapped back dist=", string.format("%.1f", dist))
					end
				end
			end)
		end
	end)
	table.insert(S.fakeConns, conn)
	pcall(function()
		table.insert(S.fakeConns, UIS.JumpRequest:Connect(function()
			if not S.on or S.mode ~= "clone" or S.flyActive then return end
			if not fakeHum then return end
			pcall(function()
				fakeHum.UseJumpPower = true
				fakeHum.JumpPower = 50
				fakeHum.Jump = true
			end)
		end))
	end)
	S.mode = "clone"
	return true
end

local function stopHold()
	if S.holdConn then
		pcall(function() S.holdConn:Disconnect() end)
		S.holdConn = nil
	end
	S.lastPos = nil
	S.lastClock = 0
	S.acc = 0
end

local function reapply()
	if S.reapplying then return end
	local now = os.clock()
	if now - S.lastFix < 0.5 then return end
	S.lastFix = now
	S.reapplying = true
	task.spawn(function()
		print("[DS] reapply", S.mode)

		if S.mode == "raknet" then
			local hrp = rootPart()
			if not hrp or not S.anchorCF then
				S.reapplying = false
				return
			end
			-- client position right now (after the server TP)
			local whereIWas = hrp.CFrame
			-- 1) freeze at original desync spot
			pcall(function()
				hrp.AssemblyLinearVelocity = Vector3.zero
				hrp.AssemblyAngularVelocity = Vector3.zero
				hrp.CFrame = S.anchorCF
			end)
			task.wait(0.06)
			-- 2) re-run method 1
			invokeDesync(resolveRaknet(), true)
			task.wait(0.1)
			-- 3) ghost stays on anchor
			spawnGhost(S.anchorCF)
			-- 4) return client to where they were
			hrp = rootPart()
			if hrp then
				pcall(function()
					hrp.CFrame = whereIWas
					hrp.AssemblyLinearVelocity = Vector3.zero
					hrp.AssemblyAngularVelocity = Vector3.zero
				end)
				S.lastPos = hrp.Position
				S.lastClock = os.clock()
			end

		elseif S.mode == "clone" then
			local realRoot = rootPart(S.realChar)
			local fakeRoot = S.fakeChar and rootPart(S.fakeChar)
			local whereIWas = (fakeRoot and fakeRoot.CFrame) or S.anchorCF
			-- hard pin real at freeze (this is what others must see)
			if not realRoot then
				realRoot = rootPart(player.Character)
				S.realChar = player.Character
			end
			if realRoot and S.anchorCF then
				for _ = 1, 5 do
					pcall(function()
						realRoot.Anchored = true
						realRoot.AssemblyLinearVelocity = Vector3.zero
						realRoot.AssemblyAngularVelocity = Vector3.zero
						realRoot.CFrame = S.anchorCF
					end)
					task.wait(0.03)
				end
			end
			if not (S.fakeChar and S.fakeChar.Parent) then
				startClone(S.anchorCF)
			end
			fakeRoot = S.fakeChar and rootPart(S.fakeChar)
			if fakeRoot and whereIWas then
				pcall(function()
					fakeRoot.CFrame = whereIWas
					fakeRoot.AssemblyLinearVelocity = Vector3.zero
				end)
			end
			pcall(function()
				local fh = S.fakeChar and S.fakeChar:FindFirstChildOfClass("Humanoid")
				if fh and workspace.CurrentCamera then
					workspace.CurrentCamera.CameraSubject = fh
				end
			end)
		end

		S.reapplying = false
	end)
end

local function startHold()
	stopHold()
	local h0 = rootPart()
	if S.mode == "clone" then
		local fr = S.fakeChar and rootPart(S.fakeChar)
		if fr then
			S.lastPos = fr.Position
		elseif h0 then
			S.lastPos = h0.Position
		end
	elseif h0 then
		S.lastPos = h0.Position
	end
	S.lastClock = os.clock()
	S.holdConn = RunService.Heartbeat:Connect(function(dt)
		if not S.on or S.reapplying then return end
		S.acc = S.acc + dt
		if S.acc < S.checkEvery then return end
		S.acc = 0
		local now = os.clock()

		if S.mode == "clone" then
			local realRoot = rootPart(S.realChar)
			if realRoot and S.anchorCF then
				local dist = (realRoot.Position - S.anchorCF.Position).Magnitude
				if dist > 2.5 or not realRoot.Anchored then
					reapply()
				end
			elseif S.anchorCF then
				-- real missing / replaced — try reapply
				reapply()
			end
			return
		end

		-- method 1: detect sudden server teleports / corrections
		local hrp = rootPart()
		if not hrp then return end
		local pos = hrp.Position
		if S.lastPos then
			local jump = (pos - S.lastPos).Magnitude
			local elapsed = math.max(now - S.lastClock, 1 / 120)
			local vel = Vector3.zero
			pcall(function() vel = hrp.AssemblyLinearVelocity end)
			local expectedJump = vel.Magnitude * elapsed + 4
			-- big instant move that velocity cannot explain = server snap/TP
			if jump > math.max(S.snapStuds, expectedJump) and (now - S.lastFix) > 0.55 then
				print("[DS] snap jump=", string.format("%.1f", jump))
				S.lastPos = pos
				S.lastClock = now
				reapply()
				return
			end
		end
		S.lastPos = pos
		S.lastClock = now
	end)
end

-- method: 1 = raknet, 2 = clone. No auto-detect (server accepts client moves either way).
local function enable(method, keepAnchor)
	local hrp = rootPart()
	if not hrp then return false, "no character" end
	if not (keepAnchor and S.anchorCF) then
		S.anchorCF = hrp.CFrame
	end
	S.wantOn = true
	method = tonumber(method) or 1

	if method == 1 then
		local lib = resolveRaknet()
		if lib and invokeDesync(lib, true) then
			task.wait(0.08)
			print("[DS] is_enabled=", tostring(readEnabled(lib)))
			print("[DS] using method 1")
			S.mode = "raknet"
			S.lastMethod = 1
			S.on = true
			spawnGhost(S.anchorCF)
			startHold()
			S.lastPos = hrp.Position
			S.lastClock = os.clock()
			paint()
			return true, "raknet"
		end
		print("[DS] method 1 failed to start")
		S.wantOn = false
		S.anchorCF = nil
		paint()
		return false, "failed"
	end

	print("[DS] using method 2")
	S.lastMethod = 2
	local clientReturn = hrp.CFrame
	if startClone(S.anchorCF) then
		S.on = true
		startHold()
		local fakeRoot = S.fakeChar and rootPart(S.fakeChar)
		if fakeRoot then
			pcall(function() fakeRoot.CFrame = clientReturn end)
		end
		paint()
		return true, "clone"
	end
	S.on = false
	S.mode = "none"
	S.wantOn = false
	paint()
	return false, "failed"
end

local function disable(userOff)
	stopHold()
	floatStop()
	clearGhost()
	if S.mode == "raknet" then
		invokeDesync(resolveRaknet(), false)
	elseif S.mode == "clone" then
		local fakeRoot = S.fakeChar and rootPart(S.fakeChar)
		local lastCF = fakeRoot and fakeRoot.CFrame or S.anchorCF
		clearClone()
		local hrp = rootPart()
		if hrp and lastCF then
			pcall(function()
				hrp.Anchored = false
				hrp.CFrame = lastCF
			end)
		end
	end
	S.on = false
	S.mode = "none"
	if userOff then
		S.wantOn = false
		S.anchorCF = nil
	end
	print("[DS] off")
	paint()
end

local pickerGui = nil

local function closePicker()
	if pickerGui then
		pcall(function() pickerGui:Destroy() end)
		pickerGui = nil
	end
end

local function openPicker()
	closePicker()
	local pg = player:FindFirstChild("PlayerGui") or player:WaitForChild("PlayerGui")
	pickerGui = Instance.new("ScreenGui")
	pickerGui.Name = "DSMethodPicker"
	pickerGui.ResetOnSpawn = false
	pickerGui.IgnoreGuiInset = true
	pickerGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	pickerGui.DisplayOrder = 100
	pickerGui.Parent = pg

	local dim = Instance.new("TextButton")
	dim.Size = UDim2.new(1, 0, 1, 0)
	dim.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	dim.BackgroundTransparency = 0.45
	dim.Text = ""
	dim.AutoButtonColor = false
	dim.Parent = pickerGui
	dim.MouseButton1Click:Connect(closePicker)

	local card = Instance.new("Frame")
	card.Size = UDim2.new(0, 280, 0, 268)
	card.Position = UDim2.new(0.5, 0, 0.5, 0)
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.BackgroundColor3 = Color3.fromRGB(22, 22, 30)
	card.Parent = pickerGui
	Instance.new("UICorner", card).CornerRadius = UDim.new(0, 12)
	local stroke = Instance.new("UIStroke", card)
	stroke.Color = Color3.fromRGB(80, 80, 100)
	stroke.Thickness = 1

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -16, 0, 28)
	title.Position = UDim2.new(0, 8, 0, 8)
	title.BackgroundTransparency = 1
	title.Text = "Choose desync method"
	title.TextColor3 = Color3.fromRGB(240, 240, 250)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 16
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = card

	local note = Instance.new("TextLabel")
	note.Size = UDim2.new(1, -16, 0, 36)
	note.Position = UDim2.new(0, 8, 0, 36)
	note.BackgroundTransparency = 1
	note.Text = "Pick a method. How each works is under the buttons."
	note.TextColor3 = Color3.fromRGB(160, 160, 175)
	note.Font = Enum.Font.Gotham
	note.TextSize = 11
	note.TextWrapped = true
	note.TextXAlignment = Enum.TextXAlignment.Left
	note.TextYAlignment = Enum.TextYAlignment.Top
	note.Parent = card

	local function makeMethodBtn(y, label, sub, method)
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(1, -16, 0, 72)
		b.Position = UDim2.new(0, 8, 0, y)
		b.BackgroundColor3 = Color3.fromRGB(36, 36, 48)
		b.AutoButtonColor = true
		b.Text = ""
		b.Parent = card
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
		local t = Instance.new("TextLabel")
		t.Size = UDim2.new(1, -12, 0, 20)
		t.Position = UDim2.new(0, 10, 0, 8)
		t.BackgroundTransparency = 1
		t.Text = label
		t.TextColor3 = Color3.fromRGB(255, 255, 255)
		t.Font = Enum.Font.GothamBold
		t.TextSize = 14
		t.TextXAlignment = Enum.TextXAlignment.Left
		t.Parent = b
		local d = Instance.new("TextLabel")
		d.Size = UDim2.new(1, -12, 0, 40)
		d.Position = UDim2.new(0, 10, 0, 28)
		d.BackgroundTransparency = 1
		d.Text = sub
		d.TextColor3 = Color3.fromRGB(170, 170, 185)
		d.Font = Enum.Font.Gotham
		d.TextSize = 11
		d.TextWrapped = true
		d.TextXAlignment = Enum.TextXAlignment.Left
		d.TextYAlignment = Enum.TextYAlignment.Top
		d.Parent = b
		b.MouseButton1Click:Connect(function()
			closePicker()
			enable(method, false)
			paint()
		end)
		return b
	end

	makeMethodBtn(78, "Method 1 — Raknet", "Newer / certain games only. Freezes your server position at the spot you enable; you move freely on your screen.", 1)
	makeMethodBtn(158, "Method 2 — Clone", "Works in all games. Pins your real body at the freeze spot and lets you control a local copy.", 2)

	local cancel = Instance.new("TextButton")
	cancel.Size = UDim2.new(1, -16, 0, 28)
	cancel.Position = UDim2.new(0, 8, 1, -36)
	cancel.BackgroundColor3 = Color3.fromRGB(50, 50, 60)
	cancel.Text = "Cancel"
	cancel.TextColor3 = Color3.fromRGB(200, 200, 210)
	cancel.Font = Enum.Font.GothamBold
	cancel.TextSize = 13
	cancel.Parent = card
	Instance.new("UICorner", cancel).CornerRadius = UDim.new(0, 6)
	cancel.MouseButton1Click:Connect(closePicker)
end

local function toggle()
	if S.on or S.wantOn then
		disable(true)
		closePicker()
		return false
	end
	openPicker()
	return nil
end

local function onRespawn(char)
	if not S.wantOn or not S.anchorCF then return end
	if S.reapplying then return end
	S.reapplying = true
	task.spawn(function()
		local hrp = char:WaitForChild("HumanoidRootPart", 8)
		if not hrp then
			S.reapplying = false
			return
		end
		task.wait(0.35)
		hrp = rootPart(char)
		if not hrp or not S.wantOn or not S.anchorCF then
			S.reapplying = false
			return
		end
		local whereIWas = hrp.CFrame
		pcall(function()
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.CFrame = S.anchorCF
		end)
		task.wait(0.06)
		enable(S.lastMethod or 1, true)
		task.wait(0.08)
		hrp = rootPart()
		if hrp then
			pcall(function()
				hrp.CFrame = whereIWas
				hrp.AssemblyLinearVelocity = Vector3.zero
			end)
			S.lastPos = hrp.Position
			S.lastClock = os.clock()
		end
		S.reapplying = false
		paint()
	end)
end


local function floatRelease()
	local part = S.floatPart
	local orig = S.floatOrig
	S.floatPart = nil
	S.floatOrig = nil
	if part and part.Parent and orig then
		pcall(function()
			part.Anchored = orig.anchored
			part.CanCollide = orig.collide
			if orig.cf then part.CFrame = orig.cf end
		end)
	end
end

local function floatIsClaimable(part)
	if not part or not part:IsA("BasePart") then return false end
	if part.Anchored then return false end
	if not part:IsDescendantOf(workspace) then return false end
	if part.Name == "HumanoidRootPart" or part.Name == "Handle" then return false end
	if part:IsDescendantOf(player.Character or nil) then return false end
	if S.fakeChar and part:IsDescendantOf(S.fakeChar) then return false end
	if S.ghostChar and part:IsDescendantOf(S.ghostChar) then return false end
	if S.realChar and part:IsDescendantOf(S.realChar) then return false end
	if part:FindFirstAncestorOfClass("Tool") or part:FindFirstAncestorOfClass("Accessory") then return false end
	local par = part.Parent
	if par and (par:FindFirstChildOfClass("Humanoid") or par:FindFirstChild("Head")) then return false end
	return true
end

local function floatAim()
	local cam = workspace.CurrentCamera
	if not cam then return nil end
	local pos = UIS:GetMouseLocation()
	local ray = cam:ViewportPointToRay(pos.X, pos.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = {}
	if player.Character then table.insert(ignore, player.Character) end
	if S.fakeChar then table.insert(ignore, S.fakeChar) end
	if S.ghostChar then table.insert(ignore, S.ghostChar) end
	if S.floatTool then table.insert(ignore, S.floatTool) end
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 800, params)
	return hit and hit.Instance or nil
end

local function floatWandEquipped()
	local tool = S.floatTool
	if not tool or not tool.Parent then return false end
	-- equipped if parented under Character (real) — backpack means not equipped
	local char = player.Character
	if char and tool.Parent == char then return true end
	-- method 2: also treat equipped if under clone
	if S.fakeChar and tool.Parent == S.fakeChar then return true end
	return false
end

local function floatPick()
	if not (S.on and S.mode == "clone" and S.floatOn) then return end
	if not floatWandEquipped() then
		print("[DS] float: equip the Float Wand first")
		return
	end
	local part = floatAim()
	if not floatIsClaimable(part) then
		print("[DS] float: not claimable")
		return
	end
	floatRelease()
	pcall(function()
		if typeof(part.SetNetworkOwner) == "function" then
			part:SetNetworkOwner(player)
		end
	end)
	S.floatOrig = {
		anchored = part.Anchored,
		collide = part.CanCollide,
		cf = part.CFrame,
	}
	S.floatPart = part
	pcall(function()
		part.Anchored = true
		part.CanCollide = true
	end)
	print("[DS] float claimed", part.Name)
end

local function floatDestroyTool()
	if S.floatTool then
		pcall(function() S.floatTool:Destroy() end)
		S.floatTool = nil
	end
	-- clean any leftover
	pcall(function()
		local bp = player:FindFirstChildOfClass("Backpack")
		if bp then
			local t = bp:FindFirstChild("Float Wand")
			if t then t:Destroy() end
		end
		local ch = player.Character
		if ch then
			local t = ch:FindFirstChild("Float Wand")
			if t then t:Destroy() end
		end
		if S.fakeChar then
			local t = S.fakeChar:FindFirstChild("Float Wand")
			if t then t:Destroy() end
		end
	end)
end

local function floatGiveTool()
	floatDestroyTool()
	local tool = Instance.new("Tool")
	tool.Name = "Float Wand"
	tool.RequiresHandle = true
	tool.CanBeDropped = false
	tool.ManualActivationOnly = false
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.3, 0.3, 3)
	handle.Color = Color3.fromRGB(80, 160, 255)
	handle.Material = Enum.Material.Neon
	handle.CanCollide = false
	handle.Massless = true
	handle.Parent = tool
	local tip = Instance.new("Part")
	tip.Name = "Tip"
	tip.Size = Vector3.new(0.5, 0.5, 0.5)
	tip.Color = Color3.fromRGB(255, 220, 80)
	tip.Material = Enum.Material.Neon
	tip.CanCollide = false
	tip.Massless = true
	tip.Parent = tool
	local w = Instance.new("WeldConstraint")
	w.Part0 = handle
	w.Part1 = tip
	w.Parent = handle
	tip.CFrame = handle.CFrame * CFrame.new(0, 0, -1.6)
	tool.Activated:Connect(function()
		floatPick()
	end)
	-- put in backpack so user equips from inventory
	local bp = player:FindFirstChildOfClass("Backpack") or player:WaitForChild("Backpack", 3)
	if bp then
		tool.Parent = bp
	else
		tool.Parent = player.Character
	end
	S.floatTool = tool
	print("[DS] Float Wand added to backpack — equip it, then click parts")
end

local function floatStart()
	if S.floatConn then
		pcall(function() S.floatConn:Disconnect() end)
		S.floatConn = nil
	end
	floatGiveTool()
	S.floatConn = RunService.RenderStepped:Connect(function()
		if not (S.on and S.mode == "clone" and S.floatOn) then return end
		local part = S.floatPart
		if not part or not part.Parent then
			S.floatPart = nil
			return
		end
		local fakeRoot = S.fakeChar and rootPart(S.fakeChar)
		if not fakeRoot then return end
		local half = part.Size.Y * 0.5
		local target = fakeRoot.CFrame * CFrame.new(0, -3 - half, 0)
		pcall(function()
			part.Anchored = true
			part.CFrame = target
		end)
	end)
end

local function floatStop()
	if S.floatConn then
		pcall(function() S.floatConn:Disconnect() end)
		S.floatConn = nil
	end
	floatRelease()
	floatDestroyTool()
	S.floatOn = false
end

local function buildGui()
	local pg = player:WaitForChild("PlayerGui")
	local old = pg:FindFirstChild("MobileDesyncButton")
	if old then old:Destroy() end

	gui = Instance.new("ScreenGui")
	gui.Name = "MobileDesyncButton"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = pg

	local wrap = Instance.new("Frame")
	wrap.Name = "Wrap"
	wrap.Size = UDim2.new(0, 72, 0, 78)
	wrap.Position = UDim2.new(1, -84, 0, 8)
	wrap.BackgroundTransparency = 1
	wrap.Parent = gui

	btn = Instance.new("TextButton")
	btn.Name = "DS"
	btn.Size = UDim2.new(0, 56, 0, 56)
	btn.Position = UDim2.new(0.5, 0, 0, 0)
	btn.AnchorPoint = Vector2.new(0.5, 0)
	btn.BackgroundColor3 = Color3.fromRGB(40, 40, 50)
	btn.Text = "DS"
	btn.TextColor3 = Color3.fromRGB(255, 255, 255)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 18
	btn.AutoButtonColor = true
	btn.Parent = wrap
	Instance.new("UICorner", btn).CornerRadius = UDim.new(1, 0)
	local stroke = Instance.new("UIStroke", btn)
	stroke.Thickness = 2
	stroke.Color = Color3.fromRGB(0, 0, 0)

	statusLbl = Instance.new("TextLabel")
	statusLbl.Name = "Status"
	statusLbl.Size = UDim2.new(1, 0, 0, 18)
	statusLbl.Position = UDim2.new(0.5, 0, 0, 58)
	statusLbl.AnchorPoint = Vector2.new(0.5, 0)
	statusLbl.BackgroundTransparency = 1
	statusLbl.Text = "OFF"
	statusLbl.TextColor3 = Color3.fromRGB(200, 200, 210)
	statusLbl.Font = Enum.Font.GothamBold
	statusLbl.TextSize = 11
	statusLbl.TextXAlignment = Enum.TextXAlignment.Center
	statusLbl.TextYAlignment = Enum.TextYAlignment.Top
	statusLbl.Parent = wrap

	flyBtn = Instance.new("TextButton")
	flyBtn.Name = "Fly"
	flyBtn.Size = UDim2.new(0, 56, 0, 26)
	flyBtn.Position = UDim2.new(0.5, 0, 0, 78)
	flyBtn.AnchorPoint = Vector2.new(0.5, 0)
	flyBtn.BackgroundColor3 = Color3.fromRGB(40, 40, 50)
	flyBtn.Text = "FLY"
	flyBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	flyBtn.Font = Enum.Font.GothamBold
	flyBtn.TextSize = 12
	flyBtn.Visible = false
	flyBtn.Parent = wrap
	Instance.new("UICorner", flyBtn).CornerRadius = UDim.new(0, 8)
	flyBtn.MouseButton1Click:Connect(function()
		if not (S.on and S.mode == "clone") then return end
		S.flyActive = not S.flyActive
		paint()
	end)

	local speedRow = Instance.new("Frame")
	speedRow.Name = "SpeedRow"
	speedRow.Size = UDim2.new(0, 72, 0, 24)
	speedRow.Position = UDim2.new(0.5, 0, 0, 108)
	speedRow.AnchorPoint = Vector2.new(0.5, 0)
	speedRow.BackgroundTransparency = 1
	speedRow.Visible = false
	speedRow.Parent = wrap

	local minusBtn = Instance.new("TextButton")
	minusBtn.Size = UDim2.new(0, 20, 0, 22)
	minusBtn.Position = UDim2.new(0, 0, 0, 0)
	minusBtn.BackgroundColor3 = Color3.fromRGB(40, 40, 50)
	minusBtn.Text = "-"
	minusBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	minusBtn.Font = Enum.Font.GothamBold
	minusBtn.TextSize = 14
	minusBtn.Parent = speedRow
	Instance.new("UICorner", minusBtn).CornerRadius = UDim.new(0, 6)

	local speedBox = Instance.new("TextBox")
	speedBox.Name = "SpeedBox"
	speedBox.Size = UDim2.new(0, 32, 0, 22)
	speedBox.Position = UDim2.new(0, 20, 0, 0)
	speedBox.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
	speedBox.Text = tostring(S.speed)
	speedBox.TextColor3 = Color3.fromRGB(220, 220, 230)
	speedBox.Font = Enum.Font.GothamBold
	speedBox.TextSize = 11
	speedBox.ClearTextOnFocus = false
	speedBox.Parent = speedRow
	Instance.new("UICorner", speedBox).CornerRadius = UDim.new(0, 6)

	local plusBtn = Instance.new("TextButton")
	plusBtn.Size = UDim2.new(0, 20, 0, 22)
	plusBtn.Position = UDim2.new(0, 52, 0, 0)
	plusBtn.BackgroundColor3 = Color3.fromRGB(40, 40, 50)
	plusBtn.Text = "+"
	plusBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	plusBtn.Font = Enum.Font.GothamBold
	plusBtn.TextSize = 14
	plusBtn.Parent = speedRow
	Instance.new("UICorner", plusBtn).CornerRadius = UDim.new(0, 6)

	local function applySpeed(n)
		n = tonumber(n)
		if not n then return end
		S.speed = math.clamp(math.floor(n + 0.5), 1, 500)
		speedBox.Text = tostring(S.speed)
	end
	local function refreshSpeed()
		speedBox.Text = tostring(math.floor(S.speed + 0.5))
	end
	minusBtn.MouseButton1Click:Connect(function()
		applySpeed(S.speed - 4)
	end)
	plusBtn.MouseButton1Click:Connect(function()
		applySpeed(S.speed + 4)
	end)
	speedBox.FocusLost:Connect(function(enter)
		applySpeed(speedBox.Text)
	end)

	s_speedRow = speedRow
	s_speedLbl = speedBox

	floatBtn = Instance.new("TextButton")
	floatBtn.Name = "Float"
	floatBtn.Size = UDim2.new(0, 56, 0, 26)
	floatBtn.Position = UDim2.new(0.5, 0, 0, 136)
	floatBtn.AnchorPoint = Vector2.new(0.5, 0)
	floatBtn.BackgroundColor3 = Color3.fromRGB(40, 40, 50)
	floatBtn.Text = "FLOAT"
	floatBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	floatBtn.Font = Enum.Font.GothamBold
	floatBtn.TextSize = 11
	floatBtn.Visible = false
	floatBtn.Parent = wrap
	Instance.new("UICorner", floatBtn).CornerRadius = UDim.new(0, 8)
	floatBtn.MouseButton1Click:Connect(function()
		if not (S.on and S.mode == "clone") then return end
		S.floatOn = not S.floatOn
		if S.floatOn then
			floatStart()
			print("[DS] float ON — equip Float Wand, then click")
		else
			floatStop()
			print("[DS] float OFF")
		end
		paint()
	end)

	wrap.Size = UDim2.new(0, 72, 0, 168)

	btn.MouseButton1Click:Connect(function()
		toggle()
		paint()
	end)

	paint()
end

buildGui()

player.CharacterAdded:Connect(function(char)
	stopHold()
	floatStop()
	clearClone()
	clearGhost()
	S.on = false
	S.mode = "none"
	paint()
	if S.wantOn and S.anchorCF then
		onRespawn(char)
	end
end)

print("[DS] MobileDesyncButton loaded")
