//! Building blocks for the procedural sound effects: noise, filters, struck
//! resonators, a reverb and the distance and stereo placing. Everything here
//! works sample by sample with the step `dt` it is given, so it holds at any
//! output rate; buffers are allocated when a sound is made (on the game
//! thread), never while it plays.

use std::f32::consts::{PI, TAU};

/// The longest step a delay is sized for: 1/22050 s. Delays are allocated for
/// rates down to this, so they are long enough at any output rate.
const MAX_RATE: f32 = 96_000.0;

/// Seeded noise (xorshift): each sound gets its own, so no two shots are the
/// same.
#[derive(Clone, Copy)]
pub struct Rng(u32);

impl Rng {
    pub fn new(seed: u32) -> Self {
        let s = seed.wrapping_mul(0x9E37_79B9) ^ 0x5151_A7A7;
        let mut rng = Self(if s == 0 { 1 } else { s });
        // A few turns so close seeds part ways
        for _ in 0..4 {
            rng.next_u32();
        }
        rng
    }

    #[inline]
    pub fn next_u32(&mut self) -> u32 {
        let mut x = self.0;
        x ^= x << 13;
        x ^= x >> 17;
        x ^= x << 5;
        self.0 = x;
        x
    }

    /// 0..1
    #[inline]
    pub fn unit(&mut self) -> f32 {
        (self.next_u32() >> 8) as f32 / (1u32 << 24) as f32
    }

    /// -1..1
    #[inline]
    pub fn white(&mut self) -> f32 {
        self.unit() * 2.0 - 1.0
    }

    /// a..b
    #[inline]
    pub fn range(&mut self, a: f32, b: f32) -> f32 {
        a + (b - a) * self.unit()
    }
}

/// One-pole low-pass (6 dB/oct): smoothing, darkening, slow noise.
#[derive(Clone, Copy, Default)]
pub struct OnePole {
    z: f32,
}

impl OnePole {
    #[inline]
    pub fn lp(&mut self, x: f32, hz: f32, dt: f32) -> f32 {
        let a = 1.0 - (-TAU * hz.max(1.0) * dt).exp();
        self.z += (x - self.z) * a;
        self.z
    }
}

/// Outputs of the state-variable filter.
#[derive(Clone, Copy)]
pub struct SvfOut {
    pub lp: f32,
    pub bp: f32,
    pub hp: f32,
}

/// State-variable filter (trapezoidal, stable while it sweeps): low-, band-
/// and high-pass at once, with resonance.
#[derive(Clone, Copy, Default)]
pub struct Svf {
    ic1: f32,
    ic2: f32,
}

impl Svf {
    #[inline]
    pub fn run(&mut self, x: f32, hz: f32, q: f32, dt: f32) -> SvfOut {
        let fc = hz.clamp(10.0, 0.45 / dt);
        let g = (PI * fc * dt).tan();
        let k = 1.0 / q.max(0.05);
        let a1 = 1.0 / (1.0 + g * (g + k));
        let a2 = g * a1;
        let a3 = g * a2;
        let v3 = x - self.ic2;
        let v1 = a1 * self.ic1 + a2 * v3;
        let v2 = self.ic2 + a2 * self.ic1 + a3 * v3;
        self.ic1 = 2.0 * v1 - self.ic1;
        self.ic2 = 2.0 * v2 - self.ic2;
        SvfOut {
            lp: v2,
            bp: v1,
            hp: x - k * v1 - v2,
        }
    }
}

/// A struck resonance (two-pole): one mode of a piece of metal, a coil, a
/// hull plate. Tuned with `tune`, set ringing with `strike`.
#[derive(Clone, Copy, Default)]
pub struct Mode {
    y1: f32,
    y2: f32,
    hz: f32,
    t60: f32,
    kick: f32,
}

impl Mode {
    pub fn tune(&mut self, hz: f32, t60: f32) {
        self.hz = hz;
        self.t60 = t60.max(0.005);
    }

    pub fn strike(&mut self, amount: f32) {
        self.kick += amount;
    }

    #[inline]
    pub fn run(&mut self, x: f32, dt: f32) -> f32 {
        if self.hz <= 0.0 || self.hz >= 0.45 / dt {
            return 0.0;
        }
        let r = (-6.908 * dt / self.t60).exp();
        let w = TAU * self.hz * dt;
        // Input scaled so a strike rings at about its size, at any rate
        let input = (x + self.kick) * w.sin();
        self.kick = 0.0;
        let y = 2.0 * r * w.cos() * self.y1 - r * r * self.y2 + input;
        self.y2 = self.y1;
        self.y1 = y;
        y
    }
}

/// A bank of struck modes: a body that rings when hit.
pub struct Body<const N: usize> {
    pub modes: [Mode; N],
    pub gains: [f32; N],
}

impl<const N: usize> Body<N> {
    pub fn new() -> Self {
        Self {
            modes: [Mode::default(); N],
            gains: [0.0; N],
        }
    }

