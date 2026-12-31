//! English said as the sounds Piper's voices were taught with: espeak-ng's
//! IPA for American English, without espeak-ng (it's GPL). Words come from
//! the CMU Pronouncing Dictionary (`data/cmudict.gz`, BSD; see
//! `scripts/cmudict.py`); those it hasn't got are made of words it has
//! (plurals, -ed, -ing, two words run together), spelled out when short
//! and in capitals, or sounded out by rule.

use std::collections::HashMap;
use std::io::Read;
use std::sync::LazyLock;

/// Each word's sounds, in the dictionary's ARPAbet ("HH AH0 L OW1").
static WORDS: LazyLock<HashMap<String, String>> = LazyLock::new(|| {
    let mut text = String::new();
    let _ = flate2::read::GzDecoder::new(&include_bytes!("../data/cmudict.gz")[..]).read_to_string(&mut text);
    text.lines().filter_map(|l| l.split_once('\t')).map(|(w, p)| (w.to_owned(), p.to_owned())).collect()
});

/// How long a piece is let get, in sounds, before it's cut at a comma or
/// a space: the voices do worse with long ones, and a piece is spoken
/// only once it's all made.
const LONGEST: usize = 300;

/// `text` as sounds, a piece a sentence (long ones cut), each ready for a
/// voice: words split by spaces, stress marked, punctuation kept.
pub fn sentences(text: &str) -> Vec<String> {
    let mut pieces = Vec::new();
    let mut piece = String::new();
    let mut last_was_word = false;
    for token in tokens(text) {
        match token {
            Token::Word(word) => {
                let Some(said) = word_sounds(&word) else { continue };
                if last_was_word || piece.ends_with([',', ';', ':']) {
                    piece.push(' ');
                }
                piece.push_str(&said);
                last_was_word = true;
            }
            Token::Pause(mark) => {
                if !piece.is_empty() && !piece.ends_with([',', '.', '!', '?', ';', ':']) {
                    piece.push(mark);
                }
                last_was_word = false;
                let ends = matches!(mark, '.' | '!' | '?');
                if ends || (mark != ' ' && piece.chars().count() > LONGEST) {
                    finish(&mut pieces, &mut piece);
                }
            }
        }
        if piece.chars().count() > LONGEST * 3 / 2 {
            finish(&mut pieces, &mut piece);
            last_was_word = false;
        }
    }
    finish(&mut pieces, &mut piece);
    pieces
}

fn finish(pieces: &mut Vec<String>, piece: &mut String) {
    let done = std::mem::take(piece);
    let done = done.trim();
    if done.chars().any(|c| c.is_alphabetic()) {
        let mut done = done.to_owned();
        if !done.ends_with(['.', '!', '?']) {
            done = done.trim_end_matches([',', ';', ':']).to_owned();
            done.push('.');
        }
        pieces.push(done);
    }
}

#[derive(Debug, PartialEq)]
enum Token {
    /// Lower-cased unless it was all capitals (kept, to be spelled).
    Word(String),
    /// `,` `.` `!` `?` `;` `:`.
    Pause(char),
}

