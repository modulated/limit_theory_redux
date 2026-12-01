use std::f32::consts::{FRAC_PI_2, TAU};
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, AtomicU32, Ordering};

use kira::Frame;
use kira::info::Info;
use kira::sound::{Sound, SoundData};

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

/// 2-pole Chamberlin State-Variable Filter (low-pass + band-pass outputs).
struct SvFilter {
    low: f32,
    band: f32,
}

impl SvFilter {
    fn new() -> Self {
        Self {
            low: 0.0,
            band: 0.0,
        }
    }

    #[inline]
    fn process_lp_bp(
        &mut self,
        input: f32,
        cutoff_hz: f32,
        q: f32,
        sample_rate: f32,
    ) -> (f32, f32) {
        let f = (2.0 * (std::f32::consts::PI * cutoff_hz / sample_rate).sin()).clamp(0.001, 0.85);
        let damp = (1.0 / q.max(0.5)).clamp(0.15, 2.0);
        self.low += f * self.band;
        let high = input - self.low - damp * self.band;
        self.band += f * high;
        self.low = self.low.clamp(-8.0, 8.0);
        self.band = self.band.clamp(-8.0, 8.0);
        (self.low, self.band)
    }

    #[inline]
    fn lowpass(&mut self, input: f32, cutoff_hz: f32, q: f32, sample_rate: f32) -> f32 {
        self.process_lp_bp(input, cutoff_hz, q, sample_rate).0
    }

    #[allow(dead_code)]
    #[inline]
    fn bandpass(&mut self, input: f32, cutoff_hz: f32, q: f32, sample_rate: f32) -> f32 {
        self.process_lp_bp(input, cutoff_hz, q, sample_rate).1
    }
}

/// Paul Kellet 3-pole pink noise approximation for warm space textures.
struct PinkNoise {
    b0: f32,
    b1: f32,
    b2: f32,
}

impl PinkNoise {
    fn new() -> Self {
        Self {
            b0: 0.0,
            b1: 0.0,
            b2: 0.0,
        }
    }

    #[inline]
    fn process(&mut self, white: f32) -> f32 {
        self.b0 = 0.99765 * self.b0 + white * 0.0990460;
        self.b1 = 0.96300 * self.b1 + white * 0.2965164;
        self.b2 = 0.57000 * self.b2 + white * 1.0526913;
        (self.b0 + self.b1 + self.b2 + white * 0.1848) * 0.12
    }
}

/// Fixed-size comb filter for lush space reverb.
struct CombFilter {
    buf: Vec<f32>,
    idx: usize,
    damp_state: f32,
}

impl CombFilter {
    fn new(len: usize) -> Self {
        Self {
            buf: vec![0.0; len.max(1)],
            idx: 0,
            damp_state: 0.0,
        }
    }

    #[inline]
    fn process(&mut self, input: f32, feedback: f32, damp: f32) -> f32 {
        let out = self.buf[self.idx];
        self.damp_state = out * (1.0 - damp) + self.damp_state * damp;
        self.buf[self.idx] = input + self.damp_state * feedback;
        self.idx += 1;
        if self.idx >= self.buf.len() {
            self.idx = 0;
        }
        out
    }
}

/// Fixed-size allpass diffuser for reverb tail smoothness.
struct AllpassFilter {
    buf: Vec<f32>,
    idx: usize,
}

impl AllpassFilter {
    fn new(len: usize) -> Self {
        Self {
            buf: vec![0.0; len.max(1)],
            idx: 0,
        }
    }

    #[inline]
    fn process(&mut self, input: f32) -> f32 {
        let delayed = self.buf[self.idx];
        let out = -input + delayed;
        self.buf[self.idx] = input + delayed * 0.5;
        self.idx += 1;
        if self.idx >= self.buf.len() {
            self.idx = 0;
        }
        out
    }
}

/// Lightweight stereo Schroeder reverb tuned for wide ambient space tails.
struct SpaceReverb {
    combs_l: [CombFilter; 4],
    combs_r: [CombFilter; 4],
    allpass_l: [AllpassFilter; 2],
    allpass_r: [AllpassFilter; 2],
}

impl SpaceReverb {
    fn new() -> Self {
        Self {
            combs_l: [
                CombFilter::new(2111),
                CombFilter::new(2543),
                CombFilter::new(2971),
                CombFilter::new(3407),
            ],
            combs_r: [
                CombFilter::new(2161),
                CombFilter::new(2609),
                CombFilter::new(3037),
                CombFilter::new(3469),
            ],
            allpass_l: [AllpassFilter::new(347), AllpassFilter::new(761)],
            allpass_r: [AllpassFilter::new(379), AllpassFilter::new(811)],
        }
    }

