--!strict
--[[
	Assets
	Image IDs for the loading / welcome screens. These are the provided art
	files, sliced pixel-exact (see ui_images/ in the project folder):

	  SD_LoadingBackground.png  – Loading_bg.png
	  SD_Logo.png               – SquishyDream_Logo_Transparent.png (trimmed)
	  SD_WelcomePanel.png       – Welcome_bg.png, columns 92–910 (the panel in
	                              squishydream_welcome_scene.png)
	  SD_Btn_Play / Setting / Tutorial.png – the three buttons, cut out of
	                              squishydream_welcome_scene.png

	Uploaded with Studio's Asset Manager (Nov 2026). If an ID is ever emptied,
	the screens draw a close recreation at the exact same positions instead.
]]

return {
	LoadingBackground = "rbxassetid://101893864640536",
	Logo = "rbxassetid://132106544189715",
	WelcomePanel = "rbxassetid://84855821033102",
	BtnPlay = "rbxassetid://88795285893973",
	BtnSetting = "rbxassetid://108403175782265",
	BtnTutorial = "rbxassetid://123005432498851",
}
