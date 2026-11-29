//! Placing a room among its siblings in a space with `m.space.child`
//! `order` strings, as dragging channels and categories does.
//!
//! The spec sorts by `order` (printable ASCII, at most 50 characters),
//! then puts rooms without one last. A move writes one new `order` between
//! its neighbours when it can; otherwise it renumbers the siblings, writing
//! only the ones that change.

/// A sibling as listed, in its current order.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Sibling {
    pub room_id: String,
    pub order: Option<String>,
}

const MAX_LEN: usize = 50;
/// Characters map to digits 0..=94 (space to `~`); base 95.
const BASE: u32 = 95;

fn valid(order: &str) -> bool {
    !order.is_empty() && order.len() <= MAX_LEN && order.bytes().all(|b| (0x20..=0x7e).contains(&b))
}

fn digits(s: &str) -> Vec<u32> {
    s.bytes().map(|b| u32::from(b - 0x20)).collect()
}

/// A string sorting strictly between `lo` and `hi` (the start or end of
/// the list when missing), if there is a short enough one.
pub fn between(lo: Option<&str>, hi: Option<&str>) -> Option<String> {
    // Read the strings as base-95 fractions in [0, 1); no `hi` is 1.
    let a = lo.map(digits).unwrap_or_default();
    let b = hi.map(digits);
    let len = a.len().max(b.as_ref().map_or(0, Vec::len)) + 1;
    let digit = |v: &[u32], i: usize| v.get(i).copied().unwrap_or(0);
    // Sum, least significant digit first, with an integer part on top.
    let mut sum = vec![0; len];
    let mut carry = 0;
    let mut whole = if b.is_none() { 1 } else { 0 };
    for i in (0..len).rev() {
        let s = digit(&a, i) + b.as_ref().map_or(0, |b| digit(b, i)) + carry;
        sum[i] = s % BASE;
        carry = s / BASE;
    }
    whole += carry;
    // Halve it.
    let mut out = Vec::with_capacity(len + 1);
    let mut rest = whole;
    for d in sum {
        let v = rest * BASE + d;
        out.push(v / 2);
        rest = v % 2;
    }
    if rest == 1 {
        out.push(BASE / 2);
    }
    while out.last() == Some(&0) {
        out.pop();
    }
    let key: String = out.iter().map(|d| char::from(0x20 + *d as u8)).collect();
    let above = lo.is_none_or(|lo| key.as_str() > lo);
    let below = hi.is_none_or(|hi| key.as_str() < hi);
    (valid(&key) && above && below).then_some(key)
}

/// Evenly spread keys for `n` rooms, two characters each while that's enough.
fn spread(n: usize) -> Vec<String> {
    let width = if n < 90 { 1 } else { 2 };
    let room = (BASE as usize).pow(width) - 1;
    (1..=n)
        .map(|i| {
            let mut v = i * room / (n + 1);
            let mut key = vec![0u8; width as usize];
            for slot in key.iter_mut().rev() {
                *slot = 0x20 + (v % BASE as usize) as u8;
                v /= BASE as usize;
            }
            String::from_utf8(key).expect("printable ASCII").trim_end().to_owned()
        })
        .collect()
}

fn order(s: Option<&Sibling>) -> Option<&str> {
    s.and_then(|s| s.order.as_deref().filter(|o| valid(o)))
}

