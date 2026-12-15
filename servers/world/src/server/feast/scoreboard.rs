use std::collections::BTreeMap;

use kawari::common::ObjectId;

use super::rules::{Match, Phase, Team};
use crate::server::{actor::NetworkedActor, instance::Instance};

const ASSIST_WINDOW: f64 = 10.0;

#[derive(Debug)]
pub(super) struct Score {
    pub team: Team,
    pub job: u8,
    pub name: String,
    pub home_world: u16,
    pub knockouts: u8,
    pub deaths: u8,
    pub assists: u8,
    pub damage: u32,
    pub healing: u32,
}

#[derive(Debug, Default)]
pub(super) struct Scoreboard {
    pub players: BTreeMap<u32, Score>,
    attackers: BTreeMap<u32, BTreeMap<u32, f64>>,
}

impl Scoreboard {
    /// Capture identities when the roster locks, so a departure doesn't erase a row.
    pub fn capture_roster(&mut self, instance: &Instance, rules: &Match) {
        for (&id, participant) in &rules.players {
            if let Some(NetworkedActor::Player { spawn, .. }) = instance.find_actor(ObjectId(id)) {
                self.players.insert(
                    id,
                    Score {
                        team: participant.team,
                        job: participant.job,
                        name: spawn.common.name.clone(),
                        home_world: spawn.home_world_id,
                        knockouts: 0,
                        deaths: 0,
                        assists: 0,
                        damage: 0,
                        healing: 0,
                    },
                );
            }
        }
    }

    /// Count actual HP lost or restored. Supply boxes and dummies aren't ranked rows.
    pub fn record_hp(
        &mut self,
        phase: Phase,
        now: f64,
        source: u32,
        target: u32,
        before: u32,
        after: u32,
    ) {
        if !matches!(phase, Phase::Active | Phase::SuddenDeath) || before == after {
            return;
        }
        let Some(target_team) = self.players.get(&target).map(|p| p.team) else {
            return;
        };
        let Some(score) = self.players.get_mut(&source) else {
            return;
        };
        if after > before && score.team == target_team {
            score.healing = score.healing.saturating_add(after - before);
        } else if after < before && score.team != target_team {
            score.damage = score.damage.saturating_add(before - after);
            if after == 0 {
                score.knockouts = score.knockouts.saturating_add(1);
                for (id, hit) in self.attackers.remove(&target).into_iter().flatten() {
                    if id != source
                        && now - hit <= ASSIST_WINDOW
                        && let Some(assistant) = self.players.get_mut(&id)
                    {
                        assistant.assists = assistant.assists.saturating_add(1);
                    }
                }
            } else {
                self.attackers
                    .entry(target)
                    .or_default()
                    .insert(source, now);
            }
        }
    }

    pub fn record_death(&mut self, phase: Phase, target: u32) {
        if matches!(phase, Phase::Active | Phase::SuddenDeath)
            && let Some(score) = self.players.get_mut(&target)
        {
            score.deaths = score.deaths.saturating_add(1);
            self.attackers.remove(&target);
        }
    }
}

#[cfg(test)]
mod tests {
    use std::sync::Arc;

    use parking_lot::Mutex;

    use super::*;
    use crate::server::feast::{
        TERRITORY,
        arena::Arena,
        effects::{Event, apply},
        rules::{COUNTDOWN, Input},
    };

    #[test]
    fn scoreboard_records_effective_hp_and_credits_the_knockout() {
        let mut instance = Instance::default();
        instance.zone.id = TERRITORY;
        let inputs: Vec<_> = (1..=4)
            .map(|id| {
                let object = ObjectId(id);
                instance.insert_empty_actor(object);
                let actor = instance
                    .find_actor_mut(object)
                    .unwrap()
                    .get_common_spawn_mut();
                actor.health_points = 1_000;
                actor.max_health_points = 1_000;
                Input {
                    id,
                    job: 24,
                    alive: true,
                    position: [0.0; 3],
                    team: Some(if id == 4 { Team::Claw } else { Team::Fang }),
                }
            })
            .collect();
        let mut rules = Match::new(0.0);
        rules.step(COUNTDOWN, &inputs);
        let mut arena = Arena::new(rules);
        arena.scoreboard.capture_roster(&instance, &arena.rules);
        // Player 3 hit earlier, outside the assist window.
        arena
            .scoreboard
            .record_hp(Phase::Active, -11.0, 3, 4, 1000, 950);
        instance.feast.arena = Some(arena);
        let network = Arc::new(Mutex::new(Default::default()));
        let hp = |actor, target, amount| Event {
            kind: "hp".into(),
            actor,
            target,
            amount,
            ..Default::default()
        };
        apply(
            &mut instance,
            &network,
            vec![
                hp(2, 4, 700),
                hp(4, 4, 1_200), // 300 effective healing, despite the larger attempt.
                hp(4, 4, 1_200), // overheal.
                hp(1, 4, 0),
                hp(1, 4, 0), // repeated notification must not credit another KO.
            ],
        );
        let arena = instance.feast.arena.as_mut().unwrap();
        assert_eq!(
            (
                arena.scoreboard.players[&1].damage,
                arena.scoreboard.players[&1].knockouts
            ),
            (1000, 1)
        );
        assert_eq!(
            (
                arena.scoreboard.players[&2].damage,
                arena.scoreboard.players[&2].assists
            ),
            (300, 1)
        );
        assert_eq!(
            (
                arena.scoreboard.players[&3].damage,
                arena.scoreboard.players[&3].assists
            ),
            (50, 0)
        );
        assert_eq!(
            (
                arena.scoreboard.players[&4].healing,
                arena.scoreboard.players[&4].deaths
            ),
            (300, 1)
        );

        arena.rules.phase = Phase::Finished(Some(Team::Fang));
        apply(&mut instance, &network, vec![hp(1, 1, 500), hp(1, 1, 1000)]);
        assert_eq!(
            instance.feast.arena.unwrap().scoreboard.players[&1].healing,
            0
        );
    }
}
