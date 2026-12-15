-- Reaper
--   Combos build the Soul Gauge, spent 50 at a time for Soul Reaver stacks
--   (Gibbet, Gallows, Guillotine), which build the Shroud Gauge. Enshroud
--   spends 50 Shroud for five Lemure: each Enshroud action spends one and
--   gains a Void Shroud, spent by the Lemure's actions.
-- Melee role actions and Raw Destruction are in Roles.lua.
-- Runs with Common.lua's helpers in scope.

local LEMURE_MAX=5      -- also Void Shroud
local SOUL_COST=50
local function soul(a,n) gain(a,"soul",n) end

chain({{"slice",1200},{"waxing_slice",1400},{"infernal_slice",1600}},
    {on_hit=function(a) soul(a,10) end})
chain({{"spinning_scythe",800},{"nightmare_scythe",1000}},
    {wide=true, after=function(a) soul(a,10) end})
hit("harpe",1400)
action("soul_slice",{
    cooldown="soul_charge",
    run=function(a,b)
        damage(a,b,1600)
        soul(a,50)
    end})
action("soul_scythe",{
    cooldown="soul_charge",
    run=function(a)
        area(a,a,D.soul_scythe.radius,1000,function() soul(a,20) end)
    end})

-- Soul spenders: each grants Soul Reaver (Gluttony two stacks).
local function soul_spender_check(key)
    return function(a)
        if has(a.id,"enshrouded") then return "Unavailable during Enshroud." end
        if key=="unveiled_gibbet" and not has(a.id,"enhanced_gibbet")
            or key=="unveiled_gallows" and not has(a.id,"enhanced_gallows") then
            return "Enhanced action required."
        end
        return require_resource("soul",SOUL_COST)(a)
    end
end
for _,key in ipairs({"blood_stalk","grim_swathe","gluttony","unveiled_gibbet","unveiled_gallows"}) do
    action(key,{
        cooldown=key=="gluttony" and key or "avatar",
        check=soul_spender_check(key),
        run=function(a,b)
            soul(a,-SOUL_COST)
            if key=="gluttony" then
                area(a,b,D[key].radius,2000)
            elseif key=="grim_swathe" then
                cone(a,b,D[key].range,1000)
            else
                damage(a,b,1600)
            end
            buff(a,a,"soul_reaver",10)
            a.statuses.soul_reaver.stacks=key=="gluttony" and 2 or 1
        end})
end

-- Hell's Ingress / Egress leave a Hellsgate to Regress back to, and make
-- the next Harpe instant.
for _,key in ipairs({"hells_ingress","hells_egress"}) do
    action(key,{
        cooldown="hells_gate",
        check=bound,
        run=function(a)
            player(a).hellgate={x=a.x,y=a.y,z=a.z}
            step(a,key=="hells_ingress" and 15 or -15)
            buff(a,a,"harpe_instant",10)
            buff(a,a,"threshold",10)
        end})
end
-- The client targets it on the ground; it always returns to the Hellsgate.
action("regress",{
    target="self",
    check=all_of(bound,require_buff("threshold")),
    run=function(a)
        local point=player(a).hellgate
        move(a,point.x,point.y,point.z)
        a.statuses.threshold=nil
    end})
-- Breaking the shield gives the party a regen (see below).
action("arcane_crest",{
    run=function(a) shield(a,a,"arcane_crest",2500,5) end})
action("enshroud",{
    check=require_resource("shroud",50),
    run=function(a)
        gain(a,"shroud",-50)
        buff(a,a,"enshrouded",15)
        player(a).lemure=LEMURE_MAX
        player(a).void_shroud=0
    end})

-- Soul Reaver actions: Gibbet and Gallows alternate, each enhancing the other.
local function reaver_check(key)
    return function(a)
        if key=="gallows" and not has(a.id,"enhanced_gallows") then return "Enhanced Gallows required." end
        return require_buff("soul_reaver")(a)
    end
end
local NEXT_ENHANCED={gibbet="enhanced_gallows",gallows="enhanced_gibbet",
    void_reaping="enhanced_cross_reaping",cross_reaping="enhanced_void_reaping"}
