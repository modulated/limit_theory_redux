use std::f32::consts::TAU;

use kira::Frame;
use kira::info::Info;
use kira::sound::{Sound, SoundData};

/// Procedural one-shot UI and combat sound effects synthesized directly on the
/// Kira audio thread (zero asset files, zero heap allocations in `process`).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum SfxKind {
    UiClick,
    UiConfirm,
    UiError,
    ShieldHit,
    HullHit,
    PlayerHitRumble,
    Explosion,
    ExplosionLarge,
    WeaponLaser,
    WeaponCannon,
    WeaponPlasma,
    WeaponRailgun,
    WeaponMissile,
    WarpCharge,
    WarpEngage,
    SonarPing,
}

/// The sonar ping's tone (Hz) `t` seconds in: it starts a little high and
/// settles, as a struck transducer does.
const PING_HZ: f32 = 1215.0;
const PING_GLIDE: f32 = 70.0;
const PING_GLIDE_RATE: f32 = 9.0;

/// The ping's phase (cycles) `t` seconds in: the integral of its glide,
/// worked out directly so the echoes can be the same voice later.
#[inline]
fn ping_phase(t: f32, ratio: f32) -> f32 {
    let glide = PING_GLIDE * (1.0 - (-PING_GLIDE_RATE * t).exp()) / PING_GLIDE_RATE;
    ratio * ((PING_HZ + PING_GLIDE) * t - glide)
}

/// One ping `t` seconds after it sounded (nothing before), `dull` 0 (bright)
/// to 1 (only the fundamental): the tone, a faint detuned twin beating
/// against it, and an inharmonic overtone that gives it its metal.
#[inline]
fn ping_voice(t: f32, dull: f32) -> f32 {
    if t < 0.0 {
        return 0.0;
    }
    let attack = (t / 0.0025).min(1.0);
    let body = (ping_phase(t, 1.0) * TAU).sin() * (-t * 2.1).exp();
    let twin = (ping_phase(t, 1.0035) * TAU).sin() * (-t * 2.4).exp() * 0.35;
    let metal = (ping_phase(t, 2.76) * TAU).sin() * (-t * 7.5).exp() * 0.22 * (1.0 - dull);
    let edge = (ping_phase(t, 5.40) * TAU).sin() * (-t * 22.0).exp() * 0.10 * (1.0 - dull);
    (body + twin + metal + edge) * attack
}

impl SfxKind {
    pub fn from_name(name: &str) -> Option<Self> {
        match name {
            "ui_click" => Some(Self::UiClick),
            "ui_confirm" => Some(Self::UiConfirm),
            "ui_error" => Some(Self::UiError),
            "shield_hit" => Some(Self::ShieldHit),
            "hull_hit" => Some(Self::HullHit),
            "player_hit" => Some(Self::PlayerHitRumble),
            "explosion" => Some(Self::Explosion),
            "explosion_large" => Some(Self::ExplosionLarge),
            "weapon_laser" => Some(Self::WeaponLaser),
            "weapon_cannon" => Some(Self::WeaponCannon),
            "weapon_plasma" => Some(Self::WeaponPlasma),
            "weapon_railgun" => Some(Self::WeaponRailgun),
            "weapon_missile" => Some(Self::WeaponMissile),
            "warp_charge" => Some(Self::WarpCharge),
            "warp_engage" => Some(Self::WarpEngage),
            "sonar_ping" => Some(Self::SonarPing),
            _ => None,
        }
    }

    fn duration(self) -> f32 {
        match self {
            Self::UiClick => 0.03,
            Self::UiConfirm => 0.024,
            Self::UiError => 0.23,
            Self::ShieldHit => 0.08,
            Self::HullHit => 0.13,
            Self::PlayerHitRumble => 0.34,
            Self::Explosion => 2.40,
            Self::ExplosionLarge => 3.85,
            Self::WeaponLaser => 0.11,
            Self::WeaponCannon => 0.30,
            Self::WeaponPlasma => 0.26,
            Self::WeaponRailgun => 0.22,
            Self::WeaponMissile => 0.64,
            Self::WarpCharge => 0.50,
            Self::WarpEngage => 1.30,
            Self::SonarPing => 3.20,
        }
    }

