-- Samurai
--   Combos build Kenki (spent 25 at a time) and Iaijutsu builds Meditation
--   (spent all at once by Shoha). Tsubame-gaeshi repeats the Iaijutsu used
--   immediately before it.
-- Melee role actions and Raw Destruction are in Roles.lua.
-- Runs with Common.lua's helpers in scope.

local SAM=JOB.SAM
local KENKI_COST=25         -- Shinten, Kyuten, Soten, Chiten
local MEDITATION_MAX=3
local IAIJUTSU_CAST=1.3
local IAIJUTSU_RECAST=15
local IAIJUTSU_RANGE=8
local CHITEN_POTENCY=1200   -- each counter-attack
local IAIJUTSU={midare_setsugekka=true,tenka_goken=true}

local function needs_kenki(a)
    if player(a).kenki<KENKI_COST then return KENKI_COST.." Kenki required." end
end

-- Midare Setsugekka hits one target; Tenka Goken is a cone.
local function iaijutsu(a,b,wide)
    if wide then
        cone(a,b,8,1600,function() gain(a,"kenki",10) end)
    else
        damage(a,b,2600)
        gain(a,"kenki",20)
    end
    gain(a,"meditation",1,MEDITATION_MAX)
end

-- Tsubame-gaeshi needs an Iaijutsu as the previous weaponskill (`expected`,
-- if given, must be that one).
local function needs_repeat(expected)
    return function(a)
        local p=player(a)
        if not p.repeat_action or (expected and p.repeat_action~=expected) then
            return "Execute the corresponding Iaijutsu immediately beforehand."
        end
    end
end

-- Single-target combo: Yukikaze > Gekko > Kasha.
weaponskill{job=SAM, name="yukikaze", id=8824, target="enemy", range=MELEE_RANGE, combo=true,
    run=function(a,b)
        damage(a,b,1400)
        gain(a,"kenki",15)
        set_combo(a,"yukikaze")
    end}
weaponskill{job=SAM, name="gekko", id=8825, target="enemy", range=MELEE_RANGE, combo=true,
    check=requires_combo("yukikaze","Yukikaze combo required."),
    run=function(a,b)
        damage(a,b,1600)
        gain(a,"kenki",10)
        set_combo(a,"gekko")
    end}
weaponskill{job=SAM, name="kasha", id=8826, target="enemy", range=MELEE_RANGE, combo=true,
    check=requires_combo("gekko","Gekko combo required."),
    run=function(a,b)
        damage(a,b,1600)
        gain(a,"kenki",10)
        end_combo(a)
    end}

-- Area combo: Mangetsu > Oka.
weaponskill{job=SAM, name="mangetsu", id=18926, target="self", combo=true,
    run=function(a)
        area(a,a,AOE_RADIUS,1000)
        gain(a,"kenki",10)
        set_combo(a,"mangetsu")
    end}
weaponskill{job=SAM, name="oka", id=18927, target="self", combo=true,
    check=requires_combo("mangetsu","Mangetsu combo required."),
    run=function(a)
        area(a,a,AOE_RADIUS,1000)
        gain(a,"kenki",10)
        end_combo(a)
    end}

weaponskill{job=SAM, name="enpi", id=8827, target="enemy", range=15,
    run=function(a,b)
        damage(a,b,1200)
        gain(a,"kenki",10)
    end}

-- Iaijutsu share a 15s cooldown on top of the GCD.
weaponskill{job=SAM, name="midare_setsugekka", id=8831, target="enemy", range=IAIJUTSU_RANGE,
    cast=IAIJUTSU_CAST, cooldown="iaijutsu", cooldown_recast=IAIJUTSU_RECAST,
    run=function(a,b) iaijutsu(a,b,false) end}
weaponskill{job=SAM, name="tenka_goken", id=8830, target="enemy", range=IAIJUTSU_RANGE,
    cast=IAIJUTSU_CAST, cooldown="iaijutsu", cooldown_recast=IAIJUTSU_RECAST,
    run=function(a,b) iaijutsu(a,b,true) end}

