-- Loads every job onto the engine. The server (combat.rs) calls this after
-- Engine.lua with the engine table, ActionData.lua's table and a function
-- that reads a script under resources/scripts/feast/.
--
-- Common.lua comes first and returns the shared helpers and registries (L).
-- Every other file then runs with L in scope, in this order. White Mage is
-- first because it tags the actions Engine.lua defined; Roles.lua before the
-- jobs that share its role actions; then the jobs by ClassJob ID. The order
-- also decides the order of their effects within one hook (two damage
-- multipliers, two after_damage effects), which rarely matters.
local FILES={
    "WhiteMage.lua",
    "Roles.lua",
    "Paladin.lua",
    "Monk.lua",
    "Warrior.lua",
    "Dragoon.lua",
    "Bard.lua",
    "BlackMage.lua",
    "Summoner.lua",
    "Scholar.lua",
    "Ninja.lua",
    "Machinist.lua",
    "DarkKnight.lua",
    "Astrologian.lua",
    "Samurai.lua",
    "RedMage.lua",
    "Gunbreaker.lua",
    "Dancer.lua",
    "Reaper.lua",
    "Sage.lua",
}

return function(M,D,read_script)
    local function run(name,env)
        local chunk=assert(load(read_script("jobs/"..name),"@feast/jobs/"..name,"t",env or _ENV))
        return chunk()
    end
    local L=run("Common.lua")(M,D)
    for _,name in ipairs(FILES) do
        -- Each file gets its own table for globals, with L behind it.
        run(name,setmetatable({},{__index=L}))
    end
    L.finish()
end