    #[inline]
    fn process(&mut self, in_l: f32, in_r: f32) -> (f32, f32) {
        let mono = (in_l + in_r) * 0.5;
        let fb = 0.89;
        let damp = 0.28;
        let mut l = 0.0;
        let mut r = 0.0;
        for c in &mut self.combs_l {
            l += c.process(mono, fb, damp);
        }
        for c in &mut self.combs_r {
            r += c.process(mono, fb, damp);
        }
        l *= 0.25;
        r *= 0.25;
        for a in &mut self.allpass_l {
            l = a.process(l);
        }
        for a in &mut self.allpass_r {
            r = a.process(r);
        }
        (l, r)
    }
}

/// Stereo ping-pong delay for exploration plucks and combat arpeggios.
struct PingPongDelay {
    buf_l: Vec<f32>,
    buf_r: Vec<f32>,
    idx_l: usize,
    idx_r: usize,
}

impl PingPongDelay {
    fn new() -> Self {
        Self {
            buf_l: vec![0.0; 24255], // ~550 ms @ 44.1 kHz
            buf_r: vec![0.0; 32634], // ~740 ms @ 44.1 kHz
            idx_l: 0,
            idx_r: 0,
        }
    }

    #[inline]
    fn process(&mut self, in_l: f32, in_r: f32, feedback: f32) -> (f32, f32) {
        let out_l = self.buf_l[self.idx_l];
        let out_r = self.buf_r[self.idx_r];
        self.buf_l[self.idx_l] = in_l + out_r * feedback;
        self.buf_r[self.idx_r] = in_r + out_l * feedback;
        self.idx_l = (self.idx_l + 1) % self.buf_l.len();
        self.idx_r = (self.idx_r + 1) % self.buf_r.len();
        (out_l, out_r)
    }
}

#[inline]
fn midi_to_hz(midi: f32) -> f32 {
    440.0 * 2.0_f32.powf((midi - 69.0) / 12.0)
}

#[inline]
fn soft_saw(phase: f32) -> f32 {
    let p = phase * TAU;
    (p.sin() + 0.45 * (2.0 * p).sin() + 0.20 * (3.0 * p).sin()) * 0.65
}

#[inline]
fn triangle(phase: f32) -> f32 {
    let x = phase - phase.floor();
    if x < 0.5 {
        4.0 * x - 1.0
    } else {
        3.0 - 4.0 * x
    }
}

// Consonantly voiced chords anchored to a steady tonic pedal (semitones above root).
// No pitch bending between chords — banks crossfade cleanly by amplitude.
const CHORDS_SECURE: [[f32; 3]; 4] = [
    [7.0, 12.0, 16.0], // I major (open fifth + octave + 3rd)
    [7.0, 14.0, 19.0], // V sus / add9 over tonic pedal
    [5.0, 12.0, 16.0], // IV maj7 over tonic pedal
    [9.0, 12.0, 16.0], // vi7 over tonic pedal
];

const CHORDS_FRONTIER: [[f32; 3]; 4] = [
    [7.0, 12.0, 15.0],  // i minor
    [7.0, 10.0, 14.0],  // i9 / v over tonic pedal
    [5.0, 12.0, 15.0],  // iv7
    [10.0, 14.0, 17.0], // bVII
];

const CHORDS_LAWLESS: [[f32; 3]; 4] = [
    [7.0, 12.0, 15.0], // i minor
    [7.0, 10.0, 15.0], // i7
    [8.0, 12.0, 15.0], // bVI
    [7.0, 12.0, 14.0], // isus2
];

// Dark, ominous deep-space voicings (Phrygian b2, tritone shadow, bVI) that
// occasionally weave into any system's ambient soundtrack.
const CHORDS_OMINOUS: [[f32; 3]; 4] = [
    [6.0, 12.0, 15.0], // diminished 5th / dark minor shadow
    [7.0, 13.0, 15.0], // Phrygian b2 + minor 3rd
    [8.0, 12.0, 15.0], // bVI ominous swell
    [7.0, 10.0, 13.0], // dark suspended b2/b7
];

