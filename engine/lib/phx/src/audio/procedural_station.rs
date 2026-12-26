use std::f32::consts::TAU;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, AtomicU32, Ordering};

use kira::Frame;
use kira::info::Info;
use kira::sound::{Sound, SoundData};

use super::dsp::{Body, OnePole, Reverb, Rng, Svf, limit};

/// The kind of station whose inside is heard while docked.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum StationPlace {
    TradeHub,
    Shipyard,
    Refinery,
    Outpost,
    Hideout,
}

impl StationPlace {
    /// By the station's archetype; one with no sound of its own is an outpost.
    pub fn from_name(name: &str) -> Self {
        match name {
            "tradeHub" => Self::TradeHub,
            "shipyard" => Self::Shipyard,
            "refinery" => Self::Refinery,
            "hideout" => Self::Hideout,
            _ => Self::Outpost,
        }
    }

    fn makeup(self) -> Makeup {
        match self {
            // A great hall: many voices, craft going by, now and then a tone
            // before an announcement
            Self::TradeHub => Makeup {
                air: (420.0, 0.050),
                roar: 0.0,
                fan: (0.0, 0.0),
                voices: (VOICES, 0.60, 2100.0),
                clank: Often(9.0, 26.0, 0.10),
                clank_hz: (190.0, 420.0),
                spray: Often(0.0, 0.0, 0.0),
                sparks: false,
                pass: Often(9.0, 22.0, 0.17),
                tone: Often(28.0, 60.0, 0.055),
                tones: Tones::Announce,
                room: (2.3, 3.4, 3200.0),
            },
            // Welding, plates struck, a crane under way
            Self::Shipyard => Makeup {
                air: (260.0, 0.055),
                roar: 0.0,
                fan: (0.0, 0.0),
                voices: (2, 0.12, 1200.0),
                clank: Often(1.6, 8.0, 0.30),
                clank_hz: (130.0, 520.0),
                spray: Often(3.0, 11.0, 0.050),
                sparks: true,
                pass: Often(12.0, 30.0, 0.15),
                tone: Often(0.0, 0.0, 0.0),
                tones: Tones::Announce,
                room: (2.6, 4.2, 2600.0),
            },
            // The furnace under everything, steam let go
            Self::Refinery => Makeup {
                air: (180.0, 0.060),
                roar: 0.17,
                fan: (0.0, 0.0),
                voices: (0, 0.0, 1000.0),
                clank: Often(6.0, 19.0, 0.20),
                clank_hz: (70.0, 210.0),
                spray: Often(6.0, 17.0, 0.060),
                sparks: false,
                pass: Often(0.0, 0.0, 0.0),
                tone: Often(0.0, 0.0, 0.0),
                tones: Tones::Announce,
                room: (2.0, 2.6, 1900.0),
            },
            // One fan, the hull settling, a set left on
            Self::Outpost => Makeup {
                air: (520.0, 0.040),
                roar: 0.0,
                fan: (57.0, 0.085),
                voices: (0, 0.0, 1000.0),
                clank: Often(8.0, 24.0, 0.13),
                clank_hz: (60.0, 150.0),
                spray: Often(0.0, 0.0, 0.0),
                sparks: false,
                pass: Often(25.0, 55.0, 0.11),
                tone: Often(7.0, 20.0, 0.022),
                tones: Tones::Set,
                room: (0.8, 0.9, 2800.0),
            },
            // Water finding its way through rock, low talk, a bad generator
            Self::Hideout => Makeup {
                air: (230.0, 0.050),
                roar: 0.0,
                fan: (41.0, 0.075),
                voices: (4, 0.34, 1300.0),
                clank: Often(13.0, 34.0, 0.10),
                clank_hz: (240.0, 700.0),
                spray: Often(0.0, 0.0, 0.0),
                sparks: false,
                pass: Often(0.0, 0.0, 0.0),
                tone: Often(1.2, 7.0, 0.075),
                tones: Tones::Drip,
                room: (2.4, 3.8, 3600.0),
            },
        }
    }
}

/// Something that happens now and then: again after between the first and the
/// second number of seconds, this loud (0: never).
#[derive(Clone, Copy)]
struct Often(f32, f32, f32);

impl Often {
    fn wait(self, rng: &mut Rng) -> f32 {
        if self.2 > 0.0 {
            rng.range(self.0, self.1)
        } else {
            f32::INFINITY
        }
    }
}

