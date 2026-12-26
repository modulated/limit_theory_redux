/// Arp and motif step that stays silent.
pub(super) const REST: f32 = -1.0;

// Wide, open-interval harmonic dyads (semitones above bass root) — spaced high and
// sparse so they read as an airy deep-space haze rather than sustained organ triads.
pub(super) const HAZE_SECURE: [[f32; 2]; 6] = [
    [19.0, 26.0], // open fifth + 9th (+1 oct)
    [14.0, 24.0], // sus2 + double octave
    [17.0, 26.0], // open 4th + 9th
    [19.0, 28.0], // 5th + major 10th shimmer
    [21.0, 26.0], // 6th + 9th, pastoral
    [16.0, 23.0], // major 10th + maj7 glow
];

pub(super) const HAZE_FRONTIER: [[f32; 2]; 6] = [
    [19.0, 27.0], // 5th + minor 10th
    [14.0, 22.0], // 9th + b7
    [17.0, 24.0], // sus4 + octave
    [19.0, 26.0], // open 5th + 9th
    [21.0, 27.0], // Dorian 6th + minor 10th
    [15.0, 22.0], // minor 3rd + b7
];

pub(super) const HAZE_LAWLESS: [[f32; 2]; 6] = [
    [19.0, 27.0], // minor shadow
    [20.0, 27.0], // b6 + minor 10th
    [14.0, 22.0], // hollow sus2 / b7
    [19.0, 25.0], // dark 5th + b9
    [15.0, 20.0], // minor 3rd + b6
    [17.0, 22.0], // 4th + b7, hollow quartal
];

pub(super) const HAZE_OMINOUS: [[f32; 2]; 6] = [
    [18.0, 27.0], // tritone shadow + minor 10th
    [13.0, 25.0], // Phrygian b9 octave
    [20.0, 26.0], // b6 + 9th tension
    [18.0, 24.0], // diminished 5th + octave
    [13.0, 18.0], // b9 + tritone
    [15.0, 21.0], // diminished stack
];

// High-register modal arpeggio patterns (semitones above bass root) for EVE-like
// hypnotic background synth sequences during exploration. REST leaves a gap.
pub(super) const AMBIENT_ARP_SECURE: [[f32; 8]; 6] = [
    [24.0, 26.0, 31.0, 28.0, 24.0, 31.0, 33.0, 26.0], // open Lydian/add9 drift
    [19.0, 24.0, 28.0, 31.0, 26.0, 31.0, 28.0, 24.0], // shimmering fifths
    [24.0, REST, 31.0, 26.0, REST, 28.0, 31.0, REST], // sparse call
    [31.0, 28.0, 26.0, 24.0, 26.0, 28.0, 31.0, 33.0], // rocking fall and rise
    [24.0, 31.0, 36.0, 31.0, 26.0, 31.0, 38.0, 31.0], // fifth pedal
    [28.0, REST, 26.0, 24.0, REST, 19.0, 24.0, 26.0], // settling answer
];
pub(super) const AMBIENT_ARP_DARK: [[f32; 8]; 6] = [
    [24.0, 27.0, 31.0, 26.0, 24.0, 31.0, 34.0, 27.0], // Aeolian/Dorian space drift
    [19.0, 24.0, 27.0, 31.0, 29.0, 27.0, 26.0, 24.0], // melancholic descent
    [24.0, REST, 27.0, 31.0, REST, 26.0, 24.0, REST], // sparse call
    [31.0, 27.0, 26.0, 24.0, 22.0, 24.0, 26.0, 27.0], // rocking minor
    [24.0, 31.0, 34.0, 31.0, 27.0, 31.0, 36.0, 31.0], // fifth pedal
    [19.0, REST, 22.0, 24.0, REST, 27.0, 26.0, 22.0], // low question
];
pub(super) const AMBIENT_ARP_OMINOUS: [[f32; 8]; 6] = [
    [24.0, 25.0, 31.0, 27.0, 24.0, 30.0, 25.0, 31.0], // Phrygian/tritone tension
    [19.0, 25.0, 27.0, 31.0, 25.0, 24.0, 30.0, 27.0], // deep-space void arp
    [24.0, REST, 25.0, REST, 30.0, REST, 25.0, 24.0], // halting semitones
    [31.0, 30.0, 27.0, 25.0, 24.0, 25.0, 27.0, 30.0], // chromatic sink
    [24.0, 30.0, 36.0, 30.0, 25.0, 30.0, 37.0, 30.0], // tritone pedal
    [18.0, REST, 24.0, 25.0, REST, 30.0, 24.0, REST], // void echo
];

