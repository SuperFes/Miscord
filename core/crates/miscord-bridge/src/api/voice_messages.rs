//! Recording voice messages; [`RoomTimeline::send_voice`] sends them.
//!
//! [`RoomTimeline::send_voice`]: crate::api::timeline::RoomTimeline::send_voice

use std::sync::Mutex;

use flutter_rust_bridge::frb;

/// A recorded voice message, ready to send.
#[derive(Debug, Clone)]
pub struct VoiceClip {
    /// Ogg Opus.
    pub data: Vec<u8>,
    pub duration_ms: u64,
    /// Loudness over time, each 0 to 1.
    pub waveform: Vec<f32>,
}

impl From<miscord_core::voice_messages::VoiceClip> for VoiceClip {
    fn from(c: miscord_core::voice_messages::VoiceClip) -> Self {
        Self { data: c.data, duration_ms: c.duration_ms, waveform: c.waveform }
    }
}

impl From<VoiceClip> for miscord_core::voice_messages::VoiceClip {
    fn from(c: VoiceClip) -> Self {
        Self { data: c.data, duration_ms: c.duration_ms, waveform: c.waveform }
    }
}

/// Whether voice messages can be recorded on this device.
#[frb(sync)]
pub fn can_record_voice() -> bool {
    cfg!(voice) && miscord_core::voice_messages::can_record()
}

/// A voice message being recorded.
#[frb(opaque)]
pub struct VoiceRecorder {
    #[cfg(voice)]
    inner: Mutex<Option<miscord_core::voice_messages::Recorder>>,
}

impl VoiceRecorder {
    /// Starts recording from `device`, the system's default when `None`.
    #[frb(sync)]
    pub fn start(device: Option<String>) -> anyhow::Result<VoiceRecorder> {
        #[cfg(voice)]
        {
            let recorder = miscord_core::voice_messages::Recorder::start(device.as_deref())?;
            Ok(VoiceRecorder { inner: Mutex::new(Some(recorder)) })
        }
        #[cfg(not(voice))]
        {
            let _ = device;
            anyhow::bail!("Voice messages can't be recorded on this device yet")
        }
    }

    /// How loud it is now, 0 to 1.
    #[frb(sync)]
    pub fn level(&self) -> f32 {
        #[cfg(voice)]
        return self.inner.lock().unwrap().as_ref().map_or(0.0, |r| r.level());
        #[cfg(not(voice))]
        0.0
    }

    /// How long it's been recording, in milliseconds.
    #[frb(sync)]
    pub fn elapsed_ms(&self) -> u64 {
        #[cfg(voice)]
        return self.inner.lock().unwrap().as_ref().map_or(0, |r| r.elapsed_ms());
        #[cfg(not(voice))]
        0
    }

    /// Stops, and encodes what was recorded.
    pub async fn finish(&self) -> anyhow::Result<VoiceClip> {
        #[cfg(voice)]
        {
            let recorder = self.inner.lock().unwrap().take().ok_or_else(|| anyhow::anyhow!("Not recording"))?;
            let clip = tokio::task::spawn_blocking(move || recorder.finish()).await??;
            Ok(clip.into())
        }
        #[cfg(not(voice))]
        anyhow::bail!("Not recording")
    }

    /// Stops, throwing it away.
    #[frb(sync)]
    pub fn cancel(&self) {
        #[cfg(voice)]
        drop(self.inner.lock().unwrap().take());
    }
}
