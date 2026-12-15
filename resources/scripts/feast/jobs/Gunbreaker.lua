-- Gunbreaker
--   Combos load cartridges (max 2), spent by Burst Strike, Fated Circle and
--   the Gnashing Fang combo, whose steps ready Continuation follow-ups.
--   Draw and Junction depends on the target's role.
-- Tank role actions and Aegis Boon are in Roles.lua.
-- Runs with Common.lua's helpers in scope.

local CARTRIDGES_MAX=2
local function cartridges(a,n) gain(a,"cartridges",n,CARTRIDGES_MAX) end

chain({{"keen_edge",1000},{"brutal_shell",1200},{"solid_barrel",1400}},
    {on_hit=function(a,_,i)
        if i==2 then
            shield(a,a,"brutal_shell",1200,10)
        elseif i==3 then
            cartridges(a,1)
        end
     end})
chain({{"demon_slice",600},{"demon_slaughter",800}},
    {wide=true,
     after=function(a,_,i)
        if i==2 then
            shield(a,a,"brutal_shell",800,10)
            cartridges(a,1)
        end
     end})
-- Each step heals for its damage and readies the matching Continuation.
local READY={"ready_rip","ready_tear","ready_gouge"}
chain({{"gnashing_fang",1400},{"savage_claw",1600},{"wicked_talon",1800}},
    {first_check=require_resource("cartridges",1),
     on_hit=function(a,_,i,n)
        if i==1 then cartridges(a,-1) end
        heal(a,a,n,true)
        a.statuses.ready_rip=nil
        a.statuses.ready_tear=nil
        a.statuses.ready_gouge=nil
        buff(a,a,READY[i],5)
     end})
-- The next weaponskill deals 50% more.
action("lightning_shot",{
    run=function(a,b)
        damage(a,b,800)
        buff(a,a,"lightning_bonus",5)
    end})
action("burst_strike",{
    check=require_resource("cartridges",1),
    run=function(a,b)
        cartridges(a,-1)
        heal(a,a,damage(a,b,1800),true)
    end})
action("fated_circle",{
    check=require_resource("cartridges",1),
    run=function(a)
        cartridges(a,-1)
        area(a,a,D.fated_circle.radius,1200,heal_self_for(a))
    end})
-- The Continuation button only works as one of these three.
action("continuation",{
    check=function() return "Execute Gnashing Fang combo first." end,
    run=function() end})
local CONTINUATIONS={{"jugular_rip","ready_rip"},{"abdomen_tear","ready_tear"},{"eye_gouge","ready_gouge"}}
for _,entry in ipairs(CONTINUATIONS) do
    local key,ready=entry[1],entry[2]
    action(key,{
        check=require_buff(ready),
        run=function(a,b)
            a.statuses[ready]=nil
            damage(a,b,800)
        end})
end
action("rough_divide",{
    check=bound,
    run=function(a,b)
        move(a,b.x,b.y,b.z)
        damage(a,b,600)
        cartridges(a,1)
    end})
-- On a tank or melee target: the Gunbreaker takes less damage and the
-- target more. On anyone else: the Gunbreaker deals more, the target less.
local DEFENSIVE_JUNCTION={[JOB.PLD]=true,[JOB.WAR]=true,[JOB.DRK]=true,[JOB.GNB]=true,
    [JOB.MNK]=true,[JOB.DRG]=true,[JOB.NIN]=true,[JOB.SAM]=true,[JOB.RPR]=true}
action("draw_and_junction",{
    run=function(a,b)
        a.statuses.draw_power=nil
        a.statuses.draw_fortitude=nil
        local defensive=DEFENSIVE_JUNCTION[b.job]
        buff(a,a,defensive and "draw_fortitude" or "draw_power",15)
        buff(a,b,defensive and "junction_vulnerable" or "junction_weak",15)
    end})
-- Heavy after Draw (power), Bind after Junction (fortitude).
action("bow_shock",{
    run=function(a)
        area(a,a,D.bow_shock.radius,1000,function(b)
            if has(a.id,"draw_power") then
                buff(a,b,"heavy",5)
            elseif has(a.id,"draw_fortitude") then
                buff(a,b,"bind",3)
            end
        end)
    end})
action("aurora",{
    run=function(a,b)
        heal(a,b,3000)
        regen(a,b,"aurora_regen",600,15)
    end})

define_job{
    id=JOB.GNB,
    role="tank",
    resources={"cartridges"},
    resolve=function(a,key)
        if key=="continuation" then
            for _,entry in ipairs(CONTINUATIONS) do
                if has(a.id,entry[2]) then return entry[1] end
            end
        end
    end,
}

empowers_next_weaponskill("lightning_bonus")
damage_dealt("draw_power",1.1,{healing=true})
damage_dealt("junction_weak",0.9,{healing=true})
damage_taken("draw_fortitude",0.9)
damage_taken("junction_vulnerable",1.1)