// Pure pentatonic/diatonic intervals for occasional distant starlight bells
pub(super) const PLUCK_SCALE_SECURE: [f32; 6] = [24.0, 26.0, 28.0, 31.0, 33.0, 36.0];
pub(super) const PLUCK_SCALE_DARK: [f32; 6] = [24.0, 26.0, 27.0, 31.0, 34.0, 36.0];
pub(super) const PLUCK_SCALE_OMINOUS: [f32; 6] = [24.0, 25.0, 27.0, 30.0, 31.0, 34.0];

/// One mood of free flight. The arp, haze and bells stay the same instruments;
/// a movement changes how they are played. Movements rotate every phrase or two.
#[derive(Clone, Copy)]
pub(super) struct ExploreMovement {
    /// Arp steps per beat: 2 eighths, 1 quarters, 3 triplets, 4/3 dotted eighths.
    pub(super) steps_per_beat: f32,
    /// Arp register shift in semitones.
    pub(super) octave: f32,
    /// Scales the chance of each arp step sounding.
    pub(super) density: f32,
    /// Arp note decay rate (higher = shorter notes).
    pub(super) decay: f32,
    /// Mean seconds between starlight bells.
    pub(super) pluck_period: f32,
    /// Bells play short three-note motifs instead of single notes.
    pub(super) motifs: bool,
}

pub(super) const EXPLORE_MOVEMENTS: [ExploreMovement; 8] = [
    // Drift: hypnotic steady eighths
    ExploreMovement {
        steps_per_beat: 2.0,
        octave: 0.0,
        density: 1.0,
        decay: 2.6,
        pluck_period: 8.75,
        motifs: false,
    },
    // Slow bloom: sparse sustained notes with long tails, melodic bells
    ExploreMovement {
        steps_per_beat: 2.0,
        octave: 0.0,
        density: 0.52,
        decay: 1.35,
        pluck_period: 6.5,
        motifs: true,
    },
    // Shimmer: lighter, brighter, crisp decay
    ExploreMovement {
        steps_per_beat: 2.0,
        octave: 0.0,
        density: 0.76,
        decay: 3.6,
        pluck_period: 10.0,
        motifs: false,
    },
    // Low murmur: an octave down, warm and close
    ExploreMovement {
        steps_per_beat: 2.0,
        octave: -12.0,
        density: 0.82,
        decay: 2.0,
        pluck_period: 8.5,
        motifs: true,
    },
    // High glints: an octave up and sparse
    ExploreMovement {
        steps_per_beat: 2.0,
        octave: 12.0,
        density: 0.50,
        decay: 3.8,
        pluck_period: 11.5,
        motifs: false,
    },
    // Echoing pulse: buoyant steady eighths with motif bells
    ExploreMovement {
        steps_per_beat: 2.0,
        octave: 0.0,
        density: 0.88,
        decay: 2.1,
        pluck_period: 7.5,
        motifs: true,
    },
    // Deep resonance: low octave pedal with lingering bell motifs
    ExploreMovement {
        steps_per_beat: 2.0,
        octave: -12.0,
        density: 0.58,
        decay: 1.5,
        pluck_period: 6.0,
        motifs: true,
    },
    // Celestial chimes: airy high octave with delicate melodic motifs
    ExploreMovement {
        steps_per_beat: 2.0,
        octave: 12.0,
        density: 0.64,
        decay: 2.4,
        pluck_period: 7.0,
        motifs: true,
    },
];

// Warp styles, one picked each time the drive engages. All keep the octave +
// fifth shimmer as the shared theme and add their own voice on top.
pub(super) const WARP_SHIMMER: usize = 0;
pub(super) const WARP_ASCENT: usize = 1;
pub(super) const WARP_CHOIR: usize = 2;
pub(super) const WARP_PULSE: usize = 3;
pub(super) const WARP_STYLES: usize = 4;

// Rising 16th-note figures for the ascent style (semitones above the root)
pub(super) const WARP_ARP_BRIGHT: [f32; 8] = [24.0, 28.0, 31.0, 36.0, 38.0, 43.0, 36.0, 31.0];
pub(super) const WARP_ARP_DARK: [f32; 8] = [24.0, 27.0, 31.0, 36.0, 39.0, 43.0, 36.0, 31.0];

