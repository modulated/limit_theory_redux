mod ambient;
mod combat;
mod docked;
mod dsp;
mod patterns;
mod warp;

use std::sync::Arc;
use std::sync::atomic::{AtomicBool, AtomicU32, Ordering};

use kira::Frame;
use kira::info::Info;
use kira::sound::{Sound, SoundData};

use self::ambient::AmbientSynth;
use self::combat::CombatSynth;
use self::docked::DockedSynth;
use self::dsp::{GranularCloud, PingPongDelay, SpaceReverb, midi_to_hz};
use self::warp::WarpSynth;

/// Lock-free parameters shared between Lua/main thread and the Kira audio thread.
pub struct MusicParams {
    volume: AtomicU32,
    intensity: AtomicU32,
    warp: AtomicU32,
    docked: AtomicU32,
    hostility: AtomicU32,
    seed: AtomicU32,
    stopped: AtomicBool,
}

impl MusicParams {
    pub fn new() -> Self {
        Self {
            volume: AtomicU32::new(0.5_f32.to_bits()),
            intensity: AtomicU32::new(0.0_f32.to_bits()),
            warp: AtomicU32::new(0.0_f32.to_bits()),
            docked: AtomicU32::new(0.0_f32.to_bits()),
            hostility: AtomicU32::new(0.0_f32.to_bits()),
            seed: AtomicU32::new(1),
            stopped: AtomicBool::new(false),
        }
    }

    #[inline]
    pub fn set_volume(&self, v: f32) {
        self.volume
            .store(v.clamp(0.0, 1.5).to_bits(), Ordering::Relaxed);
    }

    #[inline]
    pub fn set_state(&self, intensity: f32, warp: f32, docked: f32, hostility: f32, seed: u32) {
        self.intensity
            .store(intensity.clamp(0.0, 1.0).to_bits(), Ordering::Relaxed);
        self.warp
            .store(warp.clamp(0.0, 1.0).to_bits(), Ordering::Relaxed);
        self.docked
            .store(docked.clamp(0.0, 1.0).to_bits(), Ordering::Relaxed);
        self.hostility
            .store(hostility.clamp(0.0, 1.0).to_bits(), Ordering::Relaxed);
        self.seed.store(seed.max(1), Ordering::Relaxed);
    }

    #[inline]
    pub fn stop(&self) {
        self.stopped.store(true, Ordering::Relaxed);
    }

    #[inline]
    fn get_f32(a: &AtomicU32) -> f32 {
        f32::from_bits(a.load(Ordering::Relaxed))
    }
}

/// Handle returned to `Audio` when procedural music is started.
pub struct ProceduralMusicHandle {
    pub params: Arc<MusicParams>,
}

/// Kira `SoundData` factory for the procedural soundtrack.
pub struct ProceduralMusicData {
    params: Arc<MusicParams>,
}

impl ProceduralMusicData {
    pub fn new() -> (Self, ProceduralMusicHandle) {
        let params = Arc::new(MusicParams::new());
        (
            Self {
                params: Arc::clone(&params),
            },
            ProceduralMusicHandle { params },
        )
    }
}

impl SoundData for ProceduralMusicData {
    type Error = ();
    type Handle = ();

    fn into_sound(self) -> Result<(Box<dyn Sound>, Self::Handle), Self::Error> {
        Ok((Box::new(ProceduralMusicSound::new(self.params)), ()))
    }
}

/// Stereo dry and FX send outputs produced by each musical mode per sample.
#[derive(Default)]
pub(super) struct ModeSends {
    pub(super) dry: (f32, f32),
    pub(super) granular: (f32, f32),
    pub(super) delay: (f32, f32),
    pub(super) reverb: (f32, f32),
}

/// Shared synthesis context passed to each musical mode per sample: smoothed control
/// parameters, system key, shared RNG, and cross-stage ambient modulation signals.
pub(super) struct MusicContext {
    pub(super) cur_intensity: f32,
    pub(super) cur_warp: f32,
    pub(super) cur_docked: f32,
    pub(super) cur_hostility: f32,
    pub(super) target_warp: f32,
    pub(super) active_seed: u32,
    rng_state: u32,
    pub(super) root_hz: f32,
    pub(super) white: f32,
    pub(super) pink: f32,
    pub(super) ominous: bool,
    pub(super) evolve_a: f32,
    pub(super) evolve_b: f32,
}

