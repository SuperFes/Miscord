//! Message effects, as Element has them: `/confetti happy birthday` sends
//! the message with confetti over the room for everyone who sees it come
//! in. Each effect is its own message type (Element's), and some emoji in
//! an ordinary message (🎉) set it off too. Apps that don't know the type
//! show the message as text.
//!
//! A command with nothing after it sends Element's fallback, an emote
//! ("* Sam sends confetti 🎉") whose emoji sets the effect off.

/// The effects there are, with Element's names.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Effect {
    Confetti,
    Fireworks,
    Rainfall,
    Snowfall,
    SpaceInvaders,
    Hearts,
}

pub const ALL: [Effect; 6] =
    [Effect::Confetti, Effect::Fireworks, Effect::Rainfall, Effect::Snowfall, Effect::SpaceInvaders, Effect::Hearts];

impl Effect {
    /// The command that sends it, without its `/`, and its name to the app.
    pub fn name(self) -> &'static str {
        match self {
            Self::Confetti => "confetti",
            Self::Fireworks => "fireworks",
            Self::Rainfall => "rainfall",
            Self::Snowfall => "snowfall",
            Self::SpaceInvaders => "spaceinvaders",
            Self::Hearts => "hearts",
        }
    }

    /// Element's message type for it.
    pub fn msgtype(self) -> &'static str {
        match self {
            Self::Confetti => "nic.custom.confetti",
            Self::Fireworks => "nic.custom.fireworks",
            Self::Rainfall => "io.element.effect.rainfall",
            Self::Snowfall => "io.element.effect.snowfall",
            Self::SpaceInvaders => "io.element.effects.space_invaders",
            Self::Hearts => "io.element.effect.hearts",
        }
    }

    /// Emoji that set it off in an ordinary message.
    fn emoji(self) -> &'static [&'static str] {
        match self {
            Self::Confetti => &["🎊", "🎉"],
            Self::Fireworks => &["🎆"],
            Self::Rainfall => &["🌧", "⛈", "🌦"],
            Self::Snowfall => &["❄", "🌨"],
            Self::SpaceInvaders => &["👾", "🌌"],
            Self::Hearts => &["💝"],
        }
    }

    /// What's sent when the command has nothing after it, as an emote.
    pub fn fallback(self) -> &'static str {
        match self {
            Self::Confetti => "sends confetti 🎉",
            Self::Fireworks => "sends fireworks 🎆",
            Self::Rainfall => "sends rainfall 🌧️",
            Self::Snowfall => "sends snowfall ❄",
            Self::SpaceInvaders => "sends space invaders 👾",
            Self::Hearts => "sends love 💝",
        }
    }

    pub fn of_command(name: &str) -> Option<Self> {
        ALL.into_iter().find(|e| e.name() == name)
    }

    pub fn of_msgtype(msgtype: &str) -> Option<Self> {
        ALL.into_iter().find(|e| e.msgtype() == msgtype)
    }

    /// The effect the first of its emoji in `body` sets off.
    pub fn of_emoji(body: &str) -> Option<Self> {
        ALL.into_iter()
            .filter_map(|e| e.emoji().iter().filter_map(|x| body.find(x)).min().map(|at| (at, e)))
            .min_by_key(|(at, _)| *at)
            .map(|(_, e)| e)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn element_names_round_trip() {
        for e in ALL {
            assert_eq!(Effect::of_command(e.name()), Some(e));
            assert_eq!(Effect::of_msgtype(e.msgtype()), Some(e));
            assert_eq!(Effect::of_emoji(e.fallback()), Some(e), "{e:?}'s fallback sets it off");
        }
    }

    #[test]
    fn the_first_emoji_wins() {
        assert_eq!(Effect::of_emoji("happy birthday 🎉"), Some(Effect::Confetti));
        assert_eq!(Effect::of_emoji("❄️ then 🎉"), Some(Effect::Snowfall));
        assert_eq!(Effect::of_emoji("just words 🙂"), None);
    }
}
