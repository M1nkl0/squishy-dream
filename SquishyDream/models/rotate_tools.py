import sys, xml.etree.ElementTree as ET
src, dst = sys.argv[1], sys.argv[2]
tree = ET.parse(src)
root = tree.getroot()
def name_of(item):
    props = item.find("Properties")
    if props is None: return None
    for c in props:
        if c.get("name") == "Name":
            return c.text
    return None
n = 0
for folder in root.iter("Item"):
    if folder.get("class") == "Folder" and name_of(folder) == "Tools":
        for it in folder.iter("Item"):
            if it.get("class") == "MeshPart":
                props = it.find("Properties")
                for c in props:
                    if c.tag == "CoordinateFrame" and c.get("name") == "CFrame":
                        v = {e.tag: float(e.text) for e in c}
                        # 180° about Y: (x,y,z) -> (-x,y,-z); rows 0 and 2 of R negate
                        v["X"], v["Z"] = -v["X"], -v["Z"]
                        for k in ("R00", "R01", "R02", "R20", "R21", "R22"):
                            v[k] = -v[k]
                        for e in c:
                            e.text = repr(v[e.tag])
                        n += 1
tree.write(dst, encoding="utf-8", xml_declaration=False)
print("rotated", n, "tool parts")