/// Words (numbers as words) and the pauses between them.
fn tokens(text: &str) -> Vec<Token> {
    let mut out = Vec::new();
    let chars: Vec<char> = text.chars().collect();
    let mut i = 0;
    while i < chars.len() {
        let c = chars[i];
        if c.is_ascii_digit() || (c == '$' && chars.get(i + 1).is_some_and(|d| d.is_ascii_digit())) {
            let start = i;
            if c == '$' {
                i += 1;
            }
            while i < chars.len()
                && (chars[i].is_ascii_digit()
                    || (matches!(chars[i], ',' | '.') && chars.get(i + 1).is_some_and(|d| d.is_ascii_digit())))
            {
                i += 1;
            }
            let mut suffix = String::new();
            while i < chars.len() && chars[i].is_ascii_alphabetic() {
                suffix.push(chars[i].to_ascii_lowercase());
                i += 1;
            }
            let number: String = chars[start..i - suffix.len()].iter().collect();
            let percent = chars.get(i) == Some(&'%');
            if percent {
                i += 1;
            }
            for word in number_words(&number, &suffix) {
                out.push(Token::Word(word));
            }
            if percent {
                out.push(Token::Word("percent".into()));
            }
        } else if c.is_alphabetic() {
            let start = i;
            while i < chars.len()
                && (chars[i].is_alphabetic()
                    || (matches!(chars[i], '\'' | '’') && chars.get(i + 1).is_some_and(|d| d.is_alphabetic())))
            {
                i += 1;
            }
            let word: String = chars[start..i].iter().map(|&c| if c == '’' { '\'' } else { c }).collect();
            let capitals = word.chars().filter(|c| c.is_alphabetic()).all(|c| c.is_uppercase()) && word.len() > 1;
            out.push(Token::Word(if capitals { word } else { word.to_lowercase() }));
        } else {
            match c {
                '.' | '!' | '?' | ',' | ';' | ':' => out.push(Token::Pause(c)),
                '\n' => out.push(Token::Pause('.')),
                '—' | '–' | '(' | ')' => out.push(Token::Pause(',')),
                '&' => out.push(Token::Word("and".into())),
                '@' => out.push(Token::Word("at".into())),
                '+' => out.push(Token::Word("plus".into())),
                '=' => out.push(Token::Word("equals".into())),
                '%' => out.push(Token::Word("percent".into())),
                '#' => out.push(Token::Word("number".into())),
                _ => {}
            }
            i += 1;
        }
    }
    // Several marks in a row ("?!", "...") are one pause.
    out.dedup_by(|b, a| matches!((a, b), (Token::Pause(_), Token::Pause(_))));
    out
}

