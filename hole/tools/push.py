#!/usr/bin/env python3
"""Запасная синхронизация без Rojo: генерирует Luau-код, который раскладывает файлы
из hole/src и hole/ServerPackages в открытое место Studio (как это сделал бы Rojo).
Нужна, когда плагин Rojo нельзя переподключить (экран заблокирован и т.п.).

Использование:  python3 hole/tools/push.py > out.luau   (потом выполнить через MCP execute_luau в Edit)
Можно ограничить: python3 hole/tools/push.py shared server  (только эти корни)
Файлы остаются источником правды: Rojo при подключении увидит то же самое."""
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# корень в файлах → путь в игре
MAPS = {
    "shared": ("src/shared", 'game:GetService("ReplicatedStorage")', "Shared"),
    "server": ("src/server", 'game:GetService("ServerScriptService")', None),
    "client": ("src/client", 'game:GetService("StarterPlayer"):WaitForChild("StarterPlayerScripts")', None),
    "packages": ("ServerPackages", 'game:GetService("ServerStorage")', "ServerPackages"),
}


def long_str(s: str) -> str:
    n = 1
    while ("]" + "=" * n + "]") in s:
        n += 1
    eq = "=" * n
    return "[" + eq + "[\n" + s + "]" + eq + "]"


def node_for_file(path, name):
    with open(path, encoding="utf-8") as f:
        src = f.read()
    if name.endswith(".server.luau") or name.endswith(".server.lua"):
        return {"class": "Script", "name": name.rsplit(".", 2)[0], "source": src}
    if name.endswith(".client.luau") or name.endswith(".client.lua"):
        return {"class": "LocalScript", "name": name.rsplit(".", 2)[0], "source": src}
    return {"class": "ModuleScript", "name": name.rsplit(".", 1)[0], "source": src}


def node_for_dir(path, name):
    proj = os.path.join(path, "default.project.json")
    if os.path.exists(proj):
        with open(proj) as f:
            tree = json.load(f)["tree"]
        if "$path" in tree:
            inner = os.path.join(path, tree["$path"])
            if os.path.isfile(inner):
                n = node_for_file(inner, os.path.basename(inner))
                n["name"] = name
                return n
    init = None
    for cand in ("init.luau", "init.lua"):
        if os.path.exists(os.path.join(path, cand)):
            init = cand
    children = []
    for entry in sorted(os.listdir(path)):
        if entry.startswith(".") or entry == init:
            continue
        full = os.path.join(path, entry)
        if os.path.isdir(full):
            children.append(node_for_dir(full, entry))
        elif entry.endswith((".luau", ".lua")):
            children.append(node_for_file(full, entry))
    if init:
        n = node_for_file(os.path.join(path, init), init)
        n["name"] = name
        n["children"] = children
        return n
    return {"class": "Folder", "name": name, "children": children}


def emit(node, var, out, depth=0):
    """Луау для ноды: найти/создать ребёнка с этим именем и классом под var."""
    v = "n%d" % depth
    out.append("do")
    out.append('local %s = sync(%s, %s, "%s")' % (v, var, json.dumps(node["name"]), node["class"]))
    if "source" in node:
        out.append("%s.Source = %s" % (v, long_str(node["source"])))
    if "children" in node:
        names = [json.dumps(c["name"]) for c in node["children"]]
        out.append("prune(%s, {%s})" % (v, ", ".join(names)))
        for c in node["children"]:
            emit(c, v, out, depth + 1)
    out.append("end")


def main():
    roots = sys.argv[1:] or list(MAPS.keys())
    out = [
        "local function sync(parent, name, class)",
        "  local c = parent:FindFirstChild(name)",
        "  if c and c.ClassName ~= class then c:Destroy() c = nil end",
        "  if not c then c = Instance.new(class) c.Name = name c.Parent = parent end",
        "  return c",
        "end",
        "local function prune(parent, keep)",
        "  local k = {} for _, n in keep do k[n] = true end",
        "  for _, c in parent:GetChildren() do",
        "    if c:IsA('LuaSourceContainer') or c:IsA('Folder') then",
        "      if not k[c.Name] then c:Destroy() end",
        "    end",
        "  end",
        "end",
    ]
    for r in roots:
        rel, parent, wrap = MAPS[r]
        path = os.path.join(ROOT, rel)
        node = node_for_dir(path, wrap or "_")
        if wrap:
            emit(node, parent, out)
        else:
            # содержимое кладётся прямо в сервис: чистим только то, что знаем
            out.append("do local root = %s" % parent)
            for c in node["children"]:
                emit(c, "root", out, 1)
            out.append("end")
    out.append('return "pushed ' + " ".join(roots) + '"')
    print("\n".join(out))


if __name__ == "__main__":
    main()
