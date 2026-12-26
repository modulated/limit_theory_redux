use std::f32::consts::TAU;

use super::dsp::{SvFilter, midi_to_hz, soft_saw, triangle};
use super::patterns::{
    WARP_ARP_BRIGHT, WARP_ARP_DARK, WARP_ASCENT, WARP_CHOIR, WARP_PULSE, WARP_SHIMMER, WARP_STYLES,
};
use super::{ModeSends, MusicContext};

/// Warp drive synthesizer: shared octave + fifth shimmer plus one rotating style
/// voice per engage (shimmer, ascending arp, vowel choir, or gated fifths pulse).
pub(super) struct WarpSynth {
    warp_phase_a: f32,
    warp_phase_b: f32,
    warp_engaged: bool,
    pub(super) warp_style: usize,
    warp_step_timer: f32,
    warp_step: usize,
    warp_arp_env: f32,
    warp_arp_hz: f32,
    warp_arp_phase: f32,
    warp_arp_pan: f32,
    warp_voice_phase: [f32; 6],
    warp_lfo: f32,
    warp_gate_phase: f32,
    warp_filter_l: SvFilter,
    warp_filter_r: SvFilter,
}

impl WarpSynth {
    pub(super) fn new() -> Self {
        Self {
            warp_phase_a: 0.0,
            warp_phase_b: 0.0,
            warp_engaged: false,
            warp_style: WARP_SHIMMER,
            warp_step_timer: 0.0,
            warp_step: 0,
            warp_arp_env: 0.0,
            warp_arp_hz: 440.0,
            warp_arp_phase: 0.0,
            warp_arp_pan: 0.0,
            warp_voice_phase: [0.0, 0.17, 0.33, 0.5, 0.67, 0.83],
            warp_lfo: 0.0,
            warp_gate_phase: 0.0,
            warp_filter_l: SvFilter::new(),
            warp_filter_r: SvFilter::new(),
        }
    }

