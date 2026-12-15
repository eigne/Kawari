-- Dancer
--   Combos build Esprit (spent by Saber Dance) and Fourfold Feathers (spent
--   by the fan dances). Closed Position picks a dance partner who shares the
--   Dancer's buffs. Standard and Technical Step start a dance: the step
--   buttons must be pressed in a random order, then the finish.
-- Physical ranged role actions and Terminal Velocity are in Roles.lua.
-- Runs with Common.lua's helpers in scope.

local DNC=JOB.DNC
local FEATHERS_MAX=4
local DANCE_STEPS={"emboite","entrechat","jete","pirouette"}
local IS_DANCE_STEP={emboite=true,entrechat=true,jete=true,pirouette=true}
local DANCE_TIME=10

-- The Closed Position partner, if still a valid ally.
local function partner(a)
    local b=state(player(a).partner)
    return valid(b) and friendly(a,b) and b or nil
end
local function partnerbuff(a,key,duration)
    buff(a,a,key,duration)
    local b=partner(a)
    if b then buff(a,b,key,duration) end
end

-- {key, potency, area, second step}. The En Avant versions ("enhanced")
-- consume En Avant. Second steps follow Cascade / Windmill and give a feather.
local DANCER_COMBO={
    {"cascade",1000,false,false},
    {"fountain",1200,false,true},
    {"windmill",600,true,false},
    {"bladeshower",800,true,true},
    {"reverse_cascade",1600,false,false},
    {"fountainfall",1800,false,true},
    {"rising_windmill",1000,true,false},
    {"bloodshower",1200,true,true},
}
local EN_AVANT_VERSION={reverse_cascade=true,fountainfall=true,rising_windmill=true,bloodshower=true}
for _,entry in ipairs(DANCER_COMBO) do
    local key,n,wide,second=entry[1],entry[2],entry[3],entry[4]
    local enhanced=EN_AVANT_VERSION[key] or false
    local opener=wide and "windmill" or "cascade"
    action(key,{
        combo=true,
        check=function(a)
            if enhanced and not has(a.id,"en_avant") then return "En Avant required." end
            if second and not in_combo(a,opener) then return "Previous combo action required." end
        end,
        run=function(a,b)
            if enhanced then a.statuses.en_avant=nil end
            if wide then
                area(a,a,D[key].radius,n,function() gain(a,"esprit",5) end)
            else
                damage(a,b,n)
                gain(a,"esprit",10)
            end
            if second then
                gain(a,"feathers",1,FEATHERS_MAX)
                end_combo(a)
            else
                set_combo(a,opener)
            end
        end})
end
action("saber_dance",{
    check=require_resource("esprit",50),
    run=function(a,b)
        gain(a,"esprit",-50)
        area(a,b,D.saber_dance.radius,2000)
        partnerbuff(a,"saber_dance",15)
    end})
for _,key in ipairs({"fan_dance","fan_dance_ii"}) do
    action(key,{
        check=require_resource("feathers",1),
        run=function(a,b)
            gain(a,"feathers",-1,FEATHERS_MAX)
            if key=="fan_dance" then
                damage(a,b,1000)
            else
                area(a,a,D[key].radius,600)
            end
            buff(a,a,"flourishing_fan",15)
        end})
end
action("fan_dance_iii",{
    check=require_buff("flourishing_fan"),
    run=function(a,b)
        a.statuses.flourishing_fan=nil
        area(a,b,D.fan_dance_iii.radius,1200)
        partnerbuff(a,"fan_dance_iii",15)
    end})

-- Starting a dance picks a random order of the four steps. Standard Step
-- uses the first two, Technical Step all four. While dancing, Cascade,
-- Windmill, Fan Dance and Fan Dance II become the step buttons.
for _,key in ipairs({"standard_step","technical_step"}) do
    action(key,{
        run=function(a)
            local p=player(a)
            p.dance=key
            p.steps=0
            p.dance_until=M.now+DANCE_TIME
            local sequence={DANCE_STEPS[1],DANCE_STEPS[2],DANCE_STEPS[3],DANCE_STEPS[4]}
            for i=4,2,-1 do
                local j=math.random(i)
                sequence[i],sequence[j]=sequence[j],sequence[i]
            end
            p.sequence=sequence
        end})
end
-- A step only counts when it is the next one in the sequence.
for _,key in ipairs(DANCE_STEPS) do
    action(key,{
        check=function(a)
            if not player(a).dance then return "Dance required." end
        end,
        run=function(a)
            local p=player(a)
            if p.sequence[p.steps+1]==key then
                p.steps=math.min(p.dance=="standard_step" and 2 or 4,p.steps+1)
            end
        end})
