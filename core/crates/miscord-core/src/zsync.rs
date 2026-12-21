//! Updating a file by its pieces, from a `.zsync` control file (zsync 0.6,
//! as appimagetool writes beside each release's AppImage): the blocks of
//! the new file that the old one already has, anywhere in it, are copied
//! across, and only the rest are downloaded, by range. The whole is then
//! checked against the control file's SHA-1, and the caller checks it
//! against the release's own checksums as well.
//!
//! The control file lists, for each block of the new file, a weak rolling
//! checksum (zsync's `rsum`) and the start of its MD4. The old file is
//! rolled through a byte at a time, and where the weak checksums of
//! `seq_matches` blocks in a row match, their MD4s are compared.

use std::collections::HashMap;
use std::io::{Read, Seek, SeekFrom, Write};
use std::path::Path;

use md4::{Digest, Md4};
use sha1::Sha1;

use crate::session::{Error, Result};

/// A `.zsync` control file.
#[derive(Debug, Clone)]
pub struct Control {
    pub blocksize: usize,
    pub length: u64,
    /// The new file's address, perhaps relative to the control file's.
    pub url: String,
    pub sha1: [u8; 20],
    /// How many blocks in a row must match before one is taken.
    seq_matches: usize,
    rsum_bytes: usize,
    checksum_bytes: usize,
    blocks: Vec<Sums>,
}

#[derive(Debug, Clone, Copy)]
struct Sums {
    /// The weak checksum's last `rsum_bytes` bytes, as a number.
    rsum: u32,
    /// The MD4's first `checksum_bytes` bytes, the rest zero.
    md4: [u8; 16],
}

fn invalid(what: &str) -> Error {
    Error::Timeline(format!("the update's piece list {what}"))
}

impl Control {
    /// Reads a control file: its header lines, a blank line, then each
    /// block's checksums.
    pub fn parse(bytes: &[u8]) -> Result<Self> {
        let end = bytes.windows(2).position(|w| w == b"\n\n").ok_or_else(|| invalid("has no end to its header"))?;
        let header = std::str::from_utf8(&bytes[..end]).map_err(|_| invalid("isn't text"))?;
        let mut fields = HashMap::new();
        for line in header.lines() {
            if let Some((k, v)) = line.split_once(':') {
                fields.insert(k.trim(), v.trim());
            }
        }
        let field = |k: &str| fields.get(k).copied().ok_or_else(|| invalid(&format!("has no {k}")));
        let number = |k: &str| field(k)?.parse::<u64>().map_err(|_| invalid(&format!("has an odd {k}")));
        let blocksize = number("Blocksize")? as usize;
        let length = number("Length")?;
        let lengths: Vec<usize> = field("Hash-Lengths")?.split(',').filter_map(|n| n.trim().parse().ok()).collect();
        let [seq_matches, rsum_bytes, checksum_bytes] = lengths[..] else {
            return Err(invalid("has odd Hash-Lengths"));
        };
        if !(1..=2).contains(&seq_matches)
            || !(1..=4).contains(&rsum_bytes)
            || !(3..=16).contains(&checksum_bytes)
            || !blocksize.is_power_of_two()
            || blocksize < 256
        {
            return Err(invalid("has odd sizes"));
        }
        let mut sha1 = [0u8; 20];
        let hex = field("SHA-1")?;
        if hex.len() != 40 {
            return Err(invalid("has an odd SHA-1"));
        }
        for (i, byte) in sha1.iter_mut().enumerate() {
            *byte = u8::from_str_radix(&hex[i * 2..i * 2 + 2], 16).map_err(|_| invalid("has an odd SHA-1"))?;
        }
        let count = length.div_ceil(blocksize as u64) as usize;
        let body = &bytes[end + 2..];
        let each = rsum_bytes + checksum_bytes;
        if body.len() < count * each {
            return Err(invalid("is cut short"));
        }
        let blocks = body
            .chunks_exact(each)
            .take(count)
            .map(|b| {
                let rsum = b[..rsum_bytes].iter().fold(0u32, |n, &x| (n << 8) | x as u32);
                let mut md4 = [0u8; 16];
                md4[..checksum_bytes].copy_from_slice(&b[rsum_bytes..]);
                Sums { rsum, md4 }
            })
            .collect();
        Ok(Self {
            blocksize,
            length,
            url: field("URL")?.to_owned(),
            sha1,
            seq_matches,
            rsum_bytes,
            checksum_bytes,
            blocks,
        })
    }

    fn rsum_mask(&self) -> u32 {
        if self.rsum_bytes == 4 { u32::MAX } else { (1 << (8 * self.rsum_bytes)) - 1 }
    }

