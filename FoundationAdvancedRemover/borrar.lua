local mod = ...

-- Reads what is painted with each tool and clears what is inside, once the drawing stops changing.
--  * Trees, loose rocks and iron are destroyed.
--  * Berries, bushes and flowers are hidden while the area stays painted, and come back when it is erased.
--  * Loading a save destroys nothing: what was already painted counts as done.
-- The game uses log text as a printf template: a lone percent sign would close it.
local function log(msg) mod:log("[FAR] " .. string.gsub(msg, "%%", "%%%%")) end
local function corto(v) return string.sub(string.gsub(tostring(v), "%s+", " "), 1, 200) end

-- LADO: metres per drawing tile. MARGEN: extra metres around the edge. POR_CUADRO: objects removed per frame.
-- POR_LECTURA: tiles read per frame.
local LADO = 16
local MARGEN = 0.5
local POR_CUADRO = 40
local POR_LECTURA = 4096
local floor, abs, min, max = math.floor, math.abs, math.min, math.max

-- THE PAINTED AREA. The painted shape cannot be read directly, but the game draws its edge in tiles and each tile
-- gives the box its piece of edge fills. The outline is rebuilt from those boxes, and a point is inside when a line
-- from outside crosses the edge an odd number of times, so holes left unpainted are respected.
local TOL = 1.1
local function clave(i, j) return i * 4096 + j end

local function unir(uniones, c, v, eje)
    if not c or not v then return end
    local lado = ((eje == 1 and c.i or c.j) + 1) * LADO
    if abs(c.caja[eje + 2] - lado) >= TOL or abs(v.caja[eje] - lado) >= TOL then return end
    local otro = 3 - eje
    local a, b = max(c.caja[otro], v.caja[otro]), min(c.caja[otro + 2], v.caja[otro + 2])
    if b - a <= -TOL then return end
    if b < a then a, b = (a + b) / 2, (a + b) / 2 end
    local u = { eje = eje, lado = lado, op = { (a + b) / 2, a, b }, k = 1, ancho = b - a, c = c, v = v, doble = false }
    table.insert(uniones, u); table.insert(c.u, u); table.insert(v.u, u)
end

local function impar(c)
    local n = 0
    for _, u in ipairs(c.u) do if not u.doble then n = n + 1 end end
    return n % 2 == 1
end

local function emparejar(c0)
    local costo, por, listo, frente = { [c0] = 0 }, {}, {}, { c0 }
    while #frente > 0 do
        local n = 1
        for q = 2, #frente do if costo[frente[q]] < costo[frente[n]] then n = q end end
        local c = table.remove(frente, n)
        if not listo[c] then
            listo[c] = true
            if c ~= c0 and impar(c) then
                while c ~= c0 do
                    local u = por[c]
                    u.doble = not u.doble
                    c = u.c == c and u.v or u.c
                end
                return true
            end
            for _, u in ipairs(c.u) do
                local o = u.c == c and u.v or u.c
                local s = costo[c] + 1 / (0.25 + u.ancho / LADO)
                if not listo[o] and (not costo[o] or s < costo[o]) then
                    costo[o], por[o] = s, u
                    table.insert(frente, o)
                end
            end
        end
    end
    return false
end

local function punto(u, k)
    if u.eje == 1 then return u.lado, u.op[k or u.k] end
    return u.op[k or u.k], u.lado
end

local function vuelta(c, x, z)
    local dx, dz = x - c.i * LADO, z - c.j * LADO
    local lim = function(v) return max(0.05, min(LADO - 0.05, v)) end
    if abs(dz) < 0.001 then return lim(dx), c.i * LADO + lim(dx), z end
    if abs(dx - LADO) < 0.001 then return LADO + lim(dz), x, c.j * LADO + lim(dz) end
    if abs(dz - LADO) < 0.001 then return 3 * LADO - lim(dx), c.i * LADO + lim(dx), z end
    return 4 * LADO - lim(dz), x, c.j * LADO + lim(dz)
