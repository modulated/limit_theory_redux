use std::f32::consts::TAU;

use super::dsp::{SvFilter, midi_to_hz, soft_saw};
use super::patterns::{DOCK_BASS_NOTES, DOCK_GROOVES, DOCK_KEYS_CHORDS};
use super::{ModeSends, MusicContext};

/// Industrial and gritty docked station music synthesizer: rotating 8-bar station
/// grooves, hull/reactor drone, bass ostinato, hydraulic thuds, metallic clanks,
/// and electric-piano chords.
pub(super) struct DockedSynth {
    dock_step_timer: f32,
    dock_step: usize,
    dock_bar: usize,
    dock_thud_env: f32,
    dock_thud_phase: f32,
    dock_clank_env: f32,
    dock_clank_phase_a: f32,
    dock_clank_phase_b: f32,
    dock_clank_pan: f32,
    dock_bass_env: f32,
    dock_bass_hz: f32,
    dock_bass_phase_a: f32,
    dock_bass_phase_b: f32,
    dock_drone_phase: f32,
    dock_lfo: f32,
    dock_bass_filter: SvFilter,
    dock_clank_filter: SvFilter,
    dock_grit_filter: SvFilter,
    dock_engaged: bool,
    pub(super) dock_groove: usize,
    dock_keys_env: f32,
    dock_keys_hz: [f32; 3],
    dock_keys_phase: [f32; 3],
    dock_keys_mod_phase: [f32; 3],
}

impl DockedSynth {
    pub(super) fn new() -> Self {
        Self {
            dock_step_timer: 0.0,
            dock_step: 0,
            dock_bar: 0,
            dock_thud_env: 0.0,
            dock_thud_phase: 0.0,
            dock_clank_env: 0.0,
            dock_clank_phase_a: 0.0,
            dock_clank_phase_b: 0.0,
            dock_clank_pan: 0.0,
            dock_bass_env: 0.0,
            dock_bass_hz: 55.0,
            dock_bass_phase_a: 0.0,
            dock_bass_phase_b: 0.21,
            dock_drone_phase: 0.0,
            dock_lfo: 0.0,
            dock_bass_filter: SvFilter::new(),
            dock_clank_filter: SvFilter::new(),
            dock_grit_filter: SvFilter::new(),
            dock_engaged: false,
            dock_groove: 0,
            dock_keys_env: 0.0,
            dock_keys_hz: [220.0; 3],
            dock_keys_phase: [0.0, 0.33, 0.67],
            dock_keys_mod_phase: [0.0; 3],
        }
    }

