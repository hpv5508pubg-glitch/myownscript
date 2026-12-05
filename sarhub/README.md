# SarHub (Modular)

Modular BedWars script hub under `sarhub/`:

- `sarhub/init.lua` — single-entry loadstring bootstrapper
- `sarhub/core/` — `identity.lua`, `logger.lua`, `bedwars_bridge.lua`
- `sarhub/ui/` — `theme.lua`, `fonts.lua`, `anim.lua`, `controls.lua`, `window.lua`, `init.lua`
- `sarhub/modules/` — `libs/`, `combat/`, `world/`, `visuals/`, `kits_movement/`, `wiring/`, `vw/`

## Loadstring

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/hpv5508pubg-glitch/myownscript/main/sarhub/init.lua"))()
```
