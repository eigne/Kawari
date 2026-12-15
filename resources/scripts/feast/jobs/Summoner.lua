-- Summoner: the original Bio / Aetherflow / trance kit, not the Endwalker
-- PvE summons.
--   Bio III is a damage over time that Bane spreads. Energy Drain and
--   Tri-disaster give Aetherflow (max 2), spent by Fester, Painflare, Bane
--   and the trances. Dreadwyrm Trance and Firebird Trance alternate.
-- Caster role actions and Cometeor are in Roles.lua.
-- Runs with Common.lua's helpers in scope.

local AETHERFLOW_MAX=2
local BIO_POTENCY,BIO_DURATION=600,18
local TRANCE_DURATION=15
local function aetherflow(a,n) gain(a,"aetherflow",n,AETHERFLOW_MAX) end

action("ruin_iii",{
    run=function(a,b) damage(a,b,1600) end})
action("bio_iii",{
    run=function(a,b) dot(a,b,"bio",BIO_POTENCY,BIO_DURATION) end})
action("energy_drain",{
    run=function(a,b)
        damage(a,b,800)
        aetherflow(a,1)
    end})
action("tri_disaster",{
    run=function(a,b)
        damage(a,b,800)
        dot(a,b,"bio",BIO_POTENCY,BIO_DURATION)
        aetherflow(a,1)
    end})
action("outburst",{
    run=function(a,b) area(a,b,D.outburst.radius,1000) end})
-- Twice as strong on the Summoner's own Bio target.
action("fester",{
    check=require_resource("aetherflow",1),
    run=function(a,b)
        aetherflow(a,-1)
        damage(a,b,has(b.id,"bio_"..a.id) and 2000 or 1000)
    end})
action("painflare",{
    check=require_resource("aetherflow",1),
    run=function(a,b)
        aetherflow(a,-1)
        area(a,b,D.painflare.radius,1200,function(t)
            buff(a,t,"stun",2)
            emit("interrupt",a.id,t.id)
        end)
    end})
-- Spreads the target's Bio (with its remaining time and tick timer) to the
-- enemies around it.
action("bane",{
    check=require_resource("aetherflow",1),
    run=function(a,b)
        aetherflow(a,-1)
        local key="bio_"..a.id
        local s=b.statuses[key]
        if s and s.expires>M.now then
            for _,t in ipairs(enemies(a,b,D.bane.radius)) do
                if t.id~=b.id then
                    dot(a,t,"bio",BIO_POTENCY,s.expires-M.now)
                    t.statuses[key].next_tick=s.next_tick
                end
            end
        end
    end})
action("wither",{
    run=function(a,b)
        cone(a,b,D.wither.range,1600,function(t) strip(t) end)
    end})
action("deathflare",{
    check=require_buff("dreadwyrm_trance"),
    run=function(a,b) area(a,b,D.deathflare.radius,2400) end})

-- Dreadwyrm Trance, then Firebird Trance, alternating. Each spends two
-- Aetherflow and resets Tri-disaster.
local function trance_check(key)
    return function(a)
        if has(a.id,"dreadwyrm_trance") or has(a.id,"firebird_trance") then return "Already in trance." end
        if key=="firebird_trance" and not player(a).firebird_next then return "Dreadwyrm Trance required first." end
        return require_resource("aetherflow",2)(a)
    end
end
local function trance(key)
    return function(a)
        aetherflow(a,-2)
        buff(a,a,key,TRANCE_DURATION)
        player(a).firebird_next=key=="dreadwyrm_trance"
        reduce_cooldown(a,"tri_disaster",1000)
    end
end
action("dreadwyrm_trance",{check=trance_check("dreadwyrm_trance"),run=trance("dreadwyrm_trance")})
action("firebird_trance",{check=trance_check("firebird_trance"),run=trance("firebird_trance")})
-- Firebird Trance turns Ruin III and Outburst into these.
hit("fountain_of_fire",2000,{check=require_buff("firebird_trance")})
action("brand_of_purgatory",{
    check=require_buff("firebird_trance"),
    run=function(a,b) area(a,b,D.brand_of_purgatory.radius,1200) end})

define_job{
    id=JOB.SMN,
    role="caster",
    resources={"aetherflow"},
    reset=function(p) p.firebird_next=false end,
    resolve=function(a,key)
        if key=="dreadwyrm_trance" and player(a).firebird_next and not has(a.id,"dreadwyrm_trance") then
            return "firebird_trance"
        end
        if has(a.id,"firebird_trance") then
            if key=="ruin_iii" then return "fountain_of_fire" end
            if key=="outburst" then return "brand_of_purgatory" end
        end
    end,
    -- aetherflow, -, -, trance (1 dreadwyrm, 2 firebird), -, trance time left
    gauge=function(a,p)
        local kind=has(a.id,"firebird_trance") and 2 or has(a.id,"dreadwyrm_trance") and 1 or 0
        local left=math.max(ms(remaining(a,"firebird_trance")),ms(remaining(a,"dreadwyrm_trance")))
        return {p.aetherflow,0,0,kind,0,left}
    end,
}
