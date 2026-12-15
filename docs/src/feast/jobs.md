# Jobs: finishing and adding them

All 19 jobs that existed before patch 6.1 are playable: Paladin, Monk,
Warrior, Dragoon, Bard, White Mage, Black Mage, Summoner, Scholar, Ninja,
Machinist, Dark Knight, Astrologian, Samurai, Red Mage, Gunbreaker, Dancer,
Reaper and Sage. Every action in their Feast kits has an implementation.
"Implemented" does not mean "exact", though: see [How faithful the kits
are](#how-faithful-the-kits-are) before trusting a number.

## Where a job is defined

| What | Where |
|---|---|
| Action metadata (ID, name, icon, cast, recast, groups, range, MP) | `resources/feast-actions.json` (all jobs); also inline in the job file (PLD, WAR, DRG, BLM, SAM) or `resources/scripts/feast/jobs/ActionData.lua` (the others) |
| Action effects | `resources/scripts/feast/jobs/<Job>.lua`, one file per job (White Mage: `Engine.lua`) |
| Combos and procs | `combos` / `chain` and `resolve` in the job's `define_job` |
| Role actions | `jobs/Roles.lua` (each role's list and actions; a job's role is in its `define_job`); mirrored in the HUD's `FeastActionMenu.RoleActions` |
| Job gauge | player fields, the job's `gauge` function, and the HUD's `NativeJobGaugeData` / `JobGaugeManagerSync` |
| Medal limit | `rules::medal_limit` (server) and `Participant.MedalCapacity` (HUD) |

## How faithful the kits are

The kits follow the official job guides archived before 6.1, but those guides
describe actions in words, so some details had to be chosen:

- **Damage is potency as HP.** A 1200-potency Glare deals 1200 HP before
  modifiers. The real game scaled potency with stats; since every Feast player
  had the same stats, this keeps the ratios right but the absolute numbers are
  a guess. Maximum HP is by role (see [The arena](arena.md#other-arena-rules)).
- **Shapes.** Cones are 90 degrees and lines two yalms wide; the guides give
  only the range.
- **Scaling curves.** Proximity bonuses (dance finishes, Pneuma) and
  missing-HP bonuses are linear; the guides give only the end points.
- **Assists.** Ninja and Dark Knight cooldown resets count anyone who damaged
  the target in the last ten seconds.
- **Line of sight and forced movement use the arena navmesh.** Static
  obstacles in the mesh block casts and ground placement and clip dashes
  and knockbacks. See [Known gaps](known-gaps.md) for the limits of the trace.
- **Status icons** are Status sheet rows chosen by name and description
  (see below). A row that looks right may still differ from the one the
  Feast used, and many animations have not been checked in game.

Search the Lua for "approximation", "provisional" and "guide specifies" to
find each of these choices.

## Status icons

Lua statuses are names (`"sword_oath"`). `M.status_icons` in `Engine.lua`
maps each name to a row of the client's Status sheet, and the engine keeps
the client in step: whenever the server drains events, `sync_icons` compares
every actor's statuses with what it last sent and emits `status_visual` for
each one that started, changed or ended. `effects.rs` turns that into a
native status with the remaining time. Statuses applied once per caster
(`"bio_12"`) are looked up without the `_12`.

To choose an ID, list the Status sheet (for example with Lumina, as in
`tools/feast-assets`) and search for the status's name. Most names have
several rows, from PvE and from different PvP eras. Prefer:

1. the row whose description matches the Feast tooltip;
2. among equals, the PvP rows: roughly 1300–1420 (older PvP), 1978–2190 (the
   Feast's last kits), 2580–2625 for Reaper and Sage. Rows above about 2800
   are later Crystalline Conflict versions.

Be careful with rows that change how the client behaves, not just what it
shows. Crowd control (stun, heavy, bind, silence, sleep) is meant to: the
client enforces it. But a row that speeds you up, binds you or shortens
casts will do that too, so pick one whose effect matches what the engine
does. That is why Holmgang uses row 409 (HP cannot drop below 1) and not
1304, which would also root the Warrior.

A number on the icon is the status's param: Heavy's 50 (% slow), or the
stacks of the statuses listed in `stacked_icons`.

## Implementing or fixing an action

Say Sidewinder should deal more damage to targets below half HP and you want
to change it.

1. **Find it.** Open the job's file (`jobs/Bard.lua`) and search for its key
   (`"sidewinder"`). Keys are the action's English name in lower case with
   underscores; the catalog has the key for every ID. Role actions are in
   `jobs/Roles.lua`.
2. **Read the guide text.** The catalog's `description` is the archived
   tooltip. Older tooltips are in `tools/feast-assets/historical-job-sources.json`.
3. **Change the effect function.** Use the helpers, which every job file has
   in scope: the engine's (`damage`, `heal`, `buff`, `has`, `allies`,
   `enemies`, ...) and those in `jobs/Common.lua` (`gain`, `area`, `chain`,
   `require_resource`, ...):

   | Helper | Does |
   |---|---|
   | `damage(a, b, n)` | Deals `n` through every modifier; returns the amount dealt. |
   | `heal(a, b, n)` | Heals through healing modifiers. |
   | `buff(a, b, name, seconds, potency)` | Adds a status (a heal-over-time if `potency`). |
   | `has(id, name)` | Whether a status is active. |
   | `area(a, b, radius, n, extra)` / `line(a, b, r, n, extra)` / `cone(a, b, r, n, extra)` | Damage every enemy in a circle, line or cone. |
   | `allies(a, center, r)`, `enemies(a, center, r)` | Living actors around a point. |
   | `gain(a, key, n, cap)` | Change a job resource. |
   | `move(a, x, y, z)`, `step(a, n)`, `knockback(a, b, n)` | Move an actor. |
   | `in_combo(a, key)`, `set_combo(a, key)`, `end_combo(a)` | Combo tracking. |
   | `require_resource(key, n)`, `require_buff(key)`, `bound` | Ready-made `check` functions. |

4. **Make buffs matter.** A new status only does something if something
   reads it. Register that in the job file, after its `define_job`:
   `damage_dealt("name", 1.1)`, `damage_taken("name", 0.9)`,
   `healing_received`, `modify_action` (cast/recast/MP), `immune_to_cc`,
   `after_damage`, `when_hit` (counters), `on_tick`, ... (all listed in
   `Common.lua`). A shield needs its name in `SHIELDS` in `Common.lua`.
5. **Show it.** Add the status to `M.status_icons` in `Engine.lua` with its
   Status sheet row ID. See [Status icons](#status-icons).
6. **Test it** in `resources/tests/feast_all_jobs.lua` (or `feast_jobs.lua`
   for Paladin, Warrior, Dragoon, Black Mage and Samurai): set up actors, use
   the action, check HP and statuses. Then `cargo test -p kawari-world feast`.
7. **Try it in game.** Script changes apply at the next match: `!feast
   restart` after a result, or leave and re-enter.

If you change an action's numbers (cast time, recast, range), change them in
**both** `feast-actions.json` and the Lua definition (for jobs defined with
`action("key", ...)`, in `jobs/ActionData.lua` instead). The HUD tells the
client the catalog's timings; if they disagree with the server's, the
client's recast sweep will not match what the server enforces. Rebuild the
HUD after changing the JSON.

## Adding a combo step or proc

A button that turns into something else (Raiden Thrust → Full Thrust) is two
actions plus a rule:

1. Define both actions; the second usually has `combo=true` and a `check`
   requiring the first (`chain` does this for you).
2. For a combo, list it in the job's `define_job{combos=...}` (`chain`
   registers its own). For a proc, return the second key from the job's
   `resolve` function when it applies.
3. Add the second key to `Derived` in the HUD's `FeastJobActions.cs`, so it
   gets no button of its own. The server's hotbar records swap the icon.

## Adding a job

The Feast ended before Viper and Pictomancer, so adding one means designing
a kit, but the steps are the same for any job.

1. **Choose action rows.** The client can only animate actions it has rows
   for. Use rows whose animations exist (a job's PvE or Crystalline Conflict
   actions), and check them with the `tools/feast-assets` audit.
2. **Catalog.** Add a record per action to `resources/feast-actions.json`,
   with `job`, a unique `key`, the row `id`, and the timing fields. `group`
   and `secondary` are zero-based cooldown groups (57 is the GCD).
3. **Engine.** Copy a similar job's file in `resources/scripts/feast/jobs/`
   and add it to `FILES` in `jobs/init.lua`. It holds the actions
   (`action(key, {check=..., run=function(a,b) ... end})`, with metadata in
   `jobs/ActionData.lua`) and a `define_job{...}` with the job's role,
   resources, combos and procs (`resolve`), ticking (`advance`) and gauge;
   the comment above `define_job` in `Common.lua` lists every field. The role
   gives it its role actions and adrenaline rush; also add the rush to the
   table in `M.party_actions` (`Engine.lua`).
4. **Server.** Add the job ID to `feast::JOBS` (`server/feast/mod.rs`) and to
   `rules::medal_limit`.
5. **HUD.** Add the job to `FeastJobActions.Supports`, `Participant`
   (abbreviation and medal capacity), `FeastActionMenu.RoleActions`, the `F7`
   bounds in `DirectorFrames.Accept`, and its gauge to `NativeJobGaugeData`
   and `JobGaugeManagerSync`.
6. **Tests.** Add the job to the loops in `resources/tests/feast_all_jobs.lua`
   and `tools/feast-hud-tests/Program.cs`, which check every job has a kit,
   icons, a gauge and a valid default loadout.

The job ID lists in steps 4 and 5 are deliberately simple copies rather than
one shared table across three languages; the tests in step 6 catch most
omissions.
