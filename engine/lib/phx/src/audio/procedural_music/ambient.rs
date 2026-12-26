use std::f32::consts::{FRAC_PI_2, TAU};

use super::dsp::{PinkNoise, SvFilter, midi_to_hz, soft_saw, triangle};
use super::patterns::{
    AMBIENT_ARP_DARK, AMBIENT_ARP_OMINOUS, AMBIENT_ARP_SECURE, EXPLORE_MOVEMENTS, HAZE_FRONTIER,
    HAZE_LAWLESS, HAZE_OMINOUS, HAZE_SECURE, PLUCK_SCALE_DARK, PLUCK_SCALE_OMINOUS,
    PLUCK_SCALE_SECURE,
};
use super::{ModeSends, MusicContext};

/// Ambient exploration synthesizer: breathing bass drone, sparse 2-voice atmospheric
/// haze, space noise / cosmic dust textures, EVE-style background arpeggiator, and
/// distant starlight bell plucks.
pub(super) struct AmbientSynth {
    // Deep breathing bass drone (primary foundation)
    root_phase_a: f32,
    root_phase_b: f32,
    sub_phase: f32,
    fifth_drone_phase: f32,
    drone_filter_l: SvFilter,
    drone_filter_r: SvFilter,

    // Occasional ominous mood drift (weaves dark passages into ambient exploration)
    ominous_chords_left: u8,
    ominous_blend: f32,

    // Sparse, wide-spaced 2-voice atmospheric haze (replaces organ triads)
    chord_timer: f32,
    chord_step: usize,
    chord_xfade: f32, // 0 = bank A, 1 = bank B
    using_bank_b: bool,
    bank_a_hz: [f32; 2],
    bank_b_hz: [f32; 2],
    bank_a_phase_l: [f32; 2],
    bank_a_phase_r: [f32; 2],
    bank_b_phase_l: [f32; 2],
    bank_b_phase_r: [f32; 2],
    lfo_phase: f32,
    evolve_phase_a: f32,
    evolve_phase_b: f32,
    pad_filter_l: SvFilter,
    pad_filter_r: SvFilter,

    // Atmospheric space noise & resonant cosmic dust textures
    pink: PinkNoise,
    tex_lfo: f32,
    tex_lfo_b: f32,
    tex_rumble_filter: SvFilter,
    tex_dust_filter_l: SvFilter,
    tex_dust_filter_r: SvFilter,

    // Background ambient high-synth arpeggiator (EVE Online style)
    amb_arp_timer: f32,
    amb_arp_step: usize,
    pub(super) amb_arp_phrase_lfo: f32,
    amb_arp_env: f32,
    amb_arp_attack: f32,
    amb_arp_hz: f32,
    amb_arp_phase: f32,
    amb_arp_mod_phase: f32,
    amb_arp_pan: f32,
    amb_arp_vel: f32,
    amb_arp_filter: SvFilter,
    pub(super) explore_movement: usize,

    // Sparse distant starlight bell plucks
    pluck_timer: f32,
    pluck_env: f32,
    pluck_attack: f32,
    pluck_hz: f32,
    pluck_phase: f32,
    pluck_mod_phase: f32,
    pluck_pan: f32,
    pluck_idx: usize,
    pluck_motif_left: u8,
    pluck_motif_up: bool,
}

