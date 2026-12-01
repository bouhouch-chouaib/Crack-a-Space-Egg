"""Empreinte des scripts de src/, à comparer avec celle calculée dans Studio (même calcul) pour vérifier
qu'une copie est identique : fins de ligne ignorées, sauts de ligne de fin ignorés.
Usage : python tools/hash-scripts.py src/client/Guide.client.lua src/shared/Config.lua ...

Le même calcul en Luau, à lancer dans Studio (MCP Roblox Studio, execute_luau) :
    local s = game:GetService("ScriptEditorService"):GetEditorSource(script)
    s = s:gsub("\\r", ""):gsub("\\n+$", "")
    local a = 0
    for i = 1, #s do a = (a * 31 + string.byte(s, i)) % 2147483647 end
    return #s .. ":" .. a
"""
import sys

for path in sys.argv[1:]:
    data = open(path, "rb").read().replace(b"\r", b"").rstrip(b"\n")
    a = 0
    for c in data:
        a = (a * 31 + c) % 2147483647
    print(f"{path}={len(data)}:{a}")