    /// Output bus dynamics & grit profile: `(drive, comp_thresh, comp_ratio, makeup)`.
    /// UI clicks stay crisp with light glue; weapons, impacts, and explosions get
    /// punchy peak compression and warm asymmetric saturation.
    fn bus_profile(self) -> (f32, f32, f32, f32) {
        match self {
            Self::UiClick | Self::UiConfirm | Self::UiError => (1.12, 0.55, 2.0, 1.05),
            Self::WeaponLaser | Self::WeaponMissile => (1.50, 0.28, 3.8, 1.25),
            Self::WeaponCannon | Self::WeaponPlasma | Self::WeaponRailgun => {
                (1.75, 0.25, 4.2, 1.32)
            }
            Self::ShieldHit | Self::HullHit | Self::PlayerHitRumble => (1.75, 0.24, 4.2, 1.30),
            Self::Explosion | Self::ExplosionLarge => (1.85, 0.24, 4.5, 1.35),
            Self::WarpCharge | Self::WarpEngage => (1.38, 0.32, 3.2, 1.18),
            Self::SonarPing => (1.05, 0.55, 2.0, 1.0),
        }
    }
}

pub struct ProceduralSfxData {
    kind: SfxKind,
    volume: f32,
}

impl ProceduralSfxData {
    pub fn new(kind: SfxKind, volume: f32) -> Self {
        Self {
            kind,
            volume: volume.clamp(0.0, 1.5),
        }
    }
}

impl SoundData for ProceduralSfxData {
    type Error = ();
    type Handle = ();

    fn into_sound(self) -> Result<(Box<dyn Sound>, Self::Handle), Self::Error> {
        Ok((
            Box::new(ProceduralSfxSound::new(self.kind, self.volume)),
            (),
        ))
    }
}

struct ProceduralSfxSound {
    kind: SfxKind,
    volume: f32,
    t: f32,
    duration: f32,
    phase_a: f32,
    phase_b: f32,
    lp_state: f32,
    lp_state2: f32,
    lp_state_r: f32,
    lp_state2_r: f32,
    env_state: f32,
    rng: u32,
    rng_r: u32,
}

impl ProceduralSfxSound {
    fn new(kind: SfxKind, volume: f32) -> Self {
        Self {
            kind,
            volume,
            t: 0.0,
            duration: kind.duration(),
            phase_a: 0.0,
            phase_b: 0.0,
            lp_state: 0.0,
            lp_state2: 0.0,
            lp_state_r: 0.0,
            lp_state2_r: 0.0,
            env_state: 0.0,
            rng: 0x51A7_1235,
            rng_r: 0x9E37_79B9,
        }
    }

    #[inline]
    fn white(&mut self) -> f32 {
        let mut x = self.rng;
        x ^= x << 13;
        x ^= x >> 17;
        x ^= x << 5;
        self.rng = if x == 0 { 1 } else { x };
        (self.rng as f32) / (u32::MAX as f32) * 2.0 - 1.0
    }

    #[inline]
    fn white_r(&mut self) -> f32 {
        let mut x = self.rng_r;
        x ^= x << 13;
        x ^= x >> 17;
        x ^= x << 5;
        self.rng_r = if x == 0 { 1 } else { x };
        (self.rng_r as f32) / (u32::MAX as f32) * 2.0 - 1.0
    }

