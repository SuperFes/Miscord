//! Drawing in a call, over a shared screen or on a board; see
//! miscord_core::call_ink.

use miscord_core::call_ink::{Background, Ink, InkEvent};

use crate::api::calls::active_call;
use crate::api::client::{MiscordClient, RUNTIME, on_runtime};
use crate::frb_generated::StreamSink;

/// One message about drawing; see miscord_core::call_ink::Ink.
#[derive(Debug, Clone, PartialEq)]
pub enum CallInk {
    /// Points added to stroke `id`, as x, y, x, y… fractions of what's
    /// drawn on, `surface` (`screen:<identity>` or `board:<identity>`).
    Stroke {
        surface: String,
        id: u32,
        color: u32,
        width: f32,
        points: Vec<f32>,
        end: bool,
        by: Option<String>,
    },
    /// Where the sender points, or that they've stopped.
    Pointer {
        surface: String,
        x: Option<f32>,
        y: Option<f32>,
    },
    /// The sender's strokes on `surface` gone; all of them, from a board's owner.
    Clear { surface: String },
    /// The sender's board opened (or its background changed) or closed.
    Board {
        open: bool,
        background: Option<BoardBackground>,
    },
}

/// What a board's drawn on.
#[derive(Debug, Clone, PartialEq)]
pub enum BoardBackground {
    /// ARGB.
    Color { argb: u32 },
    /// The picture its owner sent named this.
    Picture { id: String },
}

/// What's heard about drawing in the call.
#[derive(Debug, Clone, PartialEq)]
pub enum InkHeard {
    Ink { from: String, ink: CallInk },
    Picture { from: String, id: String, bytes: Vec<u8> },
    Joined { identity: String },
    Left { identity: String },
}

impl From<Background> for BoardBackground {
    fn from(b: Background) -> Self {
        match b {
            Background::Color(argb) => BoardBackground::Color { argb },
            Background::Picture(id) => BoardBackground::Picture { id },
        }
    }
}

impl From<BoardBackground> for Background {
    fn from(b: BoardBackground) -> Self {
        match b {
            BoardBackground::Color { argb } => Background::Color(argb),
            BoardBackground::Picture { id } => Background::Picture(id),
        }
    }
}

impl From<Ink> for CallInk {
    fn from(ink: Ink) -> Self {
        match ink {
            Ink::Stroke {
                on,
                id,
                color,
                width,
                points,
                end,
                by,
            } => CallInk::Stroke {
                surface: on,
                id,
                color,
                width,
                points: points.into_iter().flatten().collect(),
                end,
                by,
            },
            Ink::Pointer { on, at } => CallInk::Pointer {
                surface: on,
                x: at.map(|p| p[0]),
                y: at.map(|p| p[1]),
            },
            Ink::Clear { on } => CallInk::Clear { surface: on },
            Ink::Board { open, background } => CallInk::Board {
                open,
                background: background.map(Into::into),
            },
        }
    }
}

impl From<CallInk> for Ink {
    fn from(ink: CallInk) -> Self {
        match ink {
            CallInk::Stroke {
                surface,
                id,
                color,
                width,
                points,
                end,
                by,
            } => Ink::Stroke {
                on: surface,
                id,
                color,
                width,
                points: points.as_chunks::<2>().0.to_vec(),
                end,
                by,
            },
            CallInk::Pointer { surface, x, y } => Ink::Pointer {
                on: surface,
                at: x.zip(y).map(|(x, y)| [x, y]),
            },
            CallInk::Clear { surface } => Ink::Clear { on: surface },
            CallInk::Board { open, background } => Ink::Board {
                open,
                background: background.map(Into::into),
            },
        }
    }
}

impl From<InkEvent> for InkHeard {
    fn from(e: InkEvent) -> Self {
        match e {
            InkEvent::Ink { from, ink } => InkHeard::Ink { from, ink: ink.into() },
            InkEvent::Picture { from, id, bytes } => InkHeard::Picture {
                from,
                id,
                bytes: bytes.to_vec(),
            },
            InkEvent::Joined { identity } => InkHeard::Joined { identity },
            InkEvent::Left { identity } => InkHeard::Left { identity },
        }
    }
}

impl MiscordClient {
    /// Sends `ink` to everyone in the call we're in, or to participant `to`.
    pub async fn send_call_ink(&self, ink: CallInk, to: Option<String>) -> anyhow::Result<()> {
        let call = active_call().ok_or_else(|| anyhow::anyhow!("Not in a call"))?;
        on_runtime(async move { call.send_ink(&ink.into(), to.as_deref()).await }).await?;
        Ok(())
    }

    /// Sends our board's picture, named `id`, to everyone or to `to`.
    pub async fn send_board_picture(&self, id: String, bytes: Vec<u8>, to: Option<String>) -> anyhow::Result<()> {
        let call = active_call().ok_or_else(|| anyhow::anyhow!("Not in a call"))?;
        on_runtime(async move { call.send_ink_picture(&id, &bytes, to.as_deref()).await }).await?;
        Ok(())
    }

    /// Our participant's identity in the call we're in.
    #[flutter_rust_bridge::frb(sync)]
    pub fn call_identity(&self) -> Option<String> {
        active_call().map(|call| call.own_identity())
    }

    /// What's heard about drawing in the call we're in, until it's over.
    pub fn watch_call_ink(&self, sink: StreamSink<InkHeard>) {
        // On the runtime, as hearing it starts a task there: called from
        // the bridge's own thread, that panicked, and as a panic can't
        // leave through the bridge, the app went down (0.36, on showing a
        // shared screen in a call).
        let _runtime = RUNTIME.enter();
        let Some(call) = active_call() else { return };
        let mut heard = call.ink();
        drop(call);
        RUNTIME.spawn(async move {
            while let Some(event) = heard.recv().await {
                if sink.add(event.into()).is_err() {
                    return;
                }
            }
        });
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn strokes_cross_the_bridge_as_flat_points() {
        let ink = Ink::Stroke {
            on: "board:x".into(),
            id: 1,
            color: 7,
            width: 0.004,
            points: vec![[0.1, 0.2], [0.3, 0.4]],
            end: true,
            by: Some("@a:b:C".into()),
        };
        let across: CallInk = ink.clone().into();
        let CallInk::Stroke { points, .. } = &across else {
            panic!()
        };
        assert_eq!(points, &[0.1, 0.2, 0.3, 0.4]);
        assert_eq!(Ink::from(across), ink);
        let pointer = Ink::Pointer {
            on: "screen:x".into(),
            at: None,
        };
        assert_eq!(Ink::from(CallInk::from(pointer.clone())), pointer);
    }
}
