-- Dark Knight
--   Combos build the Blood Gauge, spent by Bloodspiller and Quietus (free
--   during Delirium). Edge and Flood of Shadow extend Darkside. Breaking The
--   Blackest Night's shield grants Dark Arts: a free Edge or Flood.
-- Tank role actions and Aegis Boon are in Roles.lua.
-- Runs with Common.lua's helpers in scope.

local BLOOD_COST=50
local DARKSIDE_STEP,DARKSIDE_MAX=15,30
local function dark_blood(a,n) gain(a,"dark_blood",n) end

chain({{"hard_slash",1000},{"syphon_strike",1200},{"souleater",1400}},
    {on_hit=function(a,_,i,n)
        if i==2 then
            mp(a,500)
        elseif i==3 then
            heal(a,a,n,true)
            dark_blood(a,25)
        end
     end})
chain({{"unleash",600},{"stalwart_soul",800}},
    {wide=true,
     on_hit=function(a,_,i,n)
        if i==1 then mp(a,250) else heal(a,a,n,true) end
     end,
     after=function(a,_,i)
        if i==2 then dark_blood(a,25) end
     end})
action("unmend",{
    run=function(a,b)
        damage(a,b,800)
        dark_blood(a,10)
    end})
-- Free during Delirium.
local function needs_blood(a)
    if not has(a.id,"delirium") then return require_resource("dark_blood",BLOOD_COST)(a) end
end
local function spend_blood(a)
    if not has(a.id,"delirium") then dark_blood(a,-BLOOD_COST) end
end
action("bloodspiller",{
    check=needs_blood,
    run=function(a,b)
        spend_blood(a)
        heal(a,a,damage(a,b,1800),true)
        mp(a,500)
    end})
action("quietus",{
    check=needs_blood,
    run=function(a)
        spend_blood(a)
        area(a,a,D.quietus.radius,1000,function(_,n)
            heal(a,a,n,true)
            mp(a,250)
        end)
    end})
-- Adds 15s of Darkside (up to 30s) and lowers the targets' healing received.
local function extend_darkside(a)
    a.statuses.dark_arts=nil
    buff(a,a,"darkside",math.min(DARKSIDE_MAX,remaining(a,"darkside")+DARKSIDE_STEP))
end
action("edge_of_shadow",{
    run=function(a,b)
        extend_darkside(a)
        damage(a,b,1000)
        buff(a,b,"shadow_heal_down",10)
    end})
action("flood_of_shadow",{
    run=function(a,b)
        extend_darkside(a)
        line(a,b,D.flood_of_shadow.range,600,function(t) buff(a,t,"shadow_heal_down",10) end)
    end})
-- A kill resets it.
action("plunge",{
    check=bound,
    run=function(a,b)
        move(a,b.x,b.y,b.z)
        damage(a,b,600)
    end})
action("delirium",{
    run=function(a) buff(a,a,"delirium",6) end})
action("the_blackest_night",{
    run=function(a,b) shield(a,b,"blackest_night",3000,6) end})
action("dark_missionary",{
    run=function(a) partybuff(a,"dark_missionary",10) end})

define_job{
    id=JOB.DRK,
    role="tank",
    resources={"dark_blood"},
    kill_reset="plunge",
    -- blood, -, -, dark arts, -, darkside time left
    gauge=function(a,p)
        return {p.dark_blood,0,0,has(a.id,"dark_arts") and 1 or 0,0,ms(remaining(a,"darkside"))}
    end,
}

damage_dealt("darkside",1.1)
damage_taken("dark_missionary",0.9)
healing_received("dark_missionary",1.1)
healing_received("shadow_heal_down",0.9)
-- The Dark Knight who cast it gets Dark Arts.
on_shield_break("blackest_night",function(b,s)
    local caster=state(s.source)
    if valid(caster) then buff(caster,caster,"dark_arts",30) end
end)
modify_action(function(a,d,r)
    if (d.name=="edge_of_shadow" or d.name=="flood_of_shadow") and has(a.id,"dark_arts") then r.mp=0 end
end)