// Multi-bar dark cinematic chord progressions (root offsets in semitones) so
// combat evolves across 4-bar phrases instead of repeating on one root note.
pub(super) const COMBAT_PROGRESSIONS: [[f32; 4]; 8] = [
    [0.0, 8.0, 10.0, 5.0], // Cyberpunk Dorian/Aeolian: i -> bVI -> bVII -> iv
    [0.0, 1.0, 10.0, 7.0], // Dark Phrygian tension:    i -> bII -> bVII -> v
    [0.0, 3.0, 8.0, 7.0],  // Vangelis noir drama:      i -> bIII -> bVI -> V
    [0.0, 8.0, 5.0, 1.0],  // Industrial descent:       i -> bVI -> iv -> bII
    [0.0, 10.0, 8.0, 7.0], // Aeolian fall:             i -> bVII -> bVI -> V
    [0.0, 5.0, 3.0, 10.0], // Heroic minor:             i -> iv -> bIII -> bVII
    [0.0, 3.0, 10.0, 8.0], // Open minor loop:          i -> bIII -> bVII -> bVI
    [0.0, 1.0, 0.0, 10.0], // Phrygian pendulum:        i -> bII -> i -> bVII
];

// Six 16-step bass groove patterns (accents 0..1; 0 = rest for breathing room)
pub(super) const COMBAT_BASS_ACCENTS: [[f32; 16]; 6] = [
    // 0: Driving syncopated cyberpunk 16ths
    [
        1.0, 0.0, 0.55, 0.85, 0.0, 0.45, 0.80, 0.35, 0.95, 0.0, 0.60, 0.85, 0.40, 0.0, 0.90, 0.50,
    ],
    // 1: Heavy cyber-gallop (Blade Runner 2049 / Cyberpunk 2077 mid-bass)
    [
        1.0, 0.40, 0.75, 0.0, 0.90, 0.0, 0.65, 0.45, 1.0, 0.35, 0.80, 0.0, 0.85, 0.55, 0.70, 0.0,
    ],
    // 2: Half-time brooding tension (leaves space for Vangelis CS-80 brass swells)
    [
        1.0, 0.0, 0.0, 0.65, 0.0, 0.0, 0.80, 0.0, 0.90, 0.0, 0.0, 0.55, 0.0, 0.60, 0.0, 0.45,
    ],
    // 3: Relentless climax octave-drive
    [
        1.0, 0.50, 0.80, 0.55, 0.90, 0.45, 0.85, 0.50, 1.0, 0.50, 0.80, 0.60, 0.95, 0.55, 0.90,
        0.70,
    ],
    // 4: Broken beat: off-grid stabs that lean on the kick
    [
        1.0, 0.0, 0.0, 0.75, 0.0, 0.0, 0.85, 0.0, 0.0, 0.65, 0.0, 0.80, 0.0, 0.50, 0.0, 0.0,
    ],
    // 5: Straight eighth pulse under a four-on-the-floor kick
    [
        1.0, 0.0, 0.70, 0.0, 0.90, 0.0, 0.70, 0.0, 1.0, 0.0, 0.70, 0.0, 0.90, 0.0, 0.75, 0.45,
    ],
];

// Bass interval shapes (semitones above current chord root), one per accent pattern
pub(super) const COMBAT_BASS_INTERVALS: [[f32; 16]; 6] = [
    [
        0.0, 0.0, 0.0, 12.0, 0.0, 0.0, 7.0, 0.0, 0.0, 0.0, 12.0, 7.0, 0.0, 0.0, 10.0, 7.0,
    ],
    [
        0.0, 0.0, 12.0, 0.0, 0.0, 0.0, 3.0, 0.0, 0.0, 0.0, 12.0, 0.0, 7.0, 0.0, 10.0, 0.0,
    ],
    [
        0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 7.0, 0.0, 0.0, 0.0, 0.0, 12.0, 0.0, 7.0, 0.0, 3.0,
    ],
    [
        0.0, 12.0, 0.0, 7.0, 0.0, 12.0, 10.0, 7.0, 0.0, 12.0, 0.0, 15.0, 12.0, 10.0, 7.0, 12.0,
    ],
    [
        0.0, 0.0, 0.0, 12.0, 0.0, 0.0, 7.0, 0.0, 0.0, 10.0, 0.0, 12.0, 0.0, 7.0, 0.0, 0.0,
    ],
    [
        0.0, 0.0, 0.0, 0.0, 12.0, 0.0, 0.0, 0.0, 0.0, 0.0, 7.0, 0.0, 12.0, 0.0, 10.0, 12.0,
    ],
];

