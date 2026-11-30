use std::time::Duration;

use glam::Quat;
use kira::StartTime;
use kira::manager::{AudioManager, AudioManagerSettings, Capacities};
use kira::spatial::emitter::{EmitterDistances, EmitterSettings};
use kira::spatial::listener::{ListenerHandle, ListenerSettings};
use kira::spatial::scene::{SpatialSceneHandle, SpatialSceneSettings};
use kira::tween::{Easing, Tween};

use super::{
    ProceduralMusicData, ProceduralMusicHandle, ProceduralSfxData, SfxKind, Sound, SoundInstance,
};
use crate::math::*;

const DEFAULT_COMMAND_CAPACITY: usize = 1024;

struct AudioBackend {
    audio_manager: AudioManager,
    spatial_scene: SpatialSceneHandle,
    listener: ListenerHandle,
}

pub struct Audio {
    backend: Option<AudioBackend>,
    listener_pos: Position,
    listener_rot: Quat,
    audio_origin: Position,
    procedural_music: Option<ProceduralMusicHandle>,
}

#[luajit_ffi_gen::luajit_ffi]
impl Audio {
    #[bind(name = "Create")]
    pub fn new() -> Self {
        let settings = AudioManagerSettings {
            capacities: Capacities {
                command_capacity: DEFAULT_COMMAND_CAPACITY,
                ..Default::default()
            },
            ..Default::default()
        };

        let position = Position::ZERO;
        let orientation = Quat::IDENTITY;

        let backend = AudioManager::new(settings)
            .map_err(|e| tracing::warn!("Audio disabled (cannot create audio manager): {e}"))
            .ok()
            .and_then(|mut audio_manager| {
                let mut spatial_scene = audio_manager
                    .add_spatial_scene(
                        SpatialSceneSettings::new()
                            .emitter_capacity(128)
                            .listener_capacity(2),
                    )
                    .map_err(|e| tracing::warn!("Audio disabled (cannot add spatial scene): {e}"))
                    .ok()?;
                let listener = spatial_scene
                    .add_listener(
                        position.relative_to(Position::ZERO),
                        orientation,
                        ListenerSettings::default(),
                    )
                    .map_err(|e| tracing::warn!("Audio disabled (cannot add listener): {e}"))
                    .ok()?;
                Some(AudioBackend {
                    audio_manager,
                    spatial_scene,
                    listener,
                })
            });

        Self {
            backend,
            listener_pos: position,
            listener_rot: orientation,
            audio_origin: Position::ZERO,
            procedural_music: None,
        }
    }

    pub fn play(&mut self, sound: &mut Sound, init_volume: f64, fade_millis: u64) -> SoundInstance {
        let Some(backend) = &mut self.backend else {
            return SoundInstance::silent(init_volume);
        };
        let mut sound_data_clone = sound.sound_data().clone();
        sound_data_clone.settings.volume = init_volume.into();

        sound_data_clone.settings.fade_in_tween = Some(Tween {
            start_time: StartTime::Immediate,
            duration: Duration::from_millis(fade_millis),
            easing: Easing::Linear,
        });

        match backend.audio_manager.play(sound_data_clone) {
            Ok(sound_handle) => SoundInstance::new(sound_handle, init_volume, None),
            Err(e) => {
                tracing::warn!("Audio::play failed: {e}");
                SoundInstance::silent(init_volume)
            }
        }
    }

    pub fn play_3d(
        &mut self,
        sound: &mut Sound,
        init_volume: f64,
        fade_millis: u64,
        init_pos: Position,
        min_distance: f32,
        max_distance: f32,
    ) -> SoundInstance {
        let Some(backend) = &mut self.backend else {
            return SoundInstance::silent(init_volume);
        };
        let emitter_handle = match backend.spatial_scene.add_emitter(
            init_pos.relative_to(self.audio_origin),
            EmitterSettings::new().distances(EmitterDistances {
                min_distance,
                max_distance,
            }),
        ) {
            Ok(h) => h,
            Err(e) => {
                tracing::warn!("Audio::play_3d failed (cannot add emitter): {e}");
                return SoundInstance::silent(init_volume);
            }
        };

        let mut sound_data_clone = sound.sound_data().clone();
        sound_data_clone.settings.volume = init_volume.into();

        sound_data_clone.settings.fade_in_tween = Some(Tween {
            start_time: StartTime::Immediate,
            duration: Duration::from_millis(fade_millis),
            easing: Easing::Linear,
        });

        sound_data_clone.settings.output_destination = (&emitter_handle).into();

        match backend.audio_manager.play(sound_data_clone) {
            Ok(sound_handle) => SoundInstance::new(
                sound_handle,
                init_volume,
                Some((emitter_handle, init_pos, self.audio_origin)),
            ),
            Err(e) => {
                tracing::warn!("Audio::play_3d failed: {e}");
                SoundInstance::silent(init_volume)
            }
        }
    }

