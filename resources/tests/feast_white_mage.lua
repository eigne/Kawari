-- Behavioral tests run by cargo test -p kawari-world feast.
local function eq(a,b,label) assert(a==b,(label or "value")..": "..tostring(a).." ~= "..tostring(b)) end
local function fresh()
    local m=make_engine()
    m.sync({
        {id=1,hp=10000,max_hp=20000,mp=10000,x=0,y=0,z=0,player=true,job=24},
        {id=2,hp=1000,max_hp=20000,mp=10000,x=2,y=0,z=0,player=true,job=24},
        {id=3,hp=20000,max_hp=20000,mp=10000,x=3,y=0,z=0,player=false,job=0},
        {id=4,hp=20000,max_hp=20000,mp=10000,x=4,y=0,z=0,player=true,job=24},
        {id=5,hp=1000,max_hp=20000,mp=10000,x=40,y=0,z=0,player=true,job=24},
    },0)
    for _,id in ipairs({1,2,4,5}) do m.command(id,"on",0,0) end
    m.command(4,"team claw",0,0)
    return m
end
local count=0
local function test(name,fn) fn();count=count+1 end
test("all 20 historical action IDs are distinct",function()
    local m=fresh();local n=0;local ids={}
    for _,d in pairs(m.actions) do assert(not ids[d.id]);ids[d.id]=true;n=n+1 end
    eq(n,20)
end)
for _,case in ipairs({{"cure",2000,0,1.5},{"cure2",4000,1000,1.5},{"tetra",4000,0,0}}) do
    test(case[1],function()
        local m=fresh();m.command(1,case[1],2,0);m.advance(case[4])
        eq(m.actors[2].hp,1000+case[2]);eq(m.actors[1].mp,10000-case[3])
    end)
