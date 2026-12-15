-- Paladin
--   Most actions build Oath; Confiteor spends 50. Intervene grants Sword
--   Oath, which turns the combo openers into Atonement / Glory Slash.
-- Tank role actions and Aegis Boon are in Roles.lua.
-- Runs with Common.lua's helpers in scope.

local PLD=JOB.PLD
local SWORD_OATH_STACKS=3   -- Atonement / Glory Slash uses per Intervene
local CONFITEOR_COST=50     -- Oath

local function needs_sword_oath(a)
    if not has(a.id,"sword_oath") or player(a).sword<1 then return "Sword Oath required." end
end

-- Single-target combo: Fast Blade > Riot Blade > Royal Authority.
weaponskill{job=PLD, name="fast_blade", id=8746, target="enemy", range=MELEE_RANGE, combo=true,
    run=function(a,b)
        damage(a,b,1000)
        gain(a,"oath",5)
        set_combo(a,"fast_blade")
    end}
weaponskill{job=PLD, name="riot_blade", id=8749, target="enemy", range=MELEE_RANGE, combo=true,
    check=requires_combo("fast_blade","Fast Blade combo required."),
    run=function(a,b)
        damage(a,b,1200)
        mp(a,500)
        gain(a,"oath",5)
        set_combo(a,"riot_blade")
    end}
weaponskill{job=PLD, name="royal_authority", id=8750, target="enemy", range=MELEE_RANGE, combo=true,
    check=requires_combo("riot_blade","Riot Blade combo required."),
    run=function(a,b)
        damage(a,b,1400)
        gain(a,"oath",5)
        end_combo(a)
    end}

-- Area combo: Total Eclipse > Prominence.
weaponskill{job=PLD, name="total_eclipse", id=18900, target="self", combo=true,
    run=function(a)
        area(a,a,AOE_RADIUS,600)
        gain(a,"oath",5)
        set_combo(a,"total_eclipse")
    end}
weaponskill{job=PLD, name="prominence", id=18901, target="self", combo=true,
    check=requires_combo("total_eclipse","Total Eclipse combo required."),
    run=function(a)
        area(a,a,AOE_RADIUS,800,function() mp(a,250) end)
        gain(a,"oath",5)
        end_combo(a)
    end}

weaponskill{job=PLD, name="shield_lob", id=18902, target="enemy", range=15,
    run=function(a,b)
        damage(a,b,800)
        gain(a,"oath",5)
    end}

-- Spells that heal the Paladin for the damage dealt.
spell{job=PLD, name="holy_spirit", id=8752, target="enemy", range=SPELL_RANGE, cast=1.5, mp=5000,
    run=function(a,b)
        heal(a,a,damage(a,b,1800),true)
        gain(a,"oath",10)
    end}
spell{job=PLD, name="holy_circle", id=17693, target="self", cast=1.5, mp=5000,
    run=function(a)
        area(a,a,AOE_RADIUS,1000,heal_self_for(a))
        gain(a,"oath",10)
    end}
-- Its targets deal and heal 10% less.
spell{job=PLD, name="confiteor", id=17692, target="enemy", range=SPELL_RANGE,
    check=function(a)
        if player(a).oath<CONFITEOR_COST then return CONFITEOR_COST.." Oath required." end
    end,
    run=function(a,b)
        gain(a,"oath",-CONFITEOR_COST)
        area(a,b,AOE_RADIUS,2000,function(t) buff(a,t,"confiteor",10) end)
    end}

action{job=PLD, name="intervene", id=17694, target="enemy", recast=30, range=15,
    check=bound,
    run=function(a,b)
        move(a,b.x,b.y,b.z)
        damage(a,b,600)
        player(a).sword=SWORD_OATH_STACKS
        buff(a,a,"sword_oath",10)
    end}
-- Sword Oath turns Fast Blade and Total Eclipse into these (see resolve below).
weaponskill{job=PLD, name="atonement", id=17691, target="enemy", range=MELEE_RANGE,
    check=needs_sword_oath,
    run=function(a,b)
        damage(a,b,2000)
        mp(a,500)
        gain(a,"oath",10)
        player(a).sword=player(a).sword-1
    end}
weaponskill{job=PLD, name="glory_slash", id=18899, target="enemy", range=6,
    check=needs_sword_oath,
    run=function(a,b)
        cone(a,b,6,1200,function() mp(a,250) end)
        gain(a,"oath",10)
        player(a).sword=player(a).sword-1
    end}

-- Stronger the less MP the Paladin has; makes spells instant and free.
action{job=PLD, name="requiescat", id=8754, target="enemy", recast=30, range=MELEE_RANGE,
    run=function(a,b)
        damage(a,b,1000+1000*(1-a.mp/MP_MAX))
        buff(a,a,"requiescat",6)
    end}
action{job=PLD, name="hallowed_ground", id=8755, target="self", recast=60,
    run=function(a) buff(a,a,"hallowed_ground",5) end}
-- The partner takes 20% less damage, 30% while the Paladin has Rampart.
action{job=PLD, name="intervention", id=19085, target="other_ally", recast=15, range=30,
    run=function(a,b)
        buff(a,b,"intervention",6)
        b.statuses.intervention.reduction=has(a.id,"rampart") and 0.3 or 0.2
    end}
action{job=PLD, name="testudo", id=19086, target="self", recast=45,
    run=function(a)
        for _,b in ipairs(allies(a,a,PARTY_RADIUS)) do
            shield(a,b,"testudo",3000,10)
        end
    end}

define_job{
    id=PLD,
    role="tank",
    reset=function(p) p.oath=0; p.sword=0 end,
    combos={
        {"fast_blade","riot_blade","royal_authority"},
        {"total_eclipse","prominence"},
    },
    resolve=function(a,key)
        local sword=has(a.id,"sword_oath") and player(a).sword>0
        if sword and key=="fast_blade" then return "atonement" end
        if sword and key=="total_eclipse" then return "glory_slash" end
    end,
    gauge=function(a,p) return shared_gauge(a,p,p.oath) end,
    status=function(a,p)
        return string.format("Feast PLD: Oath %d/100, Sword Oath %d, MP %d",
            p.oath,has(a.id,"sword_oath") and p.sword or 0,a.mp)
    end,
}

damage_dealt("confiteor",0.9,{healing=true})
damage_taken(function(a,b)
    if has(b.id,"intervention") then return 1-b.statuses.intervention.reduction end
end)
makes_invulnerable("hallowed_ground")
modify_action(function(a,d,r)
    if a.job==PLD and d.spell and has(a.id,"requiescat") then
        r.cast=0
        r.mp=0
    end
end)
