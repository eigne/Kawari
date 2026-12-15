-- What every job file shares: constants, helpers, the functions that define
-- actions and jobs, and the engine hooks (M.outgoing, M.resolve,
-- M.job_gauge, ...) that combine what the job files register.
--
-- jobs/init.lua runs this file first, then each job file with everything in
-- the table L below in scope. A job file calls damage(), action{},
-- define_job{} and so on directly, without importing them.
--
-- A job file usually contains, in this order:
--   its constants and small helpers
--   its actions               action / spell / weaponskill / hit / chain
--   define_job{...}           role, resources, gauge, combos and procs
--   what its statuses do      damage_dealt, damage_taken, modify_action, ...
-- Sources: the official job guides archived before patch 6.1.
return function(M,D)
local I=M.internal
local A=M.actions
local add,state,has,buff,damage,heal,emit=I.add,I.state,I.has,I.buff,I.damage,I.heal,I.emit
local allies,enemies,valid,move=I.allies,I.enemies,I.valid,I.move

-- Everything here is visible to the job files; anything else (math, ipairs,
-- ...) comes from the standard globals.
local L=setmetatable({},{__index=_G})
L.L=L    -- for registries a job file reads, such as L.jobs
L.M=M
L.A=A    -- every action definition, by key
L.D=D    -- ActionData.lua: generated metadata for action("key", ...)
-- The engine's own helpers (Engine.lua): add, state, has, buff, damage,
-- heal, emit, move, allies, enemies, friendly, valid, distance,
-- healing_potency.
for name,f in pairs(I) do L[name]=f end

------------------------------------------------------------------------------
-- Constants
------------------------------------------------------------------------------

-- ClassJob sheet rows.
L.JOB={PLD=19,MNK=20,WAR=21,DRG=22,BRD=23,WHM=24,BLM=25,SMN=27,SCH=28,NIN=30,
    MCH=31,DRK=32,AST=33,SAM=34,RDM=35,GNB=37,DNC=38,RPR=39,SGE=40}

L.GCD=2.4               -- global cooldown, seconds
L.MP_MAX=10000
L.GAUGE_MAX=100         -- default limit of a job resource
L.COMBO_WINDOW=15       -- seconds to continue a combo
L.IN_COMBAT_TIME=10     -- seconds a hit keeps both actors in combat

-- Common ranges and radii, in yalms.
L.MELEE_RANGE=5
L.SPELL_RANGE=25
L.AOE_RADIUS=5          -- the usual circle around a target or the caster
L.PARTY_RADIUS=15       -- party-wide heals and shields
L.PARTY_BUFF_RADIUS=30  -- party-wide buffs and auras

------------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------------

function L.player(a) return M.players[a.id] end
local player=L.player

-- Seconds to whole milliseconds, for the HUD. The epsilon keeps 2.88 from
-- becoming 2879 when rounding makes it 2.8799999.
function L.ms(seconds) return math.floor(seconds*1000+0.000001) end

-- Adds to (or, with a negative n, spends) a job resource, kept in 0..max.
function L.gain(a,key,n,max)
    local p=player(a)
    p[key]=math.max(0,math.min(max or L.GAUGE_MAX,(p[key] or 0)+n))
end

function L.mp(a,n)
    a.mp=math.max(0,math.min(L.MP_MAX,a.mp+n))
    emit("mp",a.id,a.id,a.mp)
end

-- Moves the caster n yalms forward from where it faces (negative: back).
function L.step(a,n)
    local facing=a.rotation or 0
    move(a,a.x+math.sin(facing)*n,a.y,a.z+math.cos(facing)*n)
end

-- Pushes b n yalms away from a (a negative n pulls it closer). Actors immune
-- to crowd control (see immune_to_cc) are not moved.
function L.knockback(a,b,n)
    if M.immune(b,"bind") then return end
    local dx,dz=b.x-a.x,b.z-a.z
    local length=math.sqrt(dx*dx+dz*dz)
    if length>0 then move(b,b.x+dx/length*n,b.y,b.z+dz/length*n) end
end

