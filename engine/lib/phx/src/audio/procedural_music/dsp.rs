use std::f32::consts::TAU;

/// 2-pole Chamberlin State-Variable Filter (low-pass + band-pass outputs).
pub(super) struct SvFilter {
    low: f32,
    band: f32,
}

impl SvFilter {
    pub(super) fn new() -> Self {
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
    pub(super) fn lowpass(&mut self, input: f32, cutoff_hz: f32, q: f32, sample_rate: f32) -> f32 {
        self.process_lp_bp(input, cutoff_hz, q, sample_rate).0
    }

    #[inline]
    pub(super) fn bandpass(&mut self, input: f32, cutoff_hz: f32, q: f32, sample_rate: f32) -> f32 {
        self.process_lp_bp(input, cutoff_hz, q, sample_rate).1
    }
}

/// Paul Kellet 3-pole pink noise approximation for warm space textures.
pub(super) struct PinkNoise {
    b0: f32,
    b1: f32,
    b2: f32,
}

impl PinkNoise {
    pub(super) fn new() -> Self {
        Self {
            b0: 0.0,
            b1: 0.0,
            b2: 0.0,
        }
    }

    #[inline]
    pub(super) fn process(&mut self, white: f32) -> f32 {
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
pub(super) struct SpaceReverb {
    combs_l: [CombFilter; 4],
    combs_r: [CombFilter; 4],
    allpass_l: [AllpassFilter; 2],
    allpass_r: [AllpassFilter; 2],
}

impl SpaceReverb {
    pub(super) fn new() -> Self {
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
    pub(super) fn process(&mut self, in_l: f32, in_r: f32) -> (f32, f32) {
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

/// Filtered stereo ping-pong tape delay for ambient arpeggios, plucks, and textures.
pub(super) struct PingPongDelay {
    buf_l: Vec<f32>,
    buf_r: Vec<f32>,
    idx_l: usize,
    idx_r: usize,
    lp_l: f32,
    lp_r: f32,
}

impl PingPongDelay {
    pub(super) fn new() -> Self {
        Self {
            buf_l: vec![0.0; 27121], // ~615 ms @ 44.1 kHz
            buf_r: vec![0.0; 39028], // ~885 ms @ 44.1 kHz
            idx_l: 0,
            idx_r: 0,
            lp_l: 0.0,
            lp_r: 0.0,
        }
    }

    #[inline]
    pub(super) fn process(&mut self, in_l: f32, in_r: f32, feedback: f32, damp: f32) -> (f32, f32) {
        let raw_l = self.buf_l[self.idx_l];
        let raw_r = self.buf_r[self.idx_r];
        // One-pole low-pass inside feedback loop so echoes darken and melt into space
        let alpha = (1.0 - damp).clamp(0.08, 0.95);
        self.lp_l += (raw_l - self.lp_l) * alpha;
        self.lp_r += (raw_r - self.lp_r) * alpha;
        self.buf_l[self.idx_l] = (in_l + self.lp_r * feedback).clamp(-4.0, 4.0);
        self.buf_r[self.idx_r] = (in_r + self.lp_l * feedback).clamp(-4.0, 4.0);
        self.idx_l += 1;
        if self.idx_l >= self.buf_l.len() {
            self.idx_l = 0;
        }
        self.idx_r += 1;
        if self.idx_r >= self.buf_r.len() {
            self.idx_r = 0;
        }
        (self.lp_l, self.lp_r)
    }
}

#[derive(Clone, Copy)]
struct Grain {
    active: bool,
    read_pos: f32,
    rate: f32,
    phase: f32,
    inv_dur: f32,
    pan_l: f32,
    pan_r: f32,
    gain: f32,
}

impl Grain {
    fn inactive() -> Self {
        Self {
            active: false,
            read_pos: 0.0,
            rate: 1.0,
            phase: 0.0,
            inv_dur: 1.0,
            pan_l: 0.5,
            pan_r: 0.5,
            gain: 0.0,
        }
    }
}

/// Real-time stereo granular cloud: records ambient synth/arp/texture audio into a
/// ring buffer and plays back overlapping Hann-windowed, pitch-shifted micro-grains
/// (0.5x deep wash, 1x cloud, 1.5x fifth shimmer, 2x crystalline octave sparkle).
pub(super) struct GranularCloud {
    buf_l: Vec<f32>,
    buf_r: Vec<f32>,
    write_idx: usize,
    grains: [Grain; 6],
    spawn_timer: f32,
    next_slot: usize,
}

impl GranularCloud {
    const BUF_LEN: usize = 110_250; // ~2.5 s @ 44.1 kHz

    pub(super) fn new() -> Self {
        Self {
            buf_l: vec![0.0; Self::BUF_LEN],
            buf_r: vec![0.0; Self::BUF_LEN],
            write_idx: 0,
            grains: [Grain::inactive(); 6],
            spawn_timer: 0.35,
            next_slot: 0,
        }
    }

    #[inline]
    fn read_interp(buf: &[f32], pos: f32) -> f32 {
        let len = buf.len();
        let len_f = len as f32;
        let wrapped = pos.rem_euclid(len_f);
        let i0 = (wrapped as usize) % len;
        let i1 = (i0 + 1) % len;
        let frac = wrapped - wrapped.floor();
        buf[i0] * (1.0 - frac) + buf[i1] * frac
    }

    #[inline]
    pub(super) fn process(
        &mut self,
        in_l: f32,
        in_r: f32,
        dt: f32,
        sr: f32,
        r1: f32,
        r2: f32,
        r3: f32,
        r4: f32,
    ) -> (f32, f32) {
        self.buf_l[self.write_idx] = in_l;
        self.buf_r[self.write_idx] = in_r;

        self.spawn_timer -= dt;
        if self.spawn_timer <= 0.0 {
            self.spawn_timer = 0.22 + r1 * 0.34;
            let slot = self.next_slot % self.grains.len();
            self.next_slot = (self.next_slot + 1) % self.grains.len();

            // Pitch rates: deep half-speed wash, unison haze, fifth & octave shimmer
            const RATES: [f32; 5] = [0.5, 1.0, 1.0, 1.5, 2.0];
            let rate = RATES[((r2 * RATES.len() as f32) as usize).min(RATES.len() - 1)];
            let dur = 0.85 + r3 * 1.45;
            // Read 0.20s..2.15s behind write head so forward-pitched grains stay in valid audio
            let delay_samples = (0.20 + r4 * 1.95) * sr;
            let len_f = Self::BUF_LEN as f32;
            let read_pos = (self.write_idx as f32 - delay_samples).rem_euclid(len_f);

            let pan = (r1 * 1.5 - 0.75).clamp(-0.85, 0.85);
            let pan_r = 0.5 * (1.0 + pan);
            let gain = if rate > 1.2 { 0.30 } else { 0.42 };

            self.grains[slot] = Grain {
                active: true,
                read_pos,
                rate,
                phase: 0.0,
                inv_dur: 1.0 / dur,
                pan_l: 1.0 - pan_r,
                pan_r,
                gain,
            };
        }

        let mut out_l = 0.0_f32;
        let mut out_r = 0.0_f32;
        let len_f = Self::BUF_LEN as f32;

        for g in &mut self.grains {
            if !g.active {
                continue;
            }
            let win = 0.5 * (1.0 - (g.phase * TAU).cos()); // smooth Hann window
            let sl = Self::read_interp(&self.buf_l, g.read_pos);
            let sr_s = Self::read_interp(&self.buf_r, g.read_pos);
            let mono = (sl + sr_s) * 0.5 * win * g.gain;
            out_l += mono * g.pan_l;
            out_r += mono * g.pan_r;

            g.read_pos += g.rate;
            if g.read_pos >= len_f {
                g.read_pos -= len_f;
            }
            g.phase += dt * g.inv_dur;
            if g.phase >= 1.0 {
                g.active = false;
            }
        }

        self.write_idx += 1;
        if self.write_idx >= Self::BUF_LEN {
            self.write_idx = 0;
        }
        (out_l, out_r)
    }
}

#[inline]
pub(super) fn midi_to_hz(midi: f32) -> f32 {
    440.0 * 2.0_f32.powf((midi - 69.0) / 12.0)
}

#[inline]
pub(super) fn soft_saw(phase: f32) -> f32 {
    let p = phase * TAU;
    (p.sin() + 0.45 * (2.0 * p).sin() + 0.20 * (3.0 * p).sin()) * 0.65
}

#[inline]
pub(super) fn triangle(phase: f32) -> f32 {
    let x = phase - phase.floor();
    if x < 0.5 {
        4.0 * x - 1.0
    } else {
        3.0 - 4.0 * x
    }
}