const ONES: [&str; 20] = [
    "zero",
    "one",
    "two",
    "three",
    "four",
    "five",
    "six",
    "seven",
    "eight",
    "nine",
    "ten",
    "eleven",
    "twelve",
    "thirteen",
    "fourteen",
    "fifteen",
    "sixteen",
    "seventeen",
    "eighteen",
    "nineteen",
];
const TENS: [&str; 10] = ["", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"];

/// A number as it's said: "$5" five dollars, "1,200" one thousand two
/// hundred, "3.5" three point five, "2nd" second, "1984" nineteen
/// eighty-four (years said in pairs), and letters after it said too.
fn number_words(number: &str, suffix: &str) -> Vec<String> {
    let dollars = number.starts_with('$');
    let digits = number.trim_start_matches('$');
    let grouped = digits.contains(',');
    let (whole, fraction) = match digits.split_once('.') {
        Some((w, f)) => (w.replace(',', ""), Some(f)),
        None => (digits.replace(',', ""), None),
    };
    let mut words = Vec::new();
    let value = whole.parse::<u64>().ok();
    let ordinal = matches!(suffix, "st" | "nd" | "rd" | "th") && fraction.is_none();
    match value {
        Some(n) if !grouped && fraction.is_none() && !dollars && !ordinal && whole.len() == 4 && is_year(n) => {
            year(n, &mut words)
        }
        Some(n) if whole.len() <= 15 && !(whole.len() > 1 && whole.starts_with('0')) => cardinal(n, &mut words),
        _ => words.extend(whole.chars().filter_map(|d| d.to_digit(10)).map(|d| ONES[d as usize].to_owned())),
    }
    if let Some(fraction) = fraction {
        if dollars && fraction.len() == 2 {
            words.push("dollars".into());
            let cents: u64 = fraction.parse().unwrap_or(0);
            if cents > 0 {
                words.push("and".into());
                cardinal(cents, &mut words);
                words.push(if cents == 1 { "cent" } else { "cents" }.into());
            }
            return words;
        }
        words.push("point".into());
        words.extend(fraction.chars().filter_map(|d| d.to_digit(10)).map(|d| ONES[d as usize].to_owned()));
    }
    if dollars {
        words.push(if value == Some(1) && fraction.is_none() { "dollar" } else { "dollars" }.into());
    }
    if ordinal {
        if let Some(last) = words.pop() {
            words.push(ordinal_of(&last));
        }
    } else if !suffix.is_empty() {
        words.push(suffix.to_owned());
    }
    words
}

fn is_year(n: u64) -> bool {
    (1100..2000).contains(&n) && !n.is_multiple_of(100) || (2010..2100).contains(&n)
}

fn year(n: u64, words: &mut Vec<String>) {
    let (high, low) = (n / 100, n % 100);
    cardinal(high, words);
    match low {
        0 => words.push("hundred".into()),
        1..=9 => {
            words.push("oh".into());
            cardinal(low, words);
        }
        _ => cardinal(low, words),
    }
}

fn cardinal(n: u64, words: &mut Vec<String>) {
    const SCALES: [(u64, &str); 4] =
        [(1_000_000_000_000, "trillion"), (1_000_000_000, "billion"), (1_000_000, "million"), (1_000, "thousand")];
    if n == 0 {
        words.push("zero".into());
        return;
    }
    let mut rest = n;
    for (size, name) in SCALES {
        if rest >= size {
            below_thousand(rest / size, words);
            words.push(name.into());
            rest %= size;
        }
    }
    if rest > 0 {
        below_thousand(rest, words);
    }
}

fn below_thousand(n: u64, words: &mut Vec<String>) {
    if n >= 100 {
        words.push(ONES[(n / 100) as usize].into());
        words.push("hundred".into());
    }
    let rest = n % 100;
    if rest >= 20 {
        words.push(TENS[(rest / 10) as usize].into());
        if !rest.is_multiple_of(10) {
            words.push(ONES[(rest % 10) as usize].into());
        }
    } else if rest > 0 {
        words.push(ONES[rest as usize].into());
    }
}

fn ordinal_of(word: &str) -> String {
    match word {
        "one" => "first".into(),
        "two" => "second".into(),
        "three" => "third".into(),
        "five" => "fifth".into(),
        "eight" => "eighth".into(),
        "nine" => "ninth".into(),
        "twelve" => "twelfth".into(),
        w if w.ends_with('y') => format!("{}ieth", &w[..w.len() - 1]),
        w => format!("{w}th"),
    }
}

/// Words said weakly in a sentence, as espeak-ng says them there.
const WEAK: &[(&str, &str)] = &[
    ("a", "AH0"),
    ("an", "AH0 N"),
    ("the", "DH AH0"),
    ("to", "T AH0"),
    ("of", "AH0 V"),
    ("for", "F ER0"),
    ("from", "F R AH0 M"),
    ("or", "ER0"),
    ("was", "W AH0 Z"),
    ("were", "W ER0"),
    ("at", "AE0 T"),
];

/// Words said without stress in a sentence.
const UNSTRESSED: &[&str] = &[
    "am", "as", "be", "been", "but", "by", "can", "could", "did", "do", "does", "had", "has", "have", "he", "her",
    "him", "his", "i", "if", "in", "is", "it", "its", "it's", "me", "my", "on", "our", "shall", "she", "should", "so",
    "than", "that", "their", "them", "then", "they", "this", "us", "we", "will", "with", "would", "you", "your",
];

/// A word's sounds, or none for nothing sayable.
fn word_sounds(word: &str) -> Option<String> {
    let lower = word.to_lowercase();
    let capitals = word != lower;
    let phones = if let Some((_, weak)) = WEAK.iter().find(|(w, _)| *w == lower) {
        weak.to_string()
    } else if capitals && word.chars().count() <= 5 && !WORDS.contains_key(&lower) {
        spelled(&lower)
    } else {
        let phones = phones_of(&lower)?;
        if UNSTRESSED.contains(&lower.as_str()) { phones.replace(['1', '2'], "0") } else { phones }
    };
    let ipa = ipa(&phones);
    (!ipa.is_empty()).then_some(ipa)
}

/// The dictionary's word, or one made from words it has, or by rule.
fn phones_of(word: &str) -> Option<String> {
    let word = word.trim_matches('\'');
    if word.is_empty() {
        return None;
    }
    if let Some(p) = WORDS.get(word) {
        return Some(p.clone());
    }
    if let Some(p) = derived(word) {
        return Some(p);
    }
    if let Some(p) = compound(word) {
        return Some(p);
    }
    let letters = word.chars().filter(|c| c.is_ascii_alphabetic()).count();
    if letters != word.chars().count() {
        // Not English letters: nothing to say for it.
        return None;
    }
    if letters <= 3 && !word.chars().any(|c| "aeiouy".contains(c)) {
        return Some(spelled(word));
    }
    Some(sounded_out(word))
}

/// A word the dictionary hasn't got, from one it has: plurals and
/// possessives, -ed, -ing, -ly, -ness, -er, -est, -ful, -less.
fn derived(word: &str) -> Option<String> {
    let base = |stem: &str| WORDS.get(stem).cloned();
    let ending_s = |p: &str| {
        let last = p.split(' ').next_back().unwrap_or("");
        match last {
            "S" | "Z" | "SH" | "ZH" | "CH" | "JH" => format!("{p} IH0 Z"),
            "P" | "T" | "K" | "F" | "TH" => format!("{p} S"),
            _ => format!("{p} Z"),
        }
    };
    if let Some(stem) = word.strip_suffix("'s").or_else(|| word.strip_suffix("s'")) {
        return phones_of(stem).map(|p| ending_s(&p));
    }
    if let Some(stem) = word.strip_suffix('s')
        && let Some(p) = base(stem).or_else(|| word.strip_suffix("es").and_then(base))
    {
        return Some(ending_s(&p));
    }
    if let Some(stem) = word.strip_suffix("ies")
        && let Some(p) = base(&format!("{stem}y"))
    {
        return Some(ending_s(&p));
    }
    if let Some(stem) = word.strip_suffix("ed") {
        let p = base(stem).or_else(|| base(&format!("{stem}e"))).or_else(|| undoubled(stem).and_then(base));
        if let Some(p) = p {
            let last = p.split(' ').next_back().unwrap_or("");
            return Some(match last {
                "T" | "D" => format!("{p} IH0 D"),
                "P" | "K" | "F" | "TH" | "S" | "SH" | "CH" => format!("{p} T"),
                _ => format!("{p} D"),
            });
        }
    }
    let suffixes: [(&str, &str); 8] = [
        ("ing", "IH0 NG"),
        ("ly", "L IY0"),
        ("ness", "N AH0 S"),
        ("er", "ER0"),
        ("est", "AH0 S T"),
        ("ful", "F AH0 L"),
        ("less", "L AH0 S"),
        ("ment", "M AH0 N T"),
    ];
    for (suffix, sounds) in suffixes {
        if let Some(stem) = word.strip_suffix(suffix)
            && stem.len() >= 2
        {
            let p = base(stem)
                .or_else(|| base(&format!("{stem}e")))
                .or_else(|| undoubled(stem).and_then(base))
                .or_else(|| stem.strip_suffix('i').and_then(|s| base(&format!("{s}y"))));
            if let Some(p) = p {
                return Some(format!("{p} {sounds}"));
            }
        }
    }
    None
}

/// "runn" for "run": a doubled last letter undone.
fn undoubled(stem: &str) -> Option<&str> {
    let b = stem.as_bytes();
    (b.len() >= 3 && b[b.len() - 1] == b[b.len() - 2]).then(|| &stem[..stem.len() - 1])
}

/// Two words the dictionary has, run together ("gameplay"): the split
/// with the longest shorter half.
fn compound(word: &str) -> Option<String> {
    if word.len() < 6 || !word.is_ascii() {
        return None;
    }
    (3..=word.len() - 3)
        .filter_map(|at| {
            let (a, b) = word.split_at(at);
            let pa = WORDS.get(a)?;
            let pb = WORDS.get(b).cloned().or_else(|| derived(b))?;
            // One word: the second part's stress is the lesser.
            Some((a.len().min(b.len()), format!("{pa} {}", pb.replace('1', "2"))))
        })
        .max_by_key(|(shorter, _)| *shorter)
        .map(|(_, p)| p)
}

/// Each letter's name.
fn spelled(word: &str) -> String {
    let names: Vec<&str> = word
        .chars()
        .filter_map(|c| {
            Some(match c.to_ascii_lowercase() {
                'a' => "EY1",
                'b' => "B IY1",
                'c' => "S IY1",
                'd' => "D IY1",
                'e' => "IY1",
                'f' => "EH1 F",
                'g' => "JH IY1",
                'h' => "EY1 CH",
                'i' => "AY1",
                'j' => "JH EY1",
                'k' => "K EY1",
                'l' => "EH1 L",
                'm' => "EH1 M",
                'n' => "EH1 N",
                'o' => "OW1",
                'p' => "P IY1",
                'q' => "K Y UW1",
                'r' => "AA1 R",
                's' => "EH1 S",
                't' => "T IY1",
                'u' => "Y UW1",
                'v' => "V IY1",
                'w' => "D AH1 B AH0 L Y UW0",
                'x' => "EH1 K S",
                'y' => "W AY1",
                'z' => "Z IY1",
                _ => return None,
            })
        })
        .collect();
    names.join(" ")
}

/// A word sounded out by English's commoner spellings, stressed on its
/// first vowel: for names and new words.
fn sounded_out(word: &str) -> String {
    const VOWELS: &str = "aeiouy";
    let w: Vec<char> = word.chars().collect();
    let n = w.len();
    let at = |i: usize| w.get(i).copied().unwrap_or(' ');
    let vowel = |c: char| VOWELS.contains(c) && c != ' ';
    let mut out: Vec<&str> = Vec::new();
    let mut i = 0;
    let starts = |i: usize, s: &str| word[i..].starts_with(s);
    while i < n {
        let c = w[i];
        // Longer spellings first.
        let (sounds, len): (&[&str], usize) = if starts(i, "tion") {
            (&["SH", "AH0", "N"], 4)
        } else if starts(i, "sion") {
            (&["ZH", "AH0", "N"], 4)
        } else if starts(i, "igh") {
            (&["AY"], 3)
        } else if starts(i, "tch") {
            (&["CH"], 3)
        } else if i == 0 && (starts(0, "kn") || starts(0, "gn")) {
            (&["N"], 2)
        } else if i == 0 && starts(0, "wr") {
            (&["R"], 2)
        } else if starts(i, "ch") {
            (&["CH"], 2)
        } else if starts(i, "sh") {
            (&["SH"], 2)
        } else if starts(i, "th") {
            (&["TH"], 2)
        } else if starts(i, "ph") {
            (&["F"], 2)
        } else if starts(i, "wh") {
            (&["W"], 2)
        } else if starts(i, "ck") {
            (&["K"], 2)
        } else if starts(i, "ng") {
            (&["NG"], 2)
        } else if starts(i, "qu") {
            (&["K", "W"], 2)
        } else if starts(i, "gh") {
            (if i == 0 { &["G"] } else { &[] }, 2)
        } else if starts(i, "ee") || starts(i, "ea") {
            (&["IY"], 2)
        } else if starts(i, "oo") {
            (&["UW"], 2)
        } else if starts(i, "ou") || starts(i, "ow") {
            (&["AW"], 2)
        } else if starts(i, "oi") || starts(i, "oy") {
            (&["OY"], 2)
        } else if starts(i, "ai") || starts(i, "ay") || starts(i, "ey") {
            (&["EY"], 2)
        } else if starts(i, "au") || starts(i, "aw") {
            (&["AO"], 2)
        } else if starts(i, "oa") {
            (&["OW"], 2)
        } else if starts(i, "ew") {
            (&["UW"], 2)
        } else if starts(i, "ie") && i + 2 < n {
            (&["IY"], 2)
        } else if starts(i, "ar") && !vowel(at(i + 2)) {
            (&["AA", "R"], 2)
        } else if starts(i, "or") && !vowel(at(i + 2)) {
            (&["AO", "R"], 2)
        } else if (starts(i, "er") || starts(i, "ir") || starts(i, "ur")) && !vowel(at(i + 2)) {
            (&["ER"], 2)
        } else if i + 1 < n && w[i + 1] == c && !vowel(c) {
            // A doubled consonant is said once.
            (consonant(c, at(i + 2)), 2)
        } else if c == 'e' && i == n - 1 && n > 2 {
            (&[], 1)
        } else if c == 'y' {
            if i == 0 {
                (&["Y"], 1)
            } else if i == n - 1 {
                (if out.iter().any(|p| p.ends_with(['0', '1']) || is_vowel(p)) { &["IY0"] } else { &["AY"] }, 1)
            } else {
                (&["IH"], 1)
            }
        } else if vowel(c) {
            // Long before a consonant and a last "e" ("time"), short
            // otherwise.
            let long = i + 2 == n - 1 && w[n - 1] == 'e' && !vowel(at(i + 1));
            let s: &[&str] = match (c, long) {
                ('a', true) => &["EY"],
                ('e', true) => &["IY"],
                ('i', true) => &["AY"],
                ('o', true) => &["OW"],
                ('u', true) => &["UW"],
                ('a', false) => &["AE"],
                ('e', false) => &["EH"],
                ('i', false) => &["IH"],
                ('o', false) => &["AA"],
                (_, false) => &["AH"],
                _ => &["AH"],
            };
            (s, 1)
        } else {
            (consonant(c, at(i + 1)), 1)
        };
        out.extend_from_slice(sounds);
        i += len;
    }
    // Stress the first vowel; the rest unstressed.
    let mut stressed = false;
    out.iter()
        .map(|p| {
            if is_vowel(p) && !p.ends_with(['0', '1', '2']) {
                let stress = if stressed { "0" } else { "1" };
                stressed = true;
                format!("{p}{stress}")
            } else {
                if p.ends_with('1') {
                    stressed = true;
                }
                (*p).to_owned()
            }
        })
        .collect::<Vec<_>>()
        .join(" ")
}

fn consonant(c: char, next: char) -> &'static [&'static str] {
    match c {
        'b' => &["B"],
        'c' if "eiy".contains(next) && next != ' ' => &["S"],
        'c' => &["K"],
        'd' => &["D"],
        'f' => &["F"],
        'g' if "eiy".contains(next) && next != ' ' => &["JH"],
        'g' => &["G"],
        'h' => &["HH"],
        'j' => &["JH"],
        'k' => &["K"],
        'l' => &["L"],
        'm' => &["M"],
        'n' => &["N"],
        'p' => &["P"],
        'q' => &["K"],
        'r' => &["R"],
        's' => &["S"],
        't' => &["T"],
        'v' => &["V"],
        'w' => &["W"],
        'x' => &["K", "S"],
        'z' => &["Z"],
        _ => &[],
    }
}