#[derive(Clone, Copy, PartialEq)]
enum Tones {
    /// Two soft notes, the second lower
    Announce,
    /// A short run of quick ones: a set receiving
    Set,
    /// A drop falling into water
    Drip,
}

/// What a place sounds of.
struct Makeup {
    /// Air moving: how bright (Hz), how loud
    air: (f32, f32),
    /// Fire: how loud
    roar: f32,
    /// A fan or a generator: its Hz, how loud
    fan: (f32, f32),
    /// People talking: how many, how loud, how muffled (Hz)
    voices: (usize, f32, f32),
    clank: Often,
    clank_hz: (f32, f32),
    /// Steam, or with `sparks` a welder at work
    spray: Often,
    sparks: bool,
    /// Something large going by
    pass: Often,
    tone: Often,
    tones: Tones,
    /// The room: size, seconds its echo lasts, how dark it is (Hz)
    room: (f32, f32, f32),
}

/// Shared between the game's thread and the audio thread.
pub struct StationParams {
    volume: AtomicU32,
    stopped: AtomicBool,
}

impl StationParams {
    pub fn set_volume(&self, v: f32) {
        let v = if v.is_finite() {
            v.clamp(0.0, 1.5)
        } else {
            0.0
        };
        self.volume.store(v.to_bits(), Ordering::Relaxed);
    }

    pub fn stop(&self) {
        self.stopped.store(true, Ordering::Relaxed);
    }
}

/// The station's sound that is playing.
pub struct ProceduralStationHandle {
    pub place: StationPlace,
    pub params: Arc<StationParams>,
}

/// Kira `SoundData` for the inside of a station.
pub struct ProceduralStationData {
    place: StationPlace,
    params: Arc<StationParams>,
    seed: u32,
}

impl ProceduralStationData {
    pub fn new(place: StationPlace, volume: f32, seed: u32) -> (Self, ProceduralStationHandle) {
        let params = Arc::new(StationParams {
            volume: AtomicU32::new(0),
            stopped: AtomicBool::new(false),
        });
        params.set_volume(volume);
        (
            Self {
                place,
                params: Arc::clone(&params),
                seed,
            },
            ProceduralStationHandle { place, params },
        )
    }
}

impl SoundData for ProceduralStationData {
    type Error = ();
    type Handle = ();

    fn into_sound(self) -> Result<(Box<dyn Sound>, Self::Handle), Self::Error> {
        Ok((
            Box::new(StationSound::new(self.place, self.params, self.seed)),
            (),
        ))
    }
}

const VOICES: usize = 7;
/// First and second resonance of the mouth for a few vowels, in Hz.
const VOWELS: [(f32, f32); 6] = [
    (700.0, 1150.0),
    (480.0, 1700.0),
    (330.0, 2100.0),
    (520.0, 900.0),
    (380.0, 950.0),
    (600.0, 1400.0),
];
/// Samples between two settings of the slower things (filters, vowels).
const CONTROL: u32 = 32;

/// Someone talking, too far off to make out.
struct Voice {
    phase: f32,
    pitch: f32,
    rate: f32,
    /// Seconds left of this syllable (or pause), and how long it is
    left: f32,
    length: f32,
    loud: f32,
    vowel: (f32, f32),
    now: (f32, f32),
    f1: Svf,
    f2: Svf,
    pan: f32,
}

impl Voice {
    fn new(rng: &mut Rng) -> Self {
        Self {
            phase: rng.unit(),
            pitch: rng.range(92.0, 205.0),
            rate: rng.range(0.8, 1.2),
            left: rng.range(0.1, 2.0),
            length: 2.0,
            loud: 0.0,
            vowel: VOWELS[0],
            now: VOWELS[0],
            f1: Svf::default(),
            f2: Svf::default(),
            pan: rng.range(0.15, 0.85),
        }
    }