// Pure pentatonic/diatonic intervals for exploration bells (always in key)
const PLUCK_SCALE_SECURE: [f32; 6] = [12.0, 16.0, 19.0, 21.0, 24.0, 28.0];
const PLUCK_SCALE_DARK: [f32; 6] = [12.0, 15.0, 19.0, 22.0, 24.0, 27.0];
const PLUCK_SCALE_OMINOUS: [f32; 6] = [12.0, 13.0, 15.0, 18.0, 19.0, 22.0];

// 16-step combat bass pulse accents & in-key intervals
const PULSE_PATTERN: [f32; 16] = [
    1.0, 0.35, 0.55, 0.85, 0.40, 0.30, 0.80, 0.45, 0.95, 0.35, 0.60, 0.85, 0.50, 0.35, 0.90, 0.50,
];
const PULSE_INTERVAL: [f32; 16] = [
    0.0, 0.0, 0.0, 12.0, 0.0, 0.0, 7.0, 0.0, 0.0, 0.0, 12.0, 7.0, 0.0, 0.0, 10.0, 7.0,
];

/// Real-time procedural space soundtrack synthesizer.
struct ProceduralMusicSound {
    params: Arc<MusicParams>,

    // Smoothed control parameters
    cur_vol: f32,
    cur_intensity: f32,
    cur_warp: f32,
    cur_docked: f32,
    cur_hostility: f32,
    active_seed: u32,
    rng_state: u32,

    // Steady tonic root drone (never bends out of key)
    root_hz: f32,
    root_phase_a: f32,
    root_phase_b: f32,
    sub_phase: f32,

    // Occasional ominous mood drift (weaves dark passages into ambient exploration)
    ominous_chords_left: u8,
    ominous_blend: f32,

    // Dual crossfading chord banks (amplitude crossfade, zero pitch sliding!)
    chord_timer: f32,
    chord_step: usize,
    chord_xfade: f32, // 0 = bank A, 1 = bank B
    using_bank_b: bool,
    bank_a_hz: [f32; 3],
    bank_b_hz: [f32; 3],
    bank_a_phase_l: [f32; 3],
    bank_a_phase_r: [f32; 3],
    bank_b_phase_l: [f32; 3],
    bank_b_phase_r: [f32; 3],
    lfo_phase: f32,
    evolve_phase_a: f32,
    evolve_phase_b: f32,
    shimmer_phase_a: f32,
    shimmer_phase_b: f32,

    // Atmospheric space noise / texture layer
    pink: PinkNoise,
    tex_lfo: f32,
    tex_rumble_filter: SvFilter,
    tex_wind_filter_l: SvFilter,
    tex_wind_filter_r: SvFilter,

    // Exploration starlight pluck voice
    pluck_timer: f32,
    pluck_env: f32,
    pluck_attack: f32,
    pluck_hz: f32,
    pluck_phase: f32,
    pluck_mod_phase: f32,
    pluck_pan: f32,

    // Combat synth pulse + kick + hi-hat texture + arp
    step_timer: f32,
    step_index: usize,
    pulse_env: f32,
    pulse_hz: f32,
    pulse_phase_a: f32,
    pulse_phase_b: f32,
    kick_env: f32,
    kick_phase: f32,
    hat_env: f32,
    hat_filter: SvFilter,
    arp_env: f32,
    arp_hz: f32,
    arp_phase: f32,

    // Warp shimmer oscillators
    warp_phase_a: f32,
    warp_phase_b: f32,

    // Filters & spatial FX
    pad_filter_l: SvFilter,
    pad_filter_r: SvFilter,
    pulse_filter: SvFilter,
    delay: PingPongDelay,
    reverb: SpaceReverb,
}

