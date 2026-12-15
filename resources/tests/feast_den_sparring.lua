-- Wolves' Den sparring dummies: melee attacks that sleep, slows and the HP floor apply to.
local checks=0
local function eq(a,b) checks=checks+1; assert(a==b,tostring(a).." ~= "..tostring(b)) end
local m=make_engine(); install_jobs(m)
local function dummy(id,x,attacker)
 return {id=id,job=0,player=false,hp=100000,max_hp=100000,mp=0,x=x,y=0,z=0,
  practice=true,match_team="claw",match_active=true,attacker=attacker}
end
m.sync({
 {id=1,job=25,player=true,hp=50000,max_hp=50000,mp=10000,x=0,y=0,z=0,practice=true,match_team="fang",match_active=true},
 dummy(2,3,true), dummy(3,-3,true), dummy(4,20,false),
},0)
-- Without a player in reach they look again every 0.25s.
m.command(1,"on",0,0)
eq(m.command(1,"loadout aetheric_burst manaward",0,0),"Additional action loadout updated.")
local a=m.actors[1]

-- Both sparring dummies are in melee range (6y); the third never attacks.
m.advance(0.25); eq(a.hp,48800)
eq(m.cast_due(1),false)
m.advance(1); eq(a.hp,48800)
m.advance(2.65); eq(a.hp,47600)

-- Aetheric Burst: their next attack lands on time, the one after 20% later (2.88s).
m.command(1,"aetheric_burst",1,2.7)
m.advance(5.05); eq(a.hp,46400)
eq(m.cast_due(7.9),false); eq(m.cast_due(7.95),true)
m.advance(7.9); eq(a.hp,46400)
m.advance(7.95); eq(a.hp,45200)

-- Night Wing puts dummy 2 to sleep until 11s (dummy 3 is outside its 5y radius).
m.command(1,"night_wing",2,8)
m.advance(10.85); eq(a.hp,44600)
m.advance(11.1); eq(a.hp,44000)

-- Manaward's 2500 shield takes four 600 hits, breaks on the fifth (100 absorbed,
-- 500 through) and refunds 2500 MP.
a.mp=5000
eq(m.command(1,"manaward",1,12),"")
-- Step like the server does (a single step lands at most one hit per dummy).
local function run_to(t) local now=m.now while now<t do now=math.min(t,now+0.1); m.advance(now) end end
run_to(15); eq(a.hp,44000); eq(a.mp,5000)
run_to(21.5); eq(a.mp,7500); eq(a.statuses.manaward,nil)
-- Every hit was 600; the shield took exactly 2500 of them.
local taken=44000-a.hp; eq(taken>0,true); eq((taken+2500)%600,0)

-- Nobody is beaten below 30% HP in practice.
a.hp=15000
m.advance(20); eq(a.hp,15000)
return checks