    /// Tune it to `base` Hz times each ratio, each ringing `t60` s times its
    /// share (higher modes die sooner), with a little of `rng` in each so no
    /// two bodies are alike.
    pub fn tune(&mut self, base: f32, ratios: [f32; N], t60: f32, rng: &mut Rng) {
        for i in 0..N {
            let hz = base * ratios[i] * rng.range(0.97, 1.03);
            self.modes[i].tune(hz, t60 / (1.0 + i as f32 * 0.6));
            self.gains[i] = 1.0 / (1.0 + i as f32 * 0.5);
        }
    }

    pub fn strike(&mut self, amount: f32) {
        for m in &mut self.modes {
            m.strike(amount);
        }
    }

    #[inline]
    pub fn run(&mut self, x: f32, dt: f32) -> f32 {
        let mut y = 0.0;
        for i in 0..N {
            y += self.modes[i].run(x, dt) * self.gains[i];
        }
        y
    }
}

/// A delay line read at a fractional, moving position.
pub struct Delay {
    buf: Vec<f32>,
    pos: usize,
}

impl Delay {
    pub fn new(max_seconds: f32) -> Self {
        let len = (max_seconds * MAX_RATE) as usize + 4;
        Self {
            buf: vec![0.0; len],
            pos: 0,
        }
    }

    #[inline]
    pub fn read(&self, samples: f32) -> f32 {
        let len = self.buf.len();
        let d = samples.clamp(1.0, (len - 2) as f32);
        let i = d as usize;
        let frac = d - i as f32;
        let a = self.buf[(self.pos + len - i) % len];
        let b = self.buf[(self.pos + len - i - 1) % len];
        a + (b - a) * frac
    }

    #[inline]
    pub fn write(&mut self, x: f32) {
        self.pos = (self.pos + 1) % self.buf.len();
        self.buf[self.pos] = x;
    }
}

/// A diffusing all-pass: smears a click into a cloud without colouring it.
pub struct AllPass {
    line: Delay,
    seconds: f32,
    gain: f32,
}

impl AllPass {
    pub fn new(seconds: f32, gain: f32) -> Self {
        Self {
            line: Delay::new(seconds),
            seconds,
            gain,
        }
    }

    #[inline]
    pub fn run(&mut self, x: f32, dt: f32) -> f32 {
        let d = self.line.read(self.seconds / dt);
        let v = x + self.gain * d;
        self.line.write(v);
        d - self.gain * v
    }
}

/// Reverb: diffusers into a feedback network of four delays (mixed by a
/// Hadamard matrix, darkened in the loop, their lengths drifting slightly so
/// the tail shimmers instead of ringing). `size` scales the delays (room to
/// hangar), `t60` is how long the tail takes to die away, `damp_hz` how dark
/// it gets.
pub struct Reverb {
    diffusers: [AllPass; 3],
    lines: [Delay; 4],
    seconds: [f32; 4],
    damp: [OnePole; 4],
    feedback: f32,
    damp_hz: f32,
    lfo: f32,
}

impl Reverb {
    pub fn new(size: f32, t60: f32, damp_hz: f32) -> Self {
        let base = [0.0297, 0.0371, 0.0411, 0.0437];
        let seconds = base.map(|s| s * size);
        let mean = seconds.iter().sum::<f32>() / 4.0;
        Self {
            diffusers: [
                AllPass::new(0.0047, 0.7),
                AllPass::new(0.0071, 0.65),
                AllPass::new(0.0113, 0.6),
            ],
            lines: seconds.map(|s| Delay::new(s + 0.003)),
            seconds,
            damp: [OnePole::default(); 4],
            feedback: 10f32.powf(-3.0 * mean / t60.max(0.05)),
            damp_hz,
            lfo: 0.0,
        }
    }

    /// One stereo frame of the wet signal for a mono input.
    #[inline]
    pub fn run(&mut self, x: f32, dt: f32) -> (f32, f32) {
        let mut d = x;
        for ap in &mut self.diffusers {
            d = ap.run(d, dt);
        }
        self.lfo = (self.lfo + 0.37 * dt) % 1.0;
        let wobble = (self.lfo * TAU).sin();
        let mut taps = [0.0; 4];
        for i in 0..4 {
            // Each line drifts by up to ~0.6 ms, out of step with the others
            let drift = 0.0006 * if i % 2 == 0 { wobble } else { -wobble };
            taps[i] = self.lines[i].read((self.seconds[i] + drift) / dt);
        }
        let h = [
            taps[0] + taps[1] + taps[2] + taps[3],
            taps[0] - taps[1] + taps[2] - taps[3],
            taps[0] + taps[1] - taps[2] - taps[3],
            taps[0] - taps[1] - taps[2] + taps[3],
        ];
        for i in 0..4 {
            let back = self.damp[i].lp(h[i] * 0.5 * self.feedback, self.damp_hz, dt);
            self.lines[i].write(d + back);
        }
        (taps[0] + taps[2] * 0.7, taps[1] + taps[3] * 0.7)
    }
}