fn is_vowel(phone: &str) -> bool {
    matches!(
        phone.trim_end_matches(['0', '1', '2']),
        "AA" | "AE" | "AH" | "AO" | "AW" | "AY" | "EH" | "ER" | "EY" | "IH" | "IY" | "OW" | "OY" | "UH" | "UW"
    )
}

/// ARPAbet as espeak-ng writes American English: stress marks just before
/// their vowel, t between vowels flapped ("water" wˈɔːɾɚ).
fn ipa(phones: &str) -> String {
    let phones: Vec<&str> = phones.split_whitespace().collect();
    let mut out = String::new();
    for (i, phone) in phones.iter().enumerate() {
        let base = phone.trim_end_matches(['0', '1', '2']);
        let mut stress = phone.chars().last().and_then(|c| c.to_digit(10));
        let last = i == phones.len() - 1;
        let next = phones.get(i + 1).map(|p| p.trim_end_matches(['0', '1', '2']));
        // A last "-y" is said lightly, unmarked ("kabuki" kæbˈuːki).
        if base == "IY" && last && stress == Some(2) {
            stress = Some(0);
        }
        match stress {
            Some(1) => out.push('ˈ'),
            Some(2) => out.push('ˌ'),
            _ => {}
        }
        let unstressed = stress == Some(0);
        // The weak vowel of "-es", "-ed" and "re-" ("riches" ɹˈɪtʃᵻz).
        let ending = phones.len() > 2 && i + 2 == phones.len() && matches!(next, Some("Z" | "D"));
        let prefix = i == 1 && matches!(phones[0], "R" | "D" | "B");
        let reduced = unstressed && matches!(base, "IH" | "AH") && (ending || (prefix && base == "IH"));
        out.push_str(match base {
            "AA" => "ɑː",
            "AE" => "æ",
            _ if reduced => "ᵻ",
            "AH" if unstressed && i == 0 => "ɐ",
            "AH" if unstressed => "ə",
            "AH" => "ʌ",
            "AO" if matches!(next, Some("NG" | "F" | "S" | "TH")) => "ɔ",
            "AO" => "ɔː",
            "AW" => "aʊ",
            "AY" => "aɪ",
            "EH" => "ɛ",
            "ER" if next.is_some_and(is_vowel) => {
                if unstressed {
                    "ɚɹ"
                } else {
                    "ɜːɹ"
                }
            }
            "ER" if unstressed => "ɚ",
            "ER" => "ɜː",
            "EY" => "eɪ",
            "IH" => "ɪ",
            "IY" if unstressed => "i",
            "IY" => "iː",
            "OW" => "oʊ",
            "OY" => "ɔɪ",
            "UH" => "ʊ",
            "UW" => "uː",
            "B" => "b",
            "CH" => "tʃ",
            "D" => "d",
            "DH" => "ð",
            "F" => "f",
            "G" => "ɡ",
            "HH" => "h",
            "JH" => "dʒ",
            "K" => "k",
            "L" => "l",
            "M" => "m",
            "N" => "n",
            "NG" => "ŋ",
            "P" => "p",
            "R" => "ɹ",
            "S" => "s",
            "SH" => "ʃ",
            "T" if flapped(&phones, i) => "ɾ",
            "T" => "t",
            "TH" => "θ",
            "V" => "v",
            "W" => "w",
            "Y" => "j",
            "Z" => "z",
            "ZH" => "ʒ",
            _ => "",
        });
    }
    out
}

