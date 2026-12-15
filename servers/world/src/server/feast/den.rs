//! Target practice on the Wolves' Den sparring dock.
use std::{fmt::Write, sync::Arc};

use glam::Vec3A;
use kawari::{
    common::{ObjectId, Position, STRIKING_DUMMY_NAME_ID},
    ipc::zone::{ActionRequest, ActionType, CharacterDataFlag},
};
use parking_lot::Mutex;

use super::{actions, combat, director};
use crate::{
    GameData,
    server::{
        actor::{NetworkedActor, create_npc_common_spawn},
        instance::Instance,
        network::NetworkState,
    },
};

const WOLVES_DEN: u16 = 250;
const PRACTICE_RANGE: f32 = 35.0;
const TRAINING_HP: u32 = 100_000;
// Center of the dock between the four LVD_kakashi_01 layout props.
const DUMMY_POSITION: Vec3A = Vec3A::new(100.06, 2.25, -14.70);
// The props themselves (planmap.lgb of s1p1). They are scenery, so a
// targetable striking dummy stands in each one.
const DUMMY_POSITIONS: [Vec3A; 4] = [
    Vec3A::new(96.01, 2.24, -24.68),
    Vec3A::new(104.00, 2.27, -24.76),
    Vec3A::new(96.13, 2.25, -4.63),
    Vec3A::new(104.12, 2.25, -4.71),
];

/// How many of the dock dummies (the first ones in `DUMMY_POSITIONS`, 8 yalms
/// apart) fight back against players in melee range, for demonstrating sleep,
/// slows and shields. The engine runs their attack (`dummy_strikes` in Engine.lua).
const SPARRING_DUMMIES: usize = 2;

pub fn in_den(instance: &Instance) -> bool {
    instance.zone.id == WOLVES_DEN
}

pub fn is_sparring_dummy(instance: &Instance, id: ObjectId) -> bool {
    instance.feast.den_dummies[..instance.feast.den_dummies.len().min(SPARRING_DUMMIES)]
        .contains(&id)
}

#[cfg(test)]
mod tests {
    use super::*;
    use kawari::{
        common::ObjectTypeId,
        ipc::zone::{CommonSpawn, SpawnNpc},
    };

    #[test]
    fn practice_uses_the_dock_target_without_enabling_player_combat() {
        let mut instance = Instance::default();
        instance.zone.id = WOLVES_DEN;
        for (id, offset) in [(1, 4.0), (2, 8.0), (3, PRACTICE_RANGE + 1.0)] {
            instance.insert_empty_actor(ObjectId(id));
            let actor = instance
                .find_actor_mut(ObjectId(id))
                .unwrap()
                .get_common_spawn_mut();
            actor.position = Position(DUMMY_POSITION + Vec3A::X * offset);
            actor.class_job = 25;
            actor.health_points = 15_000;
            actor.max_health_points = 15_000;
            actor.resource_points = 10_000;
            actor.max_resource_points = 10_000;
        }
        let dummy = ObjectId(4);
        super::super::insert_npc(
            &mut instance,
            dummy,
            SpawnNpc {
                common: CommonSpawn {
                    position: Position(DUMMY_POSITION),
                    health_points: 1_000,
                    max_health_points: TRAINING_HP,
                    ..Default::default()
                },
                ..Default::default()
            },
        );
        instance.feast.den_dummies = vec![dummy];
        let network = Arc::new(Mutex::new(NetworkState::default()));
        let player = ObjectId(1);
        let request = |target| ActionRequest {
            action_type: ActionType::Action,
            action_id: 8858,
            target: ObjectTypeId {
                object_id: target,
                ..Default::default()
            },
            ..Default::default()
        };
        assert!(handles_action(&instance, player, &request(dummy)));
        assert!(!can_practice(&instance, ObjectId(3)));
        combat::native_action(&mut instance, &network, player, &request(ObjectId(2)));
        assert_eq!(
            instance
                .find_actor(ObjectId(2))
                .unwrap()
                .get_common_spawn()
                .health_points,
            15_000
        );
        combat::native_action(&mut instance, &network, player, &request(dummy));
        assert_eq!(
            instance
                .find_actor(dummy)
                .unwrap()
                .get_common_spawn()
                .health_points,
            TRAINING_HP
        );
        assert_eq!(
            instance
                .find_actor(player)
                .unwrap()
                .get_common_spawn()
                .resource_points,
            9_000
        );
        assert!(director::practice_frame(&instance, player).is_some());
        assert!(director::practice_frame(&instance, ObjectId(3)).is_none());
        assert!(instance.feast.arena.is_none());
    }
}

pub fn can_practice(instance: &Instance, id: ObjectId) -> bool {
    in_den(instance)
        && !instance.feast.den_dummies.is_empty()
        && matches!(instance.find_actor(id), Some(NetworkedActor::Player { spawn, .. })
            if super::is_feast_job(spawn.common.class_job)
                && spawn.common.max_health_points > 0
                && spawn.common.position.0.distance(DUMMY_POSITION) <= PRACTICE_RANGE)
}

pub fn handles_action(instance: &Instance, id: ObjectId, request: &ActionRequest) -> bool {
    if !in_den(instance) || request.action_type != ActionType::Action {
        return false;
    }
    instance.find_actor(id).is_some_and(|actor| {
        let job = actor.get_common_spawn().class_job;
        actions::all()
            .iter()
            .any(|a| a.id == request.action_id && a.job == job)
    })
}

pub fn tick(
    instance: &mut Instance,
    network: &Arc<Mutex<NetworkState>>,
    game_data: &Arc<Mutex<GameData>>,
) {
    if !in_den(instance) {
        return;
    }
    if instance.feast.den_dummies.len() != DUMMY_POSITIONS.len()
        || instance
            .feast
            .den_dummies
            .iter()
            .any(|id| instance.find_actor(*id).is_none())
    {
        let old = std::mem::take(&mut instance.feast.den_dummies);
        for id in old {
            if instance.find_actor(id).is_some() {
                network.lock().remove_actor(instance, id);
            }
        }
        for position in DUMMY_POSITIONS {
            let mut spawn = create_npc_common_spawn(
                &mut game_data.lock(),
                11744,
                STRIKING_DUMMY_NAME_ID,
                Some(TRAINING_HP),
                90,
            );
            spawn.common.position = Position(position);
            // Face the middle of the dock.
            let to_center = DUMMY_POSITION - position;
            spawn.common.rotation = to_center.x.atan2(to_center.z);
            spawn.common.battalion = 4;
            spawn
                .character_data_flags
                .insert(CharacterDataFlag::HOSTILE);
            let id = Instance::generate_actor_id();
            super::insert_npc(instance, id, spawn);
            instance.feast.den_dummies.push(id);
        }
    }
    combat::tick(instance, network);
}

pub(super) fn send_frame(instance: &Instance, network: &Arc<Mutex<NetworkState>>, id: ObjectId) {
    if !can_practice(instance, id) {
        return;
    }
    let Some(records) = director::practice_frame(instance, id) else {
        return;
    };
    // Leave room for the prefix and NUL in ServerNoticeMessage's 775-byte field.
    for chunk in records.chunks(30) {
        let mut message = String::from("KFEASTDEN1|");
        for byte in chunk.iter().flatten() {
            write!(message, "{byte:02X}").unwrap();
        }
        super::notice(network, id, message);
    }
}
