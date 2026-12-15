-- Dragoon (verified against the March 2022 official guide)
--   Combo openers grant Blood of the Dragon; follow-ups extend it. Mirage
--   Dive builds Dragon's Eyes; with two, Geirskogul switches Blood to Life of
--   the Dragon (and Nastrond back), and Stardiver needs either.
-- Melee role actions and Raw Destruction are in Roles.lua.
-- Runs with Common.lua's helpers in scope.

local DRG=JOB.DRG
local EYES_MAX=2
local BLOOD_DURATION=15     -- Blood of the Dragon from a combo opener
local DRAGON_EXTEND=10      -- seconds added by combo follow-ups
local DRAGON_MAX=30         -- longest Blood or Life of the Dragon can last

local function dragon_stance(a)
    return has(a.id,"life_dragon") and "life_dragon" or "blood_dragon"
end
-- Openers start Blood of the Dragon (unless Life is up); follow-ups extend
-- whichever is up, to at most 30s.
local function start_dragon(a)
    local name=dragon_stance(a)
    if name=="blood_dragon" then buff(a,a,name,BLOOD_DURATION) end
end
local function extend_dragon(a)
    local name=dragon_stance(a)
    if has(a.id,name) then
        local s=a.statuses[name]
        s.expires=math.min(M.now+DRAGON_MAX,s.expires+DRAGON_EXTEND)
    end
end
local function needs_dragon(a)
    if not has(a.id,"blood_dragon") and not has(a.id,"life_dragon") then
        return "Blood or Life of the Dragon required."
    end
end

-- Single-target combo: Raiden Thrust > Full Thrust > Fang and Claw > Wheeling Thrust.
weaponskill{job=DRG, name="raiden_thrust", id=18916, target="enemy", range=MELEE_RANGE, combo=true,
    run=function(a,b)
        damage(a,b,1200)
        start_dragon(a)
        set_combo(a,"raiden_thrust")
    end}
weaponskill{job=DRG, name="full_thrust", id=8793, target="enemy", range=MELEE_RANGE, combo=true,
    check=requires_combo("raiden_thrust","Dragoon combo required."),
    run=function(a,b)
        damage(a,b,1400)
        set_combo(a,"full_thrust")
    end}
weaponskill{job=DRG, name="fang_and_claw", id=8794, target="enemy", range=MELEE_RANGE, combo=true,
    check=requires_combo("full_thrust","Dragoon combo required."),
    run=function(a,b)
        damage(a,b,1600)
        extend_dragon(a)
        set_combo(a,"fang_and_claw")
    end}
weaponskill{job=DRG, name="wheeling_thrust", id=8798, target="enemy", range=MELEE_RANGE, combo=true,
    check=requires_combo("fang_and_claw","Dragoon combo required."),
    run=function(a,b)
        damage(a,b,1600)
        extend_dragon(a)
        end_combo(a)
    end}

-- Area combo, all lines: Doom Spike > Sonic Thrust > Coerthan Torment.
weaponskill{job=DRG, name="doom_spike", id=18917, target="enemy", range=10, combo=true,
    run=function(a,b)
        line(a,b,10,800)
        start_dragon(a)
        set_combo(a,"doom_spike")
    end}
weaponskill{job=DRG, name="sonic_thrust", id=18918, target="enemy", range=10, combo=true,
    check=requires_combo("doom_spike","Dragoon area combo required."),
    run=function(a,b)
        line(a,b,10,1000)
        extend_dragon(a)
        set_combo(a,"sonic_thrust")
    end}
weaponskill{job=DRG, name="coerthan_torment", id=18919, target="enemy", range=10, combo=true,
    check=requires_combo("sonic_thrust","Dragoon area combo required."),
    run=function(a,b)
        line(a,b,10,1200)
        extend_dragon(a)
        end_combo(a)
    end}

-- Stronger the farther the target, up to 15 yalms.
weaponskill{job=DRG, name="piercing_talon", id=8799, target="enemy", range=15,
    run=function(a,b)
        damage(a,b,800+800*math.min(1,distance(a,b)/15))
        extend_dragon(a)
    end}

-- Jumps. High Jump and Spineshatter Dive shorten Mirage Dive's cooldown.
action{job=DRG, name="high_jump", id=17728, target="enemy", recast=15, range=20,
    check=bound,
    run=function(a,b)
        damage(a,b,2000)
        reduce_cooldown(a,"mirage_dive",15)
    end}
action{job=DRG, name="spineshatter_dive", id=8802, target="enemy", recast=30, range=20,
    check=bound,
    run=function(a,b)
        move(a,b.x,b.y,b.z)
        damage(a,b,800)
        reduce_cooldown(a,"mirage_dive",15)
    end}
