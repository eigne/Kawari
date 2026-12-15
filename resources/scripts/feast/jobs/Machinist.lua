-- Machinist
--   Weaponskills build Heat; Hypercharge spends 50 to overheat, turning the
--   combo opener and Spread Shot into Heat Blast and Auto Crossbow.
--   Wildfire stores a third of the Machinist's damage to its target and
--   deals it when it expires.
-- Physical ranged role actions and Terminal Velocity are in Roles.lua.
-- Runs with Common.lua's helpers in scope.

local WILDFIRE_SHARE=.33
local OVERHEAT_STEP,OVERHEAT_MAX=5,10   -- seconds per Hypercharge, and the cap
local function heat(a,n) gain(a,"heat",n) end

chain({{"heated_split_shot",1000},{"heated_slug_shot",1200},{"heated_clean_shot",1400}},
    {on_hit=function(a) heat(a,10) end})
action("spread_shot",{
    run=function(a,b)
        cone(a,b,D.spread_shot.range,800,function() heat(a,5) end)
    end})
hit("drill",2000)
action("air_anchor",{
    run=function(a,b)
        damage(a,b,2000)
        heat(a,20)
    end})
-- Its targets take 10% more damage.
action("bioblaster",{
    run=function(a,b)
        cone(a,b,D.bioblaster.range,1600,function(t) buff(a,t,"bioblaster",10) end)
    end})
hit("gauss_round",1200)
action("ricochet",{
    run=function(a,b) area(a,b,D.ricochet.radius,800) end})
action("wildfire",{
    run=function(a,b)
        local key="wildfire_"..a.id
        buff(a,b,key,6)
        b.statuses[key].stored=0
    end})
-- Stronger on a Wildfire target; knocks the target back 15 yalms.
action("blank",{
    run=function(a,b)
        damage(a,b,has(b.id,"wildfire_"..a.id) and 2400 or 800)
        knockback(a,b,15)
    end})
-- Adds 5s of Overheated, up to 10s.
action("hypercharge",{
    check=require_resource("heat",50),
    run=function(a)
        heat(a,-50)
        buff(a,a,"overheated",math.min(OVERHEAT_MAX,remaining(a,"overheated")+OVERHEAT_STEP))
    end})
action("tactician",{
    run=function(a) partybuff(a,"tactician",15) end})
-- Overheated turns Heated Split Shot and Spread Shot into these.
action("heat_blast",{
    check=require_buff("overheated"),
    run=function(a,b)
        damage(a,b,1400)
        reduce_cooldown(a,"gauss_round",7.5)
        reduce_cooldown(a,"ricochet",7.5)
    end})
action("auto_crossbow",{
    check=require_buff("overheated"),
    run=function(a,b) cone(a,b,D.auto_crossbow.range,1600) end})

define_job{
    id=JOB.MCH,
    role="ranged",
    resources={"heat"},
    resolve=function(a,key)
        if has(a.id,"overheated") then
            if key=="heated_split_shot" then return "heat_blast" end
            if key=="spread_shot" then return "auto_crossbow" end
        end
    end,
    -- heat, -, -, overheated, -, overheated time left
    gauge=function(a,p)
        return {p.heat,0,0,has(a.id,"overheated") and 1 or 0,0,ms(remaining(a,"overheated"))}
    end,
}

damage_taken("tactician",0.9)
damage_taken("bioblaster",1.1)

-- Wildfire: store a share of the Machinist's damage, deal it on expiry.
after_damage(function(a,b,n)
    local s=b.statuses["wildfire_"..a.id]
    if n>0 and s and s.expires>M.now then s.stored=s.stored+n*WILDFIRE_SHARE end
end)
on_status_tick("^wildfire_",function(a,key,s,now)
    if s.expires<=now then
        local source=state(s.source)
        a.statuses[key]=nil
        if valid(source) then damage(source,a,math.floor(s.stored)) end
    end
end)
