local FACTIONS = { Horde = true, Alliance = true }

local function each(fn)
    local ns = boot()
    for map, data in pairs(ns.BossData) do
        for i, boss in ipairs(data.bosses) do fn(map, boss, i, data) end
    end
end

local function encounters(boss)
    local ids = { boss.encounter }
    for _, id in ipairs(boss.also or {}) do ids[#ids + 1] = id end
    return ids
end

test("every dungeon and raid of WoW: Forever has a boss list", function()
    local ns = boot()
    for _, map in ipairs({ 389, 36, 43, 33, 34, 48, 90, 47, 189, 2999, 2959, 3001, 2970, 3039, 2998, 3065,
        2994, 2974, 129, 70, 209, 109, 289, 349, 230, 229, 329, 429, 249, 2981, 3052 }) do
        ok(ns.BossData[map] and #ns.BossData[map].bosses > 0, "no bosses for map " .. map)
    end
end)

test("every boss has a name and something to recognize its death by", function()
    each(function(map, boss, i)
        ok(type(boss.name) == "string" and boss.name ~= "", map .. " boss " .. i .. " has no name")
        ok(boss.encounter == nil or type(boss.encounter) == "number", boss.name)
        ok(boss.npc == nil or type(boss.npc) == "number", boss.name)
        ok(boss.encounter or boss.npc, boss.name .. " has no encounter and no NPC")
        ok(boss.faction == nil or FACTIONS[boss.faction], boss.name)
        ok(boss.rare == nil or boss.rare == true, boss.name)
    end)
end)

test("encounters, NPCs and names are unique within a map", function()
    local seen = {}
    each(function(map, boss)
        local keys = { "n" .. boss.name, boss.npc and "c" .. boss.npc }
        for _, id in ipairs(encounters(boss)) do keys[#keys + 1] = "e" .. id end
        for _, key in pairs(keys) do
            ok(not seen[map .. key], map .. " has " .. key .. " twice")
            seen[map .. key] = true
        end
    end)
end)

test("every wing has a boss that isn't rare, and rares come last in it", function()
    local normal, rare = {}, {}
    each(function(map, boss, _, data)
        local wing = map .. (boss.wing or "")
        normal[wing] = normal[wing] or false
        if boss.rare then
            rare[wing] = true
        else
            ok(not rare[wing], boss.name .. " comes after a rare")
            normal[wing] = true
        end
        eq(boss.wing ~= nil, data.bosses[1].wing ~= nil, boss.name .. ": all or none of a map's bosses have a wing")
    end)
    for wing, found in pairs(normal) do ok(found, wing .. " has only rares") end
end)

test("areas and zone maps only name wings that exist", function()
    local ns = boot()
    for map, data in pairs(ns.BossData) do
        local wings = {}
        for _, boss in ipairs(data.bosses) do wings[boss.wing or ""] = true end
        for _, list in ipairs({ data.areas or {}, data.zones or {} }) do
            for place, wing in pairs(list) do ok(wings[wing], map .. ": " .. place) end
        end
    end
end)

-- Encounter IDs the game itself reported, by map.
local RECORDED = {
    [47] = { 2773, 2774, 2775, 2776, 2777, 2778 },
    [70] = { 547, 548, 549, 551, 552, 553, 554, 1887 },
    [109] = { 3582, 3583, 3584, 3586, 3587, 3588, 3589 },
    [129] = { 2780, 2781, 2782, 2784, 2785 },
    [189] = { 444, 446, 447, 448, 449, 450, 2779 },
    [209] = { 593, 595, 596, 597, 598, 599, 600 },
    [229] = { 267, 268, 269, 270, 272, 273, 274, 275, 3062, 3063, 3068, 3069 },
    [349] = { 422, 423, 424, 425, 426, 427, 428, 429 },
    [2959] = { 3298, 3299, 3300, 3301, 3302, 3303, 3310, 3311 },
    [2970] = { 3474, 3475, 3476, 3478, 3479, 3511 },
    [2974] = { 3316, 3322, 3323, 3327, 3334, 3336 },
    [2994] = { 3403, 3409, 3410, 3415, 3418 },
    [2998] = { 3480, 3481, 3482 },
    [3039] = { 3449, 3450, 3451, 3452, 3453 },
}

test("every encounter seen in the game is in the data", function()
    local known = {}
    each(function(map, boss)
        for _, id in ipairs(encounters(boss)) do known[map .. ":" .. id] = true end
    end)
    for map, ids in pairs(RECORDED) do
        for _, id in ipairs(ids) do ok(known[map .. ":" .. id], "map " .. map .. " lacks encounter " .. id) end
    end
end)

test("a boss that dies in another's fight names an encounter of its own instance", function()
    local ns = boot()
    for map, data in pairs(ns.BossData) do
        local known = {}
        for _, boss in ipairs(data.bosses) do if boss.encounter then known[boss.encounter] = true end end
        for _, boss in ipairs(data.bosses) do
            if boss.with then ok(known[boss.with] and not boss.encounter, map .. ": " .. boss.name) end
        end
    end
end)