impl MusicContext {
    fn new() -> Self {
        Self {
            cur_intensity: 0.0,
            cur_warp: 0.0,
            cur_docked: 0.0,
            cur_hostility: 0.0,
            target_warp: 0.0,
            active_seed: 1,
            rng_state: 0x9E37_79B9,
            root_hz: midi_to_hz(36.0),
            white: 0.0,
            pink: 0.0,
            ominous: false,
            evolve_a: 0.5,
            evolve_b: 0.5,
        }
    }

    #[inline]
    pub(super) fn next_rand(&mut self) -> f32 {
        let mut x = self.rng_state;
        x ^= x << 13;
        x ^= x >> 17;
        x ^= x << 5;
        self.rng_state = if x == 0 { 1 } else { x };
        (self.rng_state as f32) / (u32::MAX as f32)
    }

    #[inline]
    pub(super) fn next_signed_rand(&mut self) -> f32 {
        self.next_rand() * 2.0 - 1.0
    }

    /// A random index in `0..count` other than `current`, so a new variation
    /// never repeats the one just heard.
    pub(super) fn pick_other(&mut self, count: usize, current: usize) -> usize {
        if count < 2 {
            return 0;
        }
        let offset = 1 + (self.next_rand() * (count - 1) as f32) as usize % (count - 1);
        (current + offset) % count
    }

    #[inline]
    pub(super) fn root_midi(&self) -> f32 {
        // Deep, resonant space roots: A1 (33), C2 (36), D2 (38), E2 (40), F2 (41)
        const ROOTS: [f32; 5] = [33.0, 36.0, 38.0, 40.0, 41.0];
        ROOTS[(self.active_seed as usize) % ROOTS.len()]
    }

    fn set_system_key(&mut self, seed: u32) {
        self.active_seed = seed;
        self.rng_state = seed.wrapping_mul(1664525).wrapping_add(1013904223).max(1);
        self.root_hz = midi_to_hz(self.root_midi());
    }
}

/// Real-time procedural space soundtrack synthesizer.
struct ProceduralMusicSound {
    params: Arc<MusicParams>,
    cur_vol: f32,
    ctx: MusicContext,
    ambient: AmbientSynth,
    combat: CombatSynth,
    docked: DockedSynth,
    warp: WarpSynth,

    // Spatial FX (granular cloud + filtered ping-pong delay + space reverb)
    granular: GranularCloud,
    delay: PingPongDelay,
    reverb: SpaceReverb,
}

impl ProceduralMusicSound {
    fn new(params: Arc<MusicParams>) -> Self {
        let mut s = Self {
            params,
            cur_vol: 0.0,
            ctx: MusicContext::new(),
            ambient: AmbientSynth::new(),
            combat: CombatSynth::new(),
            docked: DockedSynth::new(),
            warp: WarpSynth::new(),
            granular: GranularCloud::new(),
            delay: PingPongDelay::new(),
            reverb: SpaceReverb::new(),
        };
        s.set_system_key(1);
        s
    }

    fn set_system_key(&mut self, seed: u32) {
        self.ctx.set_system_key(seed);
        self.ambient.reset_for_system(&mut self.ctx);
    }

