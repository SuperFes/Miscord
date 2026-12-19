//! Sound schemes: the sets Miscord's own sounds come in (the call's
//! chimes, its ringtone, and a message's and a mention's sound where the
//! desktop plays the one we give it), all made here rather than recorded,
//! and any one of them swapped for a sound file of the user's own.
//!
//! The scheme and the user's own sounds are this device's: the app says
//! which with [`set_scheme`] and [`set_own`] as it starts and as they're
//! changed, and everything that plays a sound asks [`samples`].

use std::collections::HashMap;
use std::sync::{Arc, RwLock};

use crate::audio::RATE;

/// A set of sounds.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub enum Scheme {
    /// Soft bell-like chimes: Miscord's sounds as they've always been.
    #[default]
    Classic,
    /// Lower, rounder and slower.
    Soft,
    /// Higher, short and bright.
    Crisp,
    /// Square-wave bleeps, as an old console's.
    Retro,
    /// No chimes or message sounds. Calls still ring, as a call missed for
    /// a quiet setting is worse than a sound.
    Silent,
}

impl Scheme {
    pub const ALL: [Scheme; 5] = [Self::Classic, Self::Soft, Self::Crisp, Self::Retro, Self::Silent];

    pub fn name(self) -> &'static str {
        match self {
            Self::Classic => "classic",
            Self::Soft => "soft",
            Self::Crisp => "crisp",
            Self::Retro => "retro",
            Self::Silent => "silent",
        }
    }

    /// The scheme called `name`; Classic for anything else.
    pub fn from_name(name: &str) -> Self {
        Self::ALL.into_iter().find(|s| s.name() == name).unwrap_or_default()
    }
}

/// Each of Miscord's own sounds.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum Sound {
    Joined,
    Left,
    Muted,
    Unmuted,
    Deafened,
    Undeafened,
    /// One ring of a call ringing us; [`crate::audio::Ringtone`] repeats it.
    Ringing,
    Message,
    Mention,
}

impl Sound {
    pub const ALL: [Sound; 9] = [
        Self::Message,
        Self::Mention,
        Self::Ringing,
        Self::Joined,
        Self::Left,
        Self::Muted,
        Self::Unmuted,
        Self::Deafened,
        Self::Undeafened,
    ];

    pub fn name(self) -> &'static str {
        match self {
            Self::Joined => "joined",
            Self::Left => "left",
            Self::Muted => "muted",
            Self::Unmuted => "unmuted",
            Self::Deafened => "deafened",
            Self::Undeafened => "undeafened",
            Self::Ringing => "ringing",
            Self::Message => "message",
            Self::Mention => "mention",
        }
    }

    pub fn from_name(name: &str) -> Option<Self> {
        Self::ALL.into_iter().find(|s| s.name() == name)
    }

    /// Its notes: each one's pitch (Hz), when it starts (ms) and how loud,
    /// before a scheme moves them. Rising for coming in and turning on,
    /// falling for the opposite; deafening an octave lower than muting.
    fn notes(self) -> &'static [(f32, u32, f32)] {
        match self {
            Self::Joined => &[(659.3, 0, 1.0), (987.8, 90, 1.0)],
            Self::Left => &[(987.8, 0, 1.0), (659.3, 90, 1.0)],
            Self::Unmuted => &[(880.0, 0, 1.0), (1174.7, 60, 1.0)],
            Self::Muted => &[(1174.7, 0, 1.0), (880.0, 60, 1.0)],
            Self::Undeafened => &[(440.0, 0, 1.0), (587.3, 60, 1.0)],
            Self::Deafened => &[(587.3, 0, 1.0), (440.0, 60, 1.0)],
            Self::Ringing => &[(659.3, 0, 0.8), (830.6, 110, 0.8), (987.8, 220, 1.0)],
            Self::Message => &[(784.0, 0, 1.0), (1046.5, 80, 1.0)],
            Self::Mention => &[(784.0, 0, 1.0), (1046.5, 80, 1.0), (1318.5, 160, 1.0)],
        }
    }

    /// How long each of its notes rings, in Classic.
    fn length(self) -> f32 {
        match self {
            Self::Ringing => 0.35,
            Self::Message | Self::Mention => 0.3,
            _ => 0.22,
        }
    }
}

/// The scheme and the user's own sounds.
#[derive(Default)]
struct Chosen {
    scheme: Scheme,
    own: HashMap<Sound, Arc<Vec<i16>>>,
}