    pub(super) fn process(&mut self, ctx: &mut MusicContext, dt_f: f32, sr: f32) -> ModeSends {
        // 5b. Industrial & Gritty Docked Station Soundtrack (fades in smoothly when docked)
        let mut dock_l = 0.0_f32;
        let mut dock_r = 0.0_f32;
        let mut dock_rev_l = 0.0_f32;
        let mut dock_rev_r = 0.0_f32;
        if ctx.cur_docked > 0.01 && !self.dock_engaged {
            // Docking: pick a groove for this visit
            self.dock_engaged = true;
            self.dock_groove = ctx.pick_other(DOCK_GROOVES.len(), self.dock_groove);
            self.dock_bar = usize::MAX; // the first step wraps it to bar 0
            self.dock_step = 0;
        } else if ctx.cur_docked < 0.005 {
            self.dock_engaged = false;
        }
        if ctx.cur_docked > 0.01 {
            let d_lvl = ctx.cur_docked;
            self.dock_lfo = (self.dock_lfo + dt_f * 0.06) % 1.0;
            let d_sweep = 0.5 + 0.5 * (self.dock_lfo * TAU).sin();

            // Slow station groove (~70..90 BPM, 8th-note steps)
            let groove = DOCK_GROOVES[self.dock_groove];
            let dock_bpm = 80.0 + ((ctx.active_seed % 4) as f32) * 2.0 + groove.bpm_offset;
            let dock_step_dur = 60.0 / (dock_bpm * 2.0);
            self.dock_step_timer += dt_f;
            if self.dock_step_timer >= dock_step_dur {
                self.dock_step_timer -= dock_step_dur;
                let step = self.dock_step % 8;
                self.dock_step = (self.dock_step + 1) % 8;
                if step == 0 {
                    self.dock_bar = self.dock_bar.wrapping_add(1);
                    // A long stay moves to another groove every 8 bars
                    if self.dock_bar > 0 && self.dock_bar.is_multiple_of(8) {
                        self.dock_groove = ctx.pick_other(DOCK_GROOVES.len(), self.dock_groove);
                    }
                }
                let groove = DOCK_GROOVES[self.dock_groove];
                let hit = |mask: u8| mask & (1 << step) != 0;

                // Distant hydraulic bulkhead thud (main beats + softer ghosts)
                if hit(groove.thud) {
                    self.dock_thud_env = if step == 0 { 1.0 } else { 0.85 };
                    self.dock_thud_phase = 0.0;
                } else if hit(groove.ghost) && ctx.next_rand() < 0.65 {
                    self.dock_thud_env = 0.68;
                    self.dock_thud_phase = 0.0;
                }

                // Sparse metallic hangar clank / industrial machinery ping
                if hit(groove.clank) && ctx.next_rand() < groove.clank_prob {
                    self.dock_clank_env = 0.55 + 0.45 * ctx.next_rand();
                    self.dock_clank_phase_a = 0.0;
                    self.dock_clank_phase_b = 0.0;
                    self.dock_clank_pan = ctx.next_rand() * 1.4 - 0.7;
                }

                // Gritty low-register bass ostinato
                if step.is_multiple_of(2) || ctx.next_rand() < groove.bass_density {
                    let pat = DOCK_BASS_NOTES[groove.bass];
                    self.dock_bass_hz = midi_to_hz(ctx.root_midi() + pat[step]);
                    self.dock_bass_env = if step == 0 { 1.0 } else { 0.72 };
                }

                // Soft electric-piano chord, one chord per bar
                if hit(groove.keys) {
                    let chord = DOCK_KEYS_CHORDS[self.dock_bar % DOCK_KEYS_CHORDS.len()];
                    let base = ctx.root_midi() + 12.0;
                    for (hz, semi) in self.dock_keys_hz.iter_mut().zip(chord) {
                        *hz = midi_to_hz(base + semi);
                    }
                    self.dock_keys_env = if step == 0 { 1.0 } else { 0.7 };
                }
            }

            // Gritty saturated industrial hull/reactor drone
            self.dock_drone_phase = (self.dock_drone_phase + (ctx.root_hz * 0.998) * dt_f) % 1.0;
            let raw_ind = soft_saw(self.dock_drone_phase) * 0.65
                + soft_saw((self.dock_drone_phase * 1.498) % 1.0) * 0.25
                + ctx.pink * 0.35;
            let gritty_ind = (raw_ind * 2.15).tanh();
            let ind_drone =
                self.dock_grit_filter
                    .lowpass(gritty_ind, 150.0 + 210.0 * d_sweep, 1.45, sr)
                    * 0.22
                    * d_lvl;

            // Gritty bass ostinato
            let mut d_bass = 0.0_f32;
            if self.dock_bass_env > 1e-4 {
                self.dock_bass_phase_a =
                    (self.dock_bass_phase_a + self.dock_bass_hz * 0.996 * dt_f) % 1.0;
                self.dock_bass_phase_b =
                    (self.dock_bass_phase_b + self.dock_bass_hz * 1.004 * dt_f) % 1.0;
                let raw_b =
                    (soft_saw(self.dock_bass_phase_a) + soft_saw(self.dock_bass_phase_b)) * 0.55;
                let dist_b = (raw_b * 2.25).tanh();
                let b_cut = 160.0 + (420.0 + 240.0 * d_sweep) * self.dock_bass_env;
                d_bass = self.dock_bass_filter.lowpass(dist_b, b_cut, 1.65, sr)
                    * self.dock_bass_env
                    * 0.26
                    * d_lvl;
                self.dock_bass_env *= (-dt_f * 3.8).exp();
            }

            // Distant hydraulic piston thud
            let mut d_thud = 0.0_f32;
            if self.dock_thud_env > 1e-4 {
                let th_hz = 34.0 + 46.0 * self.dock_thud_env * self.dock_thud_env;
                self.dock_thud_phase = (self.dock_thud_phase + th_hz * dt_f) % 1.0;
                d_thud = ((self.dock_thud_phase * TAU).sin() * 1.5).tanh()
                    * self.dock_thud_env
                    * 0.24
                    * d_lvl;
                self.dock_thud_env *= (-dt_f * 8.5).exp();
            }

            // Metallic hangar clank (inharmonic FM ring + grit noise -> cavern reverb)
            let mut clank_l = 0.0_f32;
            let mut clank_r = 0.0_f32;
            if self.dock_clank_env > 1e-4 {
                let c_hz = ctx.root_hz * 4.0;
                self.dock_clank_phase_a = (self.dock_clank_phase_a + c_hz * dt_f) % 1.0;
                self.dock_clank_phase_b = (self.dock_clank_phase_b + c_hz * 2.76 * dt_f) % 1.0;
                let metal = ((self.dock_clank_phase_a * TAU)
                    + (self.dock_clank_phase_b * TAU).sin() * 1.8)
                    .sin();
                let grit = self.dock_clank_filter.bandpass(ctx.white, 980.0, 2.2, sr);
                let cl = (metal * 0.45 + grit * 0.55) * self.dock_clank_env * 0.14 * d_lvl;
                let pan_r = 0.5 * (1.0 + self.dock_clank_pan);
                clank_l = cl * (1.0 - pan_r);
                clank_r = cl * pan_r;
                self.dock_clank_env *= (-dt_f * 11.0).exp();
            }

            // Electric-piano keys (FM sine, slow decay, voices spread across the field)
            let mut keys_l = 0.0_f32;
            let mut keys_r = 0.0_f32;
            if self.dock_keys_env > 1e-4 {
                const KEY_PANS: [f32; 3] = [0.35, 0.5, 0.65];
                for i in 0..3 {
                    let hz = self.dock_keys_hz[i];
                    self.dock_keys_phase[i] = (self.dock_keys_phase[i] + hz * dt_f) % 1.0;
                    self.dock_keys_mod_phase[i] =
                        (self.dock_keys_mod_phase[i] + hz * 2.0 * dt_f) % 1.0;
                    let fm = (self.dock_keys_mod_phase[i] * TAU).sin() * 0.9 * self.dock_keys_env;
                    let v = ((self.dock_keys_phase[i] * TAU) + fm).sin()
                        * self.dock_keys_env
                        * 0.045
                        * d_lvl;
                    keys_l += v * (1.0 - KEY_PANS[i]);
                    keys_r += v * KEY_PANS[i];
                }
                self.dock_keys_env *= (-dt_f * 1.6).exp();
            }

            dock_l = ind_drone + d_bass + d_thud + clank_l + keys_l;
            dock_r = ind_drone + d_bass + d_thud + clank_r + keys_r;
            dock_rev_l = clank_l * 1.2 + d_thud * 0.35 + ind_drone * 0.30 + keys_l * 1.1;
            dock_rev_r = clank_r * 1.2 + d_thud * 0.35 + ind_drone * 0.30 + keys_r * 1.1;
        }

        ModeSends {
            dry: (dock_l, dock_r),
            granular: (0.0, 0.0),
            delay: (0.0, 0.0),
            reverb: (dock_rev_l, dock_rev_r),
        }
    }
}
