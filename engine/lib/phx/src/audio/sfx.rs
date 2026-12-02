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
            _ => None,
        }
    }

    fn duration(self) -> f32 {
        match self {
            Self::UiClick => 0.045,
            Self::UiConfirm => 0.052,
            Self::UiError => 0.22,
            Self::ShieldHit => 0.18,
            Self::HullHit => 0.22,
            Self::PlayerHitRumble => 0.34,
            Self::Explosion => 1.85,
            Self::ExplosionLarge => 2.75,
            Self::WeaponLaser => 0.22,
            Self::WeaponCannon => 0.16,
            Self::WeaponPlasma => 0.26,
            Self::WeaponRailgun => 0.34,
            Self::WeaponMissile => 0.42,
            Self::WarpCharge => 0.85,
            Self::WarpEngage => 0.95,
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
                // Crisp holographic UI click (soft 1.1 kHz -> 720 Hz blip + micro transient)
                let env = (1.0 - norm).powi(3) * (t / 0.002).min(1.0);
                let hz = 1150.0 - 420.0 * norm;
                self.phase_a = (self.phase_a + hz * dt_f) % 1.0;
                let click = self.white() * (-t * 240.0).exp() * 0.25;
                ((self.phase_a * TAU).sin() * 0.75 + click) * env * 0.35
            }
            SfxKind::UiConfirm => {
                // Crisp percussive micro-detent click + subtle high glassy chime sheen
                let n = self.white();
                self.lp_state += (n - self.lp_state) * (dt_f * 1900.0 * TAU).min(0.85);
                let click = self.lp_state * (-t * 165.0).exp() * 0.90;
                let thock_hz = 220.0 - 80.0 * norm;
                self.phase_a = (self.phase_a + thock_hz * dt_f) % 1.0;
                let thock =
                    (self.phase_a * TAU).sin() * (-t * 120.0).exp() * (t / 0.001).min(1.0) * 0.32;
                // Subtle high glassy harmonic sheen (1860 Hz + 2790 Hz, fast decay)
                self.phase_b = (self.phase_b + 1860.0 * dt_f) % 1.0;
                let sheen_env = (-t * 72.0).exp() * (t / 0.0015).min(1.0);
                let sheen = ((self.phase_b * TAU).sin() * 0.65
                    + (self.phase_b * TAU * 1.5).sin() * 0.35)
                    * sheen_env
                    * 0.24;
                (click + thock + sheen) * 0.54
            }
            SfxKind::UiError => {
                // Low muted double-thud (195 Hz -> 145 Hz)
                let pulse = if t < 0.09 {
                    (-t * 26.0).exp()
                } else if t >= 0.11 {
                    (-(t - 0.11) * 24.0).exp()
                } else {
                    0.0
                };
                let hz = if t < 0.10 { 195.0 } else { 145.0 };
                self.phase_a = (self.phase_a + hz * dt_f) % 1.0;
                let tri = 1.0 - 4.0 * (self.phase_a - 0.5).abs();
                tri * pulse * 0.38
            }
            SfxKind::ShieldHit => {
                // Resonant crystalline shield absorption zap
                let env = (-t * 18.0).exp() * (t / 0.003).min(1.0);
                let hz = 920.0 - 540.0 * norm;
                self.phase_a = (self.phase_a + hz * dt_f) % 1.0;
                self.phase_b = (self.phase_b + hz * 2.41 * dt_f) % 1.0;
                let fm = (self.phase_b * TAU).sin() * 1.4 * env;
                let shimmer = ((self.phase_a * TAU) + fm).sin();
                let crackle = self.white() * (-t * 45.0).exp() * 0.35;
                (shimmer * 0.7 + crackle) * env * 0.42
            }
            SfxKind::HullHit => {
                // Heavy metallic hull crunch + sub impact thump
                let env = (-t * 14.0).exp();
                let hz = 125.0 - 75.0 * norm;
                self.phase_a = (self.phase_a + hz * dt_f) % 1.0;
                let noise = self.white();
                self.lp_state += (noise - self.lp_state) * (dt_f * 900.0).min(1.0);
                let thump = (self.phase_a * TAU).sin() * 0.65;
                (thump + self.lp_state * 0.85) * env * 0.50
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

                // 1. Sharp reactor-breach crack & mid-punch transient (first ~55 ms)
                let crack_env = (-t * if large { 24.0 } else { 32.0 }).exp() * (t / 0.002).min(1.0);
                let punch_hz = (if large { 155.0 } else { 195.0 }) * (-t * 22.0).exp() + 38.0;
                self.phase_b = (self.phase_b + punch_hz * dt_f) % 1.0;
                let punch = (self.phase_b * TAU).sin() * (-t * 14.0).exp() * 0.55;

                // 2. Deep sub-bass drop & chest-rattling boom (with 2nd harmonic warmth)
                let sub_hz = if large {
                    76.0 * (-t * 2.2).exp() + 22.0
                } else {
                    92.0 * (-t * 3.1).exp() + 26.0
                };
                self.phase_a = (self.phase_a + sub_hz * dt_f) % 1.0;
                let sub_env = (-t * if large { 1.45 } else { 2.15 }).exp() * (t / 0.008).min(1.0);
                let sub_raw = (self.phase_a * TAU).sin()
                    + 0.28 * (self.phase_a * TAU * 2.0).sin() * (-t * 4.0).exp();
                let sub = (sub_raw * 1.35).tanh() * sub_env * if large { 0.82 } else { 0.72 };

                // 3. Stereo 2-pole lowpass rolling rumble roar (billowing plasma & shockwave)
                let nl = self.white();
                let nr = self.white_r();
                let cut = if large {
                    580.0 * (-t * 1.55).exp() + 62.0
                } else {
                    720.0 * (-t * 2.25).exp() + 75.0
                };
                let alpha = (dt_f * cut * TAU).min(0.85);
                self.lp_state += (nl - self.lp_state) * alpha;
                self.lp_state2 += (self.lp_state - self.lp_state2) * alpha;
                self.lp_state_r += (nr - self.lp_state_r) * (alpha * 0.96);
                self.lp_state2_r += (self.lp_state_r - self.lp_state2_r) * (alpha * 0.96);

                let rumble_env =
                    (-t * if large { 1.15 } else { 1.75 }).exp() * (t / 0.014).min(1.0);
                let billow_l = 0.80 + 0.20 * (t * (if large { 4.2 } else { 5.8 }) * TAU).sin();
                let billow_r =
                    0.80 + 0.20 * (t * (if large { 3.7 } else { 5.1 }) * TAU + 1.1).sin();

                // 4. Secondary hull-rending crackle / debris pops in stereo
                let crackle_env = (-t * if large { 2.4 } else { 3.5 }).exp()
                    * ((t - 0.04).max(0.0) / 0.04).min(1.0);
                let crackle_l = (nl - self.lp_state) * crackle_env * 0.22;
                let crackle_r = (nr - self.lp_state_r) * crackle_env * 0.22;

                let crack_l = nl * crack_env * 0.50;
                let crack_r = nr * crack_env * 0.50;

                let left = (sub
                    + punch
                    + crack_l
                    + self.lp_state2 * 1.95 * rumble_env * billow_l
                    + crackle_l)
                    * tail_fade
                    * 0.85;
                let right = (sub
                    + punch
                    + crack_r
                    + self.lp_state2_r * 1.95 * rumble_env * billow_r
                    + crackle_r)
                    * tail_fade
                    * 0.85;

                return Frame::new((left * self.volume).tanh(), (right * self.volume).tanh());
            }
            SfxKind::WeaponLaser => {
                // Crisp energy beam / pulse laser: fast FM chirp + harmonic shimmer
                let env = (-t * 14.0).exp() * (t / 0.002).min(1.0);
                let hz = 1320.0 * (-t * 22.0).exp() + 310.0;
                self.phase_a = (self.phase_a + hz * dt_f) % 1.0;
                self.phase_b = (self.phase_b + hz * 1.995 * dt_f) % 1.0;
                let core = (self.phase_a * TAU).sin() * 0.65 + (self.phase_b * TAU).sin() * 0.30;
                let air = self.white() * (-t * 28.0).exp() * 0.25;
                (core + air) * env * 0.42
            }
            SfxKind::WeaponCannon => {
                // Punchy autocannon / kinetic bark: breech snap + low-mid thump + filtered blast
                let env = (-t * 20.0).exp() * (t / 0.0015).min(1.0);
                let hz = 185.0 * (-t * 32.0).exp() + 56.0;
                self.phase_a = (self.phase_a + hz * dt_f) % 1.0;
                let n = self.white();
                let cut = 1400.0 * (-t * 18.0).exp() + 220.0;
                self.lp_state += (n - self.lp_state) * (dt_f * cut * TAU).min(0.85);
                let thump = (self.phase_a * TAU).sin() * 0.70;
                let snap = n * (-t * 75.0).exp() * 0.50;
                (thump + self.lp_state * 0.95 + snap) * env * 0.55
            }
            SfxKind::WeaponPlasma => {
                // Weighty plasma bolt: resonant downward sweep + gritty overdriven sizzle
                let env = (-t * 10.5).exp() * (t / 0.004).min(1.0);
                let hz = 520.0 * (-t * 14.0).exp() + 115.0;
                self.phase_a = (self.phase_a + hz * dt_f) % 1.0;
                self.phase_b = (self.phase_b + (hz * 0.5) * dt_f) % 1.0;
                let n = self.white();
                self.lp_state += (n - self.lp_state) * (dt_f * 900.0 * TAU).min(0.85);
                let tone =
                    ((self.phase_a * TAU).sin() * 0.75 + (self.phase_b * TAU).sin() * 0.45).tanh();
                (tone + self.lp_state * 0.45) * env * 0.52
            }
            SfxKind::WeaponRailgun => {
                // Hyper-velocity electromagnetic crack: supersonic snap + metallic ring + sub-kick
                let env = (-t * 8.5).exp() * (t / 0.001).min(1.0);
                let sub_hz = 125.0 * (-t * 16.0).exp() + 34.0;
                let ring_hz = 1780.0 * (-t * 11.0).exp() + 410.0;
                self.phase_a = (self.phase_a + sub_hz * dt_f) % 1.0;
                self.phase_b = (self.phase_b + ring_hz * dt_f) % 1.0;
                let n = self.white();
                let crack = n * (-t * 48.0).exp() * 0.85;
                let kick = (self.phase_a * TAU).sin() * (-t * 10.0).exp() * 0.75;
                let ring = (self.phase_b * TAU).sin() * (-t * 14.0).exp() * 0.35;
                (crack + kick + ring) * env * 0.62
            }
            SfxKind::WeaponMissile => {
                // Missile/torpedo launch: pneumatic tube thump + filtered rocket exhaust whoosh
                let atk = (t / 0.035).min(1.0);
                let tail = (-t * 5.2).exp();
                let thump_hz = 110.0 * (-t * 24.0).exp() + 42.0;
                self.phase_a = (self.phase_a + thump_hz * dt_f) % 1.0;
                let n = self.white();
                let cut = 480.0 + 1650.0 * (t / 0.14).min(1.0) * (-t * 3.5).exp();
                let alpha = (dt_f * cut * TAU).min(0.85);
                self.lp_state += (n - self.lp_state) * alpha;
                self.lp_state2 += (self.lp_state - self.lp_state2) * alpha;
                let thump = (self.phase_a * TAU).sin() * (-t * 22.0).exp() * 0.55;
                (thump + self.lp_state2 * 1.45 * atk * tail) * 0.55
            }
            SfxKind::WarpCharge => {
                // Smooth sci-fi warp spool-up: rising harmonic fifth + shimmering air swell
                let fade_out = (1.0 - ((norm - 0.82) / 0.18).clamp(0.0, 1.0)).powi(2);
                let env = (t / 0.18).min(1.0) * fade_out;
                let hz = 108.0 + 225.0 * norm * norm;
                self.phase_a = (self.phase_a + hz * dt_f) % 1.0;
                self.phase_b = (self.phase_b + hz * 1.5 * dt_f) % 1.0;
                let n = self.white();
                self.lp_state +=
                    (n - self.lp_state) * (dt_f * (320.0 + 950.0 * norm) * TAU).min(0.85);
                let chord = (self.phase_a * TAU).sin() * 0.55 + (self.phase_b * TAU).sin() * 0.30;
                (chord + self.lp_state * 0.35) * env * 0.48
            }
            SfxKind::WarpEngage => {
                // Cinematic warp engagement: resonant whoosh + deep sub-drop + stereo shimmer
                let tail_fade = (1.0 - ((norm - 0.72) / 0.28).clamp(0.0, 1.0)).powi(2);
                let sub_hz = 138.0 * (-t * 4.2).exp() + 34.0;
                self.phase_a = (self.phase_a + sub_hz * dt_f) % 1.0;
                self.phase_b = (self.phase_b + (sub_hz * 2.0) * dt_f) % 1.0;
                let nl = self.white();
                let nr = self.white_r();
                let cut = 1800.0 * (-t * 3.8).exp() + 180.0;
                let alpha = (dt_f * cut * TAU).min(0.85);
                self.lp_state += (nl - self.lp_state) * alpha;
                self.lp_state_r += (nr - self.lp_state_r) * (alpha * 0.94);
                let sub = (self.phase_a * TAU).sin() * (-t * 2.8).exp() * 0.72
                    + (self.phase_b * TAU).sin() * (-t * 5.0).exp() * 0.25;
                let whoosh_env = (-t * 2.6).exp() * (t / 0.015).min(1.0);
                let left = (sub + self.lp_state * 0.90 * whoosh_env) * tail_fade * 0.68;
                let right = (sub + self.lp_state_r * 0.90 * whoosh_env) * tail_fade * 0.68;
                return Frame::new((left * self.volume).tanh(), (right * self.volume).tanh());
            }
        };

        let out = (sig * self.volume).tanh();
        Frame::new(out, out)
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
        ] {
            let kind = SfxKind::from_name(name).expect("known sfx kind");
            let mut sfx = ProceduralSfxSound::new(kind, 0.8);
            let mut peak = 0.0_f32;
            for _ in 0..44_100 * 4 {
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