-- Whether any ally within 30 yalms of a (including a) has the status.
function L.aura(a,key)
    for _,b in ipairs(allies(a,a,L.PARTY_BUFF_RADIUS)) do
        if has(b.id,key) then return true end
    end
    return false
end

-- Area shapes. Each damages every enemy inside and calls extra(target,
-- damage dealt) for each one, if given.

-- A circle of radius r around `center`.
function L.area(a,center,r,n,extra)
    for _,t in ipairs(enemies(a,center,r)) do
        local hit=damage(a,t,n)
        if extra then extra(t,hit) end
    end
end
-- From the caster towards b (or where it faces, if b is the caster), up to
-- r yalms: a 90-degree cone, or a straight line 2 yalms wide. The guides
-- give the range of these shapes but not their angle or width.
local function shape(a,b,r,n,is_cone,extra)
    local dx,dz=b.x-a.x,b.z-a.z
    local len=math.sqrt(dx*dx+dz*dz)
    if len==0 then dx,dz,len=math.sin(a.rotation or 0),math.cos(a.rotation or 0),1 end
    for _,t in ipairs(enemies(a,a,r)) do
        local x,z=t.x-a.x,t.z-a.z
        local along=(x*dx+z*dz)/len
        local across=math.abs(x*dz-z*dx)/len
        local inside=along>=0 and (is_cone and across<=along or not is_cone and across<=1)
        if inside then
            local hit=damage(a,t,n)
            if extra then extra(t,hit) end
        end
    end
end
function L.cone(a,b,r,n,extra) shape(a,b,r,n,true,extra) end
function L.line(a,b,r,n,extra) shape(a,b,r,n,false,extra) end

-- Statuses.
function L.shield(a,b,key,n,duration)
    buff(a,b,key,duration)
    b.statuses[key].shield=n