impl Chosen {
    fn set_own(&mut self, sound: Sound, samples: Option<Vec<i16>>) {
        match samples {
            Some(s) => self.own.insert(sound, Arc::new(s)),
            None => self.own.remove(&sound),
        };
    }

    fn samples(&self, sound: Sound) -> Vec<i16> {
        match self.own.get(&sound) {
            Some(own) => own.to_vec(),
            None => made(self.scheme, sound),
        }
    }
}

static CHOSEN: RwLock<Option<Chosen>> = RwLock::new(None);

/// Uses `scheme` from now on.
pub fn set_scheme(scheme: Scheme) {
    CHOSEN.write().unwrap().get_or_insert_default().scheme = scheme;
}

/// The scheme in use.
pub fn scheme() -> Scheme {
    CHOSEN.read().unwrap().as_ref().map(|c| c.scheme).unwrap_or_default()
}

/// Plays `samples` (mono, at the call's rate) for `sound` whatever the
/// scheme, or the scheme's again with None.
pub fn set_own(sound: Sound, samples: Option<Vec<i16>>) {
    CHOSEN.write().unwrap().get_or_insert_default().set_own(sound, samples);
}

/// Whether `sound` is one of the user's own.
pub fn is_own(sound: Sound) -> bool {
    CHOSEN
        .read()
        .unwrap()
        .as_ref()
        .is_some_and(|c| c.own.contains_key(&sound))
}

/// `sound` as it plays now: the user's own, else the scheme's. Empty when
/// it's silent.
pub fn samples(sound: Sound) -> Vec<i16> {
    match CHOSEN.read().unwrap().as_ref() {
        Some(c) => c.samples(sound),
        None => made(Scheme::default(), sound),
    }
}

/// How a scheme plays its notes.
struct Voice {
    /// Pitches times this.
    pitch: f32,
    /// Times between notes times this.
    spacing: f32,
    /// Each note's length times this.
    length: f32,
    /// How quickly a note comes in, in seconds.
    attack: f32,
    /// How quickly it dies away (Classic's is 18).
    decay: f32,
    loudness: f32,
    wave: Wave,
}

#[derive(Clone, Copy)]
enum Wave {
    /// A sine with a touch of the octave: a chime, not a beep.
    Bell,
    Sine,
    /// A sine with some of the twelfth, which rings brighter.
    Bright,
    Square,
}

fn voice(scheme: Scheme) -> Option<Voice> {
    let classic = Voice {
        pitch: 1.0,
        spacing: 1.0,
        length: 1.0,
        attack: 0.004,
        decay: 18.0,
        loudness: 6_000.0,
        wave: Wave::Bell,
    };
    Some(match scheme {
        Scheme::Classic => classic,
        Scheme::Soft => Voice {
            pitch: 0.75,
            spacing: 1.6,
            length: 1.8,
            attack: 0.02,
            decay: 9.0,
            loudness: 5_000.0,
            wave: Wave::Sine,
        },
        Scheme::Crisp => Voice {
            pitch: 1.5,
            spacing: 0.8,
            length: 0.5,
            attack: 0.002,
            decay: 26.0,
            loudness: 5_000.0,
            wave: Wave::Bright,
        },
        Scheme::Retro => Voice {
            pitch: 1.0,
            spacing: 1.0,
            length: 0.45,
            attack: 0.002,
            decay: 0.0,
            loudness: 2_200.0,
            wave: Wave::Square,
        },
        Scheme::Silent => return None,
    })
}

/// `sound` as `scheme` makes it, whatever's chosen. Silent's is empty, but
/// for the ringing, which is Classic's.
pub fn made(scheme: Scheme, sound: Sound) -> Vec<i16> {
    let voice = match voice(scheme) {
        Some(v) => v,
        None if sound == Sound::Ringing => voice(Scheme::Classic).unwrap(),
        None => return Vec::new(),
    };
    let length = sound.length() * voice.length;
    let notes = sound.notes();
    let start_of = |ms: u32| (ms as f32 * voice.spacing / 1000.0 * RATE as f32) as usize;
    let end = notes.iter().map(|&(_, ms, _)| start_of(ms)).max().unwrap_or(0) + (length * RATE as f32) as usize;
    let mut out = vec![0i16; end];
    for &(hz, ms, gain) in notes {
        let note = note(&voice, hz * voice.pitch, length);
        for (o, n) in out[start_of(ms)..].iter_mut().zip(note) {
            *o = o.saturating_add((f32::from(n) * gain) as i16);
        }
    }
    out
}