end
test("medica heals nearby teammates only",function()
    local m=fresh();m.command(1,"medica",3,0);m.advance(2)
    eq(m.actors[1].hp,12000);eq(m.actors[2].hp,3000);eq(m.actors[5].hp,1000)
    eq(m.actors[3].hp,20000);eq(m.actors[4].hp,20000);eq(m.actors[1].mp,9000)
end)
test("culling amplifies damage with native defenses and a five-stack cap",function()
    local m=fresh();m.actors[3].match_culling=3
    eq(m.modify_damage(1,3,1000,0),1300)
    m.actors[3].match_culling=9
    eq(m.modify_damage(1,3,1000,0),1500)
    m.actors[3].invulnerable=true
    eq(m.modify_damage(1,3,1000,0),0)
end)
test("supplies grant capped adrenaline and exactly sixty MP ticks",function()
    local m=fresh();m.players[1].adrenaline=90;m.supply(1,false,0)
    eq(m.players[1].adrenaline,100)
    m.actors[1].mp=0;m.supply(1,true,0)
    m.advance(0.999);eq(m.actors[1].mp,0)
    m.advance(1);eq(m.actors[1].mp,200)
    m.actors[1].mp=0;m.advance(60);eq(m.actors[1].mp,10000)
    m.actors[1].mp=0;m.advance(61);eq(m.actors[1].mp,0)
    assert(not m.actors[1].statuses.wolfs_heart)
end)
test("passive adrenaline pauses outside active match",function()
    local m=fresh();m.actors[1].match_active=false
    m.advance(60);eq(m.adrenaline(1),0)
    m.actors[1].match_active=true;m.advance(150);eq(m.adrenaline(1),50)
    m.advance(240);eq(m.adrenaline(1),100)
end)
test("glare fixed Feast potency",function()
    local m=fresh();m.command(1,"glare",3,0);m.advance(1.5);eq(m.actors[3].hp,18800)
end)
test("dia debuff increases subsequent hits and expires",function()
    local m=fresh();m.command(1,"dia",3,0);eq(m.actors[3].hp,19200)
    local function visual() local r={};for _,e in ipairs(m.drain()) do if e.kind=="status_visual" and e.message=="2035" then table.insert(r,e) end end;return r end
    local shown=visual();eq(#shown,1);eq(shown[1].amount,15000);eq(shown[1].target,3);eq(shown[1].actor,1)
    eq(m.modify_damage(1,3,1000,1),1100);eq(m.modify_damage(1,3,1000,15),1000)
    m.advance(15);eq(m.actors[3].hp,19200,"Dia is not a DoT")
    local removed=visual();eq(#removed,1);eq(removed[1].amount,0)
end)
test("Assize presentation includes damage and healing recipients",function()
    local m=fresh();m.command(1,"assize",0,0)
    local visual;for _,e in ipairs(m.drain()) do if e.kind=="animation" then visual=e end end
    local damage,healing=0,0
    for _,hit in ipairs(visual.hits) do
        if hit.healing then healing=healing+1 else damage=damage+1;eq(hit.amount,1000) end
    end
    eq(damage,2);eq(healing,2)
end)
test("solace costs lily, nourishes blood, five regen ticks",function()
    local m=fresh();m.players[1].lilies=1;m.players[1].blood=2
    m.command(1,"solace",2,0);eq(m.actors[2].hp,5000);eq(m.players[1].lilies,0);eq(m.players[1].blood,3)
    m.advance(15);eq(m.actors[2].hp,7000);m.advance(30);eq(m.actors[2].hp,7000)
end)
test("rapture area healing and regen",function()
    local m=fresh();m.players[1].lilies=1;m.command(1,"rapture",0,0);m.advance(15)
    eq(m.actors[1].hp,13000);eq(m.actors[2].hp,4000);eq(m.actors[5].hp,1000)
end)
test("misery area damage and blood consumption",function()
    local m=fresh();assert(m.command(1,"misery",3,0):find("Blood Lily"))
    m.players[1].blood=3;m.command(1,"misery",3,0)
    eq(m.actors[3].hp,17600);eq(m.actors[4].hp,17600);eq(m.actors[2].hp,1000);eq(m.players[1].blood,0)
end)
test("tetra charges recover sequentially",function()
    local m=fresh();m.command(1,"tetra",2,0);m.command(1,"tetra",2,0)
    assert(m.command(1,"tetra",2,0):find("cooldown"));eq(m.actors[2].hp,9000)
    m.command(1,"tetra",2,15);eq(m.actors[2].hp,13000)
    assert(m.command(1,"tetra",2,15):find("cooldown"))
end)
test("queued actions may arrive slightly early without shortening recasts",function()
    local m=fresh();m.command(1,"cure",2,0);m.advance(1.5)
    assert(m.command(1,"cure",2,2.3):find("Casting"),"0.1s early within tolerance");m.advance(3.8)
    eq(m.players[1].gcd,4.8,"GCD chains from the previous deadline")
    assert(m.command(1,"cure",2,4.2):find("Global cooldown"),"0.6s early refused")
    eq(m.command(1,"cure",2,4.5),"","0.3s early is held");eq(m.players[1].pending,nil)
    m.advance(4.79);eq(m.players[1].pending,nil,"not before the GCD ends")
    m.drain();m.advance(4.8);assert(m.players[1].pending,"used when the GCD ends")
    local cast;for _,e in ipairs(m.drain()) do if e.kind=="cast" then cast=e end end
    eq(cast.message,"cure");assert(math.abs(m.players[1].gcd-7.2)<1e-9,"held action keeps the chained GCD")
    m=fresh();m.command(1,"cure",2,0);m.advance(1.5)
    m.command(1,"cure",2,2.0);m.actors[2].hp=0;m.drain();m.advance(2.4)
    local cancelled=false;for _,e in ipairs(m.drain()) do if e.kind=="cancel" then cancelled=true end end
    assert(cancelled,"a held action that fails cancels the client's cast")
    m=fresh();m.command(1,"tetra",2,0);m.command(1,"tetra",2,0)
    m.command(1,"tetra",2,14.9);eq(m.actors[2].hp,13000)
    assert(m.command(1,"tetra",2,29.7):find("cooldown"),"charge chained to 45s, not 29.9s")
end)
test("assize simultaneously damages enemies and heals allies",function()
    local m=fresh();m.command(1,"assize",0,0)
    eq(m.actors[1].hp,12000);eq(m.actors[2].hp,3000);eq(m.actors[3].hp,19000);eq(m.actors[4].hp,19000)
end)
test("temperance modifiers and moving party aura",function()
    local m=fresh();m.command(1,"temperance",0,0)
    eq(m.modify_damage(1,3,1000,0),1200);eq(m.modify_damage(3,2,1000,0),900)
    m.command(1,"tetra",2,0);eq(m.actors[2].hp,5800)
    m.actors[2].x=31;eq(m.modify_damage(3,2,1000,0),1000)
    eq(m.modify_damage(1,3,1000,15),1000)
end)
test("purify works while afflicted and doubles on cleanse",function()
    local m=fresh();m.actors[1].statuses.sleep={expires=3};m.actors[2].statuses.bind={expires=3}
    m.command(1,"purify",2,0);eq(m.actors[2].hp,5000);assert(not m.actors[2].statuses.bind)
    local n=fresh();n.command(1,"purify",2,0);eq(n.actors[2].hp,3000)
    local p=fresh();p.actors[2].native_statuses={2};p.command(1,"purify",2,0);eq(p.actors[2].hp,5000)
end)
test("bolt starts and expires movement effect",function()
    local m=fresh();m.command(1,"bolt",0,0);assert(m.actors[1].statuses.bolt)
    m.advance(10);assert(not m.actors[1].statuses.bolt)
    local events=m.drain();local n=0;for _,e in ipairs(events) do if e.kind=="speed" then n=n+1 end end;eq(n,2)
end)
test("medical kit missing HP formula and three charges",function()
    local m=fresh();m.command(1,"kit",0,0);eq(m.actors[1].hp,14500)
    m.command(1,"kit",0,0);m.command(1,"kit",0,0)
    assert(m.command(1,"kit",0,0):find("cooldown"))
end)
test("repose sleeps three seconds and damage wakes",function()
    local m=fresh();m.command(1,"loadout repose protect",0,0);m.command(1,"repose",3,0)
    assert(m.blocked(3,true));assert(m.blocked(3,false));m.advance(3);assert(not m.blocked(3,false))
    local n=fresh();n.command(1,"loadout repose protect",0,0);n.command(1,"repose",3,0)
    n.modify_damage(1,3,100,1);assert(not n.blocked(3,false))
end)
test("protect reduces incoming damage",function()
    local m=fresh();m.command(1,"protect",2,0);eq(m.modify_damage(3,2,1000,0),800)
    eq(m.modify_damage(3,2,1000,10),1000)
end)
test("rescue moves other ally and removes Holmgang",function()
    local m=fresh();m.command(1,"loadout rescue protect",0,0)
    m.actors[2].statuses.holmgang={expires=10};m.command(1,"rescue",2,0)
    eq(m.actors[2].x,0);assert(not m.actors[2].statuses.holmgang)
    local n=fresh();n.command(1,"loadout rescue protect",0,0)
    assert(n.command(1,"rescue",1,0):find("another teammate"))
end)
test("largesse boosts healing for ten seconds",function()
    local m=fresh();m.command(1,"largesse",0,0);m.command(1,"tetra",2,0);eq(m.actors[2].hp,6000)
    m.command(1,"tetra",2,10);eq(m.actors[2].hp,10000)
end)
test("attunement heals, mitigates 99%, blocks movement and actions",function()
    local m=fresh();m.command(1,"loadout attunement protect",0,0);m.command(1,"attunement",0,0)
    eq(m.actors[1].hp,14500);eq(m.modify_damage(3,1,1000,0),10)
    assert(m.blocked(1,true));assert(m.command(1,"purify self",0,0):find("Attunement"))
    m.advance(3);assert(not m.blocked(1,true));eq(m.modify_damage(3,1,1000,3),1000)
end)
test("rain requires full adrenaline, heals half maximum, cleanses party",function()
    local m=fresh();assert(m.command(1,"rain",0,0):find("Adrenaline"))
    m.command(1,"adrenaline",0,0);m.actors[2].statuses.silence={expires=5};m.command(1,"rain",0,0)
    eq(m.actors[1].hp,20000);eq(m.actors[2].hp,11000);eq(m.actors[5].hp,1000)
    eq(m.players[1].adrenaline,0);assert(not m.actors[2].statuses.silence)
end)
test("lilies accrue only during combat at ten-second intervals",function()
    local m=fresh();m.advance(10);eq(m.players[1].lilies,0)
    m.actors[1].combat=true;m.advance(19.9);eq(m.players[1].lilies,0)
    m.advance(20);eq(m.players[1].lilies,1);m.advance(60);eq(m.players[1].lilies,3)
end)
test("range, MP, ally/enemy, dead target, and loadout validation",function()
    local m=fresh();assert(m.command(1,"cure",5,0):find("range"))
    assert(m.command(1,"glare",2,0):find("enemy"));assert(m.command(1,"cure",3,0):find("teammate"))
    m.actors[1].mp=0;assert(m.command(1,"cure2",2,0):find("MP"))
    m.actors[2].hp=0;assert(m.command(1,"cure",2,0):find("living"))
    assert(m.command(1,"repose",3,0):find("additional"))
    assert(m.command(1,"loadout protect protect",0,0):find("distinct"))
end)
test("cast interruption and shared GCD",function()
    local m=fresh();m.command(1,"glare",3,0);m.actors[1].x=1;m.advance(0.9)
    eq(m.actors[3].hp,20000);assert(not m.players[1].pending)
    eq(m.command(1,"dia",3,1),"");eq(m.actors[3].hp,19200)
    assert(m.command(1,"dia",3,2.4):find("cooldown"))
end)
test("presentation follows cast completion and interruption",function()
    local m=fresh();m.drain();m.command(1,"glare",3,0)
    local events=m.drain();eq(#events,1);eq(events[1].kind,"cast")
    eq(events[1].amount,1500);eq(events[1].target,3);eq(events[1].message,"glare")
    m.advance(1.5);local animations=0
    for _,e in ipairs(m.drain()) do if e.kind=="animation" then animations=animations+1;eq(e.target,3) end end
    eq(animations,1)
    m.command(1,"cure2",2,2.4);m.drain();m.actors[1].x=1;m.advance(3)
    local cancelled=false
    for _,e in ipairs(m.drain()) do assert(e.kind~="animation");if e.kind=="cancel" then cancelled=true end end
    assert(cancelled);eq(m.actors[2].hp,1000)
end)
test("native recast values preserve GCD and sequential charges",function()
    local m=fresh();m.command(1,"glare",3,0)
    local elapsed,total=m.recast(1,"glare",0);eq(elapsed,0);eq(total,240)
    elapsed,total=m.recast(1,"glare",1);eq(elapsed,100);eq(total,240)
    m.advance(2.4);m.command(1,"temperance",0,2.4)
    elapsed,total=m.recast(1,"temperance",2.4);eq(elapsed,0);eq(total,6000)
    m.command(1,"tetra",2,2.4)
    elapsed,total=m.recast(1,"tetra",2.4);eq(elapsed,1500);eq(total,3000)
    m.command(1,"tetra",2,2.4)
    elapsed,total=m.recast(1,"tetra",2.4);eq(elapsed,0);eq(total,3000)
end)

test("cast completion does not restart the global cooldown",function()
    local m=fresh();m.command(1,"glare",3,0)
    m.advance(1.5)
    local elapsed,total=m.recast(1,"glare",1.5)
    eq(elapsed,150);eq(total,240)
    eq(m.command(1,"glare",3,1.5),"Global cooldown is active.")
    m.advance(2.4)
    eq(m.command(1,"glare",3,2.4),"Casting Feast glare (1.5s).")
end)

test("interrupted cast refunds GCD and can immediately be retried",function()
    local m=fresh();m.command(1,"cure2",2,0);m.drain()
    m.movement(1,0.3,1,0,0);m.advance(0.3)
    eq(m.players[1].gcd,0);eq(m.actors[1].mp,10000)
    local resets=0
    for _,e in ipairs(m.drain()) do if e.kind=="reset_gcd" then resets=resets+1;eq(e.actor,1) end end
    eq(resets,1)
    eq(m.command(1,"cure2",2,0.3),"Casting Feast cure2 (1.5s).")
end)

test("failed cast completion refunds but rejected inputs do not",function()
    local m=fresh();m.command(1,"glare",3,0);m.drain()
    eq(m.command(1,"dia",3,0.1),"Already casting.")
    eq(m.players[1].gcd,2.4)
    for _,e in ipairs(m.drain()) do assert(e.kind~="reset_gcd") end
    m.actors[3].hp=0;m.advance(1.5)
    eq(m.players[1].gcd,0)
    eq(m.command(1,"cure2",2,1.5),"Casting Feast cure2 (1.5s).")
end)
test("Temperance emits native visual start and expiry",function()
    local m=fresh();m.drain();m.command(1,"temperance",0,0)
    local starts=0
    for _,e in ipairs(m.drain()) do if e.kind=="status_visual" and e.message=="1872" then starts=starts+1;eq(e.amount,15000) end end
    eq(starts,1);m.advance(15)
    local stops=0
    for _,e in ipairs(m.drain()) do if e.kind=="status_visual" and e.message=="1872" then stops=stops+1;eq(e.amount,0) end end
    eq(stops,1)
end)
test("match countdown, results, and teams constrain combat",function()
    local m=fresh();m.actors[1].match_active=false
    assert(m.command(1,"glare",3,0):find("closed"));eq(m.actors[3].hp,20000)
    m.actors[1].match_active=true;m.command(1,"glare",3,0)
    m.actors[1].match_active=false;m.advance(1.5);eq(m.actors[3].hp,20000)
    m.actors[1].match_active=true;m.actors[1].match_team="fang";m.actors[2].match_team="claw"
    assert(m.command(1,"cure",2,2.4):find("teammate"))
    assert(m.command(1,"team claw",0,2.4):find("locks"))
    m.actors[2].match_active=false;eq(m.modify_damage(1,2,1000,2.4),0)
end)

for _,at in ipairs({1.0,1.25,1.49,1.5,1.7}) do
    test("slidecast commits at or after 500ms cutoff "..at,function()
        local m=fresh();m.command(1,"glare",3,0);m.drain()
        m.movement(1,at,1,0,0);m.actors[1].x=1
        if at<1.5 then m.advance(at);eq(m.actors[3].hp,20000,"must not deal damage early") end
        m.advance(math.max(at,1.5));eq(m.actors[3].hp,18800)
        local releases=0
        for _,e in ipairs(m.drain()) do
            assert(e.kind~="cancel","late movement must not cancel")
            if e.kind=="animation" then releases=releases+1 end
        end
        eq(releases,1);m.advance(2);eq(m.actors[3].hp,18800,"exactly once")
    end)
end
test("early movement stays cancelled across a delayed server tick",function()
    local m=fresh();m.command(1,"glare",3,0);m.drain()
    m.movement(1,0.999,1,0,0);m.actors[1].x=0 -- moved back before the next tick
    m.advance(1.7);eq(m.actors[3].hp,20000);assert(not m.players[1].pending)
    local cancelled=false
    for _,e in ipairs(m.drain()) do
        assert(e.kind~="animation");if e.kind=="cancel" then cancelled=true end
    end
    assert(cancelled)
end)
test("Cure II slidecast heals and pays MP once",function()
    local m=fresh();m.command(1,"cure2",2,0)
    m.movement(1,1.0,1,0,0);m.actors[1].x=1;m.advance(1.5)
    eq(m.actors[2].hp,5000);eq(m.actors[1].mp,9000)
    m.advance(2);eq(m.actors[2].hp,5000);eq(m.actors[1].mp,9000)
end)

test("slide movement does not invalidate a target at the range limit",function()
    local m=fresh();m.actors[3].x=25;m.command(1,"glare",3,0)
    m.movement(1,1.0,-1,0,0);m.actors[1].x=-1;m.advance(1.5)
    eq(m.actors[3].hp,18800)
end)

test("party HUD reports selected actions and authoritative remaining cooldown",function()
    local m=fresh();local a=m.party_actions(1,0)
    eq(#a,3);eq(a[1][1],3362);eq(a[2][1],17832);eq(a[3][1],18957)
    eq(a[2][2],0);m.command(1,"protect",2,0)
    eq(m.party_actions(1,0.1)[2][2],449)
    eq(m.party_actions(1,45)[2][2],0)
    eq(m.party_actions(2,0.1)[2][2],0,"other actor cooldown stays ready")
    eq(#m.party_actions(999,0),0)
    m.command(1,"loadout rescue attunement",0,45)
    a=m.party_actions(1,45);eq(#a,3);eq(a[2][1],17688);eq(a[3][1],17689)
end)
test("three lily spends unlock one Misery and cannot be spammed",function()
    local m=fresh();m.actors[1].match_active=true;m.actors[1].combat=true
    assert(m.command(1,"solace",2,0):find("No lilies"))
    assert(m.command(1,"misery",3,0):find("full bloom"))
    m.advance(30);eq(m.players[1].lilies,3)
    m.command(1,"solace",2,30);m.command(1,"rapture",0,33);m.command(1,"solace",2,36)
    eq(m.players[1].lilies,0);eq(m.players[1].blood,3)
    m.command(1,"misery",3,39);eq(m.players[1].blood,0);eq(m.actors[3].hp,17600)
    assert(m.command(1,"misery",3,39):find("full bloom"));eq(m.actors[3].hp,17600)
end)
test("lilies stop at cap and during preparation",function()
    local m=fresh();m.actors[1].combat=true;m.actors[1].match_active=false
    m.advance(60);eq(m.players[1].lilies,0)
    m.actors[1].match_active=true;m.advance(95);eq(m.players[1].lilies,3);eq(m.players[1].lily_time,0)
    m.command(1,"solace",2,100);m.advance(109.9);eq(m.players[1].lilies,2)
    m.advance(110);eq(m.players[1].lilies,3)
end)
test("Rain consumes full gauge once and affects living nearby allies only",function()
    local m=fresh();m.players[1].adrenaline=100
    m.actors[1].statuses.heavy={expires=10};m.actors[2].statuses.bind={expires=10}
    m.actors[4].hp=1000 -- enemy
    m.command(1,"rain",0,0)
    eq(m.actors[1].hp,20000);eq(m.actors[2].hp,11000)
    eq(m.actors[4].hp,1000);eq(m.actors[5].hp,1000)
    assert(not m.actors[1].statuses.heavy);assert(not m.actors[2].statuses.bind)
    eq(m.adrenaline(1),0)
    assert(m.command(1,"rain",0,0):find("Adrenaline"));eq(m.actors[2].hp,11000)
    m.actors[2].hp=0;m.players[1].adrenaline=100;m.command(1,"rain",0,1)
    eq(m.actors[2].hp,0,"Rain must not resurrect like Pulse of Life")
end)
return count
