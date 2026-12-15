-- Ninja
--   Weaponskills build Ninki, spent by Bhavacakra and Hellfrog Medium.
--   Three Mudra turns the combo openers into ninjutsu, Bunshin makes the
--   next three weaponskills hit again, and Kakuremi hides the Ninja, turning
--   into Trick Attack.
-- Melee role actions and Raw Destruction are in Roles.lua.
-- Runs with Common.lua's helpers in scope.

local NIN=JOB.NIN
local KAKUREMI_DURATION=3
local HIDDEN_AFTER_KAKUREMI=10   -- Hidden lasts until 10s after Kakuremi ends
local function ninki(a,n) gain(a,"ninki",n) end

chain({{"spinning_edge",1000},{"gust_slash",1200},{"aeolian_edge",1400}},
    {on_hit=function(a) ninki(a,10) end})
chain({{"death_blossom",600},{"hakke_mujinsatsu",800}},
    {wide=true, after=function(a) ninki(a,10) end})
action("throwing_dagger",{
    run=function(a,b)
        damage(a,b,800)
        ninki(a,10)
    end})
action("bhavacakra",{
    check=require_resource("ninki",50),
    run=function(a,b)
        ninki(a,-50)
        damage(a,b,2000)
    end})
action("hellfrog_medium",{
    check=require_resource("ninki",50),
    run=function(a,b)
        ninki(a,-50)
        area(a,b,D.hellfrog_medium.radius,1200)
    end})
-- Stronger the more HP the target is missing; a kill resets it.
action("assassinate",{
    run=function(a,b) damage(a,b,1000+2000*(1-b.hp/b.max_hp)) end})
action("ill_wind",{
    run=function(a)
        area(a,a,D.ill_wind.radius,800,function(t)
            buff(a,t,"silence",1)
            emit("interrupt",a.id,t.id)
        end)
    end})
-- Turns Spinning Edge and Death Blossom into ninjutsu.
action("three_mudra",{
    run=function(a) buff(a,a,"three_mudra",5) end})
-- The next three weaponskills hit again (see the end of this file).
action("bunshin",{
    run=function(a)
        buff(a,a,"bunshin",10)
        a.statuses.bunshin.stacks=3
    end})
action("shukuchi",{
    check=bound,
    run=function(a,b)
        move(a,b.x,b.y,b.z)
        shield(a,a,"shukuchi",2000,6)
    end})
-- Hidden follows Kakuremi; Kakuremi then becomes Trick Attack.
action("kakuremi",{
    run=function(a)
        buff(a,a,"kakuremi",KAKUREMI_DURATION)
        player(a).kakuremi_until=M.now+KAKUREMI_DURATION
    end})
action("hyosho_ranryu",{
    check=require_buff("three_mudra"),
    run=function(a,b)
        a.statuses.three_mudra=nil
        damage(a,b,2000)
        ninki(a,20)
        buff(a,a,"huton",35)
    end})
action("goka_mekkyaku",{
    check=require_buff("three_mudra"),
    run=function(a,b)
        a.statuses.three_mudra=nil
        area(a,b,D.goka_mekkyaku.radius,1200,function() ninki(a,10) end)
        buff(a,a,"huton",35)
    end})
action("trick_attack",{
    check=require_buff("hidden"),
    run=function(a,b)
        damage(a,b,1200)
        buff(a,b,"trick_attack",6)
        a.statuses.hidden=nil
    end})

define_job{
    id=NIN,
    role="melee",
    resources={"ninki"},
    reset=function(p) p.kakuremi_until=nil end,
    kill_reset="assassinate",
    resolve=function(a,key)
        if has(a.id,"three_mudra") then
            if key=="spinning_edge" then return "hyosho_ranryu" end
            if key=="death_blossom" then return "goka_mekkyaku" end
        end
        if key=="kakuremi" and has(a.id,"hidden") then return "trick_attack" end
    end,
}

damage_taken("trick_attack",1.1)
-- Huton (from the ninjutsu): weaponskills recast 15% faster.
modify_action(function(a,d,r)
    if d.weapon and has(a.id,"huton") then r.recast=r.recast*.85 end
end)

-- Stealth. Kakuremi ends into Hidden; hidden actors can't be targeted by
-- enemies. Taking damage, or using anything but these, ends both.
local KEEPS_STEALTH={shukuchi=true,bolt=true,kakuremi=true,trick_attack=true}
local function unhide(a)
    a.statuses.kakuremi=nil
    a.statuses.hidden=nil
    if player(a) then player(a).kakuremi_until=nil end
end
on_tick(function(a,p,now)
    if p.kakuremi_until and now>=p.kakuremi_until then
        local expires=p.kakuremi_until+HIDDEN_AFTER_KAKUREMI
        p.kakuremi_until=nil
        a.statuses.kakuremi=nil
        if now<expires then buff(a,a,"hidden",expires-now) end
    end
end)
before_action(function(a,d)
    if not KEEPS_STEALTH[d.name] then unhide(a) end
end)
after_damage(function(a,b,n)
    if n>0 then unhide(b) end
end)
extra_check(function(a,b)
    if b and has(b.id,"hidden") and not friendly(a,b) then return "Target is hidden." end
end)

-- Bunshin: each Ninja weaponskill hits again (600 in an area, else 800
-- ranged or 1000 melee) and gives 10 Ninki, for three weaponskills.
for key,d in pairs(D) do
    local def=A[key]
    if d.job==NIN and def and def.weapon then
        local run=def.run
        def.run=function(a,b)
            run(a,b)
            if has(a.id,"bunshin") then
                local s=a.statuses.bunshin
                s.stacks=s.stacks-1
                if d.radius>0 then
                    area(a,a,d.radius,600)
                else
                    damage(a,b,d.range>5 and 800 or 1000)
                end
                ninki(a,10)
                if s.stacks==0 then a.statuses.bunshin=nil end
            end
        end
    end
end