-- Gibbet, Gallows, Void and Cross Reaping: stronger when enhanced.
local function enhanced_strike(a,b,key)
    damage(a,b,has(a.id,"enhanced_"..key) and 2200 or 1800)
    a.statuses["enhanced_"..key]=nil
    buff(a,a,NEXT_ENHANCED[key],30)
end
for _,key in ipairs({"gibbet","gallows","guillotine"}) do
    action(key,{
        check=reaver_check(key),
        run=function(a,b)
            if key=="guillotine" then
                cone(a,b,D[key].range,1200)
            else
                enhanced_strike(a,b,key)
            end
            gain(a,"shroud",20)
            local s=a.statuses.soul_reaver
            s.stacks=s.stacks-1
            if s.stacks<=0 then a.statuses.soul_reaver=nil end
        end})
end

-- Enshroud actions: each spends a Lemure and gains a Void Shroud.
local function needs_lemure(a)
    return require_buff("enshrouded")(a) or require_resource("lemure",1)(a)
end
for _,key in ipairs({"void_reaping","cross_reaping","grim_reaping"}) do
    action(key,{
        check=function(a)
            if key=="cross_reaping" and not has(a.id,"enhanced_cross_reaping") then
                return "Enhanced Cross Reaping required."
            end
            return needs_lemure(a)
        end,
        run=function(a,b)
            if key=="grim_reaping" then
                cone(a,b,D[key].range,1200)
            else
                enhanced_strike(a,b,key)
            end
            gain(a,"lemure",-1,LEMURE_MAX)
            gain(a,"void_shroud",1,LEMURE_MAX)
            if player(a).lemure==0 then a.statuses.enshrouded=nil end
        end})
end
-- Ends Enshroud.
action("communio",{
    check=needs_lemure,
    run=function(a,b)
        area(a,b,D.communio.radius,2400)
        a.statuses.enshrouded=nil
        player(a).lemure=0
        player(a).void_shroud=0
    end})
for _,key in ipairs({"lemures_slice","lemures_scythe"}) do
    action(key,{
        cooldown="avatar",
        check=all_of(require_buff("enshrouded"),require_resource("void_shroud",2)),
        run=function(a,b)
            gain(a,"void_shroud",-2,LEMURE_MAX)
            if key=="lemures_slice" then
                damage(a,b,1600)
            else
                cone(a,b,D[key].range,1000)
            end
        end})
end

-- What the buttons become while Enshrouded.
local ENSHROUDED={
    spinning_scythe="grim_reaping",
    blood_stalk="lemures_slice",
    grim_swathe="lemures_scythe",
    harpe="communio",
}

define_job{
    id=JOB.RPR,
    role="melee",
    resources={"soul","shroud","lemure"},
    reset=function(p) p.void_shroud=0 end,
    resolve=function(a,key)
        if key=="hells_ingress" and has(a.id,"threshold") then return "regress" end
        if has(a.id,"enshrouded") then
            if key=="slice" then
                return has(a.id,"enhanced_cross_reaping") and "cross_reaping" or "void_reaping"
            end
            if ENSHROUDED[key] then return ENSHROUDED[key] end
        end
        if has(a.id,"soul_reaver") then
            if key=="slice" then return has(a.id,"enhanced_gallows") and "gallows" or "gibbet" end
            if key=="spinning_scythe" then return "guillotine" end
        end
        if key=="blood_stalk" then
            if has(a.id,"enhanced_gibbet") then return "unveiled_gibbet" end
            if has(a.id,"enhanced_gallows") then return "unveiled_gallows" end
        end
    end,
    -- soul, shroud, lemure, void shroud, -, enshroud time left
    gauge=function(a,p)
        local enshrouded=has(a.id,"enshrouded")
        return {p.soul,p.shroud,enshrouded and p.lemure or 0,enshrouded and p.void_shroud or 0,0,
            ms(remaining(a,"enshrouded"))}
    end,
}

-- Regen for the Reaper's party when Arcane Crest's shield breaks.
on_shield_break("arcane_crest",function(b)
    for _,t in ipairs(allies(b,b,15)) do buff(b,t,"crest_regen",15,500) end
end)
-- Hell's Ingress / Egress make the next Harpe instant.
modify_action(function(a,d,r)
    if d.name=="harpe" and has(a.id,"harpe_instant") then r.cast=0 end
end)
after_action(function(a,d)
    if d.name=="harpe" then a.statuses.harpe_instant=nil end
end)
