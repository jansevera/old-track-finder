-- Old Track Finder
-- Lists every stretch of rail track that is NOT high speed or NOT electrified,
-- so you can find the last leftovers for the "No country for old trains" achievement.
--
-- Everything runs in the GUI state (api.engine is read-only there), so it never
-- changes your savegame.

local window, table_, summaryText, statusText
local clusters = {}
local selectedIdx = nil

local function safe(f, ...)
    local ok, r = pcall(f, ...)
    if ok then return r end
    return nil
end

local function xyz(p)
    if p == nil then return nil end
    local x = safe(function() return p.x end) or safe(function() return p[1] end)
    local y = safe(function() return p.y end) or safe(function() return p[2] end)
    local z = safe(function() return p.z end) or safe(function() return p[3] end)
    if x and y then return x, y, z or 0 end
    return nil
end

local function forEachEntity(fn)
    if api.engine.forEachEntity then
        api.engine.forEachEntity(fn)
        return true
    end
    -- fallback: game.interface is also reachable from the GUI state
    local gi = game and game.interface
    if gi and gi.getEntities then
        local area = { pos = { 0, 0 }, radius = 100000 }
        for _, t in ipairs({ "CONSTRUCTION", "BASE_EDGE" }) do
            local ids = safe(gi.getEntities, area, { type = t })
            if ids then
                for _, id in pairs(ids) do fn(id) end
            end
        end
        return true
    end
    return false
end

local function trackTypeName(idx)
    local rep = api.res and api.res.trackTypeRep
    if not rep then return nil end
    return safe(function() return rep.getName(idx) end)
end

local function isHighSpeed(idx, name)
    if name then return name:lower():find("high_speed", 1, true) ~= nil end
    local rep = api.res and api.res.trackTypeRep
    local hs = rep and safe(function() return rep.find("high_speed.lua") end)
    return hs ~= nil and hs == idx
end

-- ---------------------------------------------------------------- scanning