-- Tsubame-gaeshi itself does nothing: it becomes the Kaeshi matching the
-- last Iaijutsu. All three share its two charges, and like the Iaijutsu they
-- are weaponskills on the GCD (the Action sheet gives them the GCD as their
-- second recast group, so the client starts a GCD for them too).
local TSUBAME_RECAST=30
weaponskill{job=SAM, name="tsubame_gaeshi", id=17740, target="enemy", range=IAIJUTSU_RANGE,
    charges=2, cooldown="tsubame", cooldown_recast=TSUBAME_RECAST, check=needs_repeat()}
weaponskill{job=SAM, name="kaeshi_setsugekka", id=17743, target="enemy", range=IAIJUTSU_RANGE,
    charges=2, cooldown="tsubame", cooldown_recast=TSUBAME_RECAST, check=needs_repeat("midare_setsugekka"),
    run=function(a,b) iaijutsu(a,b,false) end}
weaponskill{job=SAM, name="kaeshi_goken", id=17742, target="enemy", range=IAIJUTSU_RANGE,
    charges=2, cooldown="tsubame", cooldown_recast=TSUBAME_RECAST, check=needs_repeat("tenka_goken"),
    run=function(a,b) iaijutsu(a,b,true) end}

-- Kenki spenders.
action{job=SAM, name="shinten", id=8832, target="enemy", recast=1, range=MELEE_RANGE,
    check=needs_kenki,
    run=function(a,b)
        gain(a,"kenki",-KENKI_COST)
        damage(a,b,1200)
    end}
action{job=SAM, name="kyuten", id=18988, target="self", recast=1,
    check=needs_kenki,
    run=function(a)
        gain(a,"kenki",-KENKI_COST)
        area(a,a,AOE_RADIUS,800)
    end}
-- Dashes to the ground target, hitting every enemy within 1 yalm of the path.
action{job=SAM, name="soten", id=7857, target="ground", recast=15, range=20,
    check=all_of(bound,needs_kenki),
    run=function(a,b)
        gain(a,"kenki",-KENKI_COST)
        local dx,dz=b.x-a.x,b.z-a.z
        local length_sq=dx*dx+dz*dz
        for _,t in ipairs(enemies(a,a,21)) do
            -- How far along the path (0 = start, 1 = end) t is closest to it.
            local f=length_sq>0 and ((t.x-a.x)*dx+(t.z-a.z)*dz)/length_sq or 0
            local off_x,off_z=t.x-a.x-f*dx,t.z-a.z-f*dz
            if f>=0 and f<=1 and off_x^2+off_z^2<=1 then damage(a,t,1600) end
        end
        move(a,b.x,b.y,b.z)
    end}
-- Halves damage taken and counters the next five hits (see below).
action{job=SAM, name="chiten", id=7855, target="self", recast=30,
    check=needs_kenki,
    run=function(a)
        gain(a,"kenki",-KENKI_COST)
        buff(a,a,"chiten",6)
        a.statuses.chiten.counters=5
    end}

action{job=SAM, name="shoha", id=18929, target="enemy", recast=1, range=MELEE_RANGE,
    check=function(a) if player(a).meditation<1 then return "Meditation required." end end,
    run=function(a,b)
        damage(a,b,800*player(a).meditation)
        player(a).meditation=0
    end}

define_job{
    id=SAM,
    role="melee",
    reset=function(p) p.kenki=0; p.meditation=0; p.repeat_action=nil end,
    combos={
        {"yukikaze","gekko","kasha"},
        {"mangetsu","oka"},
    },
    resolve=function(a,key)
        local last=player(a).repeat_action
        if key=="tsubame_gaeshi" and last then
            return last=="midare_setsugekka" and "kaeshi_setsugekka" or "kaeshi_goken"
        end
    end,
    gauge=function(a,p) return shared_gauge(a,p,p.kenki) end,
    status=function(a,p)
        return string.format("Feast SAM: Kenki %d/100, Meditation %d/3",p.kenki,p.meditation)
    end,
}

-- Remember an Iaijutsu for Tsubame-gaeshi; any other weaponskill forgets it.
after_action(function(a,d,p)
    if d.weapon then p.repeat_action=IAIJUTSU[d.name] and d.name or nil end
end)

-- Chiten: half damage taken, and each hit is countered (with 5 Kenki).
damage_taken("chiten",0.5)
when_hit(function(b)
    local s=b.statuses.chiten
    if has(b.id,"chiten") and s.counters>0 then
        s.counters=s.counters-1
        gain(b,"kenki",5)
        return CHITEN_POTENCY
    end
end)
