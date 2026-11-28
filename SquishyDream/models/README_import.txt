Re-importing the models into Roblox Studio (only needed after editing sd_models.py)

1. In Blender run sd_models.py (see the main README) -> new SD_Squishies.fbx / SD_Tools.fbx.
2. Studio: open any place -> Home -> Import -> pick SD_Squishies.fbx.
   Settings: Insert Using Scene Position = on, Set Pivot to Scene Origin = on,
   File Geometry -> Scale Factor = 0.01. Click Import. Repeat for SD_Tools.fbx.
   (Import uploads the meshes to your Roblox account as private assets.)
3. Paste models/process_import.lua into the command bar and run it. It turns the
   imported meshes into ReplicatedStorage.AssetLibrary_New (Squishies / Tools),
   reading colour, material and role from each object name
   (<model>__<Role>__<Key>__<RRGGBB>__<Material>).
4. Select AssetLibrary_New and save it (right-click -> Save to File) as an .rbxmx.
5. python clean_lib.py saved.rbxmx clean.rbxmx   (drops Studio-only properties Rojo can't read)
   python rotate_tools.py clean.rbxmx final.rbxmx (tools must face the player: +Z)
   Rename the root folder in final.rbxmx to AssetLibrary and replace
   SquishyDream/assets/AssetLibrary.rbxmx with it.
6. Rebuild with Rojo (see main README).
