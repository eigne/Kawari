-- Bard
--   Two songs: the Wanderer's Minuet (party damage, Pitch Perfect) and
--   Army's Paeon (party speed). During a song, weaponskills build Soul Voice
--   (spent by Apex Arrow) and Repertoire stacks.
-- Physical ranged role actions and Terminal Velocity are in Roles.lua.
-- Runs with Common.lua's helpers in scope.

-- During a song, adds Soul Voice and (with `stack`) a Repertoire stack:
-- up to 3 in the Wanderer's Minuet, 4 in Army's Paeon.
local function song(a,amount,stack)
    if has(a.id,"wanderers_minuet") or has(a.id,"armys_paeon") then
        gain(a,"soul_voice",amount)
        if stack then gain(a,"repertoire",1,has(a.id,"wanderers_minuet") and 3 or 4) end
    end
end

action("burst_shot",{
    run=function(a,b)
        damage(a,b,1200)
        song(a,10,true)
    end})
action("quick_nock",{
    run=function(a,b)
        cone(a,b,D.quick_nock.range,800,function() song(a,10,false) end)
    end})
-- Potency 24 per point of Soul Voice, all spent.
action("apex_arrow",{
    check=require_resource("soul_voice",50),
    run=function(a,b)
        local n=24*player(a).soul_voice
        player(a).soul_voice=0
        line(a,b,D.apex_arrow.range,n)
    end})
action("empyreal_arrow",{
    run=function(a,b)
        damage(a,b,1000)
        song(a,10,true)
    end})
action("pitch_perfect",{
    check=all_of(require_buff("wanderers_minuet"),require_resource("repertoire",1)),
    run=function(a,b)
        damage(a,b,600*player(a).repertoire)
        player(a).repertoire=0
    end})
-- Stronger the more HP the target is missing.
action("sidewinder",{
    run=function(a,b) damage(a,b,800+1600*(1-b.hp/b.max_hp)) end})
-- Stronger the more HP the target has left.
action("shadowbite",{
    run=function(a,b) area(a,b,D.shadowbite.radius,600+1200*b.hp/b.max_hp) end})
action("repelling_shot",{
    check=bound,
    run=function(a,b)
        damage(a,b,800)
        step(a,-10)
        song(a,20,true)
    end})
-- Starting a song ends the other one and clears Repertoire.
local function start_song(status)
    return function(a,b)
        damage(a,b,600)
        a.statuses.wanderers_minuet=nil
        a.statuses.armys_paeon=nil
        player(a).repertoire=0
        buff(a,a,status,30)
    end
end
action("the_wanderers_minuet",{run=start_song("wanderers_minuet")})
action("armys_paeon",{run=start_song("armys_paeon")})
action("natures_minne",{
    run=function(a,b) buff(a,b,"natures_minne",15) end})

define_job{
    id=JOB.BRD,
    role="ranged",
    resources={"soul_voice","repertoire"},
    -- soul voice, repertoire, -, song (1 minuet, 2 paeon), -, song time left
    gauge=function(a,p)
        local kind=has(a.id,"wanderers_minuet") and 1 or has(a.id,"armys_paeon") and 2 or 0
        local left=math.max(ms(remaining(a,"wanderers_minuet")),ms(remaining(a,"armys_paeon")))
        return {p.soul_voice,p.repertoire,0,kind,0,left}
    end,
}

-- The Wanderer's Minuet: the Bard's party (within 30 yalms) deals 5% more.
damage_dealt(function(a) if aura(a,"wanderers_minuet") then return 1.05 end end)
-- Army's Paeon: the party is 5% faster, and the Bard's own weaponskills a
-- further 5% per Repertoire stack.
grants_haste("armys_paeon",{aura=true})
modify_action(function(a,d,r,p)
    if p and d.weapon and has(a.id,"armys_paeon") then
        r.cast=r.cast*(1-.05*p.repertoire)
        r.recast=r.recast*(1-.05*p.repertoire)
    end
end)
damage_taken("natures_minne",0.9)
healing_received("natures_minne",1.1)