    fn run(&mut self, rng: &mut Rng, dt: f32) -> f32 {
        self.left -= dt;
        if self.left <= 0.0 {
            // The next syllable, or a breath, or the other's turn
            let turn = rng.unit();
            self.loud = if turn < 0.84 {
                rng.range(0.5, 1.0)
            } else {
                0.0
            };
            self.length = if turn < 0.84 {
                rng.range(0.10, 0.27) * self.rate
            } else if turn < 0.95 {
                rng.range(0.2, 0.6)
            } else {
                rng.range(1.0, 4.0)
            };
            self.left = self.length;
            self.vowel = VOWELS[(rng.next_u32() >> 8) as usize % VOWELS.len()];
            self.pitch = (self.pitch * rng.range(0.88, 1.13)).clamp(85.0, 230.0);
        }
        let glide = dt * 30.0;
        self.now.0 += (self.vowel.0 - self.now.0) * glide;
        self.now.1 += (self.vowel.1 - self.now.1) * glide;
        if self.loud == 0.0 && self.length > 0.0 && self.left < self.length * 0.8 {
            return 0.0;
        }
        let through = 1.0 - self.left / self.length;
        let shape = (through * std::f32::consts::PI).sin().max(0.0);
        // (falling through each syllable: talk, not song)
        self.phase = (self.phase + self.pitch * (1.12 - 0.26 * through) * dt).fract();
        // A rounded pulse, with breath in it
        let throat = (1.0 - self.phase) * (1.0 - self.phase) - 0.33 + rng.white() * 0.12;
        let x = throat * shape * self.loud;
        self.f1.run(x, self.now.0, 5.0, dt).bp + 0.5 * self.f2.run(x, self.now.1, 7.0, dt).bp
    }
}

struct StationSound {
    params: Arc<StationParams>,
    makeup: Makeup,
    rng: Rng,
    room: Reverb,
    level: f32,
    tick: u32,
    clock: f32,

    air: [OnePole; 4],
    roar: [OnePole; 3],
    fan: f32,
    fan_low: OnePole,
    voices: Vec<Voice>,
    muffle: [OnePole; 2],

    clank: Body<6>,
    clank_in: f32,
    clank_again: u32,
    clank_pan: f32,

    spray_in: f32,
    spray_t: f32,
    spray_len: f32,
    spray_low: OnePole,
    spray_env: OnePole,
    spray_pan: f32,
    spark: f32,

    pass_in: f32,
    pass_t: f32,
    pass_len: f32,
    pass_way: f32,
    pass_hz: f32,
    pass_phase: f32,
    pass_low: [OnePole; 2],

    tone_in: f32,
    tone_t: f32,
    tone_hz: f32,
    tone_left: u32,
    tone_phase: f32,

    finished: bool,
}

impl StationSound {
    fn new(place: StationPlace, params: Arc<StationParams>, seed: u32) -> Self {
        let makeup = place.makeup();
        let mut rng = Rng::new(seed);
        let voices = (0..makeup.voices.0).map(|_| Voice::new(&mut rng)).collect();
        // (the first of each comes sooner than the next ones will)
        let clank_in = makeup.clank.wait(&mut rng) * 0.4;
        let spray_in = makeup.spray.wait(&mut rng) * 0.4;
        let pass_in = makeup.pass.wait(&mut rng) * 0.4;
        let tone_in = makeup.tone.wait(&mut rng) * 0.4;
        Self {
            room: Reverb::new(makeup.room.0, makeup.room.1, makeup.room.2),
            params,
            makeup,
            rng,
            level: 0.0,
            tick: 0,
            clock: 0.0,
            air: [OnePole::default(); 4],
            roar: [OnePole::default(); 3],
            fan: 0.0,
            fan_low: OnePole::default(),
            voices,
            muffle: [OnePole::default(); 2],
            clank: Body::new(),
            clank_in,
            clank_again: 0,
            clank_pan: 0.5,
            spray_in,
            spray_t: 0.0,
            spray_len: 0.0,
            spray_low: OnePole::default(),
            spray_env: OnePole::default(),
            spray_pan: 0.5,
            spark: 0.0,
            pass_in,
            pass_t: 0.0,
            pass_len: 0.0,
            pass_way: 1.0,
            pass_hz: 60.0,
            pass_phase: 0.0,
            pass_low: [OnePole::default(); 2],
            tone_in,
            tone_t: f32::INFINITY,
            tone_hz: 0.0,
            tone_left: 0,
            tone_phase: 0.0,
            finished: false,
        }
    }