/// Drum and bass style for one 4-bar combat section. Masks hold one bit per 16th step.
#[derive(Clone, Copy)]
pub(super) struct CombatGroove {
    /// Index into the bass accent and interval tables.
    pub(super) bass: usize,
    pub(super) kick: u16,
    /// Extra kicks once the fight heats up.
    pub(super) kick_hot: u16,
    pub(super) snare: u16,
    /// Half-time feel: a single fill snare on bar 4, no kick fill.
    pub(super) half_time: bool,
    pub(super) hats: bool,
    /// Rotating tension arpeggio on top.
    pub(super) arp: bool,
}

const fn steps(list: &[usize]) -> u16 {
    let mut mask = 0u16;
    let mut i = 0;
    while i < list.len() {
        mask |= 1 << list[i];
        i += 1;
    }
    mask
}

pub(super) const COMBAT_GROOVES: [CombatGroove; 6] = [
    // 0 Build: syncopated bass + light kick
    CombatGroove {
        bass: 0,
        kick: steps(&[0, 8]),
        kick_hot: steps(&[14]),
        snare: steps(&[4, 12]),
        half_time: false,
        hats: true,
        arp: false,
    },
    // 1 Drive: cyber-gallop + industrial snare + sparse arp
    CombatGroove {
        bass: 1,
        kick: steps(&[0, 8]),
        kick_hot: steps(&[6, 10]),
        snare: steps(&[4, 12]),
        half_time: false,
        hats: true,
        arp: true,
    },
    // 2 Half-time: brooding bass, room for the brass
    CombatGroove {
        bass: 2,
        kick: steps(&[0, 10]),
        kick_hot: 0,
        snare: steps(&[8]),
        half_time: true,
        hats: false,
        arp: false,
    },
    // 3 Climax: full octave drive
    CombatGroove {
        bass: 3,
        kick: steps(&[0, 8]),
        kick_hot: steps(&[6, 10]),
        snare: steps(&[4, 12]),
        half_time: false,
        hats: true,
        arp: true,
    },
    // 4 Broken beat: off-grid kicks and stabs
    CombatGroove {
        bass: 4,
        kick: steps(&[0, 7, 10]),
        kick_hot: steps(&[13]),
        snare: steps(&[4, 12]),
        half_time: false,
        hats: true,
        arp: true,
    },
    // 5 Pulse: four-on-the-floor march
    CombatGroove {
        bass: 5,
        kick: steps(&[0, 4, 8, 12]),
        kick_hot: steps(&[14]),
        snare: steps(&[4, 12]),
        half_time: false,
        hats: true,
        arp: false,
    },
];

// Section orders for a 16-bar combat cycle (indexes into COMBAT_GROOVES). Each
// fight picks one, and a long fight moves to another every cycle.
pub(super) const COMBAT_ARRANGEMENTS: [[usize; 4]; 6] = [
    [0, 1, 2, 3], // build, drive, half-time, climax
    [0, 4, 2, 3], // build, broken beat, half-time, climax
    [5, 1, 2, 4], // march, drive, half-time, broken beat
    [2, 0, 1, 3], // tense half-time opening
    [0, 2, 1, 5], // build, half-time, drive, march
    [4, 1, 2, 3], // broken-beat opening
];

// CS-80 brass melody pools (above system root): heroic, lament, Phrygian menace
pub(super) const BRASS_MELODY_POOLS: [[f32; 8]; 3] = [
    [12.0, 14.0, 15.0, 19.0, 20.0, 22.0, 24.0, 26.0],
    [12.0, 15.0, 17.0, 19.0, 20.0, 22.0, 24.0, 27.0],
    [12.0, 13.0, 15.0, 19.0, 20.0, 24.0, 25.0, 27.0],
];

// Rotating high-register combat arpeggio figures (used sparingly in Drive/Climax)
pub(super) const COMBAT_ARP_PATTERNS: [[f32; 8]; 8] = [
    [12.0, 15.0, 19.0, 24.0, 22.0, 19.0, 15.0, 14.0],
    [19.0, 24.0, 22.0, 19.0, 15.0, 19.0, 20.0, 19.0],
    [12.0, 19.0, 24.0, 26.0, 24.0, 19.0, 15.0, 19.0],
    [15.0, 19.0, 22.0, 24.0, 19.0, 20.0, 19.0, 14.0],
    [24.0, 22.0, 19.0, 15.0, 12.0, 15.0, 19.0, 22.0],
    [12.0, 24.0, 12.0, 22.0, 12.0, 19.0, 12.0, 15.0],
    [19.0, 15.0, 12.0, 15.0, 19.0, 22.0, 24.0, 27.0],
    [12.0, 14.0, 15.0, 19.0, 15.0, 14.0, 12.0, 10.0],
];

