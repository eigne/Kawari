-- Sage
--   Damage spells also heal the Kardia partner. Eukrasia turns the next
--   Dosis / Diagnosis / Prognosis Eukrasian. Addersgall (one every 10s, max
--   3) is spent by Druochole and Ixochole. Haima is a shield that renews.
-- Healer role actions and Rain are in Engine.lua and Roles.lua.
-- Runs with Common.lua's helpers in scope.

local SGE=JOB.SGE
local ADDERSGALL_MAX=3
local ADDERSGALL_INTERVAL=10   -- seconds of the match per Addersgall
local HAIMA_LAYER=1000         -- each of Haima's shields
local HAIMA_RENEWALS=5

-- Damage spells also heal the Kardia partner.
local function kardia(a)
    local b=state(player(a).kardia)
    if valid(b) and friendly(a,b) then heal(a,b,1000) end
end
local function addersgall(a,n) gain(a,"addersgall",n,ADDERSGALL_MAX) end

action("dosis_iii",{
    run=function(a,b)
        damage(a,b,1200)
        kardia(a)
    end})
action("diagnosis",{
    run=function(a,b) heal(a,b,2000) end})
action("prognosis",{
    run=function(a)
        for _,b in ipairs(allies(a,a,D.prognosis.radius)) do heal(a,b,2000) end
    end})
-- Lasts until used.
action("eukrasia",{
    run=function(a) buff(a,a,"eukrasia",3600) end})
action("phlegma_iii",{
    run=function(a,b)
        damage(a,b,2400)
        kardia(a)
    end})
-- A line that is stronger close to the Sage, then a party heal.
action("pneuma",{
    run=function(a,b)
        local range=D.pneuma.range
        line(a,b,range,0,function(t)
            -- The proximity curve is an approximation pending packet evidence.
            damage(a,t,1500+1500*math.max(0,1-distance(a,t)/range))
        end)
        for _,t in ipairs(allies(a,a,20)) do
            heal(a,t,3000)
            buff(a,t,"pneuma",15)
        end
        kardia(a)
    end})
action("druochole",{
    check=require_resource("addersgall",1),
    run=function(a,b)
        addersgall(a,-1)
        heal(a,b,3000)
    end})
action("ixochole",{
    check=require_resource("addersgall",1),
    run=function(a)
        addersgall(a,-1)
        for _,b in ipairs(allies(a,a,D.ixochole.radius)) do heal(a,b,1500) end
    end})
-- A 1000 shield that renews five times; what's left heals on expiry (see below).
action("haima",{
    run=function(a,b)
        shield(a,b,"haima",HAIMA_LAYER,15)
        b.statuses.haima.stacks=HAIMA_RENEWALS
    end})
action("icarus",{
    target="any",
    check=bound,
    run=function(a,b) move(a,b.x,b.y,b.z) end})
action("kardia",{
    run=function(a,b) player(a).kardia=b.id end})
-- Its target's weaponskills and spells are 10% slower.
action("eukrasian_dosis_iii",{
    check=require_buff("eukrasia"),
    run=function(a,b)
        a.statuses.eukrasia=nil
        damage(a,b,1200)
        buff(a,b,"eukrasian_dosis",15)
        kardia(a)
    end})
for _,key in ipairs({"eukrasian_diagnosis","eukrasian_prognosis"}) do
    action(key,{
        check=require_buff("eukrasia"),
        run=function(a,b)
            a.statuses.eukrasia=nil
            local targets=key=="eukrasian_diagnosis" and {b} or allies(a,a,D[key].radius)
            for _,t in ipairs(targets) do
                heal(a,t,2000)
                shield(a,t,"eukrasian_barrier",healing_potency(a,t,2000),10)
            end
        end})
end

local EUKRASIAN={dosis_iii="eukrasian_dosis_iii",diagnosis="eukrasian_diagnosis",prognosis="eukrasian_prognosis"}

define_job{
    id=SGE,
    role="healer",
    resources={"addersgall","addersting"},
    reset=function(p) p.gall_time=0; p.kardia=nil end,
    resolve=function(a,key)
        if has(a.id,"eukrasia") then return EUKRASIAN[key] end
    end,
    -- An Addersgall every 10 seconds of the match, up to 3.
    advance=function(a,p,elapsed)
        if a.match_active==false then return end
        p.gall_time=(p.gall_time or 0)+elapsed
        while p.gall_time>=ADDERSGALL_INTERVAL and p.addersgall<ADDERSGALL_MAX do
            p.gall_time=p.gall_time-ADDERSGALL_INTERVAL
            addersgall(a,1)
        end
        if p.addersgall==ADDERSGALL_MAX then p.gall_time=0 end
    end,
    -- addersgall, -, -, eukrasia, -, time towards the next addersgall
    gauge=function(a,p)
        return {p.addersgall,0,0,has(a.id,"eukrasia") and 1 or 0,0,ms(p.gall_time)}
    end,
}

damage_taken("pneuma",0.9)
modify_action(function(a,d,r)
    if (d.spell or d.weapon) and has(a.id,"eukrasian_dosis") then
        r.cast=r.cast*1.1
        r.recast=r.recast*1.1
    end
end)

-- Haima renews its shield once per remaining stack, and heals for the
-- unused layers when it expires.
shield_absorber("haima",function(b,n)
    if not has(b.id,"haima") then return n end
    local s=b.statuses.haima
    while n>0 and s.shield>0 do
        local absorbed=math.min(n,s.shield)
        n=n-absorbed
        s.shield=s.shield-absorbed
        if s.shield==0 then
            if s.stacks>0 then
                s.stacks=s.stacks-1
                s.shield=HAIMA_LAYER
            else
                b.statuses.haima=nil
                break
            end
        end
    end
    return n
end)
on_status_tick("^haima$",function(a,key,s,now)
    if s.expires<=now then
        local source=state(s.source)
        a.statuses[key]=nil
        if valid(source) then heal(source,a,HAIMA_LAYER*s.stacks) end
    end
end)