/// A t after a vowel (or r) and before an unstressed one.
fn flapped(phones: &[&str], i: usize) -> bool {
    let before = i.checked_sub(1).map(|j| phones[j]);
    let after = phones.get(i + 1);
    before.is_some_and(|p| is_vowel(p) || p == "R") && after.is_some_and(|p| is_vowel(p) && p.ends_with('0'))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn says_words_as_espeak_does() {
        for (word, said) in [
            ("hello", "həlˈoʊ"),
            ("world", "wˈɜːld"),
            ("water", "wˈɔːɾɚ"),
            ("reading", "ɹˈiːdɪŋ"),
            ("thought", "θˈɔːt"),
            ("church", "tʃˈɜːtʃ"),
            ("computer", "kəmpjˈuːɾɚ"),
            ("sorry", "sˈɑːɹi"),
            ("square", "skwˈɛɹ"),
        ] {
            assert_eq!(word_sounds(word).as_deref(), Some(said), "{word}");
        }
    }

    #[test]
    fn sentences_keep_their_pauses_and_weak_words() {
        assert_eq!(
            sentences("Hello there, this is a test. Is it working? Yes!"),
            ["həlˈoʊ ðˈɛɹ, ðɪs ɪz ɐ tˈɛst.", "ɪz ɪt wˈɜːkɪŋ?", "jˈɛs!"]
        );
        assert_eq!(sentences("ok"), ["ˈoʊkˈeɪ."]);
        assert!(sentences("🎉 ...").is_empty());
    }

    #[test]
    fn numbers_are_said() {
        let said = |t: &str| {
            tokens(t)
                .into_iter()
                .filter_map(|t| match t {
                    Token::Word(w) => Some(w),
                    Token::Pause(_) => None,
                })
                .collect::<Vec<_>>()
                .join(" ")
        };
        assert_eq!(said("1,234"), "one thousand two hundred thirty four");
        assert_eq!(said("$5.50"), "five dollars and fifty cents");
        assert_eq!(said("$1"), "one dollar");
        assert_eq!(said("3.14"), "three point one four");
        assert_eq!(said("2nd 21st 40th"), "second twenty first fortieth");
        assert_eq!(said("1984 2026 1905 2000"), "nineteen eighty four twenty twenty six nineteen oh five two thousand");
        assert_eq!(said("50% 4k"), "fifty percent four k");
        assert_eq!(said("007"), "zero zero seven");
    }

    #[test]
    fn words_not_in_the_list_are_made_up() {
        // Made from listed words.
        assert!(phones_of("gameplays").is_some());
        assert_eq!(derived("streamers"), derived("streamer").map(|p| format!("{p} Z")));
        // Short capitals spelled, short vowelless words too.
        assert_eq!(word_sounds("GG").as_deref(), Some("dʒˈiːdʒˈiː"));
        assert_eq!(word_sounds("brb").as_deref(), Some("bˈiːˈɑːɹbˈiː"));
        // Sounded out.
        assert_eq!(sounded_out("zorblat"), "Z AO1 R B L AE0 T");
        assert_eq!(sounded_out("miscord"), "M IH1 S K AO0 R D");
        // Not English letters: nothing.
        assert_eq!(word_sounds("日本"), None);
    }
}