    fn md4(&self, block: &[u8]) -> [u8; 16] {
        let mut out = [0u8; 16];
        out[..self.checksum_bytes].copy_from_slice(&md4_padded(block, self.blocksize)[..self.checksum_bytes]);
        out
    }

    /// The new file's block `i`: where it starts and how long it is.
    fn block_range(&self, i: usize) -> (u64, usize) {
        let start = (i * self.blocksize) as u64;
        (start, (self.length - start).min(self.blocksize as u64) as usize)
    }
}

/// zsync's weak checksum of a block, as `a << 16 | b`.
fn rsum(block: &[u8]) -> (u16, u16) {
    let (mut a, mut b) = (0u16, 0u16);
    for (i, &c) in block.iter().enumerate() {
        a = a.wrapping_add(c as u16);
        b = b.wrapping_add(((block.len() - i) as u16).wrapping_mul(c as u16));
    }
    (a, b)
}

fn joined((a, b): (u16, u16)) -> u32 {
    (a as u32) << 16 | b as u32
}

/// A block's MD4, a short last block taken with zeros after it.
fn md4_padded(block: &[u8], blocksize: usize) -> [u8; 16] {
    let mut hash = Md4::new();
    hash.update(block);
    if block.len() < blocksize {
        hash.update(vec![0u8; blocksize - block.len()]);
    }
    hash.finalize().into()
}

/// Where in `seed` each of the new file's blocks is found, if it is.
pub fn found_in(control: &Control, seed: &[u8]) -> Vec<Option<u64>> {
    let size = control.blocksize;
    let seq = control.seq_matches;
    let n = control.blocks.len();
    let mut found = vec![None; n];
    let mask = control.rsum_mask();
    let key = |first: u32, second: u32| (first as u64) << 32 | second as u64;
    // Blocks by their weak checksums (with the next one's, when they're
    // matched in pairs), and a quick filter in front, so most of the old
    // file's positions cost no more than a bit looked at.
    let mut index: HashMap<u64, Vec<u32>> = HashMap::new();
    for i in 0..n {
        let second = match seq {
            2 if i + 1 < n => control.blocks[i + 1].rsum,
            2 => continue,
            _ => 0,
        };
        index.entry(key(control.blocks[i].rsum, second)).or_default().push(i as u32);
    }
    const FILTER_BITS: u32 = 24;
    let slot = |k: u64| (k.wrapping_mul(0x9E37_79B9_7F4A_7C15) >> (64 - FILTER_BITS)) as usize;
    let mut filter = vec![0u64; 1 << (FILTER_BITS - 6)];
    for &k in index.keys() {
        let s = slot(k);
        filter[s >> 6] |= 1 << (s & 63);
    }
    let window = size * seq;
    if seed.len() < window {
        return found;
    }
    let shift = size.trailing_zeros();
    let mut p = 0usize;
    let mut first = rsum(&seed[..size]);
    let mut second = if seq == 2 { rsum(&seed[size..2 * size]) } else { (0, 0) };
    loop {
        let k = key(joined(first) & mask, if seq == 2 { joined(second) & mask } else { 0 });
        let s = slot(k);
        let mut jumped = false;
        if filter[s >> 6] & (1 << (s & 63)) != 0
            && let Some(candidates) = index.get(&k)
        {
            let strong = control.md4(&seed[p..p + size]);
            let next = (seq == 2).then(|| control.md4(&seed[p + size..p + 2 * size]));
            for &i in candidates {
                let i = i as usize;
                if control.blocks[i].md4 == strong && next.is_none_or(|next| control.blocks[i + 1].md4 == next) {
                    found[i].get_or_insert(p as u64);
                    if seq == 2 {
                        found[i + 1].get_or_insert((p + size) as u64);
                    }
                    jumped = true;
                }
            }
        }
        if jumped {
            // On past what matched, as zsync does.
            p += size;
            if p + window > seed.len() {
                break;
            }
            first = rsum(&seed[p..p + size]);
            if seq == 2 {
                second = rsum(&seed[p + size..p + 2 * size]);
            }
            continue;
        }
        if p + window >= seed.len() {
            break;
        }
        let roll = |(a, b): (u16, u16), old: u8, new: u8| {
            let a = a.wrapping_add(new as u16).wrapping_sub(old as u16);
            (a, b.wrapping_add(a).wrapping_sub((old as u16) << shift))
        };
        first = roll(first, seed[p], seed[p + size]);
        if seq == 2 {
            second = roll(second, seed[p + size], seed[p + 2 * size]);
        }
        p += 1;
    }
    found
}

