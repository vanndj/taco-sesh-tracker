local function stats() return boot().Stats end

test("a new set has honor, kills, rank points and reputation at zero", function()
    local s = stats().New()
    eq(s.honor, 0); eq(s.honorKills, 0); eq(s.rankPoints, 0); eq(next(s.rep), nil)
end)

test("honor, honorable kills and rank points only go up", function()
    local Stats = stats(); local s = Stats.New()
    Stats.AddHonor(s, 100); Stats.AddHonor(s, -40); Stats.AddHonor(s, nil)
    Stats.AddHonorKills(s, 2); Stats.AddHonorKills(s, -1)
    Stats.AddRankPoints(s, 50); Stats.AddRankPoints(s, -5)
    eq(s.honor, 100); eq(s.honorKills, 2); eq(s.rankPoints, 50)
end)

test("reputation nets gains and losses per faction", function()
    local Stats = stats(); local s = Stats.New()
    Stats.AddRep(s, 529, "Argent Dawn", 100); Stats.AddRep(s, 529, "Argent Dawn", -30)
    Stats.AddRep(s, 21, "Booty Bay", -25)
    eq(s.rep[529].net, 70); eq(s.rep[529].name, "Argent Dawn"); eq(s.rep[21].net, -25)
end)

test("the top faction has the largest change either way; ties go to the lower ID", function()
    local Stats = stats(); local s = Stats.New()
    eq(Stats.TopRep(s), nil)
    Stats.AddRep(s, 529, "Argent Dawn", 100); Stats.AddRep(s, 21, "Booty Bay", -125)
    eq(Stats.TopRep(s).id, 21); eq(Stats.TopRep(s).net, -125); eq(Stats.TopRep(s).name, "Booty Bay")
    Stats.AddRep(s, 529, "Argent Dawn", 25)
    eq(Stats.TopRep(s).id, 21)
    Stats.AddRep(s, 529, "Argent Dawn", 1)
    eq(Stats.TopRep(s).id, 529)
end)

test("the reputation list is sorted and drops factions that net to zero", function()
    local Stats = stats(); local s = Stats.New()
    Stats.AddRep(s, 47, "Ironforge", 60); Stats.AddRep(s, 730, "Stormpike Guard", 1125)
    Stats.AddRep(s, 72, "Stormwind", 10); Stats.AddRep(s, 72, "Stormwind", -10)
    Stats.AddRep(s, 87, "Bloodsail Buccaneers", -25)
    local l = Stats.RepList(s)
    eq(#l, 3); eq(l[1].id, 730); eq(l[2].id, 47); eq(l[3].id, 87)
end)

test("a copy keeps every counter and does not share reputation", function()
    local Stats = stats(); local s = Stats.New()
    Stats.AddHonor(s, 10); Stats.AddHonorKills(s, 2); Stats.AddRankPoints(s, 3); Stats.AddRep(s, 529, "Argent Dawn", 5)
    local c = Stats.Copy(s)
    Stats.AddRep(s, 529, "Argent Dawn", 5)
    eq(c.honor, 10); eq(c.honorKills, 2); eq(c.rankPoints, 3); eq(c.rep[529].net, 5); eq(c.rep[529].name, "Argent Dawn")
end)

test("repair fills sets saved before honor existed", function()
    local Stats = stats(); local s = Stats.New()
    s.honor, s.honorKills, s.rankPoints, s.rep = nil, nil, nil, nil
    s.kills = 7
    Stats.Repair(s)
    eq(s.kills, 7); eq(s.honor, 0); eq(s.honorKills, 0); eq(s.rankPoints, 0); eq(next(s.rep), nil)
end)

test("repair drops damaged reputation and counters, keeping the good", function()
    local Stats = stats(); local s = Stats.New()
    s.honor = "lots"
    s.rep = { [529] = { name = "Argent Dawn", net = 5 }, [21] = "x", [47] = { name = "Ironforge", net = "y" },
        junk = { name = "Junk", net = 1 }, [72] = { net = 3 } }
    Stats.Repair(s)
    eq(s.honor, 0); eq(s.rep[529].net, 5); eq(s.rep[21], nil); eq(s.rep[47], nil); eq(s.rep.junk, nil)
    eq(type(s.rep[72].name), "string")
    s.rep = "broken"; Stats.Repair(s); eq(next(s.rep), nil)
end)

test("old closed sessions and runs of every character are repaired at load", function()
    local old = { start = 5, stop = 65, played = 60, stats = { kills = 1 }, runs = { { name = "Farm", kind = "manual", stats = {} } } }
    local ns = boot(function()
        TacoSeshDB = { version = 1, characters = { ["Alt-Stormrage"] = { sessions = { old } } } }
    end)
    eq(old.stats.honor, 0); eq(old.runs[1].stats.honorKills, 0); eq(old.stats.kills, 1)
    ns.History:SetCharacter("Alt-Stormrage"); ns.History:Toggle()
    ns.History:Select(2); eq(ns.History.record.title:GetText(), "Farm")
end)