/// The `order` writes that put `child` just before `before`, or last when
/// that's `None`, among `siblings` (in their current order; `child` may be
/// among them already). Returns (room ID, new order) pairs.
pub fn place(siblings: &[Sibling], child: &str, before: Option<&str>) -> Vec<(String, String)> {
    let mut list: Vec<Sibling> = siblings.iter().filter(|s| s.room_id != child).cloned().collect();
    let at = before
        .and_then(|b| list.iter().position(|s| s.room_id == b))
        .unwrap_or(list.len());
    let prev = at.checked_sub(1).map(|i| &list[i]);
    let next = list.get(at);
    let prev_ok = prev.is_none() || order(prev).is_some();
    let next_ok = next.is_none() || order(next).is_some();
    if prev_ok
        && next_ok
        && let Some(key) = between(order(prev), order(next))
    {
        return vec![(child.to_owned(), key)];
    }
    let current = siblings
        .iter()
        .find(|s| s.room_id == child)
        .and_then(|s| s.order.clone());
    list.insert(
        at,
        Sibling {
            room_id: child.to_owned(),
            order: current,
        },
    );
    list.iter()
        .zip(spread(list.len()))
        .filter(|(s, key)| s.order.as_deref() != Some(key.as_str()))
        .map(|(s, key)| (s.room_id.clone(), key))
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sib(id: &str, order: Option<&str>) -> Sibling {
        Sibling {
            room_id: id.into(),
            order: order.map(Into::into),
        }
    }

    /// The siblings' order after applying `writes`, sorted as the spec says.
    fn after(siblings: &[Sibling], writes: &[(String, String)], child: &str) -> Vec<String> {
        let mut all: Vec<Sibling> = siblings.to_vec();
        if !all.iter().any(|s| s.room_id == child) {
            all.push(sib(child, None));
        }
        for (id, key) in writes {
            all.iter_mut().find(|s| &s.room_id == id).unwrap().order = Some(key.clone());
        }
        let mut indexed: Vec<_> = all.iter().enumerate().collect();
        indexed.sort_by(|(i, a), (j, b)| match (&a.order, &b.order) {
            (Some(x), Some(y)) => x.cmp(y).then(i.cmp(j)),
            (Some(_), None) => std::cmp::Ordering::Less,
            (None, Some(_)) => std::cmp::Ordering::Greater,
            (None, None) => i.cmp(j),
        });
        indexed.into_iter().map(|(_, s)| s.room_id.clone()).collect()
    }

    #[test]
    fn between_sorts_strictly_inside() {
        for (lo, hi) in [
            (None, None),
            (Some("a"), Some("b")),
            (Some("a"), Some("a!")),
            (None, Some("!")),
            (Some("~~"), None),
        ] {
            let key = between(lo, hi).unwrap_or_else(|| panic!("nothing between {lo:?} and {hi:?}"));
            assert!(
                lo.is_none_or(|lo| key.as_str() > lo) && hi.is_none_or(|hi| key.as_str() < hi),
                "{lo:?} {key:?} {hi:?}"
            );
        }
        assert_eq!(between(Some("a"), Some("a")), None);
    }

    #[test]
    fn a_move_between_ordered_neighbours_writes_one_key() {
        let siblings = [sib("!a", Some("a")), sib("!b", Some("b")), sib("!c", Some("c"))];
        let writes = place(&siblings, "!c", Some("!b"));
        assert_eq!(writes.len(), 1);
        assert_eq!(after(&siblings, &writes, "!c"), ["!a", "!c", "!b"]);
        let writes = place(&siblings, "!a", None);
        assert_eq!(writes.len(), 1);
        assert_eq!(after(&siblings, &writes, "!a"), ["!b", "!c", "!a"]);
    }

    #[test]
    fn unordered_siblings_are_numbered_when_needed() {
        let siblings = [sib("!a", None), sib("!b", None), sib("!c", None)];
        let writes = place(&siblings, "!c", Some("!a"));
        assert_eq!(after(&siblings, &writes, "!c"), ["!c", "!a", "!b"]);
        // A newcomer from another category, dropped in the middle.
        let writes = place(&siblings, "!new", Some("!b"));
        assert_eq!(after(&siblings, &writes, "!new"), ["!a", "!new", "!b", "!c"]);
    }

    #[test]
    fn many_moves_keep_working() {
        let mut siblings: Vec<Sibling> = (0..6).map(|i| sib(&format!("!{i}"), None)).collect();
        for step in 0..200 {
            let child = format!("!{}", step % 6);
            let before = format!("!{}", (step * 7 + 1) % 6);
            let writes = place(&siblings, &child, (child != before).then_some(before.as_str()));
            let want = {
                let mut ids: Vec<String> = siblings
                    .iter()
                    .map(|s| s.room_id.clone())
                    .filter(|id| *id != child)
                    .collect();
                let at = ids.iter().position(|id| *id == before).unwrap_or(ids.len());
                ids.insert(at, child.clone());
                ids
            };
            let got = after(&siblings, &writes, &child);
            assert_eq!(got, want, "step {step}");
            for (id, key) in &writes {
                assert!(valid(key), "{key:?}");
                siblings.iter_mut().find(|s| &s.room_id == id).unwrap().order = Some(key.clone());
            }
            siblings.sort_by(|a, b| a.order.cmp(&b.order));
        }
    }

    #[test]
    fn spread_keys_rise() {
        for n in [1, 5, 89, 90, 300] {
            let keys = spread(n);
            assert!(
                keys.windows(2).all(|w| w[0] < w[1]) && keys.iter().all(|k| valid(k)),
                "{n}"
            );
        }
    }
}
