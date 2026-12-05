# SarHub (Modular)

Modular BedWars script hub under `sarhub/` (45 Lua files, 166 registered modules across 8 UI tabs: `Home`, `Combat`, `Move`, `Visuals`, `World`, `Utility`, `Kits`, `Settings`) powered by WrenchHub `newgui.lua` UI (`wrench_adapter.lua`).

## Structure

- `sarhub/init.lua` — single-entry loadstring bootstrapper, tab/module loader, and Quick actions
- `sarhub/core/` — `identity.lua` (thread identity guard), `logger.lua` (diagnostic logger), `bedwars_bridge.lua` (BedWars Store/remotes/inventory bridge with live `observedInventory` support)
- `sarhub/ui/` — `theme.lua`, `fonts.lua`, `anim.lua`, `controls.lua`, `window.lua`, `init.lua`, `wrench_adapter.lua` (WrenchHub `newgui.lua` UI adapter)
- `sarhub/modules/libs/` — `drawing.lua`, `entity.lua`, `prediction.lua`
- `sarhub/modules/combat/` — `14_motion_predictor.lua`, `16_projectile_tracer.lua`, `17_target_scanner.lua`, `18_killaura.lua` (Sword-only Killaura), `22_self_knockback.lua` (`ProjectileAura` removed)
- `sarhub/modules/world/` — `19_scaffold.lua`, `20_autobank.lua`, `24_region_lock.lua`, `25_item_list.lua`
- `sarhub/modules/visuals/` — `13_fps_booster.lua`, `15_memory_fixer.lua`, `23_esp_boxes.lua`, `28_skin_armor_changer.lua`, `29_esp_health_nametags.lua`
- `sarhub/modules/kits_movement/` — `30_movement_antidebuff_shop.lua`, `31_kit_automations.lua`
- `sarhub/modules/wiring/` — `26_wire_combat_world.lua`, `27_wire_utility_visuals.lua`, `32_wire_visuals_esp_ported.lua`, `33_wire_kits_movement_ported.lua`
- `sarhub/modules/pw_extra/` — `combat_extra.lua`, `move_extra.lua`, `world_extra.lua`, `visuals_extra.lua`, `projectile_aimbot.lua` (Hybrid/Silent), `target_info.lua` (far-aim + NPC/Player assets), `missing_a_combat.lua`, `missing_a_move.lua`, `missing_b_utility.lua`, `missing_b_visuals.lua` (ported PistonWare modules)
- `sarhub/modules/vw/` — `extra_utils.lua` (15 ported Voidware Utility/Blatant/World modules)

## Loadstring

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/hpv5508pubg-glitch/myownscript/main/sarhub/init.lua"))()
```
