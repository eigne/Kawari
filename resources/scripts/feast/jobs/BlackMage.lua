-- Black Mage
--   Fire and Flare enter Astral Fire; Blizzard and Freeze enter Umbral Ice.
--   Only those four start or refresh the element (15s). Enochian lasts while
--   either element does and grants a Polyglot every 15s, spent by Foul and
--   Xenoglossy. Fire IV / Blizzard IV need Enochian and the matching element.
-- Caster role actions and Cometeor are in Roles.lua.
-- Runs with Common.lua's helpers in scope.

local BLM=JOB.BLM
local ELEMENT_DURATION=15     -- Astral Fire and Umbral Ice
local ASTRAL_FIRE_DAMAGE=1.2  -- all damage dealt while in Astral Fire
local UMBRAL_ICE_SPEED=0.8    -- spell cast and recast while in Umbral Ice
local POLYGLOT_MAX=2          -- one per POLYGLOT_INTERVAL (Common.lua) of Enochian
local THUNDER_DURATION=15
local THUNDERCLOUD_DURATION=10
local ICE_MP=2000             -- MP from Blizzard and from each target of Freeze
-- The HUD's element timer is a byte in 100 ms units.
local ELEMENT_TIMER_MAX=ELEMENT_DURATION*10

local function set_element(a,name)
    a.statuses.astral_fire=nil
    a.statuses.umbral_ice=nil
    buff(a,a,name,ELEMENT_DURATION)
end

-- A Thunder damage over time. Once the target has taken `threshold` damage
-- from anything, it ends and the caster gains Thundercloud (see below).
local function thunder_dot(a,b,potency,threshold)
    local key="thunder_"..a.id
    buff(a,b,key,THUNDER_DURATION,potency)
    local s=b.statuses[key]
    s.dot=true; s.threshold=threshold; s.received=0
end

local function needs_element(a)
    if not has(a.id,"astral_fire") and not has(a.id,"umbral_ice") then
        return "Astral Fire or Umbral Ice required."
    end
end
local function needs_polyglot(a)
    if player(a).polyglot<1 then return "Polyglot required." end
end
local function needs_thundercloud(a)
    if not has(a.id,"thundercloud") then return "Thundercloud required." end
end
local function needs_enochian_in(element,message)
    return function(a)
        if not player(a).enochian or not has(a.id,element) then return message end
    end
end

spell{job=BLM, name="fire", id=8858, target="enemy", range=SPELL_RANGE, mp=1000,
    run=function(a,b)
        damage(a,b,1200)
        set_element(a,"astral_fire")
    end}
spell{job=BLM, name="blizzard", id=8859, target="enemy", range=SPELL_RANGE,
    run=function(a,b)
        damage(a,b,800)
        mp(a,ICE_MP)
        set_element(a,"umbral_ice")
    end}
spell{job=BLM, name="flare", id=8866, target="enemy", range=SPELL_RANGE, cast=2, mp=4000,
    run=function(a,b)
        area(a,b,AOE_RADIUS,1800)
        set_element(a,"astral_fire")
    end}
spell{job=BLM, name="freeze", id=8867, target="enemy", range=SPELL_RANGE, cast=2,
    run=function(a,b)
        area(a,b,AOE_RADIUS,1200,function() mp(a,ICE_MP) end)
        set_element(a,"umbral_ice")
    end}

spell{job=BLM, name="thunder", id=8860, target="enemy", range=SPELL_RANGE,
    run=function(a,b)
        damage(a,b,400)
        thunder_dot(a,b,400,8000)
    end}
spell{job=BLM, name="thunder_ii", id=18935, target="enemy", range=SPELL_RANGE,
    run=function(a,b)
        area(a,b,AOE_RADIUS,200,function(t) thunder_dot(a,t,200,4000) end)
    end}
-- Thunder and Thunder II become these while Thundercloud is up.
spell{job=BLM, name="thunder_iii", id=8861, target="enemy", range=SPELL_RANGE,
    check=needs_thundercloud,
    run=function(a,b)
        a.statuses.thundercloud=nil
        damage(a,b,2400)
        thunder_dot(a,b,400,8000)
    end}
spell{job=BLM, name="thunder_iv", id=18936, target="enemy", range=SPELL_RANGE,
    check=needs_thundercloud,
    run=function(a,b)
        a.statuses.thundercloud=nil
        area(a,b,AOE_RADIUS,1200,function(t) thunder_dot(a,t,200,4000) end)
    end}