    pub fn set_listener_pos(&mut self, pos: &Position) {
        if let Some(backend) = &mut self.backend {
            backend
                .listener
                .set_position(pos.relative_to(self.audio_origin), Tween::default());
        }
        self.listener_pos = *pos;
    }

    pub fn listener_pos(&self) -> Position {
        self.listener_pos
    }

    pub fn set_listener_rot(&mut self, rot: &Quat) {
        if let Some(backend) = &mut self.backend {
            backend
                .listener
                .set_orientation([rot.x, rot.y, rot.z, rot.w], Tween::default());
        }
        self.listener_rot = *rot;
    }

    pub fn listener_rot(&self) -> Quat {
        self.listener_rot
    }

    /// Updates the origin in Kira's coordinate system.
    ///
    /// As Kira maintains a 32-bit coordinate system, if the listener strays too far away from the origin, we will start to have difficulty with 32-bit precision.
    /// If this function is called, the listener and all new sounds will have their position calculated from the new origin in Kira's coordinate system.
    pub fn set_origin_pos(&mut self, origin: &Position) {
        self.audio_origin = *origin;

        if let Some(backend) = &mut self.backend {
            backend.listener.set_position(
                self.listener_pos.relative_to(self.audio_origin),
                Tween::default(),
            );
        }
    }

    pub fn origin_pos(&self) -> Position {
        self.audio_origin
    }

    pub fn get_loaded_count(&self) -> u64 {
        self.backend
            .as_ref()
            .map(|b| b.audio_manager.num_sounds() as u64)
            .unwrap_or(0)
    }

    pub fn get_total_count(&self) -> u64 {
        self.backend
            .as_ref()
            .map(|b| b.audio_manager.sound_capacity() as u64)
            .unwrap_or(0)
    }

    /// Start the real-time procedural space soundtrack (idempotent).
    pub fn start_procedural_music(&mut self, volume: f32) -> bool {
        if let Some(handle) = &self.procedural_music {
            handle.params.set_volume(volume);
            return true;
        }
        let Some(backend) = &mut self.backend else {
            return false;
        };
        let (data, handle) = ProceduralMusicData::new();
        handle.params.set_volume(volume);
        match backend.audio_manager.play(data) {
            Ok(_) => {
                self.procedural_music = Some(handle);
                true
            }
            Err(e) => {
                tracing::warn!("Audio::start_procedural_music failed: {e}");
                false
            }
        }
    }

    /// Fade out and stop the procedural soundtrack.
    pub fn stop_procedural_music(&mut self) {
        if let Some(handle) = self.procedural_music.take() {
            handle.params.stop();
        }
    }

    /// Set the procedural soundtrack volume (0..1).
    pub fn set_procedural_music_volume(&mut self, volume: f32) {
        if let Some(handle) = &self.procedural_music {
            handle.params.set_volume(volume);
        }
    }

    /// Update the procedural soundtrack's live game-state parameters.
    pub fn set_procedural_music_state(
        &mut self,
        intensity: f32,
        warp: f32,
        docked: f32,
        hostility: f32,
        seed: u32,
    ) {
        if let Some(handle) = &self.procedural_music {
            handle
                .params
                .set_state(intensity, warp, docked, hostility, seed);
        }
    }

    /// Play a procedural one-shot UI or combat SFX (`ui_click`, `ui_confirm`,
    /// `ui_error`, `shield_hit`, `hull_hit`, `explosion`).
    pub fn play_sfx(&mut self, kind: &str, volume: f32) {
        let Some(backend) = &mut self.backend else {
            return;
        };
        let Some(sfx_kind) = SfxKind::from_name(kind) else {
            return;
        };
        if volume <= 0.001 {
            return;
        }
        let _ = backend
            .audio_manager
            .play(ProceduralSfxData::new(sfx_kind, volume));
    }
}
