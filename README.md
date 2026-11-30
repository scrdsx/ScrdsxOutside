# Scrdsx Outside

Script for Outside [BETA] (Roblox, place 132242344291615), on the same Mocha GUI as ScrdsxScript / ScrdsxReload.

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/scrdsx/ScrdsxOutside/main/loader.lua?t=" .. os.time()))()
```

- **Combat:** aimbot (hold key, FOV circle, camera or mouse), spin aimbot (rage: spins, snaps to anyone visible, shoots), spinbot, triggerbot, gun mods (generic heap scan until the dump is in)
- **Targets:** skip crew (Team or crew attribute, guessed), Roblox friends, protected, downed
- **Visuals:** player ESP, Tung Tung Sahur skin (client-side)
- **Settings / Configs:** theme, sounds, saved configs

First run `tools/probes/outside_probe.lua` in game (steps at the top of the file) and bring back `workspace/outside_report.txt`:
it decides the real crew / downed / safe-zone signals and the gun tables.

`python build.py` writes the module list into loader.lua and bundles `dist/ScrdsxOutside.lua`.