    /// What starts next, looked at every `CONTROL` samples; `step` seconds
    /// since the last look.
    fn arrange(&mut self, step: f32) {
        let rng = &mut self.rng;
        let m = &self.makeup;

        self.clank_in -= step;
        if self.clank_in <= 0.0 {
            if self.clank_again == 0 {
                // A new piece of metal, hit once or a few times
                let hz = rng.range(m.clank_hz.0, m.clank_hz.1);
                let rings = rng.range(0.35, 1.3);
                self.clank
                    .tune(hz, [1.0, 1.58, 2.24, 2.92, 3.81, 5.2], rings, rng);
                self.clank_again = 1 + rng.next_u32() % 4;
                self.clank_pan = rng.range(0.15, 0.85);
            }
            self.clank.strike(rng.range(0.4, 1.0));
            self.clank_again -= 1;
            self.clank_in = if self.clank_again > 0 {
                rng.range(0.28, 0.75)
            } else {
                m.clank.wait(rng)
            };
        }

        self.spray_in -= step;
        if self.spray_in <= 0.0 {
            self.spray_len = if m.sparks {
                rng.range(0.7, 3.2)
            } else {
                rng.range(1.2, 3.0)
            };
            self.spray_t = 0.0;
            self.spray_pan = rng.range(0.1, 0.9);
            self.spray_in = self.spray_len + m.spray.wait(rng);
        }

        self.pass_in -= step;
        if self.pass_in <= 0.0 {
            self.pass_len = rng.range(5.0, 9.0);
            self.pass_t = 0.0;
            self.pass_way = if rng.unit() < 0.5 { -1.0 } else { 1.0 };
            self.pass_hz = rng.range(48.0, 88.0);
            self.pass_in = self.pass_len + m.pass.wait(rng);
        }

        self.tone_in -= step;
        if self.tone_in <= 0.0 {
            if self.tone_left == 0 {
                self.tone_left = match m.tones {
                    Tones::Announce => 2,
                    Tones::Set => 3 + rng.next_u32() % 6,
                    Tones::Drip => 1 + rng.next_u32() % 2,
                };
                self.tone_hz = match m.tones {
                    Tones::Announce => 587.0,
                    Tones::Set => rng.range(1100.0, 1700.0),
                    Tones::Drip => rng.range(520.0, 1300.0),
                };
            } else if m.tones == Tones::Announce {
                self.tone_hz *= 0.75;
            } else {
                self.tone_hz *= rng.range(0.85, 1.15);
            }
            self.tone_t = 0.0;
            self.tone_phase = 0.0;
            self.tone_left -= 1;
            self.tone_in = if self.tone_left > 0 {
                match m.tones {
                    Tones::Announce => 0.55,
                    Tones::Set => rng.range(0.09, 0.28),
                    Tones::Drip => rng.range(0.18, 0.5),
                }
            } else {
                m.tone.wait(rng)
            };
        }
    }