end

local function tramos(c)
    local p, s, r = {}, {}, c.caja
    for _, u in ipairs(c.u) do
        for _, k in ipairs(u.doble and { 2, 3 } or { u.k }) do
            local x, z = punto(u, k)
            local t
            t, x, z = vuelta(c, x, z)
            table.insert(p, { t = t, x = x, z = z, u = u })
        end
    end
    table.sort(p, function(a, b) return a.t < b.t end)
    local function linea(v)
        for q = 1, #v - 3, 2 do table.insert(s, { v[q], v[q + 1], v[q + 2], v[q + 3] }) end
    end
    if #p == 0 then linea({ r[1], r[2], r[3], r[2], r[3], r[4], r[1], r[4], r[1], r[2] })
    elseif #p == 2 and p[1].u == p[2].u then
        local u = p[1].u
        local e, o = u.eje, 3 - u.eje
        local hondo = u.c == c and r[e] or r[e + 2]
        local medio, chanfle = (u.lado + hondo) / 2, (r[o + 2] - r[o]) / 4
        local v = { { u.lado, u.op[2] }, { medio, r[o] }, { hondo, r[o] + chanfle }, { hondo, r[o + 2] - chanfle },
            { medio, r[o + 2] }, { u.lado, u.op[3] } }
        local w = {}
        for _, q in ipairs(v) do table.insert(w, q[e]); table.insert(w, q[o]) end
        linea(w)
    elseif #p == 2 then
        local a, b = p[1], p[2]
        local vx = min(a.x, b.x) - r[1] > 1.5 and r[1] or r[3] - max(a.x, b.x) > 1.5 and r[3] or nil
        local vz = min(a.z, b.z) - r[2] > 1.5 and r[2] or r[4] - max(a.z, b.z) > 1.5 and r[4] or nil
        if vx or vz then linea({ a.x, a.z, vx or (a.x + b.x) / 2, vz or (a.z + b.z) / 2, b.x, b.z })
        else linea({ a.x, a.z, b.x, b.z }) end
    else
        local function largo(desde)
            local l = 0
            for q = desde, #p, 2 do
                local a, b = p[q], p[q % #p + 1]
                l = l + math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
            end
            return l
        end
        for q = largo(1) <= largo(2) and 1 or 2, #p, 2 do
            local a, b = p[q], p[q % #p + 1]
            linea({ a.x, a.z, b.x, b.z })
        end
    end
    local mejor
    for a = 0, 1 do for b = 0, 1 do
        local x, z = (c.i + a) * LADO, (c.j + b) * LADO
        local lejos = math.huge
        for _, q in ipairs(p) do lejos = min(lejos, abs(q.x - x) + abs(q.z - z)) end
        lejos = min(lejos, LADO) + (max(r[1] - x, 0, x - r[3]) + max(r[2] - z, 0, z - r[4])) / 100
        if not mejor or lejos > mejor then mejor, c.ei, c.ej = lejos, c.i + a, c.j + b end
    end end
    c.s = s
end

local function cruzan(ax, az, bx, bz, cx, cz, dx, dz)
    local function lado(px, pz, qx, qz, rx, rz) return (qx - px) * (rz - pz) - (qz - pz) * (rx - px) end
    return (lado(ax, az, bx, bz, cx, cz) > 0) ~= (lado(ax, az, bx, bz, dx, dz) > 0)
        and (lado(cx, cz, dx, dz, ax, az) > 0) ~= (lado(cx, cz, dx, dz, bx, bz) > 0)
end

local function armarZona(cajas, lado)
    LADO = lado
    local t, lista, uniones = {}, {}, {}
    local function poner(i, j, r)
        local c = t[clave(i, j)]
        if not c then
            c = { i = i, j = j, u = {}, caja = { r[1], r[2], r[3], r[4] } }
            t[clave(i, j)] = c
            table.insert(lista, c)
        end
        c.caja = { min(c.caja[1], r[1]), min(c.caja[2], r[2]), max(c.caja[3], r[3]), max(c.caja[4], r[4]) }
    end
    for _, r in ipairs(cajas) do poner(floor((r[1] + r[3]) / 2 / LADO), floor((r[2] + r[4]) / 2 / LADO), r) end
    local function llega(c, x, z)
        return c and x > c.caja[1] - TOL and x < c.caja[3] + TOL and z > c.caja[2] - TOL and z < c.caja[4] + TOL
    end
    for n = 1, #lista do
        local c = lista[n]
        for b = -1, 1, 2 do
            local x, z = (c.i + 1) * LADO, (b == 1 and c.j + 1 or c.j) * LADO
            local alLado, arriba = t[clave(c.i + 1, c.j)], t[clave(c.i, c.j + b)]
            if llega(c, x, z) and llega(t[clave(c.i + 1, c.j + b)], x, z) and not llega(alLado, x, z) and not llega(arriba, x, z) then
                if not alLado then poner(c.i + 1, c.j, { x, z, x, z })
                elseif not arriba then poner(c.i, c.j + b, { x, z, x, z }) end
            end
        end
    end
    local i1, j1, i2, j2 = math.huge, math.huge, -math.huge, -math.huge
    for _, c in ipairs(lista) do
        unir(uniones, c, t[clave(c.i + 1, c.j)], 1)
        unir(uniones, c, t[clave(c.i, c.j + 1)], 2)
        i1, j1, i2, j2 = min(i1, c.i), min(j1, c.j), max(i2, c.i), max(j2, c.j)
    end
    local sueltos = 0
    for _, c in ipairs(lista) do if impar(c) and not emparejar(c) then sueltos = sueltos + 1 end end
    local function falta(c)
        if #c.u ~= 2 or c.u[1].doble or c.u[2].doble then return 0 end
        local ax, az = punto(c.u[1]); local bx, bz = punto(c.u[2])
        return abs(min(ax, bx) - c.caja[1]) + abs(max(ax, bx) - c.caja[3]) + abs(min(az, bz) - c.caja[2]) + abs(max(az, bz) - c.caja[4])
    end
    for _ = 1, 8 do
        local cambio = false
        for _, u in ipairs(uniones) do
            if not u.doble then
                local antes, mejor, cual = u.k, nil, u.k
                for k = 1, 3 do
                    u.k = k
                    local f = falta(u.c) + falta(u.v)
                    if not mejor or f < mejor - 0.01 then mejor, cual = f, k end
                end
                u.k = cual
                if cual ~= antes then cambio = true end
            end
        end
        if not cambio then break end
    end
    local cruza, esquina = {}, {}
    for _, u in ipairs(uniones) do if u.eje == 1 and not u.doble then cruza[clave(u.v.i, u.v.j)] = true end end
    if #lista > 0 then
        for i = i1, i2 + 1 do
            local adentro = false
            for j = j1, j2 + 1 do
                esquina[clave(i, j)] = adentro
                if cruza[clave(i, j)] then adentro = not adentro end
            end
        end
    end
    for _, c in ipairs(lista) do tramos(c) end
    local zona = { x1 = i1 * LADO, z1 = j1 * LADO, x2 = (i2 + 1) * LADO, z2 = (j2 + 1) * LADO, cuadros = #lista, sueltos = sueltos }
    function zona.adentro(x, z)
        if x < zona.x1 or x >= zona.x2 or z < zona.z1 or z >= zona.z2 then return false end
        local i, j = floor(x / lado), floor(z / lado)
        local c = t[clave(i, j)]
        if not c then return esquina[clave(i, j)] end
        local r = esquina[clave(c.ei, c.ej)]
        for _, s in ipairs(c.s) do
            if cruzan(x, z, c.ei * lado, c.ej * lado, s[1], s[2], s[3], s[4]) then r = not r end
        end
        return r
    end
    return zona
end

local function toca(q, x, z)
    if q.adentro(x, z) then return true end
    if x < q.x1 - MARGEN or x > q.x2 + MARGEN or z < q.z1 - MARGEN or z > q.z2 + MARGEN then return false end
    for k = 0, 7 do if q.adentro(x + MARGEN * math.cos(k * math.pi / 4), z + MARGEN * math.sin(k * math.pi / 4)) then return true end end
    return false
end
local function enAlguna(zonas, x, z)
    for _, q in ipairs(zonas) do if toca(q, x, z) then return true end end
    return false
end

-- THE TOOLS. What each button picks; anything that is part of a building is left alone.
local function nombre(o) return o and tostring(o.Name) or "nadie" end
local function empieza(t, con) return string.sub(string.lower(t), 1, #con) == con end

local function arbol(o)
    local p = nombre(o:getParent())
    if p == "Trees" then return o end
    return nil, p
end
local function roca(con)
    return function(o)
        local n = nombre(o)
        if empieza(n, con) and nombre(o:getParent()) == "Props" then return o end
        return nil, n
    end
end
local PIEDRA, HIERRO = roca("env_mineable_stone"), roca("env_mineable_iron")
local function recurso(o)
    local sale = PIEDRA(o)
    if sale then return sale end
    return HIERRO(o)
end

-- guarda: property saved with the game. borra: what is destroyed. esconde: what is hidden.
local HERRAMIENTAS = {
    { zona = "TALA_ZONA", que = "arboles", lado = 8, guarda = "Pintado", borra = { { "COMP_TREE", arbol } } },
    { zona = "TALA_PIEDRA", que = "piedra", lado = 16, guarda = "PintadoPiedra", borra = { { "COMP_RESOURCE_CONTAINER", PIEDRA } } },
    { zona = "TALA_HIERRO", que = "hierro", lado = 16, guarda = "PintadoHierro", borra = { { "COMP_RESOURCE_CONTAINER", HIERRO } } },
    { zona = "TALA_BAYAS", que = "bayas", lado = 16, guarda = "PintadoBayas", esconde = { bayas = true } },
    { zona = "TALA_ARBUSTOS", que = "arbustos", lado = 8, guarda = "PintadoArbustos", esconde = { arbustos = true } },
    { zona = "TALA_TODO", que = "todo", lado = 8, guarda = "PintadoTodo", borra = { { "COMP_TREE", arbol }, { "COMP_RESOURCE_CONTAINER", recurso } },
        esconde = { bayas = true, arbustos = true } }
}

local COMP_TALA_BORRAR = { TypeName = "COMP_TALA_BORRAR", ParentType = "COMPONENT", Properties = {} }
for n, d in ipairs(HERRAMIENTAS) do
    COMP_TALA_BORRAR.Properties[n] = { Name = d.guarda, Type = "string", Default = "", Flags = { "SAVE_GAME" } }
end
COMP_TALA_BORRAR.armarZona, COMP_TALA_BORRAR.toca = armarZona, toca

function COMP_TALA_BORRAR:onEnabled()
    self.reloj, self.buscarA, self.leerA = 0, 5, 5
    self.cola, self.borrados, self.yaNo, self.h = {}, 0, 0, {}
    self.esconderA, self.cambio, self.noEsconde = { bayas = 0, arbustos = 0 }, {}, {}
    for n, d in ipairs(HERRAMIENTAS) do self.h[n] = { d = d, fallas = 0 } end
end

local function xz(v) return v[1] or v.x, v[3] or v.z end

-- The game keeps every function it is given to iterate, so these are always the same ones.
local junto
local function anotar(o) junto[#junto + 1] = o end
local function anotarCuadro(o)
    local n = tostring(o.Name)
    if string.sub(n, 1, 10) == "Zone TALA_" and string.find(n, " - alpha", 1, true) then junto[#junto + 1] = { o = o, n = n } end
end
local van
local function contar() van = van + 1 end
local function anotarBaya(o) if empieza(nombre(o), "berriescluster") then junto[#junto + 1] = o end end
local function recorrer(cosas, como, con)
    junto = {}
    cosas[como](cosas, con)
    local l = junto
    junto = nil
    return l
end
local function hijo(o, cual)
    for _, h in ipairs(recorrer(o, "forEachChild", anotar)) do if nombre(h) == cual then return h end end
end
local function sigue(o, cual)
    if not o then return false end
    local ok, n = pcall(nombre, o)
    return ok and n == cual
end

-- Finds the drawing tiles of each tool.
function COMP_TALA_BORRAR:buscar()
    local g = self:getLevel():getComponentManager("PlaCCompZoneGrid"):getFirst()
    if not g then return end
    self.terreno = g:getOwner()
    if not sigue(self.suelo, "Playable Terrain Origin") then self.suelo = hijo(self.terreno, "Playable Terrain Origin") end
    local cosas, como = self.suelo or self.terreno, self.suelo and "forEachChild" or "forEachChildRecursive"
    local perdido = false
    for _, h in ipairs(self.h) do if h.perdido then perdido = true end end
    van = 0
    cosas[como](cosas, contar)
    if van == self.vistos and not perdido then return end
    self.vistos = van
    local de = {}
    for _, c in ipairs(recorrer(cosas, como, anotarCuadro)) do
        local z = string.match(c.n, "^Zone (TALA_%u+)_NAME #")
        if z then
            local l = de[z] or { obj = {}, cual = {}, veces = {} }
            de[z] = l
            l.veces[c.n] = (l.veces[c.n] or 0) + 1
            table.insert(l.obj, c.o); table.insert(l.cual, l.veces[c.n])
        end
    end
    self.faltan = false
    for _, h in ipairs(self.h) do
        local l = de[h.d.zona]
        h.obj, h.cual, h.perdido = l and l.obj or {}, l and l.cual or {}, nil
        if #h.obj > 0 then h.tuvo = true else self.faltan = true end
        if #h.obj ~= (h.anotados or 0) then h.anotados = #h.obj; log(h.d.que .. ": el dibujo tiene " .. #h.obj .. " cuadros") end
    end
end

local minimo, maximo = { 0, 0, 0 }, { 0, 0, 0 }
-- Reads a batch of tiles. While the game hides the zones (PAINT menu closed) the last reading stays valid.
local function tanda(h)
    h.oculto = #h.obj > 0 and not h.obj[1].Active
    if h.oculto then h.va = nil return true end
    if not h.va then h.va, h.lee, h.leido = 1, {}, {} end
    local lado = h.d.lado + 2
    local hasta = min(h.va + POR_LECTURA - 1, #h.obj)
    for k = h.va, hasta do
        if h.obj[k]:buildMinMaxBounding(minimo, maximo) then
            local x1, z1 = xz(minimo)
            local x2, z2 = xz(maximo)
            if x2 >= x1 and z2 >= z1 and x2 - x1 <= lado and z2 - z1 <= lado then
                local cual = h.cual[k]
                h.lee[cual] = h.lee[cual] or {}
                table.insert(h.lee[cual], { x1, z1, x2, z2 })
                table.insert(h.leido, string.format("%d:%.1f,%.1f,%.1f,%.1f", cual, x1, z1, x2, z2))
            end
        end
    end
    h.va = hasta + 1
    if h.va <= #h.obj then return false end
    h.va = nil
    local llenas = {}
    for cual = 1, 200 do if h.lee[cual] then table.insert(llenas, h.lee[cual]) end end
    h.cajas, h.texto, h.lee, h.leido = llenas, table.concat(h.leido, " "), nil, nil
    return true
end

local function deTexto(t)
    local de, l = {}, {}
    for cual, a, b, c, d in string.gmatch(t, "(%d+):([%d.-]+),([%d.-]+),([%d.-]+),([%d.-]+)") do
        cual = tonumber(cual)
        if not de[cual] then de[cual] = {}; table.insert(l, de[cual]) end
        table.insert(de[cual], { tonumber(a), tonumber(b), tonumber(c), tonumber(d) })
    end
    return l
end

local function armar(h, cajas)
    local zonas, sueltos = {}, 0
    for n, r in ipairs(cajas) do
        local q = armarZona(r, h.d.lado)
        table.insert(zonas, q)
        sueltos = sueltos + q.sueltos
        log(string.format("%s, zona %d: %d cuadros de borde, x %.0f a %.0f, z %.0f a %.0f%s", h.d.que, n, q.cuadros, q.x1, q.x2, q.z1, q.z2,
            q.sueltos > 0 and ", " .. q.sueltos .. " sin cerrar" or ""))
    end
    return zonas, sueltos
end

-- Queues what is inside the area painted now and was not inside before.
function COMP_TALA_BORRAR:juntar(h, zonas)
    local ajenos, vistos, total = {}, {}, 0
    for _, b in ipairs(h.d.borra) do
        local tipo, elige = b[1], b[2]
        for _, c in ipairs(recorrer(self:getLevel():getComponentManager(tipo):getAllComponent(), "forEach", anotar)) do
            total = total + 1
            local o = c:getOwner()
            local x, z = xz(o:getGlobalPosition())
            if enAlguna(zonas, x, z) and not enAlguna(h.hechas, x, z) then
                local sale, otro = elige(o)
                local id = sale and sale:getId()
                if id and not vistos[id] then vistos[id] = true; table.insert(self.cola, id)
                elseif otro and (tipo == "COMP_TREE" or nombre(o:getParent()) ~= "Trees") then
                    otro = string.gsub(otro, "%d+", "#")
                    ajenos[otro] = (ajenos[otro] or 0) + 1
                end
            end
        end
    end
    local otros = {}
    for k, n in pairs(ajenos) do if #otros < 8 then table.insert(otros, k .. "=" .. n) end end
    self.que = h.d.que
    log(self.que .. ": " .. total .. " revisados, para borrar: " .. #self.cola
        .. (#otros > 0 and ", de otra cosa y no se tocan: " .. table.concat(otros, " ") or ""))
    self.muestra = {}
    for n = 1, min(20, #self.cola) do self.muestra[n] = self.cola[n] end
end

function COMP_TALA_BORRAR:borrar()
    local nivel = self:getLevel()
    for _ = 1, POR_CUADRO do
        local id = table.remove(self.cola)
        if not id then break end
        local o = nivel:find(id)
        if o then o:destroy(); self.borrados = self.borrados + 1 else self.yaNo = self.yaNo + 1 end
    end
    if #self.cola == 0 then
        log(self.que .. ", borrados: " .. self.borrados .. (self.yaNo > 0 and ", ya no estaban: " .. self.yaNo or ""))
        self.borrados, self.yaNo, self.controlarA = 0, 0, self.reloj + 2
    end
end

function COMP_TALA_BORRAR:controlar()
    self.controlarA = nil
    local quedan = 0
    for _, id in ipairs(self.muestra) do if self:getLevel():find(id) then quedan = quedan + 1 end end
    log("control de " .. self.que .. ": de " .. #self.muestra .. " borrados, siguen " .. quedan)
end

function COMP_TALA_BORRAR:pintadas(cosa)
    local l = {}
    for _, h in ipairs(self.h) do
        if h.d.esconde and h.d.esconde[cosa] and h.hechas and not h.roto then for _, q in ipairs(h.hechas) do table.insert(l, q) end end
    end
    return l
end

-- Bushes and flowers are shrunk instead of disabled: the game keeps enabling them again. Berries are disabled.
local CHICO = 0.001
local function achicado(o) return o.Scale.x < 0.5 end
local ESCONDER = {}
function ESCONDER.arbustos(self, zonas, cambio)
    if not sigue(self.matas, "Props") then
        local b = hijo(self.terreno, "Biomes")
        self.matas = b and hijo(b, "Props")
        if not self.matas then error("no se encontro Biomes > Props") end
    end
    local vuelven, nuevos, total = 0, 0, 0
    for _, o in ipairs(recorrer(self.matas, "forEachChild", anotar)) do
        total = total + 1
        local x, z = xz(o:getGlobalPosition())
        if enAlguna(zonas, x, z) then
            if not achicado(o) then o:setScale(CHICO); nuevos = nuevos + 1 end
        elseif cambio and achicado(o) then o:setScale(1); vuelven = vuelven + 1 end
    end
    return total, nuevos, vuelven
end

function ESCONDER.bayas(self, zonas)
    if not sigue(self.bayas, "Dynamic Berries Manager") then
        self.bayas = nil
        for _, c in ipairs(recorrer(self:getLevel():getComponentManager("COMP_RESOURCE_CONTAINER"):getAllComponent(), "forEach", anotar)) do
            local o = c:getOwner()
            if empieza(nombre(o), "berries for") then
                o = o:getParent()
                while o and nombre(o) ~= "Dynamic Berries Manager" do o = o:getParent() end
                self.bayas = o
                if o then break end
            end
        end
        if not self.bayas then return 0, 0, 0 end
    end
    local vuelven, nuevos, total = 0, 0, 0
    for _, o in ipairs(recorrer(self.bayas, "forEachChildRecursive", anotarBaya)) do
        total = total + 1
        local x, z = xz(o:getGlobalPosition())
        local adentro = enAlguna(zonas, x, z)
        if adentro and o.Active then o.Active = false; nuevos = nuevos + 1
        elseif not adentro and not o.Active then o.Active = true; vuelven = vuelven + 1 end
    end
    return total, nuevos, vuelven
end

function COMP_TALA_BORRAR:esconder(cosa)
    if self.noEsconde[cosa] or not self.terreno then return false end
    local cambio = self.cambio[cosa]
    if not cambio and self.reloj < self.esconderA[cosa] then return false end
    self.esconderA[cosa] = self.reloj + 5
    local zonas = self:pintadas(cosa)
    if not cambio and #zonas == 0 then return false end
    self.cambio[cosa] = nil
    self.hizo = "esconder " .. cosa
    local bien, total, nuevos, vuelven = pcall(ESCONDER[cosa], self, zonas, cambio)
    if not bien then
        self.noEsconde[cosa] = true
        log(cosa .. ": ERROR al esconder, no se esconden mas hasta volver a cargar: " .. corto(total))
    elseif nuevos + vuelven > 0 then log(cosa .. ": " .. total .. " en el mapa, se esconden " .. nuevos .. ", vuelven " .. vuelven) end
    return true
end
function COMP_TALA_BORRAR:avisar(h) for cosa in pairs(h.d.esconde or {}) do self.cambio[cosa] = true end end

-- Decides what to do with a finished reading.
function COMP_TALA_BORRAR:mirar(h)
    local guardado = self[h.d.guarda] or ""
    if not h.hechas then
        if guardado ~= "si" then
            h.hechas, h.hecha, h.vista = armar(h, deTexto(guardado)), guardado, guardado
            if #h.hechas > 0 then self:avisar(h) end
        elseif #h.obj == 0 or h.oculto then
            if not h.aviso then h.aviso = true; log(h.d.que .. ": la partida tiene pintura y el juego todavia no la muestra: espera") end
        else
            h.hechas, h.hecha, h.vista = armar(h, h.cajas), h.texto, h.texto
            self[h.d.guarda] = h.texto
            if #h.hechas > 0 then log(h.d.que .. ": ya estaban pintadas " .. #h.hechas .. " zonas"); self:avisar(h) end
        end
        return
    end
    if h.oculto then
        if not h.pintando then return end
        h.vista = h.texto
    end
    if #h.obj == 0 and not h.tuvo then return end
    h.pintando = h.texto ~= h.vista
    if h.pintando then h.vista = h.texto return end
    if h.texto == h.hecha then return end
    local zonas, sueltos = armar(h, h.cajas)
    h.hecha = h.texto
    if sueltos > 0 then log(h.d.que .. ": borde sin cerrar, no se sabe que es adentro y no se hace nada") return end
    self[h.d.guarda] = h.texto
    if #zonas == 0 then log(h.d.que .. ": no queda nada pintado") end
    if h.d.borra and #zonas > 0 then self.hizo = "aplicar " .. h.d.que; self:juntar(h, zonas) end
    self:avisar(h)
    h.hechas = zonas
end

local function romper(h, que, err)
    h.roto = true
    log(h.d.que .. ": ERROR al " .. que .. ", este boton no hace nada mas hasta volver a cargar: " .. corto(err))
end

function COMP_TALA_BORRAR:medir(dt)
    if not self.hizo then self.normal = self.normal and self.normal * 0.95 + dt * 0.05 or dt return 0 end
    local extra, que = max(0, dt - (self.normal or dt)), self.hizo
    self.hizo, self.picos = nil, self.picos or {}
    if extra > (self.picos[que] or 0) + 0.005 then
        self.picos[que] = extra
        log(string.format("tiempo: %s suma %.0f ms al cuadro de %.0f ms", que, extra * 1000, (self.normal or dt) * 1000))
    end
    return extra, que
end

local function paso(self, dt)
    local extra, que = self:medir(dt)
    if que == "buscar" then
        self.buscarA = self.reloj + (self.faltan and max(2, min(15, extra * 50)) or 30)
    end
    if #self.cola > 0 then self:borrar() return end
    if self.controlarA and self.reloj >= self.controlarA then self:controlar() end
    if self.turno then
        local h = self.h[self.turno]
        if h.roto or h.perdido then self.turno = self.turno + 1
        else
            self.hizo = "leer " .. h.d.que
            local ok, listo = pcall(tanda, h)
            if not ok then
                h.va, h.perdido, h.fallas, self.buscarA = nil, true, h.fallas + 1, self.reloj
                if h.fallas >= 5 then romper(h, "leer", listo) end
            elseif listo then
                h.fallas = 0
                self.turno = self.turno + 1
                local bien, err = pcall(self.mirar, self, h)
                if not bien then self.cola = {}; romper(h, "aplicar", err) end
            end
        end
        if self.turno > #self.h then
            local pintando = false
            for _, q in ipairs(self.h) do if q.pintando and not q.roto then pintando = true end end
            self.turno, self.leerA = nil, self.reloj + (pintando and 0.7 or 2)
        end
        return
    end
    if self.reloj >= self.buscarA then self.hizo, self.buscarA = "buscar", self.reloj + 2; self:buscar() return end
    if self.terreno and self.reloj >= self.leerA then self.turno = 1 return end
    if self:esconder("arbustos") then return end
    self:esconder("bayas")
end

function COMP_TALA_BORRAR:update()
    if not self.reloj or self.roto then return end
    local dt = self:getLevel():getUnscaledDeltaTime()
    self.reloj = self.reloj + dt
    local ok, err = pcall(paso, self, dt)
    if not ok then self.roto = true; log("ERROR, no se hace nada mas hasta volver a cargar: " .. corto(err)) end
end

mod:registerClass(COMP_TALA_BORRAR)
mod:registerPrefabComponent("PREFAB_MANAGER", { DataType = "COMP_TALA_BORRAR" })