end
-- Damage over time, one per caster (the key gets the caster's ID).
function L.dot(a,b,key,n,duration)
    key=key.."_"..a.id
    buff(a,b,key,duration,n)
    b.statuses[key].dot=true
end
-- Healing over time, snapshotting the caster's healing modifiers.
function L.regen(a,b,key,n,duration)
    buff(a,b,key,duration,n*I.outgoing(a.id,true))
end
-- Removes shields and healing over time (not damage over time).
function L.strip(b)
    for key,s in pairs(b.statuses) do
        if s.shield or (s.potency and not s.dot) then b.statuses[key]=nil end
    end
end
function L.partybuff(a,key,duration,radius)
    for _,b in ipairs(allies(a,a,radius or L.PARTY_BUFF_RADIUS)) do buff(a,b,key,duration) end
end
-- For area(): heals the caster for each target's damage.
function L.heal_self_for(a)
    return function(_,hit) heal(a,a,hit,true) end
end

-- Shortens an action's running cooldown by n seconds (a large n resets it)
-- and resends its recast to the client.
function L.reduce_cooldown(a,name,n)
    local key=A[name].cooldown or name
    local times=player(a).cooldowns[key] or {}
    for i,t in ipairs(times) do times[i]=math.max(M.now,t-n) end
    local remaining=math.max(0,(times[1] or M.now)-M.now)
    emit("job_cooldown",a.id,a.id,math.ceil(remaining*100),name)
end

-- Combos: each step records itself; the next step requires it within the window.
function L.in_combo(a,previous)
    local p=player(a)
    return p.combo==previous and (p.combo_until or 0)>M.now
end
function L.set_combo(a,name)
    player(a).combo=name
    player(a).combo_until=M.now+L.COMBO_WINDOW
end
function L.end_combo(a) L.set_combo(a,nil) end

-- Checks: functions returning an error message, or nil when the action may go.
function L.bound(a)
    if M.blocked(a.id,true) then return "Cannot move while bound or incapacitated." end
end
function L.require_resource(key,n)
    return function(a)
        if (player(a)[key] or 0)<n then return key.." required." end
    end
end
function L.require_buff(key)
    return function(a)
        if not has(a.id,key) then return key.." required." end
    end
end
function L.requires_combo(previous,message)
    return function(a)
        if not L.in_combo(a,previous) then return message end
    end
end
-- The first error of several checks.
function L.all_of(...)
    local checks={...}
    return function(a,b,p)
        for _,check in ipairs(checks) do
            local err=check(a,b,p)
            if err then return err end
        end
    end
end

------------------------------------------------------------------------------
-- Defining actions
--
-- Paladin, Warrior, Dragoon, Black Mage and Samurai give each action's
-- metadata inline:
--
--   spell{job=JOB.BLM, name="fire", id=8858, target="enemy", range=SPELL_RANGE, mp=1000,
--       run=function(a,b) damage(a,b,1200) end}
--
--   name    key used everywhere (feast-actions.json, commands)
--   id      historical Action sheet row (the client plays its animation)
--   target  "self", "enemy", "ally", "other_ally", "ground" or "any"
--   cast    cast time in seconds (default 0, instant)
--   recast  seconds; spell{} and weaponskill{} default to the GCD
--   mp      MP cost (default 0)
--   range   yalms from the caster to the target (default 0)
--   run     function(caster, target) applying the effect when it lands
--
-- The other jobs take it from ActionData.lua (generated from the Action
-- sheet) and give only the gameplay:
--
--   action("six_sided_star", {
--       check=require_resource("chakra",5),   -- optional
--       run=function(a,b) damage(a,b,2400) end})
--
-- Either way, any other field (gcd, charges, cooldown, cooldown_recast,
-- additional, adrenaline, combo, check, ...) is passed to Engine.lua's
-- `add`. Inside `run`, `a` is the caster and `b` the target. Numbers passed
-- to damage() and heal() are potencies; numbers passed to buff() are
-- durations in seconds.
------------------------------------------------------------------------------

-- Actions the client targets on the ground (see M.ground_command).
local GROUND={}
local CORE_FIELDS={job=true,name=true,id=true,target=true,cast=true,recast=true,
    mp=true,range=true,run=true}
local function nothing() end

local function inline_action(def)
    assert(def.job and def.name and def.id and def.target and def.recast,
        "action needs job, name, id, target and recast: "..tostring(def.name))
    local extra={job=def.job}
    for k,v in pairs(def) do
        if not CORE_FIELDS[k] then extra[k]=v end
    end
    if def.target=="ground" then GROUND[def.name]=true end
    add(def.name,def.id,def.target,def.cast or 0,def.recast,def.mp or 0,
        def.range or 0,def.run or nothing,extra)
end

local GCD_GROUP=57   -- the Action sheet's recast group for the GCD
local function data_action(key,fields)
    local d=assert(D[key],"no ActionData.lua entry for "..key)
    local extra={}
    for k,v in pairs(fields) do
        if k~="run" then extra[k]=v end
    end
    extra.job=d.job
    extra.charges=d.charges
    extra.weapon=d.category=="Weaponskill"
    extra.spell=d.category=="Spell"
    extra.gcd=d.group==GCD_GROUP or d.secondary==GCD_GROUP
    if not extra.gcd and not extra.cooldown then extra.cooldown="job_"..d.job.."_group_"..d.group end
    -- Weaponskills with a recast group of their own (Drill, dances, ...)
    -- use the GCD and also their own cooldown.
    local recast=d.recast
    if d.secondary==GCD_GROUP and d.group~=GCD_GROUP then
        extra.cooldown_recast=d.recast
        recast=L.GCD
    end
    if d.target=="ground" then GROUND[key]=true end
    add(key,d.id,extra.target or d.target,d.cast,recast,d.mpCost,d.range,fields.run,extra)
end

-- action{...} with inline metadata, or action("key", {...}) with ActionData.lua's.
function L.action(def,fields)
    if type(def)=="string" then return data_action(def,fields) end
    inline_action(def)
end

-- A spell on the GCD (Swiftcast, silence and Umbral Ice apply).
function L.spell(def)
    def.gcd=true; def.spell=true
    def.recast=def.recast or L.GCD
    inline_action(def)
end

-- A weaponskill on the GCD.
function L.weaponskill(def)
    def.gcd=true; def.weapon=true
    def.recast=def.recast or L.GCD
    inline_action(def)
end

-- An action from ActionData.lua that only deals damage to its target.
function L.hit(key,n,fields)
    fields=fields or {}
    fields.run=function(a,b) damage(a,b,n) end
    data_action(key,fields)
end

-- Combo steps after the first, by job: {first, second, ...}. M.resolve turns
-- the first button into the next step.
L.combos={}
local function add_combo(job,keys)
    L.combos[job]=L.combos[job] or {}
    table.insert(L.combos[job],keys)
end

-- A combo from ActionData.lua actions: steps[i] = {key, potency}; each step
-- after the first requires the one before it. Options:
--   wide         hit every enemy in the step's radius around the caster
--   on_hit       function(a, target, step, damage) for each enemy hit
--   after        function(a, b, step) once per use, after the hits
--   first_check  the check for step 1 (later steps check the combo)
function L.chain(steps,options)
    options=options or {}
    local keys={}
    for i,entry in ipairs(steps) do
        local key,potency=entry[1],entry[2]
        keys[i]=key
        local previous=i>1 and steps[i-1][1]
        data_action(key,{
            combo=true,
            check=previous and function(a)
                if not L.in_combo(a,previous) then return "Previous combo action required." end
            end or options.first_check,
            run=function(a,b)
                local function apply(t)
                    local n=damage(a,t,potency)
                    if options.on_hit then options.on_hit(a,t,i,n) end
                end
                if options.wide then
                    for _,t in ipairs(enemies(a,a,D[key].radius)) do apply(t) end
                else
                    apply(b)
                end
                -- The last step ends the combo.
                if i==#steps then L.end_combo(a) else L.set_combo(a,key) end
                if options.after then options.after(a,b,i) end
            end})
    end
    add_combo(D[keys[1]].job,keys)
end

------------------------------------------------------------------------------
-- Defining a job
--
--   define_job{
--       id=JOB.MNK,
--       role="melee",            -- tank, melee, ranged, caster or healer (Roles.lua)
--       resources={"chakra"},    -- numbers reset to 0 on death and job change;
--                                -- listed by !feast job, the first one on the gauge
--       reset=function(p) ... end,         -- other job state to clear then
--       combos={{"a","b","c"}},            -- pressing "a" becomes the next step
--       resolve=function(a,key) ... end,   -- what a button becomes (procs), or nil
--       advance=function(a,p,elapsed) end, -- per tick: gauges and timers
--       gauge=function(a,p) return {...} end, -- the 6 HUD gauge values
--       status=function(a,p) return "..." end, -- the !feast job text
--       kill_reset="assassinate",          -- a kill resets this action's cooldown
--   }
------------------------------------------------------------------------------

L.jobs={}
M.jobs={}
function L.define_job(def)
    assert(def.id and def.role,"define_job needs id and role")
    L.jobs[def.id]=def
    M.jobs[def.id]=true
    for _,keys in ipairs(def.combos or {}) do add_combo(def.id,keys) end
end

-- Clears every job's resources (called on job change and death).
function M.reset_job(p)
    for _,def in pairs(L.jobs) do
        for _,key in ipairs(def.resources or {}) do p[key]=0 end
        if def.reset then def.reset(p) end
    end
    p.combo=nil
    p.contributions={}
end

-- What a hotbar button currently is: the job's own rule (a proc), else the
-- next step of a combo it starts, else itself.
function M.resolve(a,key)
    local def=L.jobs[a.job]
    if not def then return key end
    local replacement=def.resolve and def.resolve(a,key)
    if replacement then return replacement end
    for _,steps in ipairs(L.combos[a.job] or {}) do
        if steps[1]==key then
            for i=#steps-1,1,-1 do
                if L.in_combo(a,steps[i]) then return steps[i+1] end
            end
        end
    end
    return key
end

function M.advance_job(a,p,elapsed)
    local def=L.jobs[a.job]
    if def and def.advance then def.advance(a,p,elapsed) end
end

------------------------------------------------------------------------------
-- What statuses do
--
-- Job files register what their statuses change; the hooks below apply
-- everything registered, whichever job the actor is. A `status` argument is
-- a status name; where a function is accepted instead, it computes the
-- effect itself.
------------------------------------------------------------------------------

-- Damage (and healing) dealt.
--   damage_dealt("astral_fire", 1.2)                 damage while the actor has it
--   damage_dealt("combust", 0.9, {healing=true})     damage and healing
--   damage_dealt(function(a, p) return 1.5 end)      a multiplier, or nil for none
--                                                    (p is nil for non-players)
local DEALT={}
function L.damage_dealt(what,factor,options)
    if type(what)=="function" then factor,options=nil,factor end
    table.insert(DEALT,{what=what,factor=factor,healing=options and options.healing})
end
function M.outgoing(id,healing)
    local a=state(id)
    local p=M.players[id]
    local f=1
    for _,m in ipairs(DEALT) do
        if m.healing or not healing then
            if type(m.what)=="function" then
                if a then f=f*(m.what(a,p) or 1) end
            elseif has(id,m.what) then
                f=f*m.factor
            end
        end
    end
    -- See empowers_next_weaponskill.
    if not healing and p and p.empowered then f=f*1.5 end
    return f
end

-- Damage taken.
--   damage_taken("rampart", 0.8)
--   damage_taken(function(a, b) return 1.2 end)   (a, the attacker, may be nil)
-- Damage over time snapshots these when applied.
local TAKEN={}
function L.damage_taken(what,factor)
    table.insert(TAKEN,{what=what,factor=factor})
end
function M.incoming_factor(a,b)
    local f=1
    for _,m in ipairs(TAKEN) do
        if type(m.what)=="function" then
            f=f*(m.what(a,b) or 1)
        elseif has(b.id,m.what) then
            f=f*m.factor
        end
    end
    return f
end

-- Healing received: healing_received("focalization", 1.2)
local HEALING={}
function L.healing_received(status,factor)
    table.insert(HEALING,{status,factor})
end
function M.healing_received(a,b,amount)
    for _,m in ipairs(HEALING) do
        if has(b.id,m[1]) then amount=amount*m[2] end
    end
    return amount
end

-- Statuses that make stun, sleep, bind, heavy, silence and knockbacks fail.
local CROWD_CONTROL={stun=true,sleep=true,bind=true,heavy=true,silence=true}
local CC_IMMUNITY={}
function L.immune_to_cc(status) table.insert(CC_IMMUNITY,status) end
function M.immune(a,name)
    if not CROWD_CONTROL[name] then return false end
    for _,status in ipairs(CC_IMMUNITY) do
        if has(a.id,status) then return true end
    end
    return false
end

-- Statuses that block all damage, or keep HP from dropping below 1.
local INVULNERABLE,UNDYING={},{}
function L.makes_invulnerable(status) table.insert(INVULNERABLE,status) end
function L.prevents_death(status) table.insert(UNDYING,status) end
local function any_status(b,list)
    for _,status in ipairs(list) do
        if has(b.id,status) then return true end
    end
    return false
end

-- Every shield status, in the order they absorb damage. A new shield needs
-- adding here; its job file may say what happens when it breaks
-- (on_shield_break) or how it absorbs (shield_absorber).
local SHIELDS={"riddle_of_earth","shukuchi","engagement","galvanize","aspected_barrier",
    "celestial_barrier","blackest_night","brutal_shell","arcane_crest","eukrasian_barrier",
    "haima","testudo","manaward","shake_it_off"}
local ON_BREAK,ABSORBERS={},{}
-- fn(b, status) runs when b's shield is used up.
function L.on_shield_break(name,fn) ON_BREAK[name]=fn end
-- fn(b, n) absorbs from n and returns what is left.
function L.shield_absorber(name,fn) ABSORBERS[name]=fn end

local function absorb(b,n)
    for _,key in ipairs(SHIELDS) do
        if ABSORBERS[key] then
            n=ABSORBERS[key](b,n)
        else
            local s=b.statuses[key]
            if has(b.id,key) and s.shield then
                local absorbed=math.min(n,s.shield)
                n=n-absorbed
                s.shield=s.shield-absorbed
                if s.shield<=0 then
                    b.statuses[key]=nil
                    if ON_BREAK[key] then ON_BREAK[key](b,s) end
                end
            end
        end
    end
    return n
end

-- Applied to every hit after the multipliers: invulnerability, shields and
-- the 1 HP floor.
function M.incoming(a,b,amount)
    if any_status(b,INVULNERABLE) then return 0 end
    amount=math.floor(absorb(b,amount))
    if any_status(b,UNDYING) then amount=math.min(amount,math.max(0,b.hp-1)) end
    return amount
end

-- Limit break damage: a fixed amount, ignoring every damage modifier, but
-- still stopped by invulnerability, shields and the 1 HP floor.
function L.raw_damage(a,b,amount)
    if not valid(b) or b.invulnerable or any_status(b,INVULNERABLE) then return end
    local hit=math.min(b.hp,absorb(b,amount))
    if any_status(b,UNDYING) then hit=math.min(hit,math.max(0,b.hp-1)) end
    b.hp=b.hp-hit
    emit("hp",a.id,b.id,b.hp)
    emit("damage",a.id,b.id,hit)
    if hit>0 then b.statuses.sleep=nil end
    if M.players[a.id] then M.players[a.id].combat_until=M.now+L.IN_COMBAT_TIME end
    if M.players[b.id] then M.players[b.id].combat_until=M.now+L.IN_COMBAT_TIME end
    M.after_damage(a,b,hit)
end

-- fn(a, b, n) after every hit a lands on b (n is the damage dealt, maybe 0).
local AFTER_DAMAGE={}
function L.after_damage(fn) table.insert(AFTER_DAMAGE,fn) end
function M.after_damage(a,b,n)
    for _,fn in ipairs(AFTER_DAMAGE) do fn(a,b,n) end
end

-- Counter-attacks: fn(b, a, n) runs when b takes n>0 damage from a, and may
-- return a counter potency. The last potency returned wins; b then hits a
-- once. Counters run after every other after_damage effect and can't be
-- countered.
local WHEN_HIT={}
function L.when_hit(fn) table.insert(WHEN_HIT,fn) end
local countering=false
local function counter_attacks(a,b,n)
    if n<=0 or countering or not valid(a) or not valid(b) then return end
    local potency
    for _,fn in ipairs(WHEN_HIT) do potency=fn(b,a,n) or potency end
    if potency and potency>0 then
        countering=true
        local first=#M.events+1
        local dealt=damage(b,a,potency)
        -- The counter is shown as its own hit, not as one of the attack's.
        for i=first,#M.events do M.events[i].counter=true end
        countering=false
        emit("counter",b.id,a.id,dealt or 0)
    end
end

-- Kill resets (define_job's kill_reset): everyone who damaged a player in
-- the 10 seconds before it died counts.
local KILL_CREDIT_TIME=10
local function kill_resets(a,b,n)
    local victim=M.players[b.id]
    if not victim then return end
    if n>0 then
        victim.contributions=victim.contributions or {}
        victim.contributions[a.id]=M.now
    end
    if b.hp<=0 then
        for id,time in pairs(victim.contributions or {}) do
            local caster=state(id)
            local def=caster and L.jobs[caster.job]
            if valid(caster) and M.players[id] and M.now-time<=KILL_CREDIT_TIME and def and def.kill_reset then
                L.reduce_cooldown(caster,def.kill_reset,1000)
            end
        end
        victim.contributions={}
    end
end

------------------------------------------------------------------------------
-- Casting, recasts and using actions
------------------------------------------------------------------------------

-- fn(a, d, r, p) changes r, the copy of definition d that a would use now
-- (r.cast, r.recast, r.mp). p is nil for actors that aren't players.
local ACTION_MODIFIERS={}
function L.modify_action(fn) table.insert(ACTION_MODIFIERS,fn) end

-- Statuses that make weaponskills and spells 5% faster (cast and recast).
-- Several at once are still 5%. With aura, any ally within 30 yalms counts.
local HASTE=0.95
local HASTE_STATUSES={}
function L.grants_haste(status,options)
    table.insert(HASTE_STATUSES,{status=status,aura=options and options.aura})
end
local function hasted(a)
    for _,h in ipairs(HASTE_STATUSES) do
        if h.aura and L.aura(a,h.status) or not h.aura and has(a.id,h.status) then return true end
    end
    return false
end

-- fn(a, b, d) runs before every action's own check, for players: an error
-- message refuses it.
local EXTRA_CHECKS={}
function L.extra_check(fn) table.insert(EXTRA_CHECKS,fn) end

-- A copy of definition d as caster a would use it now.
function M.effective(a,d)
    local r={}
    for k,v in pairs(d) do r[k]=v end
    if not a then return r end
    local p=M.players[a.id]
    if d.target=="ground" then r.point=p and p.ground end
    for _,fn in ipairs(ACTION_MODIFIERS) do fn(a,d,r,p) end
    if (d.weapon or d.spell) and hasted(a) then
        r.cast=r.cast*HASTE
        r.recast=r.recast*HASTE
    end
    if p then
        local check=r.check
        r.check=function(c,b,q)
            for _,fn in ipairs(EXTRA_CHECKS) do
                local err=fn(c,b,d)
                if err then return err end
            end
            if check then return check(c,b,q) end
        end
    end
    return r
end

-- Statuses that make the next weaponskill deal 50% more. The weaponskill
-- uses them up; several at once are still 50%.
local EMPOWERING={}
function L.empowers_next_weaponskill(status) table.insert(EMPOWERING,status) end

-- fn(a, d, p) just before / just after an action's effect runs.
local BEFORE,AFTER={},{}
function L.before_action(fn) table.insert(BEFORE,fn) end
function L.after_action(fn) table.insert(AFTER,fn) end

function M.before_action(a,d)
    local p=player(a)
    p.cast_executed=d.cast>0
    if d.weapon then
        for _,status in ipairs(EMPOWERING) do
            if has(a.id,status) then
                p.empowered=true
                a.statuses[status]=nil
            end
        end
    end
    for _,fn in ipairs(BEFORE) do fn(a,d,p) end
end

function M.after_action(a,d)
    local p=player(a)
    -- Any other weaponskill breaks a combo.
    if d.weapon and not d.combo then p.combo=nil end
    for _,fn in ipairs(AFTER) do fn(a,d,p) end
    p.empowered=false
end

-- Ground-targeted actions: the client sends a position instead of a target.
local GROUND_LIMIT=1000   -- rejects positions outside any map
function M.ground_command(id,name,x,y,z,now)
    local a=state(id)
    local p=M.players[id]
    if not a or not p or not GROUND[name] then return "Invalid Feast ground action." end
    if x~=x or y~=y or z~=z   -- NaN
        or math.abs(x)>GROUND_LIMIT or math.abs(y)>GROUND_LIMIT or math.abs(z)>GROUND_LIMIT then
        return "Invalid ground position."
    end
    p.ground={id=id,x=x,y=y,z=z,hp=1,max_hp=1,mp=0,statuses={}}
    local result=M.command(id,name,id,now)
    p.ground=nil
    return result
end

------------------------------------------------------------------------------
-- Timers
------------------------------------------------------------------------------

-- on_tick(fn(a, p, now)): every player, each tick, before statuses expire.
-- on_status_tick(pattern, fn(a, key, s, now)): every status whose name
-- matches the Lua pattern, each tick, before it would expire.
local TICKS,STATUS_TICKS={},{}
function L.on_tick(fn) table.insert(TICKS,fn) end
function L.on_status_tick(pattern,fn) table.insert(STATUS_TICKS,{pattern=pattern,run=fn}) end

local engine_advance=M.advance
function M.advance(now)
    M.now=now
    for _,a in pairs(M.actors) do
        if valid(a) then
            -- Handlers may add statuses, so walk a copy of the names.
            local keys={}
            for key in pairs(a.statuses) do table.insert(keys,key) end
            for _,key in ipairs(keys) do
                for _,h in ipairs(STATUS_TICKS) do
                    local s=a.statuses[key]
                    if s and key:find(h.pattern) then h.run(a,key,s,now) end
                end
            end
            local p=M.players[a.id]
            if p then
                for _,fn in ipairs(TICKS) do fn(a,p,now) end
            end
        end
    end
    engine_advance(now)
end

------------------------------------------------------------------------------
-- HUD data
------------------------------------------------------------------------------

-- "Feast job resources: chakra 3, ..." for define_job's resources, plus
-- any `extra` strings.
function L.resource_status(p,keys,extra)
    local values={}
    for _,key in ipairs(keys) do
        if (p[key] or 0)>0 then table.insert(values,key.." "..p[key]) end
    end
    for _,text in ipairs(extra or {}) do table.insert(values,text) end
    return "Feast job resources: "..table.concat(values,", ")
end

function M.job_status(a,p)
    local def=L.jobs[a.job]
    if not def then return nil end
    if def.status then return def.status(a,p) end
    if def.resources then return L.resource_status(p,def.resources) end
end

-- The action's own check (gauge, combo, procs), asked without a target.
-- Checks that need one fail here; those are left to the server.
local function own_check_fails(a,p,d)
    if not d.check then return false end
    local ok,err=pcall(d.check,a,nil,p)
    return ok and err~=nil
end

-- One record per button of the player's job:
--   {button action ID, what it currently is (ID), cast ms, recast ms,
--    1 if the server would refuse it whatever the target (M.standing_error,
--    or the action's own check, such as Fell Cleave without Beast Gauge)}
function M.hotbar(id)
    local a=state(id)
    local p=M.players[id]
    local result={}
    if not a or not p or not L.jobs[a.job] then return result end
    for name,d in pairs(A) do
        if d.job==a.job or (d.jobs and d.jobs[a.job]) or name=="bolt" or name=="kit" then
            local resolved=M.resolve(a,name)
            local current=M.effective(a,A[resolved])
            local blocked=(M.standing_error(id,resolved) or own_check_fails(a,p,current)) and 1 or 0
            table.insert(result,{d.id,current.id,L.ms(current.cast),
                L.ms(current.cooldown_recast or current.recast),blocked})
        end
    end
    table.sort(result,function(x,y) return x[1]<y[1] end)
    return result
end

-- The job gauge record: {job, five bytes, a timer in ms}. Each job's gauge
-- function gives the six values after the job (tools/feast-hud/Gauges reads
-- them); without one, the first byte is the job's first resource.
function M.job_gauge(id)
    local a=state(id)
    local p=M.players[id]
    local def=a and L.jobs[a.job]
    if not a or not p or not def then return {0,0,0,0,0,0,0} end
    if def.gauge then return {a.job,table.unpack(def.gauge(a,p))} end
    local key=def.resources and def.resources[1]
    return {a.job,key and p[key] or 0,0,0,0,0,0}
end

-- Seconds left on a status, 0 if it isn't active.
function L.remaining(a,key)
    return math.max(0,has(a.id,key) and a.statuses[key].expires-M.now or 0)
end

-- Paladin, Samurai and Black Mage share one HUD gauge layout:
--   resource, meditation, polyglot, element (1 fire, 2 ice), enochian,
--   time to the next Polyglot
-- where resource is Oath, Kenki, or Black Mage's element time in 100 ms.
L.POLYGLOT_INTERVAL=15   -- seconds of Enochian per Polyglot
function L.shared_gauge(a,p,resource)
    local element=has(a.id,"astral_fire") and 1 or has(a.id,"umbral_ice") and 2 or 0
    return {resource,p.meditation,p.polyglot,element,p.enochian and 1 or 0,
        L.ms(math.max(0,L.POLYGLOT_INTERVAL-p.poly_time))}
end

------------------------------------------------------------------------------
-- After every job file
------------------------------------------------------------------------------

local AT_END={}
function L.at_end(fn) table.insert(AT_END,fn) end

function L.finish()
    L.after_damage(counter_attacks)
    L.after_damage(kill_resets)
    for _,fn in ipairs(AT_END) do fn() end
    -- A missing implementation is a startup error, never a silent empty skill.
    for key in pairs(D) do assert(A[key],"Missing historical action: "..key) end
end

return L
end