    fn process_sample(&mut self, dt: f64) -> Frame {
        let dt_f = (dt as f32).clamp(1.0 / 192_000.0, 0.05);
        let sr = 1.0 / dt_f;

        let target_vol = if self.params.stopped.load(Ordering::Relaxed) {
            0.0
        } else {
            MusicParams::get_f32(&self.params.volume)
        };
        let target_intensity = MusicParams::get_f32(&self.params.intensity);
        let target_warp = MusicParams::get_f32(&self.params.warp);
        let target_docked = MusicParams::get_f32(&self.params.docked);
        let target_hostility = MusicParams::get_f32(&self.params.hostility);
        let seed = self.params.seed.load(Ordering::Relaxed);

        if seed != self.ctx.active_seed {
            self.set_system_key(seed);
        }

        let k_fast = (dt_f * 4.0).min(1.0);
        let k_med = (dt_f * 1.2).min(1.0);
        let k_slow = (dt_f * 0.45).min(1.0);
        self.cur_vol += (target_vol - self.cur_vol) * k_fast;
        self.ctx.cur_intensity += (target_intensity - self.ctx.cur_intensity) * k_med;
        self.ctx.cur_warp += (target_warp - self.ctx.cur_warp) * k_med;
        self.ctx.cur_docked += (target_docked - self.ctx.cur_docked) * k_med;
        self.ctx.cur_hostility += (target_hostility - self.ctx.cur_hostility) * k_slow;
        self.ctx.target_warp = target_warp;

        if self.cur_vol < 1e-4 && target_vol < 1e-4 {
            return Frame::ZERO;
        }

        // Stages 1-6: Execute musical modes in fixed order sharing RNG & parameters
        let amb = self.ambient.process(&mut self.ctx, dt_f, sr);
        let combat = self.combat.process(&mut self.ctx, dt_f, sr);
        let dock = self.docked.process(&mut self.ctx, dt_f, sr);
        let warp = self.warp.process(&mut self.ctx, dt_f, sr);

        // 7. Granular Shimmer Cloud + Filtered Stereo Tape Delay + Lush Space Reverb
        let r1 = self.ctx.next_rand();
        let r2 = self.ctx.next_rand();
        let r3 = self.ctx.next_rand();
        let r4 = self.ctx.next_rand();
        let (gran_l, gran_r) =
            self.granular
                .process(amb.granular.0, amb.granular.1, dt_f, sr, r1, r2, r3, r4);

        let delay_fb = 0.58 + 0.10 * self.ctx.evolve_b;
        let delay_damp = 0.42 + 0.22 * self.ctx.cur_docked;
        let (del_l, del_r) = self.delay.process(
            amb.delay.0 + gran_l * 0.25 + combat.delay.0 + warp.delay.0,
            amb.delay.1 + gran_r * 0.25 + combat.delay.1 + warp.delay.1,
            delay_fb,
            delay_damp,
        );

        let rev_in_l = amb.reverb.0
            + gran_l * 0.85
            + del_l * 0.72
            + warp.reverb.0
            + combat.reverb.0
            + dock.reverb.0;
        let rev_in_r = amb.reverb.1
            + gran_r * 0.85
            + del_r * 0.72
            + warp.reverb.1
            + combat.reverb.1
            + dock.reverb.1;
        let (rev_l, rev_r) = self.reverb.process(rev_in_l, rev_in_r);

        // 8. Drone-anchored, textural space mix + industrial docked + warm soft limiter
        let rev_mix = (0.64 + 0.14 * self.ctx.evolve_a) * (1.0 - 0.15 * self.ctx.cur_docked);
        let mix_l = amb.dry.0
            + gran_l * 0.55
            + del_l * 0.65
            + combat.dry.0
            + dock.dry.0
            + warp.dry.0
            + rev_l * rev_mix;
        let mix_r = amb.dry.1
            + gran_r * 0.55
            + del_r * 0.65
            + combat.dry.1
            + dock.dry.1
            + warp.dry.1
            + rev_r * rev_mix;

        let out_l = (mix_l * self.cur_vol).tanh();
        let out_r = (mix_r * self.cur_vol).tanh();
        Frame::new(out_l, out_r)
    }
}

impl Sound for ProceduralMusicSound {
    fn process(&mut self, out: &mut [Frame], dt: f64, _info: &Info) {
        for frame in out.iter_mut() {
            *frame = self.process_sample(dt);
        }
    }

    fn finished(&self) -> bool {
        self.params.stopped.load(Ordering::Relaxed) && self.cur_vol < 1e-4
    }
}

#[cfg(test)]
mod tests {
    use super::patterns::{COMBAT_ARRANGEMENTS, DOCK_GROOVES, EXPLORE_MOVEMENTS, WARP_STYLES};
    use super::*;