/// Byte ranges of the new file still to download, `[start, end)`: the
/// blocks not found, with small gaps between them taken too, so there are
/// fewer requests.
pub fn missing_ranges(control: &Control, found: &[Option<u64>]) -> Vec<(u64, u64)> {
    const GAP: u64 = 64 * 1024;
    let mut ranges: Vec<(u64, u64)> = Vec::new();
    for (i, at) in found.iter().enumerate() {
        if at.is_some() {
            continue;
        }
        let (start, len) = control.block_range(i);
        let end = start + len as u64;
        match ranges.last_mut() {
            Some(last) if start <= last.1 + GAP => last.1 = end,
            _ => ranges.push((start, end)),
        }
    }
    ranges
}

/// How an update by pieces went.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Outcome {
    /// Bytes downloaded.
    pub fetched: u64,
    /// The new file's size.
    pub length: u64,
}

/// Writes the new file described by the control file at `control_url` to
/// `out`, from `seed` (the old one) and what's missing from it, downloaded.
/// `progress` hears bytes downloaded so far out of those to download, and
/// stops it by answering false. Checked against the control file's SHA-1;
/// `out` is removed if anything fails.
pub async fn update(
    control_url: &str,
    seed: &Path,
    out: &Path,
    progress: impl Fn(u64, u64) -> bool + Send,
) -> Result<Outcome> {
    let result = update_inner(control_url, seed, out, progress).await;
    if result.is_err() {
        let _ = std::fs::remove_file(out);
    }
    result
}

async fn update_inner(
    control_url: &str,
    seed: &Path,
    out: &Path,
    progress: impl Fn(u64, u64) -> bool + Send,
) -> Result<Outcome> {
    let http = crate::net::http();
    let failed = |what: &'static str| move |e: reqwest::Error| Error::Timeline(format!("{what}: {e}"));
    let bytes = http
        .get(control_url)
        .send()
        .await
        .and_then(|r| r.error_for_status())
        .map_err(failed("the update's piece list"))?
        .bytes()
        .await
        .map_err(failed("the update's piece list"))?;
    let control = Control::parse(&bytes)?;
    let url = reqwest::Url::parse(control_url)
        .and_then(|base| base.join(&control.url))
        .map_err(|_| invalid("has an odd URL"))?;
    assemble(&control, url, seed, out, progress).await
}

/// [update]'s work once the control file's read: the file at `url`, from
/// `seed` and its missing pieces.
async fn assemble(
    control: &Control,
    url: reqwest::Url,
    seed: &Path,
    out: &Path,
    progress: impl Fn(u64, u64) -> bool + Send,
) -> Result<Outcome> {
    let http = crate::net::http();
    let failed = |what: &'static str| move |e: reqwest::Error| Error::Timeline(format!("{what}: {e}"));
    // Finding what the old file has, and putting it in place, off the
    // async threads: it's reading and checksumming the whole old file.
    let (seed, out_path, control2) = (seed.to_owned(), out.to_owned(), control.clone());
    let found = tokio::task::spawn_blocking(move || -> Result<Vec<Option<u64>>> {
        let old = std::fs::read(&seed)?;
        let found = found_in(&control2, &old);
        let mut file = std::fs::File::create(&out_path)?;
        file.set_len(control2.length)?;
        for (i, at) in found.iter().enumerate() {
            if let Some(at) = at {
                let (start, len) = control2.block_range(i);
                file.seek(SeekFrom::Start(start))?;
                file.write_all(&old[*at as usize..(*at as usize + len).min(old.len())])?;
            }
        }
        Ok(found)
    })
    .await
    .map_err(|e| Error::Timeline(e.to_string()))??;

    let ranges = missing_ranges(control, &found);
    let total: u64 = ranges.iter().map(|(s, e)| e - s).sum();
    let mut fetched = 0u64;
    if !progress(0, total) {
        return Err(Error::Timeline("stopped".into()));
    }
    let mut file = std::fs::OpenOptions::new().write(true).open(out)?;
    for (start, end) in ranges {
        let mut response = http
            .get(url.clone())
            .header("Range", format!("bytes={start}-{}", end - 1))
            .send()
            .await
            .and_then(|r| r.error_for_status())
            .map_err(failed("the update's pieces"))?;
        if response.status() != reqwest::StatusCode::PARTIAL_CONTENT {
            return Err(Error::Timeline("the update's server doesn't send pieces".into()));
        }
        file.seek(SeekFrom::Start(start))?;
        let mut at = start;
        while let Some(chunk) = response.chunk().await.map_err(failed("the update's pieces"))? {
            if at + chunk.len() as u64 > end {
                return Err(Error::Timeline("the update's server sent too much".into()));
            }
            file.write_all(&chunk)?;
            at += chunk.len() as u64;
            fetched += chunk.len() as u64;
            if !progress(fetched, total) {
                return Err(Error::Timeline("stopped".into()));
            }
        }
        if at != end {
            return Err(Error::Timeline("the update's server sent too little".into()));
        }
    }
    file.sync_all()?;
    drop(file);

    let (out_path, want) = (out.to_owned(), control.sha1);
    let matches = tokio::task::spawn_blocking(move || -> Result<bool> {
        let mut file = std::fs::File::open(out_path)?;
        let mut hash = Sha1::new();
        let mut buf = vec![0u8; 1 << 20];
        loop {
            let n = file.read(&mut buf)?;
            if n == 0 {
                break;
            }
            hash.update(&buf[..n]);
        }
        Ok(<[u8; 20]>::from(hash.finalize()) == want)
    })
    .await
    .map_err(|e| Error::Timeline(e.to_string()))??;
    if !matches {
        return Err(Error::Timeline("the update put together from pieces isn't the release's".into()));
    }
    Ok(Outcome { fetched, length: control.length })
}