end
-- 300 potency per completed step plus 300, stronger near the Dancer.
for _,key in ipairs({"standard_finish","technical_finish"}) do
    local dance=key=="standard_finish" and "standard_step" or "technical_step"
    action(key,{
        check=function(a)
            if player(a).dance~=dance then return "Corresponding dance required." end
        end,
        run=function(a)
            local p=player(a)
            local steps=p.steps
            local potency=300*(steps+1)
            local radius=D[key].radius
            for _,b in ipairs(enemies(a,a,radius)) do
                -- The archived guide gives 300% proximity scaling, but not its curve.
                damage(a,b,potency*(1+3*math.max(0,1-distance(a,b)/math.max(1,radius))))
                gain(a,"esprit",5)
            end
            if steps>0 then
                if key=="standard_finish" then
                    partnerbuff(a,"standard_finish",60)
                else
                    partybuff(a,"technical_finish",15,radius)
                end
            end
            p.dance=nil
        end})
end
-- Heals around the Dancer and around the partner.
action("curing_waltz",{
    run=function(a)
        local r=D.curing_waltz.radius
        for _,b in ipairs(allies(a,a,r)) do heal(a,b,2000) end
        local other=partner(a)
        if other then
            for _,b in ipairs(allies(a,other,r)) do heal(a,b,2000) end
        end
    end})
-- Closed Position becomes Ending once a partner is chosen.
action("closed_position",{
    target="other_ally",
    run=function(a,b) player(a).partner=b.id end})
action("ending",{
    run=function(a) player(a).partner=nil end})
action("en_avant",{
    check=bound,
    run=function(a)
        step(a,10)
        buff(a,a,"en_avant",5)
    end})

-- While dancing, the four combo buttons are fixed step buttons. The
-- server's random sequence is also sent to the native step gauge and !feast job.
local STEP_BUTTONS={cascade="emboite",windmill="entrechat",fan_dance="jete",fan_dance_ii="pirouette"}
-- Dance steps as gauge digits (one per hex digit, first step lowest).
local STEP_DIGIT={emboite=1,entrechat=2,jete=3,pirouette=4}

define_job{
    id=DNC,
    role="ranged",
    resources={"esprit","feathers"},
    reset=function(p) p.dance=nil; p.partner=nil end,
    resolve=function(a,key)
        local p=player(a)
        if p.dance then
            if key==p.dance then return key=="standard_step" and "standard_finish" or "technical_finish" end
            if STEP_BUTTONS[key] then return STEP_BUTTONS[key] end
        end
        if key=="closed_position" and p.partner then return "ending" end
        local en_avant=has(a.id,"en_avant")
        if key=="cascade" then
            if in_combo(a,"cascade") then return en_avant and "fountainfall" or "fountain" end
            return en_avant and "reverse_cascade" or key
        end
        if key=="windmill" then
            if in_combo(a,"windmill") then return en_avant and "bloodshower" or "bladeshower" end
            return en_avant and "rising_windmill" or key
        end
    end,
    -- esprit, feathers, steps done, dance (1 standard, 2 technical), -,
    -- the step sequence (STEP_DIGIT per hex digit)
    gauge=function(a,p)
        local packed=0
        if p.dance then
            for i=1,(p.dance=="standard_step" and 2 or 4) do
                packed=packed+STEP_DIGIT[p.sequence[i]]*16^(i-1)
            end
        end
        local dance=p.dance=="standard_step" and 1 or p.dance=="technical_step" and 2 or 0
        return {p.esprit,p.feathers,p.dance and p.steps or 0,dance,0,packed}
    end,
    status=function(a,p)
        local next_step=p.dance and {"Next step: "..(p.sequence[p.steps+1] or "finish")}
        return resource_status(p,{"esprit","feathers"},next_step)
    end,
}

damage_dealt("saber_dance",1.1)
damage_taken("fan_dance_iii",0.9)
grants_haste("standard_finish")
grants_haste("technical_finish")

-- While dancing, only the steps, the finishes, role actions, the limit
-- break and a few others can be used.
local DANCE_ALLOWED={bolt=true,kit=true,en_avant=true,head_graze=true}
extra_check(function(a,b,d)
    if player(a).dance and not d.additional and not d.adrenaline and not DANCE_ALLOWED[d.name]
        and not d.name:find("finish") and not IS_DANCE_STEP[d.name] then
        return "Only dance and support actions are available while dancing."
    end
end)
on_tick(function(a,p,now)
    if p.dance and now>=p.dance_until then p.dance=nil end
end)