/// Where a sound is heard from: far sounds lose their top and transient and
/// are more room than source; `pan` places it left (-1) to right (1).
pub struct Placing {
    lp1: OnePole,
    lp2: OnePole,
    lp1_r: OnePole,
    lp2_r: OnePole,
    cutoff: f32,
    gain_l: f32,
    gain_r: f32,
    pub wet: f32,
}

impl Placing {
    /// `distance` 0 (at the listener) to 1 (as far as it is heard),
    /// `wet` the share of reverb up close.
    pub fn new(distance: f32, pan: f32, wet: f32) -> Self {
        let d = distance.clamp(0.0, 1.0);
        let near = 1.0 - d;
        let angle = (pan.clamp(-1.0, 1.0) * 0.8 + 1.0) * PI * 0.25;
        Self {
            lp1: OnePole::default(),
            lp2: OnePole::default(),
            lp1_r: OnePole::default(),
            lp2_r: OnePole::default(),
            cutoff: 450.0 + 17_500.0 * near * near * near,
            gain_l: (angle.cos() * 1.414).min(1.0),
            gain_r: (angle.sin() * 1.414).min(1.0),
            wet: wet + 0.45 * d,
        }
    }

    /// The source through the distance filter, placed.
    #[inline]
    pub fn place(&mut self, x: f32, dt: f32) -> (f32, f32) {
        let y = self
            .lp2
            .lp(self.lp1.lp(x, self.cutoff, dt), self.cutoff, dt);
        (y * self.gain_l, y * self.gain_r)
    }

    /// A stereo source (debris to either side) through the same filter.
    #[inline]
    pub fn place_stereo(&mut self, l: f32, r: f32, dt: f32) -> (f32, f32) {
        let c = self.cutoff;
        let yl = self.lp2.lp(self.lp1.lp(l, c, dt), c, dt);
        let yr = self.lp2_r.lp(self.lp1_r.lp(r, c, dt), c, dt);
        (yl * self.gain_l, yr * self.gain_r)
    }
}

/// Smooth saturation for the louder sounds' bodies.
#[inline]
pub fn drive(x: f32, amount: f32) -> f32 {
    (x * amount).tanh() / amount.tanh()
}

/// The final stage: volume, then a soft limit so stacked sounds round off
/// instead of clipping.
#[inline]
pub fn limit(x: f32, volume: f32) -> f32 {
    let y = x * volume;
    // Close to linear below about half scale, never past full scale
    y / (1.0 + y.abs().powf(2.5)).powf(0.4)
}

/// A rise of `attack` seconds then an exponential fall at `rate` per second.
#[inline]
pub fn ad(t: f32, attack: f32, rate: f32) -> f32 {
    if t < 0.0 {
        return 0.0;
    }
    (t / attack.max(1e-5)).min(1.0) * (-t * rate).exp()
}

/// A fade to silence over the last `share` of `duration`.
#[inline]
pub fn tail_fade(t: f32, duration: f32, share: f32) -> f32 {
    let start = duration * (1.0 - share);
    if t <= start {
        1.0
    } else {
        let x = ((t - start) / (duration - start)).clamp(0.0, 1.0);
        (1.0 - x) * (1.0 - x)
    }
}

/// Write a sound out as a WAV file (16-bit stereo), to listen to.
#[cfg(test)]
pub fn write_wav(
    path: &std::path::Path,
    rate: u32,
    frames: impl ExactSizeIterator<Item = (f32, f32)>,
) {
    let data_len = (frames.len() * 4) as u32;
    let mut bytes = Vec::with_capacity(44 + data_len as usize);
    bytes.extend_from_slice(b"RIFF");
    bytes.extend_from_slice(&(36 + data_len).to_le_bytes());
    bytes.extend_from_slice(b"WAVEfmt ");
    bytes.extend_from_slice(&16u32.to_le_bytes());
    bytes.extend_from_slice(&1u16.to_le_bytes()); // PCM
    bytes.extend_from_slice(&2u16.to_le_bytes()); // stereo
    bytes.extend_from_slice(&rate.to_le_bytes());
    bytes.extend_from_slice(&(rate * 4).to_le_bytes());
    bytes.extend_from_slice(&4u16.to_le_bytes());
    bytes.extend_from_slice(&16u16.to_le_bytes());
    bytes.extend_from_slice(b"data");
    bytes.extend_from_slice(&data_len.to_le_bytes());
    for (l, r) in frames {
        for v in [l, r] {
            bytes.extend_from_slice(&((v.clamp(-1.0, 1.0) * 32767.0) as i16).to_le_bytes());
        }
    }
    std::fs::write(path, bytes).expect("written");
}