action{job=DRG, name="stardiver", id=17729, target="enemy", recast=45, range=20,
    check=all_of(bound,needs_dragon),
    run=function(a,b)
        move(a,b.x,b.y,b.z)
        area(a,b,AOE_RADIUS,2400)
    end}
-- Leaps 15 yalms back, removing Heavy, Bind and Holmgang's tether.
local ELUSIVE_JUMP_CLEANSES={13,14,1344,1345}   -- Status sheet rows
action{job=DRG, name="elusive_jump", id=8803, target="self", recast=30,
    run=function(a)
        a.statuses.heavy=nil; a.statuses.bind=nil; a.statuses.holmgang=nil
        for _,status in ipairs(ELUSIVE_JUMP_CLEANSES) do emit("cleanse",a.id,a.id,status) end
        emit("remove_holmgang",a.id,a.id)
        step(a,-15)
    end}
action{job=DRG, name="mirage_dive", id=17730, target="enemy", recast=15, range=20, charges=2,
    check=needs_dragon,
    run=function(a,b)
        damage(a,b,1000)
        gain(a,"eyes",1,EYES_MAX)
    end}

-- Geirskogul (Blood > Life) and Nastrond (Life > Blood) share a cooldown.
-- The new stance keeps the old one's remaining time, but at least 15s.
local function swap_stance(old,new,potency)
    return function(a,b)
        local duration=math.max(15,a.statuses[old].expires-M.now)
        a.statuses[old]=nil
        buff(a,a,new,duration)
        gain(a,"eyes",-2,EYES_MAX)
        line(a,b,15,potency)
    end
end
local function needs_stance_and_eyes(stance)
    return function(a)
        if not has(a.id,stance) or player(a).eyes<2 then return "Dragon stance and two eyes required." end
    end
end
action{job=DRG, name="geirskogul", id=8805, target="enemy", recast=1, range=15, cooldown="geirskogul",
    check=needs_stance_and_eyes("blood_dragon"),
    run=swap_stance("blood_dragon","life_dragon",1600)}
action{job=DRG, name="nastrond", id=8806, target="enemy", recast=1, range=15, cooldown="geirskogul",
    check=needs_stance_and_eyes("life_dragon"),
    run=swap_stance("life_dragon","blood_dragon",2000)}

-- The next weaponskill deals 50% more damage (see below).
action{job=DRG, name="life_surge", id=18920, target="self", recast=30, charges=2,
    run=function(a) buff(a,a,"life_surge",5) end}
-- The Dragoon and the partner deal 10% more.
action{job=DRG, name="dragon_sight", id=10032, target="other_ally", recast=60, range=15,
    run=function(a,b)
        buff(a,a,"right_eye",10)
        buff(a,b,"left_eye",10)
    end}

define_job{
    id=DRG,
    role="melee",
    reset=function(p) p.eyes=0; p.surge_active=false end,
    combos={
        {"raiden_thrust","full_thrust","fang_and_claw","wheeling_thrust"},
        {"doom_spike","sonic_thrust","coerthan_torment"},
    },
    resolve=function(a,key)
        if key=="geirskogul" and has(a.id,"life_dragon") then return "nastrond" end
    end,
    -- Losing both stances loses the eyes.
    advance=function(a,p)
        if not has(a.id,"blood_dragon") and not has(a.id,"life_dragon") then p.eyes=0 end
    end,
    -- eyes, -, -, stance (1 blood, 2 life), -, stance time left
    gauge=function(a,p)
        local stance=has(a.id,"life_dragon") and 2 or has(a.id,"blood_dragon") and 1 or 0
        return {p.eyes,0,0,stance,0,ms(remaining(a,dragon_stance(a)))}
    end,
    status=function(a,p)
        return string.format("Feast DRG: Eyes %d/2, Blood %s, Life %s",p.eyes,
            tostring(has(a.id,"blood_dragon") or false),tostring(has(a.id,"life_dragon") or false))
    end,
}

damage_dealt(function(a)
    if has(a.id,"right_eye") or has(a.id,"left_eye") then return 1.1 end
end)

-- Life Surge: the next weaponskill on the GCD deals 50% more.
damage_dealt(function(a,p) if p and p.surge_active then return 1.5 end end)
before_action(function(a,d,p)
    if a.job==DRG and d.weapon and d.gcd and has(a.id,"life_surge") then p.surge_active=true end
end)
after_action(function(a,d,p)
    if p.surge_active then
        p.surge_active=false
        a.statuses.life_surge=nil
    end
end)
