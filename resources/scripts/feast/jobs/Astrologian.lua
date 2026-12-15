-- Astrologian
--   Neutral Sect turns Benefic and Helios into aspected versions (adding a
--   regen and a barrier). Minor Arcana draws one of two cards, then plays it.
--   Benefic and Malefic IV casts grant Abridged: the next spell is instant.
-- Healer role actions and Rain are in Engine.lua and Roles.lua.
-- Runs with Common.lua's helpers in scope.

local AST=JOB.AST

-- {key, area heal, aspected (needs Neutral Sect; adds a regen and a barrier)}
local BENEFICS={
    {"benefic",false,false},
    {"benefic_ii",false,false},
    {"helios",true,false},
    {"aspected_benefic",false,true},
    {"aspected_helios",true,true},
}
for _,entry in ipairs(BENEFICS) do
    local key,wide,aspect=entry[1],entry[2],entry[3]
    action(key,{
        check=aspect and require_buff("neutral_sect") or nil,
        run=function(a,b)
            for _,t in ipairs(wide and allies(a,a,D[key].radius) or {b}) do
                heal(a,t,key=="benefic_ii" and 4000 or 2000)
                if aspect then
                    regen(a,t,"aspected_regen",wide and 400 or 800,15)
                    shield(a,t,"aspected_barrier",healing_potency(a,t,wide and 1000 or 2000),10)
                end
            end
        end})
end
hit("malefic_iv",1200)
-- The target deals and heals 10% less.
action("combust_iii",{
    run=function(a,b)
        damage(a,b,800)
        buff(a,b,"combust",15)
    end})
-- Stronger the more HP the target has left.
action("gravity",{
    run=function(a,b) area(a,b,D.gravity.radius,1600+1600*b.hp/b.max_hp) end})
-- Stronger the more HP the target is missing.
action("essential_dignity",{
    run=function(a,b) heal(a,b,2500+2500*(1-b.hp/b.max_hp)) end})
-- Strips enemies' shields and regens; regen and barrier on allies.
action("celestial_opposition",{
    run=function(a)
        local r=D.celestial_opposition.radius
        for _,b in ipairs(enemies(a,a,r)) do strip(b) end
        for _,b in ipairs(allies(a,a,r)) do
            regen(a,b,"celestial_regen",800,15)
            shield(a,b,"celestial_barrier",2000,10)
        end
    end})
-- Draws one of the two cards at random; Minor Arcana then plays it.
action("minor_arcana",{
    cooldown="arcana",
    run=function(a)
        player(a).card=math.random(2)==1 and "lord_of_crowns" or "lady_of_crowns"
    end})
for _,key in ipairs({"lord_of_crowns","lady_of_crowns"}) do
    action(key,{
        cooldown="arcana",
        check=function(a)
            if player(a).card~=key then return "Draw the corresponding card first." end
        end,
        run=function(a,b)
            player(a).card=nil
            buff(a,b,key,15)
        end})
end
action("divination",{
    run=function(a) partybuff(a,"divination",15) end})
action("neutral_sect",{
    run=function(a) buff(a,a,"neutral_sect",15) end})

-- The cards as gauge values.
local CARD={lord_of_crowns=7,lady_of_crowns=8}

define_job{
    id=AST,
    role="healer",
    resources={},
    reset=function(p) p.card=nil end,
    resolve=function(a,key)
        if key=="minor_arcana" and player(a).card then return player(a).card end
        if has(a.id,"neutral_sect") then
            if key=="benefic" then return "aspected_benefic" end
            if key=="helios" then return "aspected_helios" end
        end
    end,
    -- card (7 lord, 8 lady), -, -, -, -, -
    gauge=function(a,p) return {CARD[p.card] or 0,0,0,0,0,0} end,
}

damage_dealt("combust",0.9,{healing=true})
damage_dealt("divination",1.1)
damage_dealt("lord_of_crowns",1.2)
damage_taken("divination",0.9)
damage_taken("lady_of_crowns",0.8)
-- Neutral Sect: spells cast and recast 10% faster.
modify_action(function(a,d,r)
    if d.spell and has(a.id,"neutral_sect") then
        r.cast=r.cast*.9
        r.recast=r.recast*.9
    end
end)

-- Abridged: casting one of these makes the next spell instant.
local ABRIDGES={benefic=true,aspected_benefic=true,malefic_iv=true}
modify_action(function(a,d,r)
    if d.spell and has(a.id,"abridged") then r.cast=0 end
end)
before_action(function(a,d)
    if d.spell and has(a.id,"abridged") then a.statuses.abridged=nil end
end)
after_action(function(a,d,p)
    if d.spell and p.cast_executed and a.job==AST and ABRIDGES[d.name] then
        buff(a,a,"abridged",10)
    end
end)