// Low, brooding 8-step station ostinatos (semitones above the root)
pub(super) const DOCK_BASS_NOTES: [[f32; 8]; 6] = [
    [0.0, 0.0, 1.0, 0.0, 7.0, 0.0, 3.0, 1.0], // Phrygian industrial grind
    [0.0, 0.0, 7.0, 0.0, 8.0, 7.0, 0.0, 10.0], // Heavy steel bulkhead groove
    [0.0, 0.0, 3.0, 0.0, 5.0, 0.0, 3.0, 7.0], // Lounge minor walk
    [0.0, 12.0, 0.0, 10.0, 0.0, 7.0, 0.0, 5.0], // Maintenance octave bounce
    [0.0, 0.0, 0.0, 0.0, 7.0, 0.0, 5.0, 0.0], // Night-cycle pedal
    [0.0, 0.0, 3.0, 0.0, 0.0, 7.0, 0.0, 10.0], // Freight tresillo
];

// Soft electric-piano chords for the quieter station grooves (semitones above root + 12)
pub(super) const DOCK_KEYS_CHORDS: [[f32; 3]; 4] = [
    [15.0, 19.0, 22.0], // i m7 colour
    [12.0, 15.0, 19.0], // i
    [10.0, 14.0, 17.0], // bVII
    [8.0, 12.0, 15.0],  // bVI
];

/// One station groove. Masks hold one bit per 8th step. Grooves rotate every 8 bars.
#[derive(Clone, Copy)]
pub(super) struct DockGroove {
    pub(super) bpm_offset: f32,
    pub(super) thud: u8,
    /// Softer thuds that sound about two times in three.
    pub(super) ghost: u8,
    pub(super) clank: u8,
    pub(super) clank_prob: f32,
    /// Index into DOCK_BASS_NOTES.
    pub(super) bass: usize,
    /// Chance of a bass note on an odd step (even steps always sound).
    pub(super) bass_density: f32,
    pub(super) keys: u8,
}

pub(super) const DOCK_GROOVES: [DockGroove; 6] = [
    // Grind: the original hangar groove
    DockGroove {
        bpm_offset: 0.0,
        thud: 0b0000_0001,
        ghost: 0b0010_0000,
        clank: 0b0100_1000,
        clank_prob: 0.55,
        bass: 0,
        bass_density: 0.45,
        keys: 0,
    },
    // Bulkhead: heavier offbeat thuds
    DockGroove {
        bpm_offset: 2.0,
        thud: 0b0000_0001,
        ghost: 0b1010_0000,
        clank: 0b0100_1000,
        clank_prob: 0.45,
        bass: 1,
        bass_density: 0.45,
        keys: 0,
    },
    // Lounge: slower, keys over a walking bass, few clanks
    DockGroove {
        bpm_offset: -6.0,
        thud: 0b0000_0001,
        ghost: 0,
        clank: 0b0100_0000,
        clank_prob: 0.15,
        bass: 2,
        bass_density: 0.25,
        keys: 0b0000_1001,
    },
    // Maintenance shift: busy machinery
    DockGroove {
        bpm_offset: -2.0,
        thud: 0b0001_0001,
        ghost: 0b0100_0000,
        clank: 0b1100_1100,
        clank_prob: 0.7,
        bass: 3,
        bass_density: 0.3,
        keys: 0,
    },
    // Night cycle: sparse pedal and a single chord per bar
    DockGroove {
        bpm_offset: -10.0,
        thud: 0b0000_0001,
        ghost: 0,
        clank: 0b0001_0000,
        clank_prob: 0.3,
        bass: 4,
        bass_density: 0.0,
        keys: 0b0000_0001,
    },
    // Freight: tresillo thuds and a pushier bass
    DockGroove {
        bpm_offset: 4.0,
        thud: 0b0100_1001,
        ghost: 0,
        clank: 0b1000_0100,
        clank_prob: 0.45,
        bass: 5,
        bass_density: 0.55,
        keys: 0,
    },
];