    /// Punchy peak compressor + warm asymmetric soft-clipping distortion bus.
    #[inline]
    fn apply_bus(&mut self, l: f32, r: f32, dt_f: f32) -> Frame {
        let (drive, thresh, ratio, makeup) = self.kind.bus_profile();

        // Fast-attack (2 ms) / snappy-release (65 ms) peak detector
        let peak = l.abs().max(r.abs());
        let coeff = if peak > self.env_state {
            (dt_f / 0.002).min(1.0)
        } else {
            (dt_f / 0.065).min(1.0)
        };
        self.env_state += (peak - self.env_state) * coeff;

        let comp_gain = if self.env_state > thresh {
            let over = self.env_state / thresh;
            over.powf(1.0 / ratio - 1.0)
        } else {
            1.0
        } * makeup;

        #[inline]
        fn saturate(x: f32, drive: f32) -> f32 {
            let d = x * drive;
            // Subtle asymmetric tube/tape curve (zero DC offset at silence)
            if d >= 0.0 {
                (d * 1.12).tanh() / 1.06
            } else {
                (d * 0.94).tanh() / 0.97
            }
        }

        let out_l = (saturate(l * comp_gain, drive) * self.volume).tanh();
        let out_r = (saturate(r * comp_gain, drive) * self.volume).tanh();
        Frame::new(out_l, out_r)
    }