    #[test]
    fn procedural_music_generates_finite_audio_and_stops_cleanly() {
        let (_data, handle) = ProceduralMusicData::new();
        let mut sound = ProceduralMusicSound::new(Arc::clone(&handle.params));

        handle.params.set_volume(0.8);
        handle.params.set_state(0.0, 0.0, 0.0, 0.1, 42);
        let dt = 1.0 / 44_100.0;
        let mut peak_ambient = 0.0_f32;
        for _ in 0..4410 {
            let f = sound.process_sample(dt);
            assert!(f.left.is_finite() && f.right.is_finite());
            peak_ambient = peak_ambient.max(f.left.abs()).max(f.right.abs());
        }
        assert!(
            peak_ambient > 0.01,
            "expected audible ambient signal, got {peak_ambient}"
        );
        assert!(peak_ambient <= 1.0, "output must stay bounded");

        // Multi-bar Cyberpunk / Vangelis combat mode
        handle.params.set_state(1.0, 0.0, 0.0, 0.8, 42);
        let mut peak_combat = 0.0_f32;
        for _ in 0..44_100 * 3 {
            let f = sound.process_sample(dt);
            assert!(f.left.is_finite() && f.right.is_finite());
            peak_combat = peak_combat.max(f.left.abs()).max(f.right.abs());
        }
        assert!(
            peak_combat > 0.05,
            "expected audible combat signal, got {peak_combat}"
        );
        assert!(peak_combat <= 1.0, "combat output must stay bounded");

        // Industrial & gritty docked station mode
        handle.params.set_state(0.0, 0.0, 1.0, 0.3, 42);
        let mut peak_docked = 0.0_f32;
        for _ in 0..44_100 * 2 {
            let f = sound.process_sample(dt);
            assert!(f.left.is_finite() && f.right.is_finite());
            peak_docked = peak_docked.max(f.left.abs()).max(f.right.abs());
        }
        assert!(
            peak_docked > 0.05,
            "expected audible docked industrial signal, got {peak_docked}"
        );
        assert!(peak_docked <= 1.0, "docked output must stay bounded");

        handle.params.stop();
        for _ in 0..44_100 * 3 {
            let _ = sound.process_sample(dt);
            if sound.finished() {
                break;
            }
        }
        assert!(sound.finished(), "expected sound to finish after stop");
    }

    /// Plays `seconds` of audio in the given state; returns the peak level.
    fn play(sound: &mut ProceduralMusicSound, seconds: f32) -> f32 {
        let dt = 1.0 / 44_100.0;
        let mut peak = 0.0_f32;
        for _ in 0..(seconds * 44_100.0) as usize {
            let f = sound.process_sample(dt);
            assert!(f.left.is_finite() && f.right.is_finite());
            peak = peak.max(f.left.abs()).max(f.right.abs());
        }
        peak
    }

    fn sound_in(state: (f32, f32, f32, f32)) -> (ProceduralMusicSound, ProceduralMusicHandle) {
        let (_data, handle) = ProceduralMusicData::new();
        let sound = ProceduralMusicSound::new(Arc::clone(&handle.params));
        handle.params.set_volume(0.8);
        handle
            .params
            .set_state(state.0, state.1, state.2, state.3, 42);
        (sound, handle)
    }

    #[test]
    fn every_explore_movement_is_audible() {
        for movement in 0..EXPLORE_MOVEMENTS.len() {
            let (mut sound, _handle) = sound_in((0.0, 0.0, 0.0, 0.3));
            sound.ambient.explore_movement = movement;
            sound.ambient.amb_arp_phrase_lfo = 0.3; // mid-swell, no rotation during the test
            let peak = play(&mut sound, 4.0);
            assert!(
                peak > 0.01 && peak <= 1.0,
                "movement {movement}: peak {peak}"
            );
        }
    }

    #[test]
    fn every_warp_style_is_audible() {
        for style in 0..WARP_STYLES {
            let (mut sound, _handle) = sound_in((0.0, 1.0, 0.0, 0.3));
            play(&mut sound, 0.05); // engages the drive and picks a style
            sound.warp.warp_style = style;
            let peak = play(&mut sound, 4.0);
            assert!(
                peak > 0.02 && peak <= 1.0,
                "warp style {style}: peak {peak}"
            );
        }
    }

    #[test]
    fn every_dock_groove_is_audible() {
        for groove in 0..DOCK_GROOVES.len() {
            let (mut sound, _handle) = sound_in((0.0, 0.0, 1.0, 0.3));
            play(&mut sound, 0.05);
            sound.docked.dock_groove = groove;
            let peak = play(&mut sound, 4.0);
            assert!(
                peak > 0.05 && peak <= 1.0,
                "dock groove {groove}: peak {peak}"
            );
        }
    }

