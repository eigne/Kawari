-- Role actions and limit breaks, shared by every job of a role.
--
-- Each role has six PvP role actions. The first is always equipped; players
-- choose two of the other five in the Wolves' Den (their "loadout"). Each
-- role also shares one limit break (an adrenaline action).
--
-- Role actions are defined once, under the job that introduced the role
-- (tank: Paladin, melee: Samurai, caster: Black Mage, healer: White Mage in
-- Engine.lua, physical ranged: Bard); every other job of the role is added
-- to their `jobs` at the end of loading.
-- Runs with Common.lua's helpers in scope.

local ROLE_ACTIONS={
    healer={"purify","repose","protect","rescue","largesse","attunement"},
    caster={"phantom_dart","drain","addle","aetheric_burst","swiftcast","manaward"},
    melee={"smite","feint","bloodbath","arms_length","fetter_ward","backstep"},
    tank={"low_blow","full_swing","weapon_throw","reprisal","rampart","retaliation"},
    ranged={"head_graze","leg_graze","foot_graze","concentrate","recuperate","peloton"},
}
local LIMIT_BREAK={healer="rain",caster="cometeor",melee="raw_destruction",
    tank="aegis_boon",ranged="terminal_velocity"}

local MANAWARD_SHIELD=2500
local MANAWARD_REFUND=2500     -- MP returned when the shield breaks
local RETALIATION_POTENCY=800
-- Status sheet rows for Heavy, Bind and Holmgang's tether (cleansed by Recuperate).
local CLEANSABLE={[13]=true,[14]=true,[1344]=true,[1345]=true}

local function role(job) return L.jobs[job] and L.jobs[job].role end

function M.party_list(job) return ROLE_ACTIONS[role(job)] or {} end