-- On the GCD but not a spell: Swiftcast and Umbral Ice don't change it.
action{job=BLM, name="enochian", id=8862, target="self", recast=GCD, gcd=true,
    check=needs_element,
    run=function(a)
        player(a).enochian=true
        player(a).poly_time=0
    end}
-- Enochian becomes these once active.
spell{job=BLM, name="fire_iv", id=8863, target="enemy", range=SPELL_RANGE, cast=2, mp=2000,
    check=needs_enochian_in("astral_fire","Enochian and Astral Fire required."),
    run=function(a,b) damage(a,b,2400) end}
spell{job=BLM, name="blizzard_iv", id=8864, target="enemy", range=SPELL_RANGE, cast=2,
    check=needs_enochian_in("umbral_ice","Enochian and Umbral Ice required."),
    run=function(a,b)
        damage(a,b,1600)
        mp(a,4000)
    end}

spell{job=BLM, name="foul", id=8865, target="enemy", range=SPELL_RANGE,
    check=needs_polyglot,
    run=function(a,b)
        gain(a,"polyglot",-1,POLYGLOT_MAX)
        area(a,b,AOE_RADIUS,1800)
    end}
spell{job=BLM, name="xenoglossy", id=17774, target="enemy", range=SPELL_RANGE,
    check=needs_polyglot,
    run=function(a,b)
        gain(a,"polyglot",-1,POLYGLOT_MAX)
        damage(a,b,2400)
    end}

action{job=BLM, name="night_wing", id=17775, target="enemy", recast=45, range=SPELL_RANGE,
    run=function(a,b)
        for _,t in ipairs(enemies(a,b,AOE_RADIUS)) do
            buff(a,t,"sleep",3)
            emit("interrupt",a.id,t.id)
        end
    end}
action{job=BLM, name="manipulation", id=8869, target="other_ally", recast=15, range=SPELL_RANGE,
    check=bound,
    run=function(a,b) move(a,b.x,b.y,b.z) end}

define_job{
    id=BLM,
    role="caster",
    reset=function(p) p.polyglot=0; p.enochian=nil; p.poly_time=0 end,
    resolve=function(a,key)
        if key=="enochian" and player(a).enochian then
            return has(a.id,"astral_fire") and "fire_iv" or "blizzard_iv"
        end
        if has(a.id,"thundercloud") then
            if key=="thunder" then return "thunder_iii" end
            if key=="thunder_ii" then return "thunder_iv" end
        end
    end,
    advance=function(a,p,elapsed)
        if not has(a.id,"astral_fire") and not has(a.id,"umbral_ice") then
            -- Losing the element ends Enochian.
            p.enochian=nil
            p.poly_time=0
        elseif p.enochian and a.match_active~=false then
            p.poly_time=p.poly_time+elapsed
            while p.poly_time>=POLYGLOT_INTERVAL do
                gain(a,"polyglot",1,POLYGLOT_MAX)
                p.poly_time=p.poly_time-POLYGLOT_INTERVAL
            end
        end
    end,
    -- The first byte is the element's time left, in 100 ms units.
    gauge=function(a,p)
        local element=has(a.id,"astral_fire") and "astral_fire" or "umbral_ice"
        local timer=math.min(ELEMENT_TIMER_MAX,math.ceil(remaining(a,element)*10))
        return shared_gauge(a,p,timer)
    end,
    status=function(a,p)
        local element=has(a.id,"astral_fire") and "Astral Fire" or has(a.id,"umbral_ice") and "Umbral Ice" or "neutral"
        return string.format("Feast BLM: %s, Enochian %s, Polyglot %d/2, MP %d",
            element,tostring(p.enochian or false),p.polyglot,a.mp)
    end,
}

damage_dealt("astral_fire",ASTRAL_FIRE_DAMAGE)
modify_action(function(a,d,r)
    if d.spell and has(a.id,"umbral_ice") then
        r.cast=r.cast*UMBRAL_ICE_SPEED
        r.recast=r.recast*UMBRAL_ICE_SPEED
    end
end)
-- Thunder: enough damage taken ends it and grants the caster Thundercloud.
after_damage(function(a,b,n)
    for key,s in pairs(b.statuses) do
        if s.threshold then
            s.received=s.received+n
            if s.received>s.threshold then
                local caster=state(s.source)
                if valid(caster) then buff(caster,caster,"thundercloud",THUNDERCLOUD_DURATION) end
                b.statuses[key]=nil
            end
        end
    end
end)
