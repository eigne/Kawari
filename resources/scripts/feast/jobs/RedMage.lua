-- Red Mage
--   A spell with a cast time grants Dualcast, making the next spell instant
--   and turning Verstone / Verfire / Scatter into Veraero / Verthunder /
--   Impact. Spells build Black and White Mana, spent by the enchanted melee
--   combo, whose last step enables Verholy / Verflare and then Scorch.
-- Caster role actions and Cometeor are in Roles.lua.
-- Runs with Common.lua's helpers in scope.

local RDM=JOB.RDM
local function mana(a,black,white)
    gain(a,"black_mana",black)
    gain(a,"white_mana",white)
end
local function require_mana(n)
    return all_of(require_resource("black_mana",n),require_resource("white_mana",n))
end

-- Spends 50 of each mana; the last step enables Verholy / Verflare.
chain({{"enchanted_riposte",1600},{"enchanted_zwerchhau",1800},{"enchanted_redoublement",2000}},
    {first_check=require_mana(50),
     on_hit=function(a,_,i)
        if i==1 then
            gain(a,"black_mana",-50)
            gain(a,"white_mana",-50)
        elseif i==3 then
            buff(a,a,"verfinisher",15)
        end
     end})

-- {key, mana colour, potency, mana gained, check}
local VERSPELLS={
    {"verstone","white_mana",1400,10},
    {"verfire","black_mana",1400,10},
    {"veraero","white_mana",1800,15,require_buff("dualcast")},
    {"verthunder","black_mana",1800,15,require_buff("dualcast")},
    {"verholy","white_mana",2400,20,require_buff("verfinisher")},
    {"verflare","black_mana",2400,20,require_buff("verfinisher")},
}
for _,v in ipairs(VERSPELLS) do
    local key,colour,potency,amount,check=v[1],v[2],v[3],v[4],v[5]
    local finisher=key=="verholy" or key=="verflare"
    action(key,{
        check=check,
        run=function(a,b)
            damage(a,b,potency)
            gain(a,colour,amount)
            if finisher then
                a.statuses.verfinisher=nil
                buff(a,a,"scorch_ready",15)
            end
        end})
end
local function scatter(key,potency)
    return function(a,b)
        area(a,b,D[key].radius,potency,function()
            gain(a,"white_mana",5)
            gain(a,"black_mana",5)
        end)
    end
end
action("scatter",{run=scatter("scatter",800)})
action("impact",{check=require_buff("dualcast"),run=scatter("impact",1200)})
-- Builds mana only in combat (the caster's or the target's).
action("vercure",{
    run=function(a,b)
        heal(a,b,3000)
        local target=M.players[b.id]
        if a.combat or player(a).combat_until>M.now or (target and target.combat_until>M.now) then
            gain(a,"white_mana",5)
            gain(a,"black_mana",5)
        end
    end})
action("enchanted_reprise",{
    check=require_mana(25),
    run=function(a,b)
        mana(a,-25,-25)
        damage(a,b,2000)
    end})
action("enchanted_moulinet",{
    check=require_mana(25),
    run=function(a,b)
        mana(a,-25,-25)
        cone(a,b,D.enchanted_moulinet.range,1600)
    end})
action("corps_a_corps",{
    check=bound,
    run=function(a,b)
        move(a,b.x,b.y,b.z)
        damage(a,b,800)
        buff(a,b,"heavy",5)
    end})
action("displacement",{
    check=bound,
    run=function(a,b)
        damage(a,b,800)
        step(a,-15)
        buff(a,b,"bind",3)
    end})
action("engagement",{
    run=function(a,b)
        damage(a,b,1200)
        shield(a,a,"engagement",2500,6)
    end})
-- The party deals more damage, 2% per 3 seconds left.
action("embolden",{
    run=function(a) partybuff(a,"embolden",15) end})
-- Follows Verholy or Verflare.
action("scorch",{
    check=require_buff("scorch_ready"),
    run=function(a,b)
        a.statuses.scorch_ready=nil
        damage(a,b,3000)
        mana(a,10,10)
    end})

define_job{
    id=RDM,
    role="caster",
    resources={"black_mana","white_mana"},
    resolve=function(a,key)
        if (key=="verstone" or key=="verfire") and has(a.id,"scorch_ready") then return "scorch" end
        if has(a.id,"verfinisher") then
            if key=="verstone" then return "verholy" end
            if key=="verfire" then return "verflare" end
        end
        if has(a.id,"dualcast") then
            if key=="verstone" then return "veraero" end
            if key=="verfire" then return "verthunder" end
            if key=="scatter" then return "impact" end
        end
    end,
    -- black mana, white mana, -, -, -, -
    gauge=function(a,p) return {p.black_mana,p.white_mana,0,0,0,0} end,
}

damage_dealt(function(a)
    if has(a.id,"embolden") then
        return 1+.02*math.ceil((a.statuses.embolden.expires-M.now)/3)
    end
end)

-- Dualcast: a spell with a cast time makes the next spell instant.
modify_action(function(a,d,r)
    if d.spell and has(a.id,"dualcast") then r.cast=0 end
end)
before_action(function(a,d)
    if d.spell and has(a.id,"dualcast") then a.statuses.dualcast=nil end
end)
after_action(function(a,d,p)
    if d.spell and p.cast_executed and a.job==RDM then buff(a,a,"dualcast",10) end
end)
