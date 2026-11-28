--!strict
--[[
	Sounds
	Every sound the game plays, in one place.

	PLACEHOLDERS: no audio files were provided with the project, so these use
	sound files that ship inside the Roblox client itself (rbxasset://sounds/…,
	verified present in your Studio install), re-pitched and softened to suit
	each ASMR action. They are clearly placeholders – to use real ASMR
	recordings, upload them (Asset Manager → Bulk Import, audio) and replace the
	`id` below with "rbxassetid://<number>". Volumes are kept deliberately low.

	Music: no music track is included. Paste an uploaded/licensed track's
	"rbxassetid://<number>" into Music.id and it will loop softly in the
	"Music" volume group. Until then the game uses quiet pond ambience only.
]]

export type SoundDef = { id: string, volume: number, speed: number, looped: boolean?, group: string }

local Sounds: { [string]: SoundDef } = {
	Music = { id = "", volume = 0.25, speed = 1, looped = true, group = "Music" },
	-- Ambience: soft water lapping by the pond / fountain (placeholder)
	PondAmbience = { id = "rbxasset://sounds/action_swim.mp3", volume = 0.06, speed = 0.45, looped = true, group = "Ambience" },

	UiClick = { id = "rbxasset://sounds/volume_slider.ogg", volume = 0.25, speed = 1.2, group = "SFX" },
	Coins = { id = "rbxasset://sounds/volume_slider.ogg", volume = 0.3, speed = 1.8, group = "SFX" },

	PourMix = { id = "rbxasset://sounds/impact_water.mp3", volume = 0.18, speed = 1.35, group = "SFX" },
	StirSpoon = { id = "rbxasset://sounds/action_swim.mp3", volume = 0.3, speed = 0.8, looped = true, group = "SFX" },
	StirWhisk = { id = "rbxasset://sounds/action_swim.mp3", volume = 0.3, speed = 1.25, looped = true, group = "SFX" },

	PressHand = { id = "rbxasset://sounds/action_jump_land.mp3", volume = 0.35, speed = 0.55, group = "SFX" },
	PressSpring = { id = "rbxasset://sounds/action_jump_land.mp3", volume = 0.35, speed = 0.8, group = "SFX" },
	PressDone = { id = "rbxasset://sounds/impact_water.mp3", volume = 0.15, speed = 0.55, group = "SFX" },

	CutKnife = { id = "rbxasset://sounds/action_footsteps_plastic.mp3", volume = 0.35, speed = 1.7, group = "SFX" },
	CutScissors = { id = "rbxasset://sounds/action_footsteps_plastic.mp3", volume = 0.35, speed = 2.4, group = "SFX" },

	CoatPour = { id = "rbxasset://sounds/action_swim.mp3", volume = 0.22, speed = 0.6, looped = true, group = "SFX" },
	CoatDrip = { id = "rbxasset://sounds/impact_water.mp3", volume = 0.14, speed = 0.8, group = "SFX" },

	Squeeze = { id = "rbxasset://sounds/action_jump_land.mp3", volume = 0.4, speed = 0.45, group = "SFX" },
	Polish = { id = "rbxasset://sounds/action_swim.mp3", volume = 0.18, speed = 1.7, looped = true, group = "SFX" },
	Sparkle = { id = "rbxasset://sounds/volume_slider.ogg", volume = 0.3, speed = 2.3, group = "SFX" },
	Bite = { id = "rbxasset://sounds/action_footsteps_plastic.mp3", volume = 0.3, speed = 0.75, group = "SFX" },
	Sip = { id = "rbxasset://sounds/impact_water.mp3", volume = 0.12, speed = 1.7, group = "SFX" },
	Ship = { id = "rbxasset://sounds/action_get_up.mp3", volume = 0.3, speed = 1.0, group = "SFX" },
}

return Sounds