    fn process_sample(&mut self, dt: f64) -> Frame {
        if self.t >= self.duration {
            return Frame::ZERO;
        }
        let dt_f = (dt as f32).clamp(1.0 / 192_000.0, 0.05);
        let t = self.t;
        self.t += dt_f;
        let norm = (t / self.duration).clamp(0.0, 1.0);

        let sig = match self.kind {
            SfxKind::UiClick => {
                // Crisp holographic UI click (1.11 kHz -> 470 Hz blip + snappy transient)
                let env = (1.0 - norm).powi(3) * (t / 0.002).min(1.0);
                let hz = 1110.0 - 640.0 * norm;
                self.phase_a = (self.phase_a + hz * dt_f) % 1.0;
                let click = self.white() * (-t * 240.0).exp() * 0.44;
                ((self.phase_a * TAU).sin() * 0.75 + click) * env * 0.44
            }
            SfxKind::UiConfirm => {
                // Tight percussive micro-detent click + punchy thock + glassy sheen
                let n = self.white();
                self.lp_state += (n - self.lp_state) * (dt_f * 2600.0 * TAU).min(0.85);
                let click = self.lp_state * (-t * 165.0).exp() * 0.60;
                let thock_hz = 480.0 - 80.0 * norm;
                self.phase_a = (self.phase_a + thock_hz * dt_f) % 1.0;
                let thock =
                    (self.phase_a * TAU).sin() * (-t * 120.0).exp() * (t / 0.001).min(1.0) * 0.40;
                // Subtle high glassy harmonic sheen (2040 Hz + 3060 Hz, fast decay)
                self.phase_b = (self.phase_b + 2040.0 * dt_f) % 1.0;
                let sheen_env = (-t * 72.0).exp() * (t / 0.0015).min(1.0);
                let sheen = ((self.phase_b * TAU).sin() * 0.65
                    + (self.phase_b * TAU * 1.5).sin() * 0.35)
                    * sheen_env
                    * 0.22;
                (click + thock + sheen) * 0.60
            }
            SfxKind::UiError => {
                // Tight muted double-thud (195 Hz -> 150 Hz)
                let split = self.duration * 0.45;
                let gap = self.duration * 0.50;
                let pulse = if t < split {
                    (-t * 42.0).exp()
                } else if t >= gap {
                    (-(t - gap) * (42.0 * 0.92)).exp()
                } else {
                    0.0
                };
                let hz = if t < gap { 195.0 } else { 150.0 };
                self.phase_a = (self.phase_a + hz * dt_f) % 1.0;
                let tri = 1.0 - 4.0 * (self.phase_a - 0.5).abs();
                tri * pulse * 0.38
            }
            SfxKind::ShieldHit => {
                // Tight low-resonant shield absorption thump + crackle
                let env = (-t * 8.0).exp() * (t / 0.003).min(1.0);
                let hz = 300.0 - 100.0 * norm;
                self.phase_a = (self.phase_a + hz * dt_f) % 1.0;
                self.phase_b = (self.phase_b + hz * 2.41 * dt_f) % 1.0;
                let fm = (self.phase_b * TAU).sin() * 0.8 * env;
                let shimmer = ((self.phase_a * TAU) + fm).sin();
                let crackle = self.white() * (-t * 45.0).exp() * 0.60;
                (shimmer * 0.7 + crackle) * env * 0.20
            }
            SfxKind::HullHit => {
                // Heavy metallic hull crunch + sub impact thump
                let env = (-t * 12.0).exp();
                let hz = 110.0 - 75.0 * norm;
                self.phase_a = (self.phase_a + hz * dt_f) % 1.0;
                let noise = self.white();
                self.lp_state += (noise - self.lp_state) * (dt_f * 1250.0).min(1.0);
                let thump = (self.phase_a * TAU).sin() * 0.65;
                (thump + self.lp_state * 1.20) * env * 0.50
            }
            SfxKind::PlayerHitRumble => {
                // Deep cabin noise rumble + sub-bass impact thump when taking hits
                let env = (-t * 7.5).exp() * (t / 0.005).min(1.0);
                let sub_hz = 62.0 - 28.0 * norm;
                self.phase_a = (self.phase_a + sub_hz * dt_f) % 1.0;
                let noise = self.white();
                let cut = 260.0 * (1.0 - 0.6 * norm) + 75.0;
                self.lp_state += (noise - self.lp_state) * (dt_f * cut * 2.5).min(1.0);
                let sub = (self.phase_a * TAU).sin() * 0.55;
                (sub + self.lp_state * 1.15) * env * 0.65
            }
            SfxKind::Explosion | SfxKind::ExplosionLarge => {
                let large = matches!(self.kind, SfxKind::ExplosionLarge);
                let tail_fade = (1.0 - ((norm - 0.78) / 0.22).clamp(0.0, 1.0)).powi(2);

                // 1. Sharp reactor-breach crack & mid-punch transient
                let crack_env = (-t * if large { 24.0 } else { 32.0 }).exp() * (t / 0.002).min(1.0);
                let punch_hz = (if large { 155.0 } else { 195.0 }) * (-t * 22.0).exp() + 38.0;
                self.phase_b = (self.phase_b + punch_hz * dt_f) % 1.0;
                let punch = (self.phase_b * TAU).sin() * (-t * 14.0).exp() * 0.55;

                // 2. Deep sub-bass drop & chest-rattling boom (with 2nd harmonic warmth)
                let sub_hz = if large {
                    52.0 * (-t * 2.2).exp() + 22.0
                } else {
                    70.0 * (-t * 3.1).exp() + 26.0
                };
                self.phase_a = (self.phase_a + sub_hz * dt_f) % 1.0;
                let sub_env = (-t * if large { 1.45 } else { 2.15 }).exp() * (t / 0.008).min(1.0);
                let sub_raw = (self.phase_a * TAU).sin()
                    + 0.28 * (self.phase_a * TAU * 2.0).sin() * (-t * 4.0).exp();
                let sub = (sub_raw * 1.35).tanh() * sub_env * if large { 0.95 } else { 0.70 };

                // 3. Stereo 2-pole lowpass rolling rumble roar (billowing plasma & shockwave)
                let nl = self.white();
                let nr = self.white_r();
                let cut = if large {
                    580.0 * (-t * 1.55).exp() + 62.0
                } else {
                    920.0 * (-t * 2.25).exp() + 75.0
                };
                let alpha = (dt_f * cut * TAU).min(0.85);
                self.lp_state += (nl - self.lp_state) * alpha;
                self.lp_state2 += (self.lp_state - self.lp_state2) * alpha;
                self.lp_state_r += (nr - self.lp_state_r) * (alpha * 0.96);
                self.lp_state2_r += (self.lp_state_r - self.lp_state2_r) * (alpha * 0.96);

                let rumble_env =
                    (-t * if large { 0.85 } else { 1.50 }).exp() * (t / 0.014).min(1.0);
                let billow_l = 0.80 + 0.20 * (t * (if large { 4.2 } else { 5.8 }) * TAU).sin();
                let billow_r =
                    0.80 + 0.20 * (t * (if large { 3.7 } else { 5.1 }) * TAU + 1.1).sin();
                let rumble_mix = if large { 0.20 } else { 0.85 };

                // 4. Secondary hull-rending crackle / debris pops in stereo
                let crackle_env = (-t * if large { 2.4 } else { 3.5 }).exp()
                    * ((t - 0.04).max(0.0) / 0.04).min(1.0);
                let crackle_l = (nl - self.lp_state) * crackle_env * 0.22;
                let crackle_r = (nr - self.lp_state_r) * crackle_env * 0.22;

                let crack_mix = if large { 0.15 } else { 0.35 };
                let crack_l = nl * crack_env * crack_mix;
                let crack_r = nr * crack_env * crack_mix;

                let exp_gain = if large { 1.00 } else { 0.85 };
                let left = (sub
                    + punch
                    + crack_l
                    + self.lp_state2 * rumble_mix * rumble_env * billow_l
                    + crackle_l)
                    * tail_fade
                    * exp_gain;
                let right = (sub
                    + punch
                    + crack_r
                    + self.lp_state2_r * rumble_mix * rumble_env * billow_r
                    + crackle_r)
                    * tail_fade
                    * exp_gain;

                return self.apply_bus(left, right, dt_f);
            }
            SfxKind::WeaponLaser => {
                // Snappy energy beam / pulse laser: bright FM chirp + crisp air crackle
                let env = (-t * 7.0).exp() * (t / 0.002).min(1.0);
                let hz = 1920.0 * (-t * 23.0).exp() + 450.0;
                self.phase_a = (self.phase_a + hz * dt_f) % 1.0;
                self.phase_b = (self.phase_b + hz * 1.995 * dt_f) % 1.0;
                let core = (self.phase_a * TAU).sin() * 0.65 + (self.phase_b * TAU).sin() * 0.30;
                let air = self.white() * (-t * 28.0).exp() * 0.46;
                (core + air) * env * 0.36
            }
            SfxKind::WeaponCannon => {
                // Deep autocannon / kinetic boom: heavy low-mid thump + dark filtered blast
                let env = (-t * 10.0).exp() * (t / 0.0015).min(1.0);
                let hz = 85.0 * (-t * 32.0).exp() + 67.0;
                self.phase_a = (self.phase_a + hz * dt_f) % 1.0;
                let n = self.white();
                let cut = 450.0 * (-t * 18.0).exp() + 220.0;
                self.lp_state += (n - self.lp_state) * (dt_f * cut * TAU).min(0.85);
                let thump = (self.phase_a * TAU).sin() * 0.70;
                let snap = n * (-t * 75.0).exp() * 0.10;
                (thump + self.lp_state * 0.75 + snap) * env * 0.55
            }
            SfxKind::WeaponPlasma => {
                // Weighty plasma bolt: deep resonant sweep + dark overdriven sizzle
                let env = (-t * 7.5).exp() * (t / 0.004).min(1.0);
                let hz = 410.0 * (-t * 14.0).exp() + 65.0;
                self.phase_a = (self.phase_a + hz * dt_f) % 1.0;
                self.phase_b = (self.phase_b + (hz * 0.5) * dt_f) % 1.0;
                let n = self.white();
                self.lp_state += (n - self.lp_state) * (dt_f * 400.0 * TAU).min(0.85);
                let tone =
                    ((self.phase_a * TAU).sin() * 0.75 + (self.phase_b * TAU).sin() * 0.60).tanh();
                (tone + self.lp_state * 0.70) * env * 0.38
            }
            SfxKind::WeaponRailgun => {
                // Heavy EM railgun punch: dominant sub-kick + controlled crack & ring
                let env = (-t * 10.5).exp() * (t / 0.001).min(1.0);
                let sub_hz = 90.0 * (-t * 16.0).exp() + 34.0;
                let ring_hz = 820.0 * (-t * 11.0).exp() + 410.0;
                self.phase_a = (self.phase_a + sub_hz * dt_f) % 1.0;
                self.phase_b = (self.phase_b + ring_hz * dt_f) % 1.0;
                let n = self.white();
                let crack = n * (-t * 48.0).exp() * 0.15;
                let kick = (self.phase_a * TAU).sin() * (-t * 10.0).exp() * 1.20;
                let ring = (self.phase_b * TAU).sin() * (-t * 14.0).exp() * 0.15;
                (crack + kick + ring) * env * 0.64
            }
            SfxKind::WeaponMissile => {
                // Missile/torpedo launch: solid tube thump + longer dark rocket exhaust whoosh
                let atk = (t / 0.035).min(1.0);
                let tail = (-t * 3.8).exp();
                let thump_hz = 140.0 * (-t * 24.0).exp() + 42.0;
                self.phase_a = (self.phase_a + thump_hz * dt_f) % 1.0;
                let n = self.white();
                let cut = 480.0 + 850.0 * (t / 0.14).min(1.0) * (-t * 3.5).exp();
                let alpha = (dt_f * cut * TAU).min(0.85);
                self.lp_state += (n - self.lp_state) * alpha;
                self.lp_state2 += (self.lp_state - self.lp_state2) * alpha;
                let thump = (self.phase_a * TAU).sin() * (-t * 22.0).exp() * 0.60;
                (thump + self.lp_state2 * 1.55 * atk * tail) * 0.52
            }
            SfxKind::WarpCharge => {
                // Deep sci-fi warp spool-up: low harmonic fifth + airy swell
                let fade_out = (1.0 - ((norm - 0.82) / 0.18).clamp(0.0, 1.0)).powi(2);
                let env = (t / 0.18).min(1.0) * fade_out;
                let hz = 70.0 + 90.0 * norm * norm;
                self.phase_a = (self.phase_a + hz * dt_f) % 1.0;
                self.phase_b = (self.phase_b + hz * 1.5 * dt_f) % 1.0;
                let n = self.white();
                self.lp_state +=
                    (n - self.lp_state) * (dt_f * (320.0 + 950.0 * norm) * TAU).min(0.85);
                let chord = (self.phase_a * TAU).sin() * 0.55 + (self.phase_b * TAU).sin() * 0.52;
                (chord + self.lp_state * 0.78) * env * 0.24
            }
            SfxKind::SonarPing => {
                // Sonar ping: the struck tone ringing out, a soft low thump
                // under its start, a breath of watery hiss round it, and two
                // returns (duller and quieter each time, off to either side)
                let tail = (1.0 - ((norm - 0.85) / 0.15).clamp(0.0, 1.0)).powi(2);
                let ping = ping_voice(t, 0.0);
                let echo1 = ping_voice(t - 0.42, 0.55) * 0.34;
                let echo2 = ping_voice(t - 0.97, 0.85) * 0.15;

                // The thump: a short 95 Hz body as the transducer fires
                self.phase_a = (self.phase_a + 95.0 * dt_f) % 1.0;
                let thump =
                    (self.phase_a * TAU).sin() * (-t * 38.0).exp() * (t / 0.002).min(1.0) * 0.30;

                // The hiss: noise through two low-passes (a band round the
                // tone), swelling with the ping and the first return
                let nl = self.white();
                let nr = self.white_r();
                let a_hi = (dt_f * 2600.0 * TAU).min(0.85);
                let a_lo = (dt_f * 700.0 * TAU).min(0.85);
                self.lp_state += (nl - self.lp_state) * a_hi;
                self.lp_state2 += (nl - self.lp_state2) * a_lo;
                self.lp_state_r += (nr - self.lp_state_r) * a_hi;
                self.lp_state2_r += (nr - self.lp_state2_r) * a_lo;
                let hiss_env = (-t * 3.0).exp() * 0.06
                    + (-(t - 0.42).max(0.0) * 4.0).exp()
                        * 0.025
                        * if t >= 0.42 { 1.0 } else { 0.0 };
                let hiss_l = (self.lp_state - self.lp_state2) * hiss_env;
                let hiss_r = (self.lp_state_r - self.lp_state2_r) * hiss_env;

                let centre = ping * 0.42 + thump;
                let left = (centre + echo1 * 0.42 * 1.25 + echo2 * 0.42 * 0.75 + hiss_l) * tail;
                let right = (centre + echo1 * 0.42 * 0.75 + echo2 * 0.42 * 1.25 + hiss_r) * tail;
                return self.apply_bus(left, right, dt_f);
            }
            SfxKind::WarpEngage => {
                // Cinematic warp engagement: deep resonant sub-drop + subtle stereo air
                let tail_fade = (1.0 - ((norm - 0.72) / 0.28).clamp(0.0, 1.0)).powi(2);
                let sub_hz = 74.0 * (-t * 4.2).exp() + 34.0;
                self.phase_a = (self.phase_a + sub_hz * dt_f) % 1.0;
                self.phase_b = (self.phase_b + (sub_hz * 2.0) * dt_f) % 1.0;
                let nl = self.white();
                let nr = self.white_r();
                let cut = 2800.0 * (-t * 3.8).exp() + 180.0;
                let alpha = (dt_f * cut * TAU).min(0.85);
                self.lp_state += (nl - self.lp_state) * alpha;
                self.lp_state_r += (nr - self.lp_state_r) * (alpha * 0.94);
                let sub = (self.phase_a * TAU).sin() * (-t * 2.8).exp() * 1.15
                    + (self.phase_b * TAU).sin() * (-t * 5.0).exp() * 0.25;
                let whoosh_env = (-t * 2.6).exp() * (t / 0.015).min(1.0);
                let left = (sub + self.lp_state * 0.10 * whoosh_env) * tail_fade * 0.68;
                let right = (sub + self.lp_state_r * 0.10 * whoosh_env) * tail_fade * 0.68;
                return self.apply_bus(left, right, dt_f);
            }
        };

        self.apply_bus(sig, sig, dt_f)
    }
}

