-- Warrior (verified against the March 2022 official guide)
--   Combos build the Beast Gauge; Fell Cleave / Decimate spend 50 (free
--   during Inner Release) and shorten Infuriate, which grants Nascent Chaos
--   to turn them into Inner Chaos / Chaotic Cyclone.
-- Tank role actions and Aegis Boon are in Roles.lua.
-- Runs with Common.lua's helpers in scope.

local WAR=JOB.WAR
local FELL_CLEAVE_COST=50   -- Beast Gauge, also Decimate
local ONSLAUGHT_COST=20

local function needs_beast(cost)
    return function(a)
        if not has(a.id,"inner_release") and player(a).beast<cost then return "Not enough Beast Gauge." end
    end
end
local function spend_beast(a,cost)
    if not has(a.id,"inner_release") then gain(a,"beast",-cost) end
end

-- Single-target combo: Heavy Swing > Maim > Storm's Path.
weaponskill{job=WAR, name="heavy_swing", id=8758, target="enemy", range=MELEE_RANGE, combo=true,
    run=function(a,b)
        damage(a,b,1000)
        gain(a,"beast",10)
        set_combo(a,"heavy_swing")
    end}
weaponskill{job=WAR, name="maim", id=8761, target="enemy", range=MELEE_RANGE, combo=true,
    check=requires_combo("heavy_swing","Heavy Swing combo required."),
    run=function(a,b)
        damage(a,b,1200)
        gain(a,"beast",10)
        set_combo(a,"maim")
    end}
weaponskill{job=WAR, name="storms_path", id=8762, target="enemy", range=MELEE_RANGE, combo=true,
    check=requires_combo("maim","Maim combo required."),
    run=function(a,b)
        heal(a,a,damage(a,b,1400),true)
        gain(a,"beast",20)
        end_combo(a)
    end}

-- Area combo: Mythril Tempest > Steel Cyclone.
weaponskill{job=WAR, name="mythril_tempest", id=18904, target="self", combo=true,
    run=function(a)
        area(a,a,AOE_RADIUS,600)
        gain(a,"beast",10)
        set_combo(a,"mythril_tempest")
    end}
weaponskill{job=WAR, name="steel_cyclone", id=18905, target="self", combo=true,
    check=requires_combo("mythril_tempest","Mythril Tempest combo required."),
    run=function(a)
        area(a,a,AOE_RADIUS,800,heal_self_for(a))
        gain(a,"beast",20)
        end_combo(a)
    end}

weaponskill{job=WAR, name="tomahawk", id=8764, target="enemy", range=15,
    run=function(a,b)
        damage(a,b,800)
        gain(a,"beast",10)
    end}

-- Beast Gauge spenders.
weaponskill{job=WAR, name="fell_cleave", id=8763, target="enemy", range=MELEE_RANGE,
    check=needs_beast(FELL_CLEAVE_COST),
    run=function(a,b)
        spend_beast(a,FELL_CLEAVE_COST)
        damage(a,b,2000)
        reduce_cooldown(a,"infuriate",10)
    end}
weaponskill{job=WAR, name="decimate", id=17695, target="self",
    check=needs_beast(FELL_CLEAVE_COST),
    run=function(a)
        spend_beast(a,FELL_CLEAVE_COST)
        area(a,a,AOE_RADIUS,1200,function() reduce_cooldown(a,"infuriate",5) end)
    end}
action{job=WAR, name="onslaught", id=8765, target="enemy", recast=15, range=15,
    check=all_of(bound,needs_beast(ONSLAUGHT_COST)),
    run=function(a,b)
        spend_beast(a,ONSLAUGHT_COST)
        move(a,b.x,b.y,b.z)
        damage(a,b,1200)
    end}

-- Pulls the target in and binds both; the Warrior can't drop below 1 HP.
action{job=WAR, name="holmgang", id=8767, target="enemy", recast=45, range=10,
    run=function(a,b)
        move(b,a.x,a.y,a.z)
        buff(a,a,"holmgang",3)
        -- Set directly so the bind ignores Fetter Ward and Inner Release.
        a.statuses.bind={source=a.id,expires=M.now+3}
        b.statuses.bind={source=a.id,expires=M.now+3}
    end}
action{job=WAR, name="infuriate", id=17698, target="self", recast=30, charges=2,
    run=function(a) buff(a,a,"nascent_chaos",5) end}
-- Free Beast Gauge spenders, and immunity to crowd control and knockback.
action{job=WAR, name="inner_release", id=8768, target="self", recast=45,
    run=function(a) buff(a,a,"inner_release",6) end}
-- The Warrior and the partner both heal from the Warrior's damage, and
-- take 10% less.
action{job=WAR, name="nascent_flash", id=17889, target="other_ally", recast=15, range=30,
    run=function(a,b)
        buff(a,a,"nascent_flash",6)
        a.statuses.nascent_flash.partner=b.id
        buff(a,b,"nascent_glint",6)
    end}
-- Consumes Rampart to double the shield.
action{job=WAR, name="shake_it_off", id=17699, target="self", recast=45,
    run=function(a)
        local n=has(a.id,"rampart") and 4000 or 2000
        a.statuses.rampart=nil
        for _,b in ipairs(allies(a,a,PARTY_RADIUS)) do
            shield(a,b,"shake_it_off",n,10)
        end
    end}

-- Nascent Chaos turns Fell Cleave and Decimate into these.
local function needs_nascent_chaos(a)
    if not has(a.id,"nascent_chaos") then return "Nascent Chaos required." end
end
local function chaos_hit(a,t,potency)
    heal(a,a,damage(a,t,potency),true)
    buff(a,t,"chaos_vulnerability",10)
end
weaponskill{job=WAR, name="inner_chaos", id=17696, target="enemy", range=MELEE_RANGE,
    check=needs_nascent_chaos,
    run=function(a,b)
        a.statuses.nascent_chaos=nil
        chaos_hit(a,b,2000)
    end}
weaponskill{job=WAR, name="chaotic_cyclone", id=17697, target="self",
    check=needs_nascent_chaos,
    run=function(a)
        a.statuses.nascent_chaos=nil
        for _,t in ipairs(enemies(a,a,AOE_RADIUS)) do chaos_hit(a,t,1200) end
    end}

define_job{
    id=WAR,
    role="tank",
    reset=function(p) p.beast=0 end,
    combos={
        {"heavy_swing","maim","storms_path"},
        {"mythril_tempest","steel_cyclone"},
    },
    resolve=function(a,key)
        if not has(a.id,"nascent_chaos") then return end
        if key=="fell_cleave" then return "inner_chaos" end
        if key=="decimate" then return "chaotic_cyclone" end
    end,
    -- beast gauge, -, -, -, -, -
    gauge=function(a,p) return {p.beast,0,0,0,0,0} end,
    status=function(a,p) return string.format("Feast WAR: Beast %d/100",p.beast) end,
}

immune_to_cc("inner_release")
prevents_death("holmgang")
damage_taken(function(a,b)
    if has(b.id,"nascent_flash") or has(b.id,"nascent_glint") then return 0.9 end
end)
damage_taken("chaos_vulnerability",1.1)
after_damage(function(a,b,n)
    if not has(a.id,"nascent_flash") then return end
    heal(a,a,n,true)
    local partner=state(a.statuses.nascent_flash.partner)
    if valid(partner) and has(partner.id,"nascent_glint") then heal(a,partner,n,true) end
end)