    #[test]
    fn every_combat_arrangement_is_audible() {
        for arrangement in 0..COMBAT_ARRANGEMENTS.len() {
            let (mut sound, _handle) = sound_in((1.0, 0.0, 0.0, 0.8));
            play(&mut sound, 0.05);
            sound.combat.combat_arrangement = arrangement;
            let peak = play(&mut sound, 4.0);
            assert!(
                peak > 0.05 && peak <= 1.0,
                "arrangement {arrangement}: peak {peak}"
            );
        }
    }

    #[test]
    fn variations_rotate_and_never_repeat_back_to_back() {
        let (mut sound, handle) = sound_in((0.0, 0.0, 0.0, 0.3));
        for _ in 0..50 {
            let before = sound.warp.warp_style;
            let next = sound.ctx.pick_other(WARP_STYLES, before);
            assert_ne!(next, before);
            assert!(next < WARP_STYLES);
        }

        // Each new engage of the drive picks a new warp style
        let mut styles = vec![];
        for _ in 0..6 {
            handle.params.set_state(0.0, 1.0, 0.0, 0.3, 42);
            play(&mut sound, 0.5);
            styles.push(sound.warp.warp_style);
            handle.params.set_state(0.0, 0.0, 0.0, 0.3, 42);
            play(&mut sound, 6.0);
        }
        for pair in styles.windows(2) {
            assert_ne!(pair[0], pair[1], "warp styles {styles:?}");
        }

        // Each docking picks a new groove
        let mut grooves = vec![];
        for _ in 0..4 {
            handle.params.set_state(0.0, 0.0, 1.0, 0.3, 42);
            play(&mut sound, 0.5);
            grooves.push(sound.docked.dock_groove);
            handle.params.set_state(0.0, 0.0, 0.0, 0.3, 42);
            play(&mut sound, 6.0);
        }
        for pair in grooves.windows(2) {
            assert_ne!(pair[0], pair[1], "dock grooves {grooves:?}");
        }
    }

    /// Writes a WAV of every variation for listening:
    /// `LTR_MUSIC_WAV_DIR=/some/dir cargo test -p phx render_music_samples -- --ignored`
    #[test]
    #[ignore]
    fn render_music_samples() {
        let Ok(dir) = std::env::var("LTR_MUSIC_WAV_DIR") else {
            return;
        };
        let dir = std::path::PathBuf::from(dir);
        std::fs::create_dir_all(&dir).unwrap();

        fn render(name: &str, dir: &std::path::Path, sound: &mut ProceduralMusicSound, secs: f32) {
            let n = (secs * 44_100.0) as usize;
            let frames = (0..n).map(|_| {
                let f = sound.process_sample(1.0 / 44_100.0);
                (f.left, f.right)
            });
            super::super::dsp::write_wav(&dir.join(format!("{name}.wav")), 44_100, frames);
        }

        for movement in 0..EXPLORE_MOVEMENTS.len() {
            let (mut sound, _h) = sound_in((0.0, 0.0, 0.0, 0.3));
            sound.ambient.amb_arp_phrase_lfo = 0.25;
            sound.ambient.explore_movement = movement;
            play(&mut sound, 4.0); // let the drone settle
            sound.ambient.explore_movement = movement;
            render(&format!("freefly_{movement}"), &dir, &mut sound, 20.0);
        }
        for style in 0..WARP_STYLES {
            let (mut sound, _h) = sound_in((0.0, 1.0, 0.0, 0.3));
            play(&mut sound, 0.05);
            sound.warp.warp_style = style;
            render(&format!("warp_{style}"), &dir, &mut sound, 12.0);
        }
        for groove in 0..DOCK_GROOVES.len() {
            let (mut sound, _h) = sound_in((0.0, 0.0, 1.0, 0.3));
            play(&mut sound, 0.05);
            sound.docked.dock_groove = groove;
            render(&format!("docked_{groove}"), &dir, &mut sound, 16.0);
        }
        for arrangement in 0..COMBAT_ARRANGEMENTS.len() {
            let (mut sound, _h) = sound_in((1.0, 0.0, 0.0, 0.8));
            play(&mut sound, 0.05);
            sound.combat.combat_arrangement = arrangement;
            render(&format!("combat_{arrangement}"), &dir, &mut sound, 36.0);
        }
    }
}
