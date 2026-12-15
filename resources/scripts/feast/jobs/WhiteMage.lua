-- White Mage. Its actions and its Healing Gauge (lilies and the Blood Lily)
-- are built into Engine.lua, the first job the engine supported; this file
-- only registers it like the others.
-- Runs with Common.lua's helpers in scope.

-- Engine.lua defines White Mage's actions without a job. Bolt and Medical
-- Kit are shared by every job.
for name,d in pairs(A) do
    if name~="bolt" and name~="kit" then d.job=JOB.WHM end
end

define_job{
    id=JOB.WHM,
    role="healer",
    reset=function(p)
        p.lilies=0; p.blood=0; p.lily_time=0
    end,
    -- lilies, blood lily, -, -, -, time towards the next lily
    gauge=function(a,p)
        return {p.lilies,p.blood,0,0,0,ms(p.lily_time)}
    end,
    -- No status: Engine.lua's !feast job text describes White Mage.
}
