-- Scholar
--   Heals in combat and damage build the Faerie Gauge, spent by
--   Dissipation. Adloquium and Succor also shield (Galvanize).
-- Healer role actions and Rain are in Engine.lua and Roles.lua.
-- Runs with Common.lua's helpers in scope.

local EXCOGITATION_HEAL=4000

local function in_combat(a,b)
    local target=M.players[b.id]
    return a.combat or player(a).combat_until>M.now or b.combat or target and target.combat_until>M.now
end
local function faerie(a,n) gain(a,"faerie",n) end

-- Adloquium and Succor also shield (Galvanize) for the amount healed.
local function scholar_heal(key)
    return function(a,b)
        local targets=key=="succor" and allies(a,a,D[key].radius) or {b}
        local n=key=="succor" and 1000 or 2000
        local combat=false
        for _,t in ipairs(targets) do
            heal(a,t,n)
            if key~="physick" then shield(a,t,"galvanize",healing_potency(a,t,n),10) end
            combat=combat or in_combat(a,t)
        end
        if combat then faerie(a,10) end
    end
end
action("physick",{run=scholar_heal("physick")})
action("adloquium",{run=scholar_heal("adloquium")})
action("succor",{run=scholar_heal("succor")})
action("broil_iii",{
    run=function(a,b)
        damage(a,b,1200)
        faerie(a,20)
    end})
action("biolysis",{
    run=function(a,b)
        damage(a,b,800)
        buff(a,b,"biolysis",15)
        faerie(a,20)
    end})
action("lustrate",{
    cooldown="sch_heal",
    run=function(a,b) heal(a,b,3000) end})
action("indomitability",{
    cooldown="sch_heal",
    run=function(a)
        for _,b in ipairs(allies(a,a,D.indomitability.radius)) do heal(a,b,1500) end
    end})
-- Heals when the target drops below half HP or when it expires (see below).
action("excogitation",{
    run=function(a,b) buff(a,b,"excogitation",15) end})
action("focalization",{
    run=function(a) partybuff(a,"focalization",15) end})
action("aura_blast",{
    run=function(a)
        area(a,a,D.aura_blast.radius,2000,function() faerie(a,10) end)
    end})
action("dissipation",{
    check=require_resource("faerie",50),
    run=function(a)
        faerie(a,-50)
        buff(a,a,"dissipation",10)
        reduce_cooldown(a,"lustrate",15)
    end})

define_job{
    id=JOB.SCH,
    role="healer",
    resources={"faerie"},
}

damage_dealt("dissipation",1.25,{healing=true})
healing_received("focalization",1.2)
healing_received("biolysis",0.9)

-- Excogitation heals its target once: when it drops below half HP, or when
-- the status runs out.
local function excogitate(b)
    local s=b.statuses.excogitation
    b.statuses.excogitation=nil
    local caster=state(s.source)
    if valid(caster) then heal(caster,b,EXCOGITATION_HEAL) end
end
after_damage(function(a,b)
    if b.hp>0 and b.hp<b.max_hp*.5 and has(b.id,"excogitation") then excogitate(b) end
end)
on_status_tick("^excogitation$",function(a,key,s,now)
    if s.expires<=now or a.hp<a.max_hp*.5 then excogitate(a) end
end)
