#!/usr/bin/env python3
"""Запасной способ без плагина Rojo: собрать Luau, который создаёт все скрипты из src/ в Studio.
Вывод вставляется в MCP execute_luau (Edit). Источник правды всё равно файлы в src/."""
import os, sys
ROOT = os.path.join(os.path.dirname(__file__), '..', 'src')
MAP = [('shared', 'game:GetService("ReplicatedStorage")', 'Shared'),
       ('server', 'game:GetService("ServerScriptService")', None),
       ('client', 'game:GetService("StarterPlayer"):WaitForChild("StarterPlayerScripts")', None)]
out = ['local function folder(parent, name) local f = parent:FindFirstChild(name) if not f then f = Instance.new("Folder") f.Name = name f.Parent = parent end return f end',
       'local function put(parent, name, class, src) local o = parent:FindFirstChild(name) if o and o.ClassName ~= class then o:Destroy() o = nil end if not o then o = Instance.new(class) o.Name = name o.Parent = parent end o.Source = src end',
       'local n = 0']
for sub, svc, wrap in MAP:
    base = os.path.join(ROOT, sub)
    out.append(f'do local root = {svc}')
    if wrap:
        out.append(f'root = folder(root, "{wrap}")')
    for dp, dns, fns in os.walk(base):
        dns[:] = sorted(d for d in dns if not d.startswith("."))
        rel = os.path.relpath(dp, base)
        parts = [] if rel == '.' else rel.split(os.sep)
        out.append('do local p = root')
        for part in parts:
            out.append(f'p = folder(p, "{part}")')
        for fn in sorted(fns):
            if not fn.endswith('.luau'):
                continue
            src = open(os.path.join(dp, fn)).read()
            name = fn[:-5]
            cls = 'ModuleScript'
            if name.endswith('.server'): cls, name = 'Script', name[:-7]
            elif name.endswith('.client'): cls, name = 'LocalScript', name[:-7]
            eq = '=' * 4
            assert f']{eq}]' not in src
            out.append(f'put(p, "{name}", "{cls}", [{eq}[{src}]{eq}]) n += 1')
        out.append('end')
    out.append('end')
out.append('return "pushed " .. n')
sys.stdout.write('\n'.join(out))