impl AmbientSynth {
    pub(super) fn new() -> Self {
        Self {
            root_phase_a: 0.0,
            root_phase_b: 0.25,
            sub_phase: 0.0,
            fifth_drone_phase: 0.13,
            drone_filter_l: SvFilter::new(),
            drone_filter_r: SvFilter::new(),
            ominous_chords_left: 0,
            ominous_blend: 0.0,
            chord_timer: 0.0,
            chord_step: 0,
            chord_xfade: 0.0,
            using_bank_b: false,
            bank_a_hz: [220.0, 329.63],
            bank_b_hz: [220.0, 329.63],
            bank_a_phase_l: [0.0, 0.41],
            bank_a_phase_r: [0.17, 0.79],
            bank_b_phase_l: [0.05, 0.63],
            bank_b_phase_r: [0.29, 0.89],
            lfo_phase: 0.0,
            evolve_phase_a: 0.15,
            evolve_phase_b: 0.42,
            pad_filter_l: SvFilter::new(),
            pad_filter_r: SvFilter::new(),
            pink: PinkNoise::new(),
            tex_lfo: 0.0,
            tex_lfo_b: 0.37,
            tex_rumble_filter: SvFilter::new(),
            tex_dust_filter_l: SvFilter::new(),
            tex_dust_filter_r: SvFilter::new(),
            amb_arp_timer: 0.6,
            amb_arp_step: 0,
            amb_arp_phrase_lfo: 0.18, // start partway into first gentle swell
            amb_arp_env: 0.0,
            amb_arp_attack: 0.0,
            amb_arp_hz: 523.25,
            amb_arp_phase: 0.0,
            amb_arp_mod_phase: 0.0,
            amb_arp_pan: 0.0,
            amb_arp_vel: 0.7,
            amb_arp_filter: SvFilter::new(),
            explore_movement: 0,
            pluck_timer: 4.5,
            pluck_env: 0.0,
            pluck_attack: 0.0,
            pluck_hz: 440.0,
            pluck_phase: 0.0,
            pluck_mod_phase: 0.0,
            pluck_pan: 0.0,
            pluck_idx: 0,
            pluck_motif_left: 0,
            pluck_motif_up: true,
        }
    }

    fn haze_frequencies(&self, ctx: &MusicContext, step: usize) -> [f32; 2] {
        let root = ctx.root_midi();
        let bank = if self.ominous_chords_left > 0 {
            &HAZE_OMINOUS
        } else if ctx.cur_hostility < 0.35 {
            &HAZE_SECURE
        } else if ctx.cur_hostility < 0.65 {
            &HAZE_FRONTIER
        } else {
            &HAZE_LAWLESS
        };
        let dyad = bank[step % bank.len()];
        [midi_to_hz(root + dyad[0]), midi_to_hz(root + dyad[1])]
    }

    pub(super) fn reset_for_system(&mut self, ctx: &mut MusicContext) {
        self.ominous_chords_left = 0;
        ctx.ominous = false;
        let freqs = self.haze_frequencies(ctx, 0);
        self.bank_a_hz = freqs;
        self.bank_b_hz = freqs;
        self.chord_step = 0;
        self.chord_timer = 0.0;
        self.amb_arp_step = 0;
        self.explore_movement = (ctx.active_seed as usize / 7) % EXPLORE_MOVEMENTS.len();
    }

    fn trigger_next_chord(&mut self, ctx: &mut MusicContext) {
        // Usually the next harmony, now and then one further on, so the
        // haze does not always cycle in the same order.
        let stride = if ctx.next_rand() < 0.3 { 2 } else { 1 };
        self.chord_step = (self.chord_step + stride) % 12;
        if self.ominous_chords_left > 0 {
            self.ominous_chords_left -= 1;
        } else {
            // Periodically drift into an ominous deep-space passage even in secure space
            let chance = 0.25 + 0.28 * ctx.cur_hostility;
            if ctx.next_rand() < chance {
                self.ominous_chords_left = if ctx.next_rand() < 0.5 { 2 } else { 3 };
            }
        }
        ctx.ominous = self.ominous_chords_left > 0;
        let next = self.haze_frequencies(ctx, self.chord_step);
        self.using_bank_b = !self.using_bank_b;
        if self.using_bank_b {
            self.bank_b_hz = next;
        } else {
            self.bank_a_hz = next;
        }
    }