impl ProceduralMusicSound {
    fn new(params: Arc<MusicParams>) -> Self {
        let mut s = Self {
            params,
            cur_vol: 0.0,
            cur_intensity: 0.0,
            cur_warp: 0.0,
            cur_docked: 0.0,
            cur_hostility: 0.0,
            active_seed: 1,
            rng_state: 0x9E37_79B9,
            root_hz: midi_to_hz(38.0),
            root_phase_a: 0.0,
            root_phase_b: 0.25,
            sub_phase: 0.0,
            ominous_chords_left: 0,
            ominous_blend: 0.0,
            chord_timer: 0.0,
            chord_step: 0,
            chord_xfade: 0.0,
            using_bank_b: false,
            bank_a_hz: [110.0, 146.83, 185.0],
            bank_b_hz: [110.0, 146.83, 185.0],
            bank_a_phase_l: [0.0, 0.17, 0.41],
            bank_a_phase_r: [0.11, 0.53, 0.79],
            bank_b_phase_l: [0.05, 0.29, 0.63],
            bank_b_phase_r: [0.19, 0.67, 0.89],
            lfo_phase: 0.0,
            evolve_phase_a: 0.15,
            evolve_phase_b: 0.42,
            shimmer_phase_a: 0.0,
            shimmer_phase_b: 0.31,
            pink: PinkNoise::new(),
            tex_lfo: 0.0,
            tex_rumble_filter: SvFilter::new(),
            tex_wind_filter_l: SvFilter::new(),
            tex_wind_filter_r: SvFilter::new(),
            pluck_timer: 3.0,
            pluck_env: 0.0,
            pluck_attack: 0.0,
            pluck_hz: 440.0,
            pluck_phase: 0.0,
            pluck_mod_phase: 0.0,
            pluck_pan: 0.0,
            step_timer: 0.0,
            step_index: 0,
            pulse_env: 0.0,
            pulse_hz: 73.42,
            pulse_phase_a: 0.0,
            pulse_phase_b: 0.0,
            kick_env: 0.0,
            kick_phase: 0.0,
            hat_env: 0.0,
            hat_filter: SvFilter::new(),
            arp_env: 0.0,
            arp_hz: 293.66,
            arp_phase: 0.0,
            warp_phase_a: 0.0,
            warp_phase_b: 0.0,
            pad_filter_l: SvFilter::new(),
            pad_filter_r: SvFilter::new(),
            pulse_filter: SvFilter::new(),
            delay: PingPongDelay::new(),
            reverb: SpaceReverb::new(),
        };
        s.set_system_key(1);
        s
    }

    #[inline]
    fn next_rand(&mut self) -> f32 {
        let mut x = self.rng_state;
        x ^= x << 13;
        x ^= x >> 17;
        x ^= x << 5;
        self.rng_state = if x == 0 { 1 } else { x };
        (self.rng_state as f32) / (u32::MAX as f32)
    }

    #[inline]
    fn next_white(&mut self) -> f32 {
        self.next_rand() * 2.0 - 1.0
    }

    #[inline]
    fn root_midi(&self) -> f32 {
        // Stable musical roots: D2 (38), E2 (40), F2 (41), G2 (43), A2 (45)
        const ROOTS: [f32; 5] = [38.0, 40.0, 41.0, 43.0, 45.0];
        ROOTS[(self.active_seed as usize) % ROOTS.len()]
    }

    fn chord_frequencies(&self, step: usize) -> [f32; 3] {
        let root = self.root_midi();
        let bank = if self.ominous_chords_left > 0 {
            &CHORDS_OMINOUS
        } else if self.cur_hostility < 0.35 {
            &CHORDS_SECURE
        } else if self.cur_hostility < 0.65 {
            &CHORDS_FRONTIER
        } else {
            &CHORDS_LAWLESS
        };
        let chord = bank[step % bank.len()];
        [
            midi_to_hz(root + chord[0]),
            midi_to_hz(root + chord[1]),
            midi_to_hz(root + chord[2]),
        ]
    }

    fn set_system_key(&mut self, seed: u32) {
        self.active_seed = seed;
        self.rng_state = seed.wrapping_mul(1664525).wrapping_add(1013904223).max(1);
        self.root_hz = midi_to_hz(self.root_midi());
        self.ominous_chords_left = 0;
        let freqs = self.chord_frequencies(0);
        self.bank_a_hz = freqs;
        self.bank_b_hz = freqs;
        self.chord_step = 0;
        self.chord_timer = 0.0;
    }

