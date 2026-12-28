#!/usr/bin/env python3
"""Собирает скрипты Rojo-проекта в одну Luau-команду для Studio MCP (execute_luau).
Нужен, когда плагин Rojo не подключён (например, вторая плейс). Источник правды остаются файлы.
Использование: python3 tools/push.py lobby.project.json [только_пути_с_префиксом ...] > out.luau"""
import json, os, sys

def walk(node, path, out):
    for key, child in node.items():
        if key.startswith("$"):
            continue
        p = path + [key]
        if isinstance(child, dict) and "$path" in child:
            base = child["$path"]
            for dirpath, dirs, names in os.walk(base):
                dirs[:] = [d for d in dirs if not d.startswith(".")]
                for n in sorted(names):
                    if not n.endswith(".luau"):
                        continue
                    rel = os.path.relpath(os.path.join(dirpath, n), base).split(os.sep)
                    name = rel[-1]
                    if name.endswith(".server.luau"):
                        cls, name = "Script", name[:-12]
                    elif name.endswith(".client.luau"):
                        cls, name = "LocalScript", name[:-12]
                    else:
                        cls, name = "ModuleScript", name[:-5]
                    src = open(os.path.join(dirpath, n), encoding="utf-8").read()
                    out.append((p + rel[:-1] + [name], cls, src))
        if isinstance(child, dict):
            walk(child, p, out)

def lua_str(s):
    level = 0
    while ("]" + "=" * level + "]") in s:
        level += 1
    eq = "=" * level
    return "[" + eq + "[" + s + "]" + eq + "]"

proj = json.load(open(sys.argv[1]))
prefixes = sys.argv[2:]
files = []
walk(proj["tree"], [], files)
if prefixes:
    files = [f for f in files if any(".".join(f[0]).startswith(px) for px in prefixes)]
print("local function ensure(path, cls)")
print("\tlocal node = game:GetService(path[1])")
print("\tfor i = 2, #path do")
print("\t\tlocal c = node:FindFirstChild(path[i])")
print("\t\tlocal want = if i == #path then cls else 'Folder'")
print("\t\tif c and c.ClassName ~= want then c:Destroy() c = nil end")
print("\t\tif not c then c = Instance.new(want) c.Name = path[i] c.Parent = node end")
print("\t\tnode = c")
print("\tend")
print("\treturn node")
print("end")
print("local n = 0")
for path, cls, src in files:
    print("ensure({%s}, %r).Source = %s n += 1" % (", ".join('"%s"' % x for x in path), cls, lua_str(src)))
print("return 'pushed ' .. n")