-- Whether the job may use this action at all (role actions must be its role's).
function M.allowed(a,d)
    if not d.additional then return true end
    for _,name in ipairs(M.party_list(a.job)) do
        if name==d.name then return true end
    end
    return false
end

-- The default loadout is the second and third role actions. White Mage
-- keeps the one Engine.lua gives it (Protect and Largesse).
function M.initialize(a,p)
    M.reset_job(p)
    if a.job~=JOB.WHM then
        local r=M.party_list(a.job)
        p.loadout={[r[2]]=true,[r[3]]=true}
    end
end

-- Every job of a role may use its role actions and limit break.
at_end(function()
    for job,def in pairs(L.jobs) do
        local names={LIMIT_BREAK[def.role]}
        for _,name in ipairs(ROLE_ACTIONS[def.role]) do table.insert(names,name) end
        for _,name in ipairs(names) do
            local d=A[name]
            if d.job~=job then
                d.jobs=d.jobs or {}
                d.jobs[job]=true
            end
        end
    end
end)

------------------------------------------------------------------------------
-- Caster (Black Mage, Summoner, Red Mage)
------------------------------------------------------------------------------

action{job=JOB.BLM, name="phantom_dart", id=17684, target="enemy", recast=30, range=SPELL_RANGE,
    run=function(a,b)
        damage(a,b,1000)
        buff(a,b,"phantom_dart",6)
    end}
action{job=JOB.BLM, name="drain", id=17683, target="enemy", recast=30, range=SPELL_RANGE, additional=true,
    run=function(a,b)
        -- Stronger the more HP the caster is missing; heals twice the damage.
        local missing=1-a.hp/a.max_hp
        local dealt=damage(a,b,600+1800*missing)
        heal(a,a,dealt*2,true)
    end}
action{job=JOB.BLM, name="addle", id=17686, target="enemy", recast=30, range=SPELL_RANGE, additional=true,
    run=function(a,b) buff(a,b,"addle",6) end}
action{job=JOB.BLM, name="aetheric_burst", id=18956, target="self", recast=45, additional=true,
    run=function(a)
        area(a,a,AOE_RADIUS,1600,function(t) buff(a,t,"aetheric_burst",10) end)
    end}
action{job=JOB.BLM, name="swiftcast", id=17685, target="self", recast=15, additional=true,
    run=function(a) buff(a,a,"swiftcast",5) end}
action{job=JOB.BLM, name="manaward", id=17687, target="self", recast=30, additional=true,
    run=function(a)
        buff(a,a,"manaward",10)
        a.statuses.manaward.shield=MANAWARD_SHIELD
    end}

damage_taken("phantom_dart",1.2)
damage_dealt("addle",0.6)
on_shield_break("manaward",function(b) mp(b,MANAWARD_REFUND) end)

-- Aetheric Burst slows the targets' weaponskills and spells.
local AETHERIC_BURST_SLOW=1.2
modify_action(function(a,d,r)
    if (d.spell or d.weapon) and has(a.id,"aetheric_burst") then
        r.cast=r.cast*AETHERIC_BURST_SLOW
        r.recast=r.recast*AETHERIC_BURST_SLOW
    end
end)
-- Swiftcast makes the next spell with a cast time instant, and is used up by it.
modify_action(function(a,d,r)
    if d.spell and has(a.id,"swiftcast") then r.cast=0 end
end)
before_action(function(a,d)
    if d.spell and A[d.name].cast>0 then a.statuses.swiftcast=nil end
end)

------------------------------------------------------------------------------
-- Melee (Monk, Dragoon, Ninja, Samurai, Reaper)
------------------------------------------------------------------------------

action{job=JOB.SAM, name="smite", id=18992, target="enemy", recast=30, range=MELEE_RANGE,
    run=function(a,b)
        -- Stronger the more HP the target is missing.
        damage(a,b,600+2400*(1-b.hp/b.max_hp))
    end}
action{job=JOB.SAM, name="feint", id=18954, target="enemy", recast=45, range=15, additional=true,
    run=function(a,b) buff(a,b,"feint_"..a.id,6) end}
action{job=JOB.SAM, name="bloodbath", id=17676, target="self", recast=30, additional=true,
    run=function(a) buff(a,a,"bloodbath",6) end}
action{job=JOB.SAM, name="arms_length", id=17681, target="self", recast=45, additional=true,
    run=function(a) buff(a,a,"arms_length",6) end}
action{job=JOB.SAM, name="fetter_ward", id=17677, target="self", recast=60, additional=true,
    run=function(a) buff(a,a,"fetter_ward",10) end}
action{job=JOB.SAM, name="backstep", id=17674, target="self", recast=15, additional=true,
    check=bound,
    run=function(a) step(a,-10) end}

-- Feint: the target takes 20% more from the melee who used it.
damage_taken(function(a,b)
    if a and has(b.id,"feint_"..a.id) then return 1.2 end
end)
damage_taken("arms_length",0.9)
damage_dealt("arms_debuff",0.9)
immune_to_cc("fetter_ward")
-- Bloodbath: heals for the damage dealt.
after_damage(function(a,b,n)
    if n>0 and has(a.id,"bloodbath") and role(a.job)=="melee" then heal(a,a,n,true) end
end)
-- Arm's Length: attackers deal less damage for a while.
when_hit(function(b,a)
    if has(b.id,"arms_length") then buff(b,a,"arms_debuff",6) end
end)

------------------------------------------------------------------------------
-- Tank (Paladin, Warrior, Dark Knight, Gunbreaker)
------------------------------------------------------------------------------

action{job=JOB.PLD, name="low_blow", id=17669, target="enemy", recast=30, range=MELEE_RANGE,
    run=function(a,b)
        damage(a,b,600)
        buff(a,b,"stun",2)
        emit("interrupt",a.id,b.id)
    end}
action{job=JOB.PLD, name="full_swing", id=17671, target="enemy", recast=30, range=MELEE_RANGE, additional=true,
    run=function(a,b)
        damage(a,b,1200)
        knockback(a,b,15)
    end}
-- Draws the target up to 10 yalms closer.
action{job=JOB.PLD, name="weapon_throw", id=18952, target="enemy", recast=30, range=15, additional=true,
    run=function(a,b)
        damage(a,b,400)
        knockback(a,b,-math.min(10,distance(a,b)))
    end}
action{job=JOB.PLD, name="reprisal", id=17866, target="self", recast=45, additional=true,
    run=function(a)
        for _,b in ipairs(enemies(a,a,AOE_RADIUS)) do buff(a,b,"reprisal",10) end
    end}
action{job=JOB.PLD, name="rampart", id=17672, target="self", recast=45, additional=true,
    run=function(a) buff(a,a,"rampart",10) end}
action{job=JOB.PLD, name="retaliation", id=18990, target="self", recast=45, additional=true,
    run=function(a) buff(a,a,"retaliation",10) end}

damage_dealt("reprisal",0.8)
damage_taken("rampart",0.8)
when_hit(function(b)
    if has(b.id,"retaliation") then return RETALIATION_POTENCY end
end)

------------------------------------------------------------------------------
-- Physical ranged (Bard, Machinist, Dancer). Head Graze is always equipped.
------------------------------------------------------------------------------

action("head_graze",{
    run=function(a,b)
        buff(a,b,"silence",2)
        emit("interrupt",a.id,b.id)
    end})
action("leg_graze",{
    additional=true,
    run=function(a,b) buff(a,b,"heavy",5) end})
action("foot_graze",{
    additional=true,
    run=function(a,b) buff(a,b,"bind",3) end})
action("concentrate",{
    additional=true,
    run=function(a) buff(a,a,"concentrate",5) end})
-- Heals and removes Heavy, Bind and Holmgang.
action("recuperate",{
    additional=true,
    run=function(a)
        heal(a,a,3000)
        a.statuses.heavy=nil
        a.statuses.bind=nil
        a.statuses.holmgang=nil
        emit("remove_holmgang",a.id,a.id)
        for _,id in ipairs(a.native_statuses or {}) do
            if CLEANSABLE[id] then emit("cleanse",a.id,a.id,id) end
        end
    end})
action("peloton",{
    additional=true,
    run=function(a)
        for _,b in ipairs(allies(a,a,20)) do
            buff(a,b,"bolt",10)
            emit("speed",a.id,b.id,150)
        end
    end})

empowers_next_weaponskill("concentrate")

------------------------------------------------------------------------------
-- Limit breaks (White Mage's Rain is in Engine.lua). They deal a fixed
-- amount, ignoring damage modifiers (raw_damage).
------------------------------------------------------------------------------

action{job=JOB.BLM, name="cometeor", id=3361, target="ground", cast=2, recast=0, range=SPELL_RANGE,
    adrenaline=true, spell=true,
    run=function(a,b)
        for _,t in ipairs(enemies(a,b,8)) do
            raw_damage(a,t,4000)
            buff(a,t,"cometeor",10)
        end
    end}
action{job=JOB.SAM, name="raw_destruction", id=3360, target="enemy", cast=2, recast=0, range=8,
    adrenaline=true, weapon=true,
    run=function(a,b) raw_damage(a,b,10000) end}
action{job=JOB.PLD, name="aegis_boon", id=3359, target="self", recast=0,
    adrenaline=true,
    run=function(a)
        for _,b in ipairs(allies(a,a,30)) do buff(a,b,"aegis_boon",10) end
    end}
action("terminal_velocity",{
    adrenaline=true,
    run=function(a,b)
        line(a,b,30,0,function(t)
            raw_damage(a,t,6000)
            buff(a,t,"terminal_velocity",10)
        end)
    end})

damage_taken("cometeor",1.25)
damage_taken("aegis_boon",0.75)
healing_received("terminal_velocity",0.75)
