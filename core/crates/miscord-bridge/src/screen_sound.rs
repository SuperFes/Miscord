//! The phone's sound sent with our screen: Android records it itself
//! (AudioPlaybackCapture, in ScreenCapture.kt) and hands it here, to go
//! to the call 10 ms at a time.

use std::sync::Mutex;

use miscord_core::audio::{STEREO, StereoFrame};
use tokio::sync::mpsc::{unbounded_channel, UnboundedReceiver, UnboundedSender};

/// Where recorded sound goes, and what's left over short of a frame.
struct Sound {
    listener: u64,
    frames: UnboundedSender<StereoFrame>,
    pending: Vec<i16>,
}

static SOUND: Mutex<Option<Sound>> = Mutex::new(None);
static LISTENERS: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(0);

/// Taking sound in; dropped, it goes nowhere again. A newer one isn't
/// stopped by an older one going.
pub(crate) struct Listening(u64);

impl Drop for Listening {
    fn drop(&mut self) {
        let mut sound = SOUND.lock().unwrap();
        if sound.as_ref().is_some_and(|s| s.listener == self.0) {
            sound.take();
        }
    }
}

/// Starts taking recorded sound in, in place of any listener: it comes
/// out frame by frame.
pub(crate) fn listen() -> (UnboundedReceiver<StereoFrame>, Listening) {
    let listener = LISTENERS.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
    let (frames, received) = unbounded_channel();
    *SOUND.lock().unwrap() = Some(Sound {
        listener,
        frames,
        pending: Vec::with_capacity(STEREO * 2),
    });
    (received, Listening(listener))
}

/// Sound the platform recorded, 48 kHz stereo, left and right in turn;
/// dropped while nobody listens.
pub(crate) fn heard(samples: &[i16]) {
    let mut sound = SOUND.lock().unwrap();
    let Some(sound) = sound.as_mut() else { return };
    sound.pending.extend_from_slice(samples);
    let whole = sound.pending.len() / STEREO * STEREO;
    for frame in sound.pending[..whole].as_chunks::<STEREO>().0 {
        let _ = sound.frames.send(*frame);
    }
    sound.pending.drain(..whole);
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn recorded_sound_goes_out_in_whole_frames_while_listened_to() {
        heard(&[1; STEREO]);
        let (mut frames, listening) = listen();
        heard(&[2; 1_400]);
        assert_eq!(frames.try_recv().unwrap(), [2; STEREO]);
        assert!(frames.try_recv().is_err(), "440 left over");
        heard(&[3; 520]);
        let second = frames.try_recv().unwrap();
        assert_eq!((second[0], second[439], second[440], second[STEREO - 1]), (2, 2, 3, 3));

        let (mut newer, again) = listen();
        drop(listening);
        heard(&[4; STEREO]);
        assert_eq!(newer.try_recv().unwrap(), [4; STEREO], "an older listener going leaves the newer");
        drop(again);
        heard(&[5; STEREO]);
        assert!(newer.try_recv().is_err());
    }
}