    pub(super) fn process(&mut self, ctx: &mut MusicContext, dt_f: f32, sr: f32) -> ModeSends {
        // 6. Warp: the octave + fifth shimmer is the shared theme; each engage of the
        //    drive also picks a style voice (ascending arp, choir, or gated pulse).
        if ctx.target_warp > 0.3 && !self.warp_engaged {
            self.warp_engaged = true;
            self.warp_style = ctx.pick_other(WARP_STYLES, self.warp_style);
            self.warp_step = 0;
            self.warp_step_timer = 0.0;
        } else if ctx.target_warp < 0.05 && ctx.cur_warp < 0.05 {
            self.warp_engaged = false;
        }
        let mut warp_l = 0.0_f32;
        let mut warp_r = 0.0_f32;
        let mut warp_echo_l = 0.0_f32;
        let mut warp_echo_r = 0.0_f32;
        if ctx.cur_warp > 0.01 {
            let w = ctx.cur_warp;
            let root = ctx.root_midi();
            let w_hz_a = midi_to_hz(root + 24.0);
            let w_hz_b = midi_to_hz(root + 31.0);
            self.warp_phase_a = (self.warp_phase_a + w_hz_a * dt_f) % 1.0;
            self.warp_phase_b = (self.warp_phase_b + w_hz_b * dt_f) % 1.0;
            let sa = (self.warp_phase_a * TAU).sin();
            let sb = (self.warp_phase_b * TAU).sin();
            let core = if self.warp_style == WARP_SHIMMER {
                1.0
            } else {
                0.5
            };
            let g = 0.10 * w * core;
            warp_l = (sa * 0.65 + sb * 0.35) * g;
            warp_r = (sb * 0.65 + sa * 0.35) * g;
            self.warp_lfo = (self.warp_lfo + dt_f * 0.11) % 1.0;
            let sweep = 0.5 + 0.5 * (self.warp_lfo * TAU).sin();
            let minor = ctx.cur_hostility >= 0.45 || ctx.ominous;

            match self.warp_style {
                WARP_ASCENT => {
                    // Rising 16th-note figure, an octave higher at full warp
                    let step_dur = 60.0 / (132.0 * 4.0);
                    self.warp_step_timer += dt_f;
                    if self.warp_step_timer >= step_dur {
                        self.warp_step_timer -= step_dur;
                        let pat = if minor {
                            &WARP_ARP_DARK
                        } else {
                            &WARP_ARP_BRIGHT
                        };
                        let step = self.warp_step % pat.len();
                        self.warp_step = (self.warp_step + 1) % pat.len();
                        let lift = if w > 0.9 { 12.0 } else { 0.0 };
                        self.warp_arp_hz = midi_to_hz(root + pat[step] + lift);
                        self.warp_arp_env = 0.75 + 0.25 * ctx.next_rand();
                        self.warp_arp_pan = if step.is_multiple_of(2) { -0.5 } else { 0.5 };
                    }
                    if self.warp_arp_env > 1e-4 {
                        self.warp_arp_phase = (self.warp_arp_phase + self.warp_arp_hz * dt_f) % 1.0;
                        let tone = (self.warp_arp_phase * TAU).sin() * 0.7
                            + triangle(self.warp_arp_phase) * 0.3;
                        let sig = tone * self.warp_arp_env * 0.06 * w;
                        let pan_r = 0.5 * (1.0 + self.warp_arp_pan);
                        warp_echo_l = sig * (1.0 - pan_r);
                        warp_echo_r = sig * pan_r;
                        self.warp_arp_env *= (-dt_f * 10.0).exp();
                    }
                }
                WARP_CHOIR => {
                    // Three detuned voices through a slowly moving vowel formant
                    let third = if minor { 27.0 } else { 28.0 };
                    let notes = [root + 19.0, root + 24.0, root + third];
                    let mut raw_l = 0.0_f32;
                    let mut raw_r = 0.0_f32;
                    for (i, note) in notes.iter().enumerate() {
                        let hz = midi_to_hz(*note);
                        let pl = &mut self.warp_voice_phase[i * 2];
                        *pl = (*pl + hz * 0.997 * dt_f) % 1.0;
                        raw_l += triangle(*pl);
                        let pr = &mut self.warp_voice_phase[i * 2 + 1];
                        *pr = (*pr + hz * 1.003 * dt_f) % 1.0;
                        raw_r += triangle(*pr);
                    }
                    let formant = 520.0 + 760.0 * sweep + 300.0 * w;
                    let gain = 0.035 * w;
                    warp_l += (self.warp_filter_l.bandpass(raw_l, formant, 1.8, sr) * 1.4
                        + raw_l * 0.2)
                        * gain;
                    warp_r += (self.warp_filter_r.bandpass(raw_r, formant * 1.07, 1.8, sr) * 1.4
                        + raw_r * 0.2)
                        * gain;
                }
                WARP_PULSE => {
                    // Stacked fifths gated on eighth notes, opening up with the drive
                    self.warp_gate_phase = (self.warp_gate_phase + dt_f * 4.0) % 1.0;
                    let gate = (-self.warp_gate_phase * 5.0).exp();
                    let notes = [root + 12.0, root + 19.0, root + 24.0];
                    let mut raw_l = 0.0_f32;
                    let mut raw_r = 0.0_f32;
                    for (i, note) in notes.iter().enumerate() {
                        let hz = midi_to_hz(*note);
                        let pl = &mut self.warp_voice_phase[i * 2];
                        *pl = (*pl + hz * 0.998 * dt_f) % 1.0;
                        raw_l += soft_saw(*pl);
                        let pr = &mut self.warp_voice_phase[i * 2 + 1];
                        *pr = (*pr + hz * 1.002 * dt_f) % 1.0;
                        raw_r += soft_saw(*pr);
                    }
                    let cut = 280.0 + 1700.0 * w * gate + 300.0 * sweep;
                    let gain = 0.045 * w * (0.25 + 0.75 * gate);
                    warp_l += self.warp_filter_l.lowpass(raw_l, cut, 1.3, sr) * gain;
                    warp_r += self.warp_filter_r.lowpass(raw_r, cut * 1.04, 1.3, sr) * gain;
                }
                _ => {}
            }
            warp_l += warp_echo_l;
            warp_r += warp_echo_r;
        }

        ModeSends {
            dry: (warp_l, warp_r),
            granular: (0.0, 0.0),
            delay: (warp_echo_l * 0.8, warp_echo_r * 0.8),
            reverb: (warp_l * 0.90, warp_r * 0.90),
        }
    }
}
