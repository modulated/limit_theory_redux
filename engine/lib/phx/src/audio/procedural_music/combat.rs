use std::f32::consts::TAU;

use super::dsp::{SvFilter, midi_to_hz, soft_saw};
use super::patterns::{
    BRASS_MELODY_POOLS, COMBAT_ARP_PATTERNS, COMBAT_ARRANGEMENTS, COMBAT_BASS_ACCENTS,
    COMBAT_BASS_INTERVALS, COMBAT_GROOVES, COMBAT_PROGRESSIONS,
};
use super::{ModeSends, MusicContext};

/// Evolving Cyberpunk / Vangelis combat score synthesizer: 16-bar macro sequencer,
/// Reese mid-bass, kick/snare/hi-hat percussion, tension arpeggiator, and CS-80 brass swells.
pub(super) struct CombatSynth {
    // Multi-bar combat sequencer
    step_timer: f32,
    step_index: usize,
    combat_bar: usize,
    combat_prog_idx: usize,
    combat_filter_lfo: f32,
    combat_engaged: bool,
    pub(super) combat_arrangement: usize,
    brass_pool: usize,

    // Gritty Reese / mid-bass pulse
    pulse_env: f32,
    pulse_hz: f32,
    pulse_phase_a: f32,
    pulse_phase_b: f32,
    pulse_sub_phase: f32,
    pulse_filter: SvFilter,

    // Percussion & tension arpeggio
    kick_env: f32,
    kick_phase: f32,
    snare_env: f32,
    snare_phase: f32,
    snare_filter: SvFilter,
    hat_env: f32,
    hat_filter: SvFilter,
    arp_env: f32,
    arp_hz: f32,
    arp_phase: f32,
    arp_pan: f32,

    // Vangelis / Blade Runner CS-80 Brass Lead Swells
    brass_timer: f32,
    brass_env: f32,
    brass_attack: f32,
    brass_hz: f32,
    brass_target_hz: f32,
    brass_phase_a: f32,
    brass_phase_b: f32,
    brass_phase_c: f32,
    brass_vib_phase: f32,
    brass_filter_l: SvFilter,
    brass_filter_r: SvFilter,
}

impl CombatSynth {
    pub(super) fn new() -> Self {
        Self {
            step_timer: 0.0,
            step_index: 0,
            combat_bar: 0,
            combat_prog_idx: 0,
            combat_filter_lfo: 0.0,
            combat_engaged: false,
            combat_arrangement: 0,
            brass_pool: 0,
            pulse_env: 0.0,
            pulse_hz: 65.41,
            pulse_phase_a: 0.0,
            pulse_phase_b: 0.0,
            pulse_sub_phase: 0.0,
            pulse_filter: SvFilter::new(),
            kick_env: 0.0,
            kick_phase: 0.0,
            snare_env: 0.0,
            snare_phase: 0.0,
            snare_filter: SvFilter::new(),
            hat_env: 0.0,
            hat_filter: SvFilter::new(),
            arp_env: 0.0,
            arp_hz: 293.66,
            arp_phase: 0.0,
            arp_pan: 0.0,
            brass_timer: 1.5,
            brass_env: 0.0,
            brass_attack: 0.0,
            brass_hz: 220.0,
            brass_target_hz: 220.0,
            brass_phase_a: 0.0,
            brass_phase_b: 0.31,
            brass_phase_c: 0.67,
            brass_vib_phase: 0.0,
            brass_filter_l: SvFilter::new(),
            brass_filter_r: SvFilter::new(),
        }
    }

