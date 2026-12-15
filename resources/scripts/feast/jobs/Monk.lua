-- Monk
--   Combos and most actions build Chakra (max 5), spent by The Forbidden
--   Chakra and Enlightenment. Brotherhood lets the party's weaponskills and
--   spells give the Monk Chakra.
-- Melee role actions and Raw Destruction are in Roles.lua.
-- Runs with Common.lua's helpers in scope.

local CHAKRA_MAX=5
local function chakra(a) gain(a,"chakra",1,CHAKRA_MAX) end

chain({{"bootshine",1000},{"true_strike",1200},{"snap_punch",1400}},
    {on_hit=function(a) chakra(a) end})
chain({{"four_point_fury",600},{"rockbreaker",800}},
    {wide=true, after=function(a) chakra(a) end})
action("six_sided_star",{
    run=function(a,b)
        damage(a,b,2400)
        chakra(a)
    end})
action("the_forbidden_chakra",{
    check=require_resource("chakra",CHAKRA_MAX),
    run=function(a,b)
        gain(a,"chakra",-CHAKRA_MAX,CHAKRA_MAX)
        damage(a,b,2000)
    end})
action("enlightenment",{
    check=require_resource("chakra",CHAKRA_MAX),
    run=function(a,b)
        gain(a,"chakra",-CHAKRA_MAX,CHAKRA_MAX)
        line(a,b,D.enlightenment.range,1200)
    end})
hit("tornado_kick",1800)
action("shoulder_tackle",{
    check=bound,
    run=function(a,b)
        move(a,b.x,b.y,b.z)
        damage(a,b,800)
    end})
action("axe_kick",{
    run=function(a)
        area(a,a,D.axe_kick.radius,1000,function() chakra(a) end)
    end})
-- 10% more damage, and 10% more again on the next weaponskill.
action("riddle_of_fire",{
    run=function(a)
        buff(a,a,"riddle_of_fire",6)
        buff(a,a,"riddle_weapon",6)
    end})
action("riddle_of_earth",{
    run=function(a) shield(a,a,"riddle_of_earth",2500,6) end})
action("brotherhood",{
    run=function(a) partybuff(a,"brotherhood",10) end})

define_job{
    id=JOB.MNK,
    role="melee",
    resources={"chakra"},
}

damage_dealt("riddle_of_fire",1.1)
damage_dealt("brotherhood",1.05)
damage_taken("riddle_of_earth",0.9)

-- Riddle of Fire's bonus for the next weaponskill (riddle_weapon).
damage_dealt(function(a,p) if p and p.riddle_active then return 1.1 end end)
before_action(function(a,d,p)
    if d.weapon and has(a.id,"riddle_weapon") then p.riddle_active=true end
end)
after_action(function(a,d,p)
    if p.riddle_active then
        p.riddle_active=false
        a.statuses.riddle_weapon=nil
    end
end)

-- Brotherhood: each weaponskill or spell of a party member under it has a
-- 50% chance to give the Monk who used it a Chakra.
after_action(function(a,d)
    if (d.spell or d.weapon) and has(a.id,"brotherhood") then
        local monk=state(a.statuses.brotherhood.source)
        if valid(monk) and player(monk) and math.random()<.5 then chakra(monk) end
    end
end)