/// A control file for `data`, as zsyncmake writes one: for tests, and for
/// seeing what an update would download.
pub fn make(data: &[u8], blocksize: usize, url: &str, hash_lengths: (usize, usize, usize)) -> Vec<u8> {
    let (seq, rsum_bytes, checksum_bytes) = hash_lengths;
    let sha1: [u8; 20] = Sha1::digest(data).into();
    let hex: String = sha1.iter().map(|b| format!("{b:02x}")).collect();
    let mut out = format!(
        "zsync: 0.6.2\nFilename: {url}\nBlocksize: {blocksize}\nLength: {}\nHash-Lengths: {seq},{rsum_bytes},{checksum_bytes}\nURL: {url}\nSHA-1: {hex}\n\n",
        data.len()
    )
    .into_bytes();
    for block in data.chunks(blocksize) {
        let mut padded = block.to_vec();
        padded.resize(blocksize, 0);
        let r = joined(rsum(&padded)).to_be_bytes();
        out.extend_from_slice(&r[4 - rsum_bytes..]);
        out.extend_from_slice(&md4_padded(block, blocksize)[..checksum_bytes]);
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    fn noise(len: usize, seed: u64) -> Vec<u8> {
        let mut x = seed;
        (0..len)
            .map(|_| {
                x ^= x << 13;
                x ^= x >> 7;
                x ^= x << 17;
                x as u8
            })
            .collect()
    }

    #[test]
    fn rolling_matches_a_fresh_sum() {
        let data = noise(5000, 1);
        let size = 1024usize;
        let shift = size.trailing_zeros();
        let mut r = rsum(&data[..size]);
        for p in 0..data.len() - size {
            let (old, new) = (data[p], data[p + size]);
            let a = r.0.wrapping_add(new as u16).wrapping_sub(old as u16);
            r = (a, r.1.wrapping_add(a).wrapping_sub((old as u16) << shift));
            assert_eq!(r, rsum(&data[p + 1..p + 1 + size]), "at {p}");
        }
    }

    #[test]
    fn a_shifted_and_edited_file_needs_only_what_changed() {
        let size = 1024;
        let old = noise(200 * size + 300, 2);
        // New: 123 bytes put in at the start, a stretch in the middle
        // changed, and the end cut, so most blocks move.
        let mut new = noise(123, 3);
        new.extend_from_slice(&old[..100 * size]);
        new.extend_from_slice(&noise(3 * size, 4));
        new.extend_from_slice(&old[103 * size..190 * size + 17]);
        for lengths in [(2, 2, 5), (1, 4, 16), (2, 3, 4)] {
            let control = Control::parse(&make(&new, size, "new.AppImage", lengths)).unwrap();
            assert_eq!(control.length, new.len() as u64);
            let found = found_in(&control, &old);
            let missing: u64 = missing_ranges(&control, &found).iter().map(|(s, e)| e - s).sum();
            // Every block found is truly the new file's.
            for (i, at) in found.iter().enumerate() {
                if let Some(at) = at {
                    let (start, len) = control.block_range(i);
                    assert_eq!(&old[*at as usize..*at as usize + len], &new[start as usize..start as usize + len]);
                }
            }
            // What's new, and a block or two either side of each change.
            assert!(missing < 12 * size as u64, "{lengths:?}: {missing} bytes to fetch");
        }
    }

    /// How much of one AppImage an update from another would download:
    /// `MISCORD_ZSYNC_OLD=… MISCORD_ZSYNC_NEW=… cargo test -- --ignored --nocapture zsync`.
    #[test]
    #[ignore]
    fn what_an_update_downloads() {
        let (Ok(old), Ok(new)) = (std::env::var("MISCORD_ZSYNC_OLD"), std::env::var("MISCORD_ZSYNC_NEW")) else {
            return;
        };
        let (old, new) = (std::fs::read(old).unwrap(), std::fs::read(new).unwrap());
        for size in [2048, 4096] {
            let control = Control::parse(&make(&new, size, "new", (2, 3, 5))).unwrap();
            let started = std::time::Instant::now();
            let found = found_in(&control, &old);
            let missing: u64 = missing_ranges(&control, &found).iter().map(|(s, e)| e - s).sum();
            println!(
                "blocks of {size}: {} of {} MB to download ({:.0}%), {} requests, {:.1}s",
                missing >> 20,
                new.len() >> 20,
                missing as f64 * 100.0 / new.len() as f64,
                missing_ranges(&control, &found).len(),
                started.elapsed().as_secs_f64()
            );
        }
    }

    /// A real control file, as appimagetool writes it, read and used:
    /// `MISCORD_ZSYNC_CONTROL=….zsync MISCORD_ZSYNC_OLD=… MISCORD_ZSYNC_NEW=…`.
    /// What's found in the old file is the new one's, and the new one is
    /// what the control file's SHA-1 says.
    #[test]
    #[ignore]
    fn a_real_control_file() {
        let (Ok(control), Ok(old), Ok(new)) = (
            std::env::var("MISCORD_ZSYNC_CONTROL"),
            std::env::var("MISCORD_ZSYNC_OLD"),
            std::env::var("MISCORD_ZSYNC_NEW"),
        ) else {
            return;
        };
        let control = Control::parse(&std::fs::read(control).unwrap()).unwrap();
        let (old, new) = (std::fs::read(old).unwrap(), std::fs::read(new).unwrap());
        assert_eq!(control.length, new.len() as u64);
        assert_eq!(<[u8; 20]>::from(Sha1::digest(&new)), control.sha1);
        let found = found_in(&control, &old);
        for (i, at) in found.iter().enumerate() {
            if let Some(at) = at {
                let (start, len) = control.block_range(i);
                assert_eq!(
                    &old[*at as usize..*at as usize + len],
                    &new[start as usize..start as usize + len],
                    "block {i}"
                );
            }
        }
        let missing: u64 = missing_ranges(&control, &found).iter().map(|(s, e)| e - s).sum();
        println!(
            "blocks of {}, lengths {},{},{}: {} of {} MB to download, URL {}",
            control.blocksize,
            control.seq_matches,
            control.rsum_bytes,
            control.checksum_bytes,
            missing >> 20,
            new.len() >> 20,
            control.url
        );
    }

    /// An update from GitHub as a release's would be, by range through its
    /// redirect: `MISCORD_ZSYNC_OLD=<0.44.0 AppImage> MISCORD_ZSYNC_NEW=<0.45.1 AppImage>`,
    /// the new one also fetched from the v0.45.1 release.
    #[tokio::test]
    #[ignore]
    async fn an_update_from_github() {
        let (Ok(old), Ok(new)) = (std::env::var("MISCORD_ZSYNC_OLD"), std::env::var("MISCORD_ZSYNC_NEW")) else {
            return;
        };
        let bytes = std::fs::read(&new).unwrap();
        let name = "Miscord-0.45.1-x86_64.AppImage";
        let control = Control::parse(&make(&bytes, 4096, name, (2, 2, 5))).unwrap();
        let url = reqwest::Url::parse("https://github.com/SuperFes/Miscord/releases/download/v0.45.1/")
            .unwrap()
            .join(name)
            .unwrap();
        let out = std::env::temp_dir().join(format!("miscord-zsync-{}", std::process::id()));
        let outcome = assemble(&control, url, old.as_ref(), &out, |_, _| true).await;
        let written = std::fs::read(&out);
        let _ = std::fs::remove_file(&out);
        let outcome = outcome.unwrap();
        assert_eq!(written.unwrap(), bytes);
        println!("{} of {} MB downloaded", outcome.fetched >> 20, outcome.length >> 20);
    }

    #[test]
    fn odd_control_files_are_refused() {
        assert!(Control::parse(b"zsync: 0.6.2\nBlocksize: 1000\n").is_err());
        let good = make(&noise(5000, 5), 2048, "x", (2, 2, 5));
        assert!(Control::parse(&good[..good.len() - 1]).is_err());
        assert!(Control::parse(&good).is_ok());
    }
}