    pub(super) fn process(&mut self, ctx: &mut MusicContext, dt_f: f32, sr: f32) -> ModeSends {
        // 5. Evolving Vangelis / Blade Runner + Cyberpunk Combat Score
        //    16-bar macro structure (4 sections x 4 bars):
        //      Section 0 (Build):     syncopated bass + light kick + distant brass
        //      Section 1 (Drive):     cyber-gallop + industrial snare + sparse arp
        //      Section 2 (Half-time): brooding half-time bass + soaring CS-80 brass swell
        //      Section 3 (Climax):    full octave drive + heavy drums + bar-4 fills
        let mut combat_l = 0.0_f32;
        let mut combat_r = 0.0_f32;
        let mut arp_send_l = 0.0_f32;
        let mut arp_send_r = 0.0_f32;
        let mut brass_l = 0.0_f32;
        let mut brass_r = 0.0_f32;
        let mut snare_rev = 0.0_f32;

        let combat_active = ctx.cur_intensity * (1.0 - ctx.cur_docked);
        if combat_active > 0.01 && !self.combat_engaged {
            // A new fight: pick its arrangement and brass mood, start from bar 1
            self.combat_engaged = true;
            self.combat_arrangement =
                ctx.pick_other(COMBAT_ARRANGEMENTS.len(), self.combat_arrangement);
            self.brass_pool = ctx.pick_other(BRASS_MELODY_POOLS.len(), self.brass_pool);
            self.combat_bar = usize::MAX; // the first step wraps it to bar 0
            self.step_index = 0;
            self.step_timer = 0.0;
        } else if combat_active < 0.005 {
            self.combat_engaged = false;
        }
        if combat_active > 0.01 {
            // Steady cyberpunk groove tempo (intensity drives layers/filters, not BPM drift)
            let bpm = 112.0_f32;
            let step_dur = 60.0 / (bpm * 4.0);
            self.combat_filter_lfo = (self.combat_filter_lfo + dt_f * 0.095) % 1.0;
            let filter_sweep = 0.5 + 0.5 * (self.combat_filter_lfo * TAU).sin();

            self.step_timer += dt_f;
            if self.step_timer >= step_dur {
                self.step_timer -= step_dur;
                let step = self.step_index % 16;
                self.step_index = (self.step_index + 1) % 16;
                if step == 0 {
                    self.combat_bar = self.combat_bar.wrapping_add(1);
                    // Rotate chord progression every 8 bars so long fights keep evolving
                    if self.combat_bar.is_multiple_of(8) {
                        self.combat_prog_idx =
                            (self.combat_prog_idx + 1 + ((ctx.next_rand() * 3.0) as usize))
                                % COMBAT_PROGRESSIONS.len();
                    }
                    // A long fight moves to another arrangement every 16 bars
                    if self.combat_bar > 0 && self.combat_bar.is_multiple_of(16) {
                        self.combat_arrangement =
                            ctx.pick_other(COMBAT_ARRANGEMENTS.len(), self.combat_arrangement);
                        if ctx.next_rand() < 0.5 {
                            self.brass_pool =
                                ctx.pick_other(BRASS_MELODY_POOLS.len(), self.brass_pool);
                        }
                    }
                }

                let bar_in_phrase = self.combat_bar % 4;
                let section = (self.combat_bar / 4) % 4;
                let groove = COMBAT_GROOVES[COMBAT_ARRANGEMENTS[self.combat_arrangement][section]];
                let is_fill_bar = bar_in_phrase == 3;
                let prog = COMBAT_PROGRESSIONS[(self.combat_prog_idx + (ctx.active_seed as usize))
                    % COMBAT_PROGRESSIONS.len()];
                let chord_offset = prog[bar_in_phrase];
                let bass_root = ctx.root_midi() + chord_offset;

                let accent = COMBAT_BASS_ACCENTS[groove.bass][step];
                if accent > 0.01 {
                    let interval = COMBAT_BASS_INTERVALS[groove.bass][step];
                    self.pulse_hz = midi_to_hz(bass_root + interval);
                    self.pulse_env = accent * (0.85 + 0.15 * ctx.next_rand());
                }

                // Section kick pattern, extra kicks when the fight heats up, bar-4 fill
                let hit = |mask: u16| mask & (1 << step) != 0;
                let trigger_kick = hit(groove.kick)
                    || (combat_active > 0.5 && hit(groove.kick_hot))
                    || (is_fill_bar && !groove.half_time && step == 14);
                if trigger_kick {
                    self.kick_env = if step == 0 { 1.0 } else { 0.85 };
                    self.kick_phase = 0.0;
                }

                // Industrial gated-reverb snare on the section's backbeat + bar-4 fills
                let trigger_snare = hit(groove.snare)
                    || if groove.half_time {
                        is_fill_bar && step == 14
                    } else {
                        is_fill_bar && (step == 14 || step == 15) && ctx.next_rand() < 0.7
                    };
                if trigger_snare && combat_active > 0.28 {
                    self.snare_env = if hit(groove.snare) { 1.0 } else { 0.65 };
                    self.snare_phase = 0.0;
                }

                // Syncopated hi-hat / industrial shaker
                if groove.hats && step % 2 == 1 && ctx.next_rand() < 0.82 {
                    self.hat_env = if step % 4 == 3 { 0.72 } else { 0.36 };
                }

                // Sparse rotating tension arpeggio (only in Drive & Climax, with rests)
                if groove.arp
                    && combat_active > 0.40
                    && step.is_multiple_of(2)
                    && ctx.next_rand() < 0.72
                {
                    let arp_pat = COMBAT_ARP_PATTERNS[(self.combat_bar
                        + (ctx.active_seed as usize))
                        % COMBAT_ARP_PATTERNS.len()];
                    let note = arp_pat[(step / 2) % arp_pat.len()];
                    self.arp_hz = midi_to_hz(bass_root + note);
                    self.arp_env = 0.85 + 0.15 * ctx.next_rand();
                    self.arp_pan = ((step as f32 * 0.37).sin() * 0.65).clamp(-0.75, 0.75);
                }
            }

            // Gritty Cyberpunk Reese / Mid-Bass (detuned saw stack + sub + asymmetric drive)
            self.pulse_phase_a = (self.pulse_phase_a + self.pulse_hz * 0.997 * dt_f) % 1.0;
            self.pulse_phase_b = (self.pulse_phase_b + self.pulse_hz * 1.003 * dt_f) % 1.0;
            self.pulse_sub_phase = (self.pulse_sub_phase + (self.pulse_hz * 0.5) * dt_f) % 1.0;
            let raw_pulse = (soft_saw(self.pulse_phase_a) + soft_saw(self.pulse_phase_b)) * 0.55
                + (self.pulse_sub_phase * TAU).sin() * 0.50;
            let gritty_pulse = (raw_pulse * (1.35 + 0.95 * combat_active)).tanh();
            let pulse_cut = 130.0
                + (520.0 + 1150.0 * combat_active + 480.0 * filter_sweep)
                    * self.pulse_env
                    * self.pulse_env;
            let filt_pulse = self.pulse_filter.lowpass(gritty_pulse, pulse_cut, 1.55, sr)
                * self.pulse_env
                * 0.34
                * combat_active;
            self.pulse_env *= (-dt_f * 9.5).exp();

            // Punchy sub-kick
            let mut kick = 0.0_f32;
            if self.kick_env > 1e-4 {
                let kick_hz = 38.0 + 92.0 * self.kick_env * self.kick_env;
                self.kick_phase = (self.kick_phase + kick_hz * dt_f) % 1.0;
                kick = ((self.kick_phase * TAU).sin() * 1.35).tanh()
                    * self.kick_env
                    * 0.32
                    * combat_active;
                self.kick_env *= (-dt_f * 13.5).exp();
            }

            // Industrial metallic snare (snappy noise burst + low-mid body -> cavern reverb)
            let mut snare = 0.0_f32;
            if self.snare_env > 1e-4 {
                let sn_hz = 165.0 + 70.0 * self.snare_env;
                self.snare_phase = (self.snare_phase + sn_hz * dt_f) % 1.0;
                let sn_noise = self.snare_filter.bandpass(ctx.white, 1350.0, 1.1, sr);
                let sn_body = (self.snare_phase * TAU).sin() * 0.45;
                snare = (sn_noise * 0.85 + sn_body) * self.snare_env * 0.24 * combat_active;
                snare_rev = snare * 1.15;
                self.snare_env *= (-dt_f * 17.5).exp();
            }

            let mut hat = 0.0_f32;
            if self.hat_env > 1e-4 {
                hat = self.hat_filter.bandpass(ctx.pink, 3400.0, 1.4, sr)
                    * self.hat_env
                    * 0.055
                    * combat_active;
                self.hat_env *= (-dt_f * 42.0).exp();
            }

            if self.arp_env > 1e-4 {
                self.arp_phase = (self.arp_phase + self.arp_hz * dt_f) % 1.0;
                let arp_level = ((combat_active - 0.35) / 0.65).clamp(0.0, 1.0);
                let arp_sig = soft_saw(self.arp_phase) * self.arp_env * 0.10 * arp_level;
                let pan_r = 0.5 * (1.0 + self.arp_pan);
                arp_send_l = arp_sig * (1.0 - pan_r);
                arp_send_r = arp_sig * pan_r;
                self.arp_env *= (-dt_f * 8.5).exp();
            }

            // Vangelis / Blade Runner CS-80 Brass Lead Swells (long expressive cinematic notes)
            self.brass_timer -= dt_f;
            if self.brass_timer <= 0.0 {
                self.brass_timer = 4.2 + ctx.next_rand() * 4.8;
                let prog = COMBAT_PROGRESSIONS[(self.combat_prog_idx + (ctx.active_seed as usize))
                    % COMBAT_PROGRESSIONS.len()];
                let chord_offset = prog[self.combat_bar % 4];
                let pool = &BRASS_MELODY_POOLS[self.brass_pool];
                let idx = (ctx.next_rand() * pool.len() as f32) as usize % pool.len();
                let next_hz = midi_to_hz(ctx.root_midi() + chord_offset + pool[idx]);
                if self.brass_env < 0.05 {
                    self.brass_hz = next_hz;
                }
                self.brass_target_hz = next_hz;
                self.brass_env = 1.0;
                self.brass_attack = 0.0;
            }

            if self.brass_env > 1e-4 {
                // Smooth analog portamento glide + expressive CS-80 vibrato
                self.brass_hz += (self.brass_target_hz - self.brass_hz) * (dt_f * 3.5).min(1.0);
                self.brass_attack = (self.brass_attack + dt_f * 0.78).min(1.0); // ~1.3s lush swell
                self.brass_vib_phase = (self.brass_vib_phase + dt_f * 4.6) % 1.0;
                let vib = 1.0 + 0.0045 * (self.brass_vib_phase * TAU).sin() * self.brass_attack;
                let hz = self.brass_hz * vib;

                self.brass_phase_a = (self.brass_phase_a + hz * 0.9945 * dt_f) % 1.0;
                self.brass_phase_b = (self.brass_phase_b + hz * dt_f) % 1.0;
                self.brass_phase_c = (self.brass_phase_c + hz * 1.0055 * dt_f) % 1.0;

                let raw_l =
                    soft_saw(self.brass_phase_a) * 0.55 + soft_saw(self.brass_phase_b) * 0.45;
                let raw_r =
                    soft_saw(self.brass_phase_c) * 0.55 + soft_saw(self.brass_phase_b) * 0.45;
                let swell = self.brass_attack * self.brass_attack * self.brass_env;
                let br_cut = 240.0 + (1750.0 + 650.0 * combat_active) * swell;
                let gain = swell * (0.14 + 0.08 * combat_active) * combat_active;
                brass_l = self.brass_filter_l.lowpass(raw_l, br_cut, 2.1, sr) * gain;
                brass_r = self.brass_filter_r.lowpass(raw_r, br_cut * 1.03, 2.1, sr) * gain;
                self.brass_env *= (-dt_f * 0.24).exp(); // long majestic decay into reverb
            }

            combat_l = filt_pulse + kick + snare + hat + arp_send_l * 0.55 + brass_l * 0.65;
            combat_r = filt_pulse + kick + snare + hat + arp_send_r * 0.55 + brass_r * 0.65;
        }

        ModeSends {
            dry: (combat_l, combat_r),
            granular: (0.0, 0.0),
            delay: (arp_send_l + brass_l * 0.45, arp_send_r + brass_r * 0.45),
            reverb: (
                arp_send_l * 0.40 + brass_l * 1.10 + snare_rev,
                arp_send_r * 0.40 + brass_r * 1.10 + snare_rev,
            ),
        }
    }
}