    fn trigger_next_chord(&mut self) {
        self.chord_step = (self.chord_step + 1) % 4;
        if self.ominous_chords_left > 0 {
            self.ominous_chords_left -= 1;
        } else {
            // Periodically drift into an ominous 2-3 chord passage even in secure space
            let chance = 0.28 + 0.25 * self.cur_hostility;
            if self.next_rand() < chance {
                self.ominous_chords_left = if self.next_rand() < 0.5 { 2 } else { 3 };
            }
        }
        let next = self.chord_frequencies(self.chord_step);
        self.using_bank_b = !self.using_bank_b;
        if self.using_bank_b {
            self.bank_b_hz = next;
        } else {
            self.bank_a_hz = next;
        }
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

        if seed != self.active_seed {
            self.set_system_key(seed);
        }

        let k_fast = (dt_f * 4.0).min(1.0);
        let k_med = (dt_f * 1.2).min(1.0);
        let k_slow = (dt_f * 0.45).min(1.0);
        self.cur_vol += (target_vol - self.cur_vol) * k_fast;
        self.cur_intensity += (target_intensity - self.cur_intensity) * k_med;
        self.cur_warp += (target_warp - self.cur_warp) * k_med;
        self.cur_docked += (target_docked - self.cur_docked) * k_med;
        self.cur_hostility += (target_hostility - self.cur_hostility) * k_slow;

        if self.cur_vol < 1e-4 && target_vol < 1e-4 {
            return Frame::ZERO;
        }

        // 1. Calm harmonic progression (20s per chord in exploration, 10s in combat)
        let chord_period = 20.0 - 10.0 * self.cur_intensity;
        self.chord_timer += dt_f;
        if self.chord_timer >= chord_period {
            self.chord_timer -= chord_period;
            self.trigger_next_chord();
        }

        // Smooth equal-power amplitude crossfade between chord banks (4s fade, zero pitch bend)
        let xfade_target = if self.using_bank_b { 1.0 } else { 0.0 };
        let xfade_step = dt_f / 4.0;
        if self.chord_xfade < xfade_target {
            self.chord_xfade = (self.chord_xfade + xfade_step).min(1.0);
        } else if self.chord_xfade > xfade_target {
            self.chord_xfade = (self.chord_xfade - xfade_step).max(0.0);
        }
        let gain_a = (self.chord_xfade * FRAC_PI_2).cos();
        let gain_b = (self.chord_xfade * FRAC_PI_2).sin();

        // 2. Steady Tonic Pedal Drone + Crossfaded In-Key Chord Pad + Slow Evolution
        self.lfo_phase = (self.lfo_phase + dt_f * (0.040 + 0.06 * self.cur_intensity)) % 1.0;
        self.evolve_phase_a = (self.evolve_phase_a + dt_f * 0.0085) % 1.0; // ~118s slow arc
        self.evolve_phase_b = (self.evolve_phase_b + dt_f * 0.0135) % 1.0; // ~74s counter-arc
        let lfo = 0.5 + 0.5 * (self.lfo_phase * TAU).sin();
        let evolve_a = 0.5 + 0.5 * (self.evolve_phase_a * TAU).sin();
        let evolve_b = 0.5 + 0.5 * (self.evolve_phase_b * TAU).sin();

        self.root_phase_a = (self.root_phase_a + self.root_hz * 0.9994 * dt_f) % 1.0;
        self.root_phase_b = (self.root_phase_b + self.root_hz * 1.0006 * dt_f) % 1.0;
        self.sub_phase = (self.sub_phase + (self.root_hz * 0.5) * dt_f) % 1.0;
        let om_target = if self.ominous_chords_left > 0 {
            1.0
        } else {
            0.0
        };
        self.ominous_blend += (om_target - self.ominous_blend) * k_slow;

        let sub_drone = (self.sub_phase * TAU).sin()
            * (0.06 + 0.14 * self.ominous_blend + 0.22 * self.cur_warp);
        let drone_l = ((self.root_phase_a * TAU).sin()
            + (0.10 + 0.14 * evolve_a) * (self.root_phase_a * 2.0 * TAU).sin())
            * 0.28
            + sub_drone;
        let drone_r = ((self.root_phase_b * TAU).sin()
            + (0.10 + 0.14 * evolve_a) * (self.root_phase_b * 2.0 * TAU).sin())
            * 0.28
            + sub_drone;

        let mut pad_l = drone_l;
        let mut pad_r = drone_r;
        let voice_gains = [0.20_f32, 0.16, 0.14];
        let detunes = [0.0008_f32, 0.0011, 0.0013];
        let saw_blend = 0.18 + 0.34 * evolve_a; // morphs slowly from pure/warm to richer harmonics

        for i in 0..3 {
            let fa = self.bank_a_hz[i];
            let fb = self.bank_b_hz[i];
            self.bank_a_phase_l[i] =
                (self.bank_a_phase_l[i] + fa * (1.0 - detunes[i]) * dt_f) % 1.0;
            self.bank_a_phase_r[i] =
                (self.bank_a_phase_r[i] + fa * (1.0 + detunes[i]) * dt_f) % 1.0;
            self.bank_b_phase_l[i] =
                (self.bank_b_phase_l[i] + fb * (1.0 - detunes[i]) * dt_f) % 1.0;
            self.bank_b_phase_r[i] =
                (self.bank_b_phase_r[i] + fb * (1.0 + detunes[i]) * dt_f) % 1.0;

            let al = triangle(self.bank_a_phase_l[i]) * (1.0 - saw_blend)
                + soft_saw(self.bank_a_phase_l[i]) * saw_blend;
            let ar = triangle(self.bank_a_phase_r[i]) * (1.0 - saw_blend)
                + soft_saw(self.bank_a_phase_r[i]) * saw_blend;
            let bl = triangle(self.bank_b_phase_l[i]) * (1.0 - saw_blend)
                + soft_saw(self.bank_b_phase_l[i]) * saw_blend;
            let br = triangle(self.bank_b_phase_r[i]) * (1.0 - saw_blend)
                + soft_saw(self.bank_b_phase_r[i]) * saw_blend;

            pad_l += (al * gain_a + bl * gain_b) * voice_gains[i];
            pad_r += (ar * gain_a + br * gain_b) * voice_gains[i];
        }

        // Evolving high harmonic shimmer (+1 octave fifth & +2 octave ninth swelling over ~74s)
        let shim_hz_a = midi_to_hz(self.root_midi() + 19.0);
        let shim_hz_b = midi_to_hz(self.root_midi() + 26.0);
        self.shimmer_phase_a = (self.shimmer_phase_a + shim_hz_a * dt_f) % 1.0;
        self.shimmer_phase_b = (self.shimmer_phase_b + shim_hz_b * dt_f) % 1.0;
        let shim_gain = 0.085 * evolve_b * evolve_b * (1.0 - 0.5 * self.cur_docked);
        let shim_l = ((self.shimmer_phase_a * TAU).sin() * 0.7
            + (self.shimmer_phase_b * TAU).sin() * 0.3)
            * shim_gain;
        let shim_r = ((self.shimmer_phase_b * TAU).sin() * 0.7
            + (self.shimmer_phase_a * TAU).sin() * 0.3)
            * shim_gain;

        let base_cutoff = (220.0
            + 340.0 * lfo
            + 220.0 * evolve_a
            + 420.0 * self.cur_warp
            + 420.0 * self.cur_intensity)
            * (1.0 - 0.28 * self.ominous_blend);
        let pad_cutoff = base_cutoff * (1.0 - 0.55 * self.cur_docked);
        pad_l = self.pad_filter_l.lowpass(pad_l, pad_cutoff, 0.8, sr);
        pad_r = self.pad_filter_r.lowpass(pad_r, pad_cutoff * 1.03, 0.8, sr);

        // 3. Atmospheric Space Noise & Texture (low-passed warm rumble, stronger on boost/warp)
        let white = self.next_white();
        let pink = self.pink.process(white);
        self.tex_lfo = (self.tex_lfo + dt_f * 0.031) % 1.0;
        let tex_sweep = 0.5 + 0.5 * (self.tex_lfo * TAU).sin();
        let rumble_cut = 72.0 + 48.0 * tex_sweep + 55.0 * self.cur_warp;
        let rumble_gain = 0.20 + 0.42 * self.cur_warp + 0.08 * self.ominous_blend;
        let rumble = self.tex_rumble_filter.lowpass(pink, rumble_cut, 0.85, sr) * rumble_gain;
        // Gentle low-pass air texture (tames harsh high-frequency hiss)
        let wind_cut = 210.0 + 180.0 * tex_sweep + 160.0 * self.cur_warp;
        let wind_gain = 0.055 + 0.055 * self.cur_warp;
        let wind_l = self.tex_wind_filter_l.lowpass(pink, wind_cut, 0.75, sr) * wind_gain;
        let wind_r = self
            .tex_wind_filter_r
            .lowpass(pink, wind_cut * 1.08, 0.75, sr)
            * wind_gain;
        let tex_l = (rumble + wind_l) * (1.0 - 0.40 * self.cur_docked);
        let tex_r = (rumble + wind_r) * (1.0 - 0.40 * self.cur_docked);

        // 4. Sparse In-Key Starlight Bell Plucks
        self.pluck_timer -= dt_f;
        if self.pluck_timer <= 0.0 {
            self.pluck_timer = 3.2 + self.next_rand() * 4.5;
            if self.cur_intensity < 0.45 && self.cur_docked < 0.7 {
                let scale = if self.ominous_chords_left > 0 {
                    &PLUCK_SCALE_OMINOUS
                } else if self.cur_hostility < 0.45 {
                    &PLUCK_SCALE_SECURE
                } else {
                    &PLUCK_SCALE_DARK
                };
                let idx = (self.next_rand() * scale.len() as f32) as usize % scale.len();
                self.pluck_hz = midi_to_hz(self.root_midi() + scale[idx]);
                self.pluck_env = 1.0;
                self.pluck_attack = 0.0;
                self.pluck_pan = self.next_rand() * 1.2 - 0.6;
            }
        }

        let mut pluck_l = 0.0_f32;
        let mut pluck_r = 0.0_f32;
        if self.pluck_env > 1e-4 {
            self.pluck_attack = (self.pluck_attack + dt_f * 8.0).min(1.0); // soft 125ms ambient swell
            self.pluck_phase = (self.pluck_phase + self.pluck_hz * dt_f) % 1.0;
            self.pluck_mod_phase = (self.pluck_mod_phase + self.pluck_hz * 2.0 * dt_f) % 1.0;
            let fm = (self.pluck_mod_phase * TAU).sin() * 0.22 * self.pluck_env;
            let sig = ((self.pluck_phase * TAU) + fm).sin()
                * self.pluck_env
                * self.pluck_attack
                * 0.14
                * (1.0 - self.cur_intensity * 0.7);
            let pan_r = 0.5 * (1.0 + self.pluck_pan);
            pluck_l = sig * (1.0 - pan_r);
            pluck_r = sig * pan_r;
            self.pluck_env *= (-dt_f * 0.65).exp(); // long dreamy decay
        }

        // 5. Dramatic In-Key Combat Synth Pulse + Sub-Kick + Hi-Hat Texture + Arp
        let mut combat_l = 0.0_f32;
        let mut combat_r = 0.0_f32;
        let mut arp_send_l = 0.0_f32;
        let mut arp_send_r = 0.0_f32;

        if self.cur_intensity > 0.01 {
            let bpm = 120.0 + 8.0 * self.cur_intensity;
            let step_dur = 60.0 / (bpm * 4.0);
            self.step_timer += dt_f;
            if self.step_timer >= step_dur {
                self.step_timer -= step_dur;
                let step = self.step_index % 16;
                self.step_index = (self.step_index + 1) % 16;

                let accent = PULSE_PATTERN[step];
                let bass_root = self.root_midi() - 12.0;
                self.pulse_hz = midi_to_hz(bass_root + PULSE_INTERVAL[step]);
                self.pulse_env = accent;

                if step == 0
                    || step == 8
                    || (self.cur_intensity > 0.55 && (step == 4 || step == 12))
                {
                    self.kick_env = 1.0;
                    self.kick_phase = 0.0;
                }

                // Crisp noise hi-hat texture on offbeats
                if step % 2 == 1 {
                    self.hat_env = if step % 4 == 2 { 0.8 } else { 0.45 };
                }

                // In-key tension arpeggio when combat heats up
                if self.cur_intensity > 0.35 && step % 2 == 0 {
                    let arp_notes = if self.cur_hostility < 0.35 {
                        [12.0_f32, 16.0, 19.0, 24.0, 19.0, 16.0, 21.0, 19.0]
                    } else {
                        [12.0_f32, 15.0, 19.0, 24.0, 19.0, 15.0, 22.0, 19.0]
                    };
                    let note = arp_notes[(step / 2) % arp_notes.len()];
                    self.arp_hz = midi_to_hz(self.root_midi() + note);
                    self.arp_env = 1.0;
                }
            }

            self.pulse_phase_a = (self.pulse_phase_a + self.pulse_hz * dt_f) % 1.0;
            self.pulse_phase_b = (self.pulse_phase_b + self.pulse_hz * 1.002 * dt_f) % 1.0;
            let raw_pulse = (soft_saw(self.pulse_phase_a) + soft_saw(self.pulse_phase_b)) * 0.5
                + (self.pulse_phase_a * TAU).sin() * 0.45;
            let pulse_cut =
                140.0 + (750.0 + 1300.0 * self.cur_intensity) * self.pulse_env * self.pulse_env;
            let filt_pulse = self.pulse_filter.lowpass(raw_pulse, pulse_cut, 1.3, sr)
                * self.pulse_env
                * 0.36
                * self.cur_intensity;
            self.pulse_env *= (-dt_f * 11.5).exp();

            let mut kick = 0.0_f32;
            if self.kick_env > 1e-4 {
                let kick_hz = 42.0 + 78.0 * self.kick_env * self.kick_env;
                self.kick_phase = (self.kick_phase + kick_hz * dt_f) % 1.0;
                kick = (self.kick_phase * TAU).sin() * self.kick_env * 0.30 * self.cur_intensity;
                self.kick_env *= (-dt_f * 15.0).exp();
            }

            let mut hat = 0.0_f32;
            if self.hat_env > 1e-4 {
                hat = self.hat_filter.lowpass(pink, 2400.0, 0.9, sr)
                    * self.hat_env
                    * 0.045
                    * self.cur_intensity;
                self.hat_env *= (-dt_f * 38.0).exp();
            }

            if self.arp_env > 1e-4 {
                self.arp_phase = (self.arp_phase + self.arp_hz * dt_f) % 1.0;
                let arp_level = ((self.cur_intensity - 0.35) / 0.65).clamp(0.0, 1.0);
                let arp_sig = triangle(self.arp_phase) * self.arp_env * 0.13 * arp_level;
                arp_send_l = arp_sig * 0.65;
                arp_send_r = arp_sig * 0.35;
                self.arp_env *= (-dt_f * 9.0).exp();
            }

            combat_l = filt_pulse + kick + hat + arp_send_l * 0.5;
            combat_r = filt_pulse + kick + hat + arp_send_r * 0.5;
        }

        // 6. Warp Shimmer (pure octave + fifth harmonic swell)
        let mut warp_l = 0.0_f32;
        let mut warp_r = 0.0_f32;
        if self.cur_warp > 0.01 {
            let w_hz_a = midi_to_hz(self.root_midi() + 24.0);
            let w_hz_b = midi_to_hz(self.root_midi() + 31.0);
            self.warp_phase_a = (self.warp_phase_a + w_hz_a * dt_f) % 1.0;
            self.warp_phase_b = (self.warp_phase_b + w_hz_b * dt_f) % 1.0;
            let sa = (self.warp_phase_a * TAU).sin();
            let sb = (self.warp_phase_b * TAU).sin();
            let g = 0.10 * self.cur_warp;
            warp_l = (sa * 0.65 + sb * 0.35) * g;
            warp_r = (sb * 0.65 + sa * 0.35) * g;
        }

        // 7. Deep Stereo Ping-Pong Delay + Lush Space Reverb
        let delay_fb = 0.56 + 0.10 * evolve_b;
        let (del_l, del_r) = self.delay.process(
            pluck_l + shim_l * 0.8 + pad_l * 0.18 + arp_send_l,
            pluck_r + shim_r * 0.8 + pad_r * 0.18 + arp_send_r,
            delay_fb,
        );
        let rev_in_l = pad_l * 0.65
            + shim_l * 0.9
            + tex_l * 0.45
            + (pluck_l + del_l) * 0.75
            + warp_l * 0.9
            + arp_send_l * 0.40;
        let rev_in_r = pad_r * 0.65
            + shim_r * 0.9
            + tex_r * 0.45
            + (pluck_r + del_r) * 0.75
            + warp_r * 0.9
            + arp_send_r * 0.40;
        let (rev_l, rev_r) = self.reverb.process(rev_in_l, rev_in_r);

        // 8. Ambient-forward stereo mix + warm soft limiter
        let rev_mix = 0.58 + 0.14 * evolve_a;
        let mix_l = pad_l * 0.62
            + shim_l * 0.55
            + tex_l
            + pluck_l * 0.8
            + del_l * 0.62
            + combat_l
            + warp_l
            + rev_l * rev_mix;
        let mix_r = pad_r * 0.62
            + shim_r * 0.55
            + tex_r
            + pluck_r * 0.8
            + del_r * 0.62
            + combat_r
            + warp_r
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

        handle.params.set_state(1.0, 0.0, 0.0, 0.8, 42);
        let mut peak_combat = 0.0_f32;
        for _ in 0..8820 {
            let f = sound.process_sample(dt);
            assert!(f.left.is_finite() && f.right.is_finite());
            peak_combat = peak_combat.max(f.left.abs()).max(f.right.abs());
        }
        assert!(
            peak_combat > 0.05,
            "expected audible combat pulse, got {peak_combat}"
        );

        handle.params.stop();
        for _ in 0..44_100 * 3 {
            let _ = sound.process_sample(dt);
            if sound.finished() {
                break;
            }
        }
        assert!(sound.finished(), "expected sound to finish after stop");
    }
}
