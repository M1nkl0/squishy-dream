Re-importing the models into Roblox Studio

=== Squishies & tools (only needed after editing sd_models.py) ===

1. In Blender run the repo-root models/sd_models.py (see the main README) ->
   new SD_Squishies.fbx / SD_Tools.fbx in that models/ folder.
   After geometry changes, also copy models/SquishyMaps.luau into
   SquishyDream/src/shared/SquishyMaps.luau (the generator writes both when
   run from models/). AssetLibrary.rbxmx only updates after this Studio import.
2. Studio: open any place -> Home -> Import -> pick SD_Squishies.fbx.
   Settings: Insert Using Scene Position = on, Set Pivot to Scene Origin = on,
   File Geometry -> Scale Factor = 0.01. Click Import. Repeat for SD_Tools.fbx.
   (Import uploads the meshes to your Roblox account as private assets.)
3. Paste models/process_import.lua into the command bar and run it. It turns the
   imported meshes into ReplicatedStorage.AssetLibrary_New (Squishies / Tools / Nature),
   reading colour, material and role from each object name
   (<model>__<Role>__<Key>__<RRGGBB>__<Material>).
4. Select AssetLibrary_New and save it (right-click -> Save to File) as an .rbxmx.
5. python clean_lib.py saved.rbxmx clean.rbxmx   (drops Studio-only properties Rojo can't read)
   python rotate_tools.py clean.rbxmx final.rbxmx (tools must face the player: +Z)
   Rename the root folder in final.rbxmx to AssetLibrary and replace
   SquishyDream/assets/AssetLibrary.rbxmx with it.
6. Rebuild with Rojo (see main README).

=== Nature props (repo-root models/sd_nature.py -> SD_Nature.fbx) ===

1. In Blender run repo-root models/sd_nature.py -> models/SD_Nature.fbx.
2. Studio Import SD_Nature.fbx with the same pivot settings, but Scale Factor = 1
   (nature props are already authored in stud-sized units). Rename the imported
   root to SD_Nature if Studio gave it another name.
3. Run models/process_import.lua. Nature empties are renamed into templates:
     sakura_tree -> sakura, rock -> moss, plus bonsai / bamboo / bush.
   Craft tools bundled in the same FBX are ignored for the Nature folder.
4. Open ReplicatedStorage.AssetLibrary_New.Nature, select that Nature folder,
   Save to File as nature_raw.rbxmx.
5. python clean_lib.py nature_raw.rbxmx nature_clean.rbxmx
   Rename the root Folder in nature_clean.rbxmx to NatureLibrary and replace
   SquishyDream/assets/NatureLibrary.rbxm (or keep .rbxmx and point Rojo at it).
6. lune run tools/build_map.luau
   Map.Nature / plaza flora are cloned from NatureLibrary as sakura_1, moss_2, …

Until a MeshPart NatureLibrary is imported, tools/build_nature_library.luau
writes Part silhouettes that match sd_nature.py so the map can rebuild offline.
