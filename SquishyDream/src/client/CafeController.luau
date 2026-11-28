--!strict
--[[
	CafeController – enjoy the café snacks.
	Click while holding the Mochi or Matcha Tea: the arm slowly lifts the
	snack to your mouth, you take a bite / sip (sound, crumbs or steam, the
	snack gets smaller), then the arm slowly lowers again. ~2.6 s per bite so
	it feels calm and cosy. The server validates each bite and removes the
	snack when it's finished.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Net = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"))
local Client = script.Parent
local Audio = require(Client.Audio)
local Fx = require(Client.Fx)
local State = require(Client.State)

local CafeController = {}

local player = Players.LocalPlayer
local eating = false

type ArmRig = { apply: (a: number, wobble: number) -> (), reset: () -> () }

-- R15 (Motor6D or the newer AnimationConstraint joints): we add a lift on top
-- of whatever the Animator plays by editing the joint's Transform every
-- frame right before physics. Classic R6 rigs go through Motor6D.C0.
local LIFT15 = CFrame.Angles(math.rad(46), math.rad(32), math.rad(6))

local function armRig(char: Model): ArmRig?
	local upper = char:FindFirstChild("RightUpperArm")
	local joint = upper and upper:FindFirstChild("RightShoulder")
	if joint and (joint:IsA("Motor6D") or joint:IsA("AnimationConstraint")) then
		local j = joint :: any
		local amount, wob = 0, 0
		local lastWritten: CFrame? = nil
		local animT = CFrame.new()
		local conn = RunService.Stepped:Connect(function()
			if not j.Parent then
				return
			end
			local cur: CFrame = j.Transform
			-- if the Animator didn't write this frame, don't stack our lift twice
			if lastWritten and cur == lastWritten then
				cur = animT
			else
				animT = cur
			end
			local new = CFrame.new():Lerp(LIFT15, amount) * CFrame.Angles(wob, 0, 0) * cur
			j.Transform = new
			lastWritten = new
		end)
		return {
			apply = function(a, w)
				amount, wob = a, w
			end,
			reset = function()
				conn:Disconnect()
				if j.Parent and lastWritten and j.Transform == lastWritten then
					j.Transform = animT
				end
			end,
		}
	end
	local torso6 = char:FindFirstChild("Torso")
	local m6 = torso6 and torso6:FindFirstChild("Right Shoulder")
	if m6 and m6:IsA("Motor6D") then
		local c0 = m6.C0
		local lift6 = CFrame.Angles(math.rad(-35), 0, math.rad(55))
		return {
			apply = function(a, w)
				m6.C0 = c0 * CFrame.new():Lerp(lift6, a) * CFrame.Angles(w, 0, 0)
			end,
			reset = function()
				m6.C0 = c0
			end,
		}
	end
	return nil
end

local function smooth(a: number): number
	return a * a * (3 - 2 * a)
end

local function bite(tool: Tool)
	if eating then
		return
	end
	local char = player.Character
	local head = char and char:FindFirstChild("Head")
	if not char or not head or tool.Parent ~= char then
		return
	end
	local rig = armRig(char)
	eating = true
	local function pose(a: number, wobble: number)
		if rig then
			rig.apply(a, wobble)
		end
	end
	local isTea = tool:GetAttribute("Snack") == "Matcha Tea"
	-- 1) slowly bring it up
	local t0 = os.clock()
	while os.clock() - t0 < 0.95 do
		pose(smooth((os.clock() - t0) / 0.95), 0)
		RunService.RenderStepped:Wait()
	end
	pose(1, 0)
	-- 2) bite / sip (server validates and shrinks the snack)
	task.spawn(function()
		local r = Net.call("CafeBite", tool.Name)
		if r.ok and r.left == 0 then
			State.toast(isTea and "Ahh… so warm and calming ♡" or "Mmm, the mochi was delicious ♡")
		end
	end)
	Audio.play(isTea and "Sip" or "Bite", 0.1)
	local mouth = (head :: BasePart).CFrame * CFrame.new(0, -0.25, -0.6)
	if isTea then
		Fx.wisps(mouth.Position + Vector3.new(0, -0.2, 0), Color3.fromRGB(255, 255, 255), 1.2)
	else
		Fx.burst(mouth.Position, Color3.fromRGB(255, 236, 240), 6)
	end
	-- gentle chewing / sipping
	local t1 = os.clock()
	local hold = isTea and 1.0 or 0.8
	while os.clock() - t1 < hold do
		local w = math.sin((os.clock() - t1) * (isTea and 4 or 10)) * (isTea and 0.03 or 0.05)
		pose(1, w)
		RunService.RenderStepped:Wait()
	end
	if not isTea then
		Audio.play("Bite", 0.15, 0.6)
	end
	-- 3) slowly lower it
	local t2 = os.clock()
	while os.clock() - t2 < 0.95 do
		pose(1 - smooth((os.clock() - t2) / 0.95), 0)
		RunService.RenderStepped:Wait()
	end
	if rig then
		rig.reset()
	end
	eating = false
end

local function watchTool(tool: Instance)
	if not tool:IsA("Tool") or tool:GetAttribute("Snack") == nil or tool:GetAttribute("SD_Hooked") then
		return
	end
	tool:SetAttribute("SD_Hooked", true)
	tool.Activated:Connect(function()
		task.spawn(bite, tool)
	end)
end

local function watchContainer(container: Instance?)
	if not container then
		return
	end
	for _, c in container:GetChildren() do
		watchTool(c)
	end
	container.ChildAdded:Connect(watchTool)
end

function CafeController.start()
	watchContainer(player:WaitForChild("Backpack", 10))
	if player.Character then
		watchContainer(player.Character)
	end
	player.CharacterAdded:Connect(function(char)
		eating = false
		watchContainer(char)
		watchContainer(player:WaitForChild("Backpack", 10))
	end)
end

return CafeController
