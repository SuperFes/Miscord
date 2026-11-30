//! Spelling and grammar for the message box, on desktop.

use miscord_core::spelling;

use crate::api::client::on_runtime;

/// Something to look at in a message.
#[derive(Debug, Clone)]
pub struct TextIssue {
    /// Where it starts and ends, in UTF-16 code units.
    pub start: u32,
    pub end: u32,
    /// Grammar or style rather than spelling.
    pub grammar: bool,
    /// What's wrong, for grammar.
    pub message: Option<String>,
    /// What it could be instead, best first.
    pub suggestions: Vec<String>,
}

/// Spelling dictionaries installed, as tags ("en_US").
pub fn spelling_languages() -> Vec<String> {
    spelling::languages()
}

/// The installed dictionary nearest `locale` ("en_US", "en-GB").
pub fn best_spelling_language(locale: String) -> Option<String> {
    spelling::best_language(&locale)
}

/// Whether grammar can be checked: Harper is installed.
pub fn grammar_available() -> bool {
    spelling::grammar_available()
}

/// Never flag these words.
pub fn add_spelling_words(words: Vec<String>) {
    spelling::add_words(words);
}

/// What's misspelled in `text`, and its grammar when `grammar`; sorted.
pub async fn check_text(text: String, language: String, grammar: bool) -> Vec<TextIssue> {
    on_runtime(spelling::check(text, language, grammar))
        .await
        .into_iter()
        .map(|i| TextIssue {
            start: i.start as u32,
            end: i.end as u32,
            grammar: i.grammar,
            message: i.message,
            suggestions: i.suggestions,
        })
        .collect()
}
