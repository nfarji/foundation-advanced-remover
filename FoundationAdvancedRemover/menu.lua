local mod = ...

local function log(msg) mod:log("[FAR] menu, " .. string.gsub(msg, "%%", "%%%%")) end
local function corto(v) return string.sub(string.gsub(tostring(v), "%s+", " "), 1, 160) end

-- Adds the six zones to the PAINT menu. The menu builds its buttons once, when the game starts, so the zones
-- must be in the terrain's AvailableZoneList before that: it is done from create(), using the previous component,
-- which already has an owner (getLevel() without an owner closes the game).
local COMP_TALA_MENU = { TypeName = "COMP_TALA_MENU", ParentType = "COMPONENT", Properties = {} }

local ZONAS = { "TALA_ZONA", "TALA_PIEDRA", "TALA_HIERRO", "TALA_BAYAS", "TALA_ARBUSTOS", "TALA_TODO" }
-- The game keeps every function it is given to iterate, so it is always the same one.
local cuantas, estan
local function contar(z)
    cuantas = cuantas + 1
    local t = tostring(z)
    for _, id in ipairs(ZONAS) do if string.find(t, id, 1, true) then estan[id] = true end end
end

local function agregar(nivel, quien)
    local terrenos = nivel:getComponentManager("PlaCCompZoneGrid")
    local terreno = terrenos and terrenos:getFirst()
    if not terreno then log(quien .. "todavia no hay terreno") return end
    cuantas, estan = 0, {}
    terreno.AvailableZoneList:forEach(contar)
    local antes, faltan = cuantas, {}
    for _, id in ipairs(ZONAS) do if not estan[id] then table.insert(faltan, id) end end
    if #faltan == 0 then log(quien .. "las " .. #ZONAS .. " zonas ya estaban, " .. cuantas .. " en total") return end
    local lista = terreno.AvailableZoneList
    for _, id in ipairs(faltan) do lista[#lista + 1] = foundation.findAsset(id) end
    cuantas, estan = 0, {}
    terreno.AvailableZoneList:forEach(contar)
    local no = {}
    for _, id in ipairs(faltan) do if not estan[id] then table.insert(no, id) end end
    log(quien .. (#no == 0 and #faltan .. " zonas agregadas" or "NO entraron " .. table.concat(no, " ")) .. ", de " .. antes .. " a " .. cuantas)
end

local previa
local function alArmar()
    if not previa or not previa:isValid() then return end
    local dueno = previa:getOwner()
    if not dueno then return end
    local nivel = previa:getLevel()
    if nivel then agregar(nivel, "al armar la partida, por " .. tostring(dueno.Name) .. ": ") end
end

function COMP_TALA_MENU:create()
    local ok, err = pcall(alArmar)
    if not ok then log("al armar la partida: ERROR " .. corto(err)) end
    previa = self
end

function COMP_TALA_MENU:init()
    previa = nil
    local ok, err = pcall(function() agregar(self:getLevel(), "al arrancar " .. tostring(self:getOwner().Name) .. ": ") end)
    if not ok then log("al arrancar: ERROR " .. corto(err)) end
end

mod:registerClass(COMP_TALA_MENU)
mod:registerPrefabComponent("PREFAB_GAME_CAMERA", { DataType = "COMP_TALA_MENU" })
mod:registerPrefabComponent("PREFAB_MANAGER", { DataType = "COMP_TALA_MENU" })