    pub(super) fn process(&mut self, ctx: &mut MusicContext, dt_f: f32, sr: f32) -> ModeSends {
        let k_slow = (dt_f * 0.45).min(1.0);

        // 1. Slow harmonic drift (28s per shift in exploration, 12s in combat)
        let chord_period = 28.0 - 16.0 * ctx.cur_intensity;
        self.chord_timer += dt_f;
        if self.chord_timer >= chord_period {
            self.chord_timer -= chord_period;
            self.trigger_next_chord(ctx);
        }
        ctx.ominous = self.ominous_chords_left > 0;

        // Long 7s equal-power crossfade so harmonic shifts dissolve seamlessly
        let xfade_target = if self.using_bank_b { 1.0 } else { 0.0 };
        let xfade_step = dt_f / 7.0;
        if self.chord_xfade < xfade_target {
            self.chord_xfade = (self.chord_xfade + xfade_step).min(1.0);
        } else if self.chord_xfade > xfade_target {
            self.chord_xfade = (self.chord_xfade - xfade_step).max(0.0);
        }
        let gain_a = (self.chord_xfade * FRAC_PI_2).cos();
        let gain_b = (self.chord_xfade * FRAC_PI_2).sin();

        // 2. Deep Breathing Bass Drone (harmonic foundation) + Sparse Ghostly Haze
        self.lfo_phase = (self.lfo_phase + dt_f * (0.028 + 0.045 * ctx.cur_intensity)) % 1.0;
        self.evolve_phase_a = (self.evolve_phase_a + dt_f * 0.0085) % 1.0; // ~118s slow arc
        self.evolve_phase_b = (self.evolve_phase_b + dt_f * 0.0135) % 1.0; // ~74s counter-arc
        let lfo = 0.5 + 0.5 * (self.lfo_phase * TAU).sin();
        let evolve_a = 0.5 + 0.5 * (self.evolve_phase_a * TAU).sin();
        let evolve_b = 0.5 + 0.5 * (self.evolve_phase_b * TAU).sin();
        ctx.evolve_a = evolve_a;
        ctx.evolve_b = evolve_b;

        self.root_phase_a = (self.root_phase_a + ctx.root_hz * 0.9992 * dt_f) % 1.0;
        self.root_phase_b = (self.root_phase_b + ctx.root_hz * 1.0008 * dt_f) % 1.0;
        self.sub_phase = (self.sub_phase + (ctx.root_hz * 0.5) * dt_f) % 1.0;
        self.fifth_drone_phase = (self.fifth_drone_phase + (ctx.root_hz * 1.4983) * dt_f) % 1.0;
        let om_target = if self.ominous_chords_left > 0 {
            1.0
        } else {
            0.0
        };
        self.ominous_blend += (om_target - self.ominous_blend) * k_slow;

        // Solid, warm sub + detuned bass fundamental + gentle breathing overtone
        let sub_drone = (self.sub_phase * TAU).sin()
            * (0.24 + 0.12 * evolve_a + 0.10 * self.ominous_blend + 0.18 * ctx.cur_warp);
        let fifth_under = (self.fifth_drone_phase * TAU).sin() * (0.055 * evolve_b);
        let raw_drone_l = (self.root_phase_a * TAU).sin() * 0.30
            + soft_saw(self.root_phase_a) * (0.14 + 0.10 * lfo)
            + fifth_under
            + sub_drone;
        let raw_drone_r = (self.root_phase_b * TAU).sin() * 0.30
            + soft_saw(self.root_phase_b) * (0.14 + 0.10 * lfo)
            + fifth_under
            + sub_drone;
        let drone_cut = (95.0
            + 110.0 * lfo
            + 65.0 * evolve_a
            + 120.0 * ctx.cur_warp
            + 90.0 * ctx.cur_intensity)
            * (1.0 - 0.35 * ctx.cur_docked);
        let drone_l = self
            .drone_filter_l
            .lowpass(raw_drone_l, drone_cut, 1.15, sr);
        let drone_r = self
            .drone_filter_r
            .lowpass(raw_drone_r, drone_cut * 1.04, 1.15, sr);

        // Ghostly, wide-interval 2-voice atmospheric haze (no sustained mid organ triads!)
        let mut haze_l = 0.0_f32;
        let mut haze_r = 0.0_f32;
        let voice_gains = [
            0.085_f32 * (0.35 + 0.65 * evolve_a),
            0.065_f32 * (0.25 + 0.75 * evolve_b),
        ];
        let detunes = [0.0014_f32, 0.0019];

        for i in 0..2 {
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

            let al = (self.bank_a_phase_l[i] * TAU).sin() * 0.75
                + triangle(self.bank_a_phase_l[i]) * 0.25;
            let ar = (self.bank_a_phase_r[i] * TAU).sin() * 0.75
                + triangle(self.bank_a_phase_r[i]) * 0.25;
            let bl = (self.bank_b_phase_l[i] * TAU).sin() * 0.75
                + triangle(self.bank_b_phase_l[i]) * 0.25;
            let br = (self.bank_b_phase_r[i] * TAU).sin() * 0.75
                + triangle(self.bank_b_phase_r[i]) * 0.25;

            haze_l += (al * gain_a + bl * gain_b) * voice_gains[i];
            haze_r += (ar * gain_a + br * gain_b) * voice_gains[i];
        }

        let haze_cutoff = (260.0
            + 320.0 * lfo
            + 200.0 * evolve_b
            + 360.0 * ctx.cur_warp
            + 260.0 * ctx.cur_intensity)
            * (1.0 - 0.25 * self.ominous_blend)
            * (1.0 - 0.50 * ctx.cur_docked);
        haze_l = self.pad_filter_l.lowpass(haze_l, haze_cutoff, 0.75, sr);
        haze_r = self
            .pad_filter_r
            .lowpass(haze_r, haze_cutoff * 1.05, 0.75, sr);

        // 3. Atmospheric Space Noise & Resonant Cosmic Dust Textures
        let white = ctx.next_signed_rand();
        let pink = self.pink.process(white);
        ctx.white = white;
        ctx.pink = pink;
        self.tex_lfo = (self.tex_lfo + dt_f * 0.023) % 1.0;
        self.tex_lfo_b = (self.tex_lfo_b + dt_f * 0.037) % 1.0;
        let tex_sweep_a = 0.5 + 0.5 * (self.tex_lfo * TAU).sin();
        let tex_sweep_b = 0.5 + 0.5 * (self.tex_lfo_b * TAU).sin();

        let rumble_cut = 62.0 + 44.0 * tex_sweep_a + 60.0 * ctx.cur_warp;
        let rumble_gain = 0.22 + 0.42 * ctx.cur_warp + 0.10 * self.ominous_blend;
        let rumble = self.tex_rumble_filter.lowpass(pink, rumble_cut, 0.9, sr) * rumble_gain;

        // Swept stereo band-pass cosmic dust/air whispers (feeds granulator & reverb)
        let dust_cut_l = 280.0 + 780.0 * tex_sweep_a + 240.0 * ctx.cur_warp;
        let dust_cut_r = 340.0 + 820.0 * tex_sweep_b + 240.0 * ctx.cur_warp;
        let dust_gain = (0.055 + 0.055 * ctx.cur_warp) * (1.0 - 0.45 * ctx.cur_docked);
        let dust_l = self.tex_dust_filter_l.bandpass(pink, dust_cut_l, 2.4, sr) * dust_gain;
        let dust_r = self.tex_dust_filter_r.bandpass(pink, dust_cut_r, 2.4, sr) * dust_gain;
        let tex_l = rumble * (1.0 - 0.35 * ctx.cur_docked) + dust_l;
        let tex_r = rumble * (1.0 - 0.35 * ctx.cur_docked) + dust_r;

        // 4a. Background Ambient High-Synth Arpeggiator (EVE Online exploration texture)
        let phrase_next = self.amb_arp_phrase_lfo + dt_f * 0.0225; // ~44s breathing cycle
        if phrase_next >= 1.0 && ctx.next_rand() < 0.55 {
            // A new movement about every one or two phrases
            self.explore_movement = ctx.pick_other(EXPLORE_MOVEMENTS.len(), self.explore_movement);
        }
        self.amb_arp_phrase_lfo = phrase_next % 1.0;
        let movement = EXPLORE_MOVEMENTS[self.explore_movement];
        let phrase_raw = 0.5 + 0.5 * (self.amb_arp_phrase_lfo * TAU).sin();
        // Smooth swell that recedes gently for ~15s and blooms for ~29s
        let phrase_swell = ((phrase_raw - 0.18) / 0.82).clamp(0.0, 1.0);
        let phrase_level = phrase_swell * phrase_swell * (1.0 - 0.70 * ctx.cur_intensity);

        let amb_bpm = 74.0 + ((ctx.active_seed % 5) as f32) * 3.0;
        let amb_step_dur = 60.0 / (amb_bpm * movement.steps_per_beat);
        self.amb_arp_timer -= dt_f;
        if self.amb_arp_timer <= 0.0 {
            self.amb_arp_timer += amb_step_dur;
            let step = self.amb_arp_step;
            self.amb_arp_step = (self.amb_arp_step + 1) % 8;

            // Subtle probabilistic rests on offbeats keep the arp organic & non-mechanical
            let play_prob = if step.is_multiple_of(2) { 0.88 } else { 0.68 } * movement.density;
            if phrase_level > 0.02 && ctx.cur_docked < 0.85 && ctx.next_rand() < play_prob {
                let patterns = if self.ominous_chords_left > 0 {
                    &AMBIENT_ARP_OMINOUS
                } else if ctx.cur_hostility < 0.40 {
                    &AMBIENT_ARP_SECURE
                } else {
                    &AMBIENT_ARP_DARK
                };
                let pat = &patterns[((ctx.active_seed as usize)
                    + self.chord_step
                    + self.explore_movement)
                    % patterns.len()];
                let semi = pat[step];
                if semi >= 0.0 {
                    self.amb_arp_hz = midi_to_hz(ctx.root_midi() + semi + movement.octave);
                    self.amb_arp_env = 1.0;
                    self.amb_arp_attack = 0.0;
                    self.amb_arp_vel = 0.55 + 0.45 * ctx.next_rand();
                    // Gentle stereo drift across the background
                    let base_pan = if step.is_multiple_of(2) { -0.45 } else { 0.45 };
                    self.amb_arp_pan =
                        (base_pan + (ctx.next_rand() - 0.5) * 0.45).clamp(-0.85, 0.85);
                }
            }
        }

        let mut amb_arp_l = 0.0_f32;
        let mut amb_arp_r = 0.0_f32;
        if self.amb_arp_env > 1e-4 {
            self.amb_arp_attack = (self.amb_arp_attack + dt_f * 26.0).min(1.0); // soft 38ms pluck attack
            self.amb_arp_phase = (self.amb_arp_phase + self.amb_arp_hz * dt_f) % 1.0;
            self.amb_arp_mod_phase = (self.amb_arp_mod_phase + self.amb_arp_hz * 2.0 * dt_f) % 1.0;
            // Glassy FM + triangle tone, muted through a decaying low-pass filter
            let fm = (self.amb_arp_mod_phase * TAU).sin() * (0.28 * self.amb_arp_env);
            let raw_arp = ((self.amb_arp_phase * TAU) + fm).sin() * 0.65
                + triangle(self.amb_arp_phase) * 0.35;
            let arp_cut = (680.0 + 1650.0 * self.amb_arp_env * self.amb_arp_env)
                * (1.0 - 0.45 * ctx.cur_docked);
            let filt_arp = self.amb_arp_filter.lowpass(raw_arp, arp_cut, 1.05, sr);
            let sig = filt_arp
                * self.amb_arp_env
                * self.amb_arp_attack
                * self.amb_arp_vel
                * phrase_level
                * 0.135;
            let pan_r = 0.5 * (1.0 + self.amb_arp_pan);
            amb_arp_l = sig * (1.0 - pan_r);
            amb_arp_r = sig * pan_r;
            self.amb_arp_env *= (-dt_f * movement.decay).exp();
        }

        // 4b. Sparse Distant Starlight Bell Plucks
        self.pluck_timer -= dt_f;
        if self.pluck_timer <= 0.0 {
            let continuing = self.pluck_motif_left > 0;
            self.pluck_timer = if continuing {
                0.55 + ctx.next_rand() * 0.2
            } else {
                movement.pluck_period * (0.63 + ctx.next_rand() * 0.74)
            };
            if ctx.cur_intensity < 0.45 && ctx.cur_docked < 0.7 {
                let scale = if self.ominous_chords_left > 0 {
                    &PLUCK_SCALE_OMINOUS
                } else if ctx.cur_hostility < 0.45 {
                    &PLUCK_SCALE_SECURE
                } else {
                    &PLUCK_SCALE_DARK
                };
                let last = scale.len() - 1;
                if continuing {
                    // Step along the scale, turning back at either end
                    self.pluck_motif_left -= 1;
                    if self.pluck_motif_up && self.pluck_idx == last
                        || !self.pluck_motif_up && self.pluck_idx == 0
                    {
                        self.pluck_motif_up = !self.pluck_motif_up;
                    }
                    self.pluck_idx = if self.pluck_motif_up {
                        self.pluck_idx + 1
                    } else {
                        self.pluck_idx - 1
                    };
                } else {
                    self.pluck_idx = (ctx.next_rand() * scale.len() as f32) as usize % scale.len();
                    if movement.motifs && ctx.next_rand() < 0.6 {
                        self.pluck_motif_left = 2;
                        self.pluck_motif_up = ctx.next_rand() < 0.5;
                        self.pluck_timer = 0.55 + ctx.next_rand() * 0.2;
                    }
                }
                self.pluck_hz = midi_to_hz(ctx.root_midi() + scale[self.pluck_idx]);
                self.pluck_env = 1.0;
                self.pluck_attack = 0.0;
                self.pluck_pan = ctx.next_rand() * 1.4 - 0.7;
            } else {
                self.pluck_motif_left = 0;
            }
        }

        let mut pluck_l = 0.0_f32;
        let mut pluck_r = 0.0_f32;
        if self.pluck_env > 1e-4 {
            self.pluck_attack = (self.pluck_attack + dt_f * 7.0).min(1.0); // soft ambient swell
            self.pluck_phase = (self.pluck_phase + self.pluck_hz * dt_f) % 1.0;
            self.pluck_mod_phase = (self.pluck_mod_phase + self.pluck_hz * 3.0 * dt_f) % 1.0;
            let fm = (self.pluck_mod_phase * TAU).sin() * 0.18 * self.pluck_env;
            let sig = ((self.pluck_phase * TAU) + fm).sin()
                * self.pluck_env
                * self.pluck_attack
                * 0.10
                * (1.0 - ctx.cur_intensity * 0.7);
            let pan_r = 0.5 * (1.0 + self.pluck_pan);
            pluck_l = sig * (1.0 - pan_r);
            pluck_r = sig * pan_r;
            self.pluck_env *= (-dt_f * 0.55).exp(); // long dreamy decay
        }

        let space_wet = 1.0 - 0.65 * ctx.cur_docked;
        let space_drone_gain = 0.82 * (1.0 - 0.55 * ctx.cur_docked);
        ModeSends {
            dry: (
                drone_l * space_drone_gain
                    + haze_l * 0.22 * space_wet
                    + tex_l
                    + amb_arp_l * 0.24
                    + pluck_l * 0.45,
                drone_r * space_drone_gain
                    + haze_r * 0.22 * space_wet
                    + tex_r
                    + amb_arp_r * 0.24
                    + pluck_r * 0.45,
            ),
            granular: (
                (amb_arp_l * 0.90 + pluck_l * 0.85 + dust_l * 0.95 + haze_l * 0.45) * space_wet,
                (amb_arp_r * 0.90 + pluck_r * 0.85 + dust_r * 0.95 + haze_r * 0.45) * space_wet,
            ),
            delay: (
                amb_arp_l * 0.85 + pluck_l * 0.90,
                amb_arp_r * 0.85 + pluck_r * 0.90,
            ),
            reverb: (
                drone_l * 0.15 + haze_l * 0.85 + dust_l * 0.65 + (amb_arp_l + pluck_l) * 0.72,
                drone_r * 0.15 + haze_r * 0.85 + dust_r * 0.65 + (amb_arp_r + pluck_r) * 0.72,
            ),
        }
    }
}