local function scan()
    local CT = api.type.ComponentType
    local nodePos = {}
    local function getNodePos(n)
        local c = nodePos[n]
        if c == nil then
            local comp = safe(api.engine.getComponent, n, CT.BASE_NODE)
            local x, y, z = xyz(comp and comp.position)
            c = x and { x, y, z } or false
            nodePos[n] = c
        end
        return c or nil
    end

    local frozen = {}        -- edge id -> construction file name
    local offenders = {}     -- list of {id, n0, n1, len, noHS, noCat, typeName}
    local totalLen, goodLen = 0, 0

    local ok = forEachEntity(function(e)
        local bet = safe(api.engine.getComponent, e, CT.BASE_EDGE_TRACK)
        if bet then
            local be = safe(api.engine.getComponent, e, CT.BASE_EDGE)
            if be then
                local p0, p1 = getNodePos(be.node0), getNodePos(be.node1)
                local len = 0
                if p0 and p1 then
                    local dx, dy, dz = p0[1]-p1[1], p0[2]-p1[2], p0[3]-p1[3]
                    len = math.sqrt(dx*dx + dy*dy + dz*dz)
                end
                local name = trackTypeName(bet.trackType)
                local noHS = not isHighSpeed(bet.trackType, name)
                local noCat = not bet.catenary
                totalLen = totalLen + len
                if noHS or noCat then
                    offenders[#offenders + 1] = {
                        id = e, n0 = be.node0, n1 = be.node1, len = len,
                        noHS = noHS, noCat = noCat, typeName = name or tostring(bet.trackType),
                    }
                else
                    goodLen = goodLen + len
                end
            end
        else
            local con = safe(api.engine.getComponent, e, CT.CONSTRUCTION)
            if con and con.frozenEdges then
                local fname = con.fileName or "construction"
                for i = 1, #con.frozenEdges do
                    frozen[con.frozenEdges[i]] = fname
                end
            end
        end
    end)
    if not ok then return nil, "api.engine.forEachEntity is not available in this game version" end

    -- group touching offender edges into stretches (union-find over nodes)
    local parent = {}
    local function find(a)
        while parent[a] ~= a do
            parent[a] = parent[parent[a]]
            a = parent[a]
        end
        return a
    end
    local function union(a, b)
        if parent[a] == nil then parent[a] = a end
        if parent[b] == nil then parent[b] = b end
        local ra, rb = find(a), find(b)
        if ra ~= rb then parent[ra] = rb end
    end
    for _, o in ipairs(offenders) do union(o.n0, o.n1) end

    local groups = {}
    for _, o in ipairs(offenders) do
        local r = find(o.n0)
        local g = groups[r]
        if not g then
            g = { edges = 0, len = 0, noHS = 0, noCat = 0, sx = 0, sy = 0, sz = 0, pts = 0,
                  types = {}, construction = nil, firstEdge = o.id }
            groups[r] = g
        end
        g.edges = g.edges + 1
        g.len = g.len + o.len
        if o.noHS then g.noHS = g.noHS + 1 end
        if o.noCat then g.noCat = g.noCat + 1 end
        g.types[o.typeName] = true
        if frozen[o.id] then g.construction = frozen[o.id] end
        for _, n in ipairs({ o.n0, o.n1 }) do
            local p = getNodePos(n)
            if p then g.sx, g.sy, g.sz, g.pts = g.sx + p[1], g.sy + p[2], g.sz + p[3], g.pts + 1 end
        end
    end

    local list = {}
    for _, g in pairs(groups) do
        if g.pts > 0 then
            g.x, g.y, g.z = g.sx / g.pts, g.sy / g.pts, g.sz / g.pts
            local t = {}
            for k in pairs(g.types) do t[#t + 1] = k end
            table.sort(t)
            g.typeStr = table.concat(t, ", ")
            list[#list + 1] = g
        end
    end
    table.sort(list, function(a, b) return a.len > b.len end)
    return list, nil, totalLen, goodLen
end

-- ---------------------------------------------------------------- camera

local function jumpTo(g)
    local cam = safe(function() return game.gui.getCamera() end)
    if type(cam) == "table" then
        local new = {}
        for k, v in pairs(cam) do new[k] = v end
        if cam.x ~= nil or cam.y ~= nil then
            new.x, new.y = g.x, g.y
        else
            new[1], new[2] = g.x, g.y
            if type(new[3]) == "number" then new[3] = 120 end -- zoom in (distance)
        end
        safe(function() game.gui.setCamera(new) end)
    else
        safe(function() game.gui.setCamera({ g.x, g.y, 120, 0, 0.6 }) end)
    end
end

-- ---------------------------------------------------------------- UI

local function reasonOf(g)
    local r = {}
    if g.noHS > 0 then r[#r + 1] = "not high speed" end
    if g.noCat > 0 then r[#r + 1] = "no catenary" end
    return table.concat(r, " + ")
end

local function refresh()
    local list, err, total, good = scan()
    clusters = list or {}
    selectedIdx = nil
    table_:deleteAll()
    if err then
        statusText:setText(err)
        return
    end
    for i, g in ipairs(clusters) do
        table_:addRow({
            api.gui.comp.TextView.new(tostring(i)),
            api.gui.comp.TextView.new(string.format("%.0f m", g.len)),
            api.gui.comp.TextView.new(reasonOf(g)),
            api.gui.comp.TextView.new(g.typeStr),
            api.gui.comp.TextView.new(g.construction and (g.construction:gsub("^.*/", "")) or "open track"),
            api.gui.comp.TextView.new(string.format("%.0f, %.0f", g.x, g.y)),
        })
        print(string.format("[OldTrackFinder] #%d  %.0f m  %s  [%s]  at x=%.0f y=%.0f  %s",
            i, g.len, reasonOf(g), g.typeStr, g.x, g.y, g.construction or ""))
    end
    local km = (total or 0) / 1000
    summaryText:setText(string.format("%d leftover stretch(es).  Total track: %.1f km (%.1f km already OK).",
        #clusters, km, (good or 0) / 1000))
    if #clusters == 0 then
        statusText:setText(km >= 100 and "Nothing left - the achievement should unlock!"
            or "All track is OK, but you need at least 100 km of it.")
    else
        statusText:setText("Click a row, then 'Go to selected'.")
    end
end

local function buildWindow()
    local layout = api.gui.layout.BoxLayout.new("VERTICAL")
    summaryText = api.gui.comp.TextView.new("Press Scan.")
    statusText = api.gui.comp.TextView.new("")

    table_ = api.gui.comp.Table.new(6, "SINGLE")
    table_:setHeader({
        api.gui.comp.TextView.new("#"),
        api.gui.comp.TextView.new("Length"),
        api.gui.comp.TextView.new("Problem"),
        api.gui.comp.TextView.new("Track type"),
        api.gui.comp.TextView.new("Part of"),
        api.gui.comp.TextView.new("Map x, y"),
    })
    table_:onSelect(function(i)
        selectedIdx = i >= 0 and (i + 1) or nil
        if selectedIdx and clusters[selectedIdx] then jumpTo(clusters[selectedIdx]) end
    end)

    local scanBtn = api.gui.comp.Button.new(api.gui.comp.TextView.new("Scan"), true)
    scanBtn:onClick(function() refresh() end)
    local goBtn = api.gui.comp.Button.new(api.gui.comp.TextView.new("Go to selected"), true)
    goBtn:onClick(function()
        if selectedIdx and clusters[selectedIdx] then jumpTo(clusters[selectedIdx]) end
    end)

    local row = api.gui.layout.BoxLayout.new("HORIZONTAL")
    row:addItem(scanBtn)
    row:addItem(goBtn)

    layout:addItem(summaryText)
    layout:addItem(row)
    layout:addItem(table_)
    layout:addItem(statusText)

    window = api.gui.comp.Window.new("Old Track Finder", layout)
    safe(function() window:setResizable(true) end)
    safe(function() window:setSize(api.gui.util.Size.new(640, 420)) end)
    safe(function() window:addHideOnCloseHandler() end)
    safe(function() window:setVisible(false, false) end)
end

local buttonAdded = false
local function addOpenButton()
    buttonAdded = true
    local btn = api.gui.comp.Button.new(api.gui.comp.TextView.new("Old tracks"), true)
    btn:onClick(function()
        local show = not window:isVisible()
        window:setVisible(show, true)
        if show then refresh() end
    end)
    local ok = pcall(function()
        api.gui.util.getById("gameInfo"):getLayout():addItem(btn)
    end)
    if not ok then
        -- fallback: just open the window right away
        window:setVisible(true, true)
        refresh()
    end
end

function data()
    return {
        guiInit = function()
            buildWindow()
        end,
        -- The top bar ("gameInfo") builds its layout in its own guiInit, so the
        -- button is added on the first update, after every guiInit has run.
        guiUpdate = function()
            if not buttonAdded and window then addOpenButton() end
        end,
    }
end