impl Sound for ProceduralSfxSound {
    fn process(&mut self, out: &mut [Frame], dt: f64, _info: &Info) {
        for frame in out.iter_mut() {
            *frame = self.process_sample(dt);
        }
    }

    fn finished(&self) -> bool {
        self.t >= self.duration
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn procedural_sfx_kinds_generate_finite_and_finish() {
        let dt = 1.0 / 44_100.0;
        for name in [
            "ui_click",
            "ui_confirm",
            "ui_error",
            "shield_hit",
            "hull_hit",
            "player_hit",
            "explosion",
            "explosion_large",
            "weapon_laser",
            "weapon_cannon",
            "weapon_plasma",
            "weapon_railgun",
            "weapon_missile",
            "warp_charge",
            "warp_engage",
            "sonar_ping",
        ] {
            let kind = SfxKind::from_name(name).expect("known sfx kind");
            let mut sfx = ProceduralSfxSound::new(kind, 0.8);
            let mut peak = 0.0_f32;
            for _ in 0..44_100 * 5 {
                let f = sfx.process_sample(dt);
                assert!(f.left.is_finite() && f.right.is_finite());
                peak = peak.max(f.left.abs()).max(f.right.abs());
                if sfx.finished() {
                    break;
                }
            }
            assert!(peak > 0.02, "{name} should produce audible output");
            assert!(sfx.finished(), "{name} should finish");
        }
    }
}
