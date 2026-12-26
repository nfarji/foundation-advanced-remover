-- Foundation Advanced Remover (FAR): paint an area with the game's own brush and it is cleared, without villagers.
-- This file registers the six zones (one button each in the PAINT menu).
local mod = foundation.createMod()

-- One tool: a global zone with its icon. The drawing grid has to cover the whole 1024 m map.
local function herramienta(id, icono, color, cuadros, lado)
    local i = id .. "_ICON"
    if id == "TALA_ZONA" then i = "TALA_ICON" end
    mod:registerAssetId("icons/" .. icono .. ".png", i, "ATLAS_CELL")
    mod:registerAssetId("icons/" .. icono .. "_hover.png", i .. "_HOVER", "ATLAS_CELL")
    mod:registerAssetId("icons/" .. icono .. "_sel.png", i .. "_SEL", "ATLAS_CELL")
    mod:registerAsset({
        DataType = "ZONE", Id = id, Name = id .. "_NAME", Description = id .. "_DESC",
        ZoningCategory = ZONING_CATEGORY.DEFAULT, Color = color,
        Icon = i, HoverIcon = i .. "_HOVER", SelectionIcon = i .. "_SEL",
        ForbiddenZone = false,
        IsGlobalZone = true,
        IsLockedByDefault = false,
        IsShowPaintedZone = true,
        DrawZoneTileCount = { cuadros, cuadros }, DrawZoneTileSize = lado
    })
end

herramienta("TALA_ZONA", "arbol", { 0.85, 0.12, 0.08, 1 }, 128, 8.0)
herramienta("TALA_PIEDRA", "piedra", { 0.55, 0.60, 0.68, 1 }, 64, 16.0)
herramienta("TALA_HIERRO", "hierro", { 0.80, 0.45, 0.15, 1 }, 64, 16.0)
herramienta("TALA_BAYAS", "bayas", { 0.70, 0.15, 0.55, 1 }, 64, 16.0)
herramienta("TALA_ARBUSTOS", "arbusto", { 0.95, 0.75, 0.15, 1 }, 128, 8.0)
herramienta("TALA_TODO", "todo", { 0.10, 0.65, 0.75, 1 }, 128, 8.0)

mod:dofile("menu.lua")
mod:dofile("borrar.lua")
