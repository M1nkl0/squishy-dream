import re, sys
src, dst = sys.argv[1], sys.argv[2]
s = open(src, encoding="utf-8").read()
DROP = ["Tags", "Capabilities", "DefinesCapabilities", "SerializedOverrides", "AeroMeshData", "PhysicalConfigData",
        "SlimHash", "ModelMeshData", "ModelMeshCFrame", "ModelMeshSize", "FluidFidelityInternal", "AudioCanCollide",
        "InertiaMigrated", "UnscaledVolume", "UnscaledCofm", "UnscaledVolInertiaDiags", "UnscaledVolInertiaOffDiags",
        "EnableFluidForces", "NeedsPivotMigration", "IconTint", "HasSkinnedMesh", "VertexCount", "ScaleFactor",
        "LevelOfDetail", "ModelStreamingMode", "MaterialVariantSerialized", "RootPriority", "HasJointOffset", "JointOffset",
        "PhysicsData"]
n0 = len(s)
for name in DROP:
    s = re.sub(r'\s*<(\w+) name="%s"(?:\s*/>|>.*?</\1>)' % name, "", s, flags=re.S)
s = re.sub(r"\s*<SharedStrings>.*?</SharedStrings>", "", s, flags=re.S)
open(dst, "w", encoding="utf-8").write(s)
print("cleaned", n0, "->", len(s))