    fn process_sample(&mut self, dt: f32, stopped: bool) -> Frame {
        let volume = f32::from_bits(self.params.volume.load(Ordering::Relaxed));
        let goal = if stopped { 0.0 } else { volume };
        // In over a second or so, out rather quicker
        let pace = if stopped { 5.0 } else { 2.2 };
        self.level += (goal - self.level) * (pace * dt).min(1.0);
        if stopped && self.level < 0.0005 {
            self.finished = true;
            return Frame::ZERO;
        }

        if self.tick == 0 {
            self.arrange(dt * CONTROL as f32);
        }
        self.tick = (self.tick + 1) % CONTROL;
        self.clock = (self.clock + dt) % 1000.0;

        // Straight to the ear (left, right), and into the room
        let (mut l, mut r, mut wet) = (0.0, 0.0, 0.0);

        // The air, rising and falling slowly
        let (air_hz, air_gain) = self.makeup.air;
        let swell = 0.8 + 0.2 * (self.clock * TAU * 0.071).sin();
        let nl = self.rng.white();
        let nr = self.rng.white();
        let al = self.air[0].lp(nl, air_hz, dt);
        let ar = self.air[1].lp(nr, air_hz, dt);
        l += self.air[2].lp(al, air_hz, dt) * air_gain * swell * 4.0;
        r += self.air[3].lp(ar, air_hz, dt) * air_gain * swell * 4.0;

        // The fire: low noise that never holds still
        if self.makeup.roar > 0.0 {
            let lick = self.roar[0].lp(nl, 5.0, dt) * 45.0;
            let low = self.roar[1].lp(nr, 150.0, dt);
            let low = self.roar[2].lp(low, 150.0, dt);
            let fire = low * 7.0 * (0.75 + lick.clamp(-0.35, 0.6)) * self.makeup.roar;
            l += fire * 0.8;
            r += fire * 0.8;
            wet += fire * 0.15;
        }

        // The fan: its blades, a little out of true
        let (fan_hz, fan_gain) = self.makeup.fan;
        if fan_gain > 0.0 {
            let slip = 1.0 + 0.004 * (self.clock * TAU * 0.13).sin();
            self.fan = (self.fan + fan_hz * slip * dt).fract();
            let a = self.fan * TAU;
            let hum = a.sin() + 0.45 * (2.0 * a).sin() + 0.22 * (3.0 * a + 0.6).sin();
            let blades = self.fan_low.lp(nl, 900.0, dt) * (0.5 + 0.5 * a.sin());
            let beat = 0.85 + 0.15 * (self.clock * TAU * 0.9).sin();
            let fan = (hum * 0.55 + blades * 0.8) * beat * fan_gain;
            l += fan;
            r += fan * 0.85;
        }

        // The talk
        let (count, voice_gain, voice_hz) = self.makeup.voices;
        if count > 0 {
            let (mut vl, mut vr) = (0.0, 0.0);
            for v in &mut self.voices {
                let y = v.run(&mut self.rng, dt);
                vl += y * (1.0 - v.pan);
                vr += y * v.pan;
            }
            let share = voice_gain / (count as f32).sqrt();
            let vl = self.muffle[0].lp(vl, voice_hz, dt) * share;
            let vr = self.muffle[1].lp(vr, voice_hz, dt) * share;
            l += vl * 0.45;
            r += vr * 0.45;
            wet += (vl + vr) * 0.55;
        }

        // Metal struck
        let clank = self.clank.run(0.0, dt) * self.makeup.clank.2 * 0.5;
        l += clank * (1.0 - self.clank_pan) * 0.5;
        r += clank * self.clank_pan * 0.5;
        wet += clank * 0.8;

        // Steam, or the welder
        if self.spray_t < self.spray_len {
            self.spray_t += dt;
            let bright = nl - self.spray_low.lp(nl, 2600.0, dt);
            let open = if self.makeup.sparks {
                // An arc that spits: on and off many times a second
                if self.rng.unit() < 90.0 * dt {
                    self.spark = self.rng.range(0.1, 1.0);
                }
                self.spark
            } else {
                1.0 - self.spray_t / self.spray_len
            };
            let ends = (self.spray_t * 12.0)
                .min((self.spray_len - self.spray_t) * 12.0)
                .clamp(0.0, 1.0);
            let spray = bright * self.spray_env.lp(open, 120.0, dt) * ends * self.makeup.spray.2;
            l += spray * (1.0 - self.spray_pan);
            r += spray * self.spray_pan;
            wet += spray * 0.5;
        }

        // Something large going by, from one side to the other
        if self.pass_t < self.pass_len {
            self.pass_t += dt;
            let along = (self.pass_t / self.pass_len).min(1.0);
            let near = (along * std::f32::consts::PI).sin().max(0.0);
            let near = near * near;
            self.pass_phase = (self.pass_phase + self.pass_hz * (1.06 - 0.12 * along) * dt).fract();
            let a = self.pass_phase * TAU;
            let rush = self.pass_low[0].lp(nr, 160.0 + 520.0 * near, dt);
            let rush = self.pass_low[1].lp(rush, 700.0, dt);
            let craft =
                (rush * 2.2 + (a.sin() + 0.5 * (2.0 * a).sin()) * 0.45) * near * self.makeup.pass.2;
            let side = 0.5 + 0.4 * self.pass_way * (2.0 * along - 1.0);
            l += craft * (1.0 - side);
            r += craft * side;
            wet += craft * 0.35;
        }

        // A tone
        if self.tone_t < 2.5 {
            self.tone_t += dt;
            let t = self.tone_t;
            let (bend, shape) = match self.makeup.tones {
                Tones::Announce => (1.0, (t * 60.0).min(1.0) * (-t * 2.6).exp()),
                Tones::Set => (1.0, (t * 400.0).min(1.0) * (-t * 42.0).exp()),
                // (a drop's note rises as the bubble closes)
                Tones::Drip => (
                    1.0 + (t * 9.0).min(0.6),
                    (t * 500.0).min(1.0) * (-t * 26.0).exp(),
                ),
            };
            self.tone_phase = (self.tone_phase + self.tone_hz * bend * dt).fract();
            let a = self.tone_phase * TAU;
            let tone = (a.sin() + 0.18 * (2.0 * a).sin()) * shape * self.makeup.tone.2;
            l += tone * 0.4;
            r += tone * 0.4;
            wet += tone;
        }

        let (wl, wr) = self.room.run(wet, dt);
        Frame::new(
            limit(l + wl * 0.42, self.level),
            limit(r + wr * 0.42, self.level),
        )
    }
}