/// One note `length` seconds long, coming in and fading to silence, so it
/// never clicks.
fn note(voice: &Voice, hz: f32, length: f32) -> Vec<i16> {
    let rate = RATE as f32;
    (0..(length * rate) as usize)
        .map(|i| {
            let t = i as f32 / rate;
            let attack = (t / voice.attack).min(1.0);
            // Dies away, then fades to nothing by the note's end; a square
            // holds, only ramping off in its last few milliseconds.
            let decay = if voice.decay > 0.0 {
                (-t * voice.decay * 0.22 / length).exp() * (1.0 - t / length)
            } else {
                ((length - t) / 0.005).min(1.0)
            };
            let phase = std::f32::consts::TAU * hz * t;
            let tone = match voice.wave {
                Wave::Bell => phase.sin() + 0.25 * (2.0 * phase).sin(),
                Wave::Sine => phase.sin(),
                Wave::Bright => phase.sin() + 0.3 * (3.0 * phase).sin(),
                Wave::Square => phase.sin().signum(),
            };
            (tone * attack * decay * voice.loudness) as i16
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    // On a Chosen of its own: the one everything plays from is shared
    // with the other tests, which run alongside.
    #[test]
    fn choosing_a_scheme_and_a_sound_of_our_own() {
        let mut chosen = Chosen::default();
        assert_eq!(chosen.samples(Sound::Joined), made(Scheme::Classic, Sound::Joined));

        chosen.scheme = Scheme::Retro;
        assert_eq!(chosen.samples(Sound::Joined), made(Scheme::Retro, Sound::Joined));

        chosen.set_own(Sound::Joined, Some(vec![1, 2, 3]));
        assert_eq!(chosen.samples(Sound::Joined), [1, 2, 3]);
        assert_eq!(
            chosen.samples(Sound::Left),
            made(Scheme::Retro, Sound::Left),
            "only that one"
        );

        chosen.scheme = Scheme::Silent;
        assert_eq!(chosen.samples(Sound::Joined), [1, 2, 3], "ours plays even when silent");
        assert!(chosen.samples(Sound::Left).is_empty());

        chosen.set_own(Sound::Joined, None);
        assert!(chosen.samples(Sound::Joined).is_empty());
    }

    #[test]
    fn classic_is_as_miscord_always_sounded() {
        // Today's join chime, note for note: two bell notes, 90 ms apart.
        let s = made(Scheme::Classic, Sound::Joined);
        assert_eq!(s.len(), (0.09 * RATE as f32) as usize + (0.22 * RATE as f32) as usize);
    }

    #[test]
    fn every_scheme_starts_and_ends_at_silence() {
        for scheme in Scheme::ALL {
            for sound in Sound::ALL {
                let s = made(scheme, sound);
                if scheme == Scheme::Silent && sound != Sound::Ringing {
                    assert!(s.is_empty(), "{scheme:?} {sound:?}");
                    continue;
                }
                assert!(s.len() > RATE as usize / 20, "{scheme:?} {sound:?} is heard");
                assert!(s[0].abs() < 200, "{scheme:?} {sound:?} starts quietly");
                assert!(s[s.len() - 1].abs() < 200, "{scheme:?} {sound:?} ends quietly");
                assert!(s.iter().any(|x| x.abs() > 1_500), "{scheme:?} {sound:?} is loud enough");
            }
        }
    }

    #[test]
    fn schemes_sound_different() {
        for sound in Sound::ALL {
            let made: Vec<_> = [Scheme::Classic, Scheme::Soft, Scheme::Crisp, Scheme::Retro]
                .into_iter()
                .map(|s| made(s, sound))
                .collect();
            for (i, a) in made.iter().enumerate() {
                for b in &made[i + 1..] {
                    assert_ne!(a, b, "{sound:?}");
                }
            }
        }
        assert_eq!(
            made(Scheme::Silent, Sound::Ringing),
            made(Scheme::Classic, Sound::Ringing),
            "calls still ring"
        );
    }

    #[test]
    fn names_go_both_ways() {
        for s in Scheme::ALL {
            assert_eq!(Scheme::from_name(s.name()), s);
        }
        for s in Sound::ALL {
            assert_eq!(Sound::from_name(s.name()), Some(s));
        }
        assert_eq!(Scheme::from_name("nope"), Scheme::Classic);
    }
}