impl Sound for StationSound {
    fn process(&mut self, out: &mut [Frame], dt: f64, _info: &Info) {
        let dt = (dt as f32).clamp(1.0 / 192_000.0, 0.05);
        let stopped = self.params.stopped.load(Ordering::Relaxed);
        for frame in out.iter_mut() {
            *frame = if self.finished {
                Frame::ZERO
            } else {
                self.process_sample(dt, stopped)
            };
        }
    }

    fn finished(&self) -> bool {
        self.finished
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const PLACES: [StationPlace; 5] = [
        StationPlace::TradeHub,
        StationPlace::Shipyard,
        StationPlace::Refinery,
        StationPlace::Outpost,
        StationPlace::Hideout,
    ];
    const RATE: f32 = 24_000.0;

    fn sound(place: StationPlace, seed: u32) -> StationSound {
        let (data, _) = ProceduralStationData::new(place, 1.0, seed);
        StationSound::new(data.place, data.params, data.seed)
    }

    fn render(sound: &mut StationSound, seconds: f32) -> Vec<Frame> {
        (0..(seconds * RATE) as usize)
            .map(|_| sound.process_sample(1.0 / RATE, false))
            .collect()
    }

    fn loudness(frames: &[Frame]) -> f32 {
        let sum: f32 = frames
            .iter()
            .map(|f| f.left * f.left + f.right * f.right)
            .sum();
        (sum / (2.0 * frames.len() as f32)).sqrt()
    }

    #[test]
    fn every_place_is_heard_and_stays_in_the_background() {
        for place in PLACES {
            for seed in [1, 77] {
                let frames = render(&mut sound(place, seed), 20.0);
                let peak = frames
                    .iter()
                    .map(|f| f.left.abs().max(f.right.abs()))
                    .fold(0.0, f32::max);
                assert!(
                    frames
                        .iter()
                        .all(|f| f.left.is_finite() && f.right.is_finite())
                );
                assert!(peak < 0.6, "{place:?} peaks at {peak}");
                let rms = loudness(&frames[(2.0 * RATE) as usize..]);
                assert!((0.008..0.09).contains(&rms), "{place:?} is {rms} loud");
            }
        }
    }

    /// Half a minute of every place as WAV files, to listen to:
    ///   LTR_STATION_WAV_DIR=/some/dir cargo test -p phx --lib render_stations -- --ignored
    #[test]
    #[ignore]
    fn render_stations() {
        let Ok(dir) = std::env::var("LTR_STATION_WAV_DIR") else {
            return;
        };
        std::fs::create_dir_all(&dir).expect("a directory for the files");
        for place in PLACES {
            let mut sound = sound(place, 3);
            let frames = (0..44_100 * 30).map(|_| {
                let f = sound.process_sample(1.0 / 44_100.0, false);
                (f.left, f.right)
            });
            let path = std::path::Path::new(&dir).join(format!("{place:?}.wav"));
            super::super::dsp::write_wav(&path, 44_100, frames);
        }
    }

    #[test]
    fn it_comes_in_softly_and_goes_quietly() {
        for place in PLACES {
            let mut sound = sound(place, 5);
            let start = render(&mut sound, 0.02);
            assert!(loudness(&start) < 0.01, "{place:?} starts with a bump");
            render(&mut sound, 4.0);
            let mut n = 0;
            while !sound.finished() {
                sound.process_sample(1.0 / RATE, true);
                n += 1;
                assert!(n < (4.0 * RATE) as usize, "{place:?} never ends");
            }
        }
    }

    #[test]
    fn a_place_is_known_by_the_stations_archetype() {
        assert_eq!(StationPlace::from_name("tradeHub"), StationPlace::TradeHub);
        assert_eq!(StationPlace::from_name("shipyard"), StationPlace::Shipyard);
        assert_eq!(StationPlace::from_name("refinery"), StationPlace::Refinery);
        assert_eq!(StationPlace::from_name("hideout"), StationPlace::Hideout);
        assert_eq!(
            StationPlace::from_name("miningOutpost"),
            StationPlace::Outpost
        );
        assert_eq!(StationPlace::from_name(""), StationPlace::Outpost);
    }
}
