//! A video's size and length from its MP4, QuickTime, WebM or Matroska
//! headers, without decoding it, for the event other clients size their
//! players by.

/// Width, height and length in milliseconds of an MP4, QuickTime, WebM or
/// Matroska video.
pub fn details(data: &[u8]) -> Option<(u32, u32, u64)> {
    mp4_details(data).or_else(|| matroska_details(data))
}

/// Width, height (upright) and length in milliseconds, when `data` is an
/// MP4 or QuickTime file with a video track.
pub fn mp4_details(data: &[u8]) -> Option<(u32, u32, u64)> {
    let moov = boxes(data).find(|(kind, _)| kind == b"moov")?.1;
    let mut duration = None;
    let mut size = None;
    for (kind, body) in boxes(moov) {
        match &kind {
            b"mvhd" => duration = movie_duration(body),
            b"trak" if size.is_none() && is_video(body) => {
                size = boxes(body)
                    .find(|(k, _)| k == b"tkhd")
                    .and_then(|(_, tkhd)| track_size(tkhd));
            }
            _ => {}
        }
    }
    let (width, height) = size?;
    Some((width, height, duration?))
}

/// The boxes directly in `data`, as (type, contents).
pub(crate) fn boxes(mut data: &[u8]) -> impl Iterator<Item = ([u8; 4], &[u8])> {
    std::iter::from_fn(move || {
        let size = u32::from_be_bytes(data.get(..4)?.try_into().ok()?) as u64;
        let kind: [u8; 4] = data.get(4..8)?.try_into().ok()?;
        let (header, size) = match size {
            // To the end of the file.
            0 => (8, data.len() as u64),
            1 => (16, u64::from_be_bytes(data.get(8..16)?.try_into().ok()?)),
            n => (8, n),
        };
        let size = usize::try_from(size).ok().filter(|&s| s >= header && s <= data.len())?;
        let body = &data[header..size];
        data = &data[size..];
        Some((kind, body))
    })
}

pub(crate) fn u32_at(data: &[u8], at: usize) -> Option<u32> {
    Some(u32::from_be_bytes(data.get(at..at + 4)?.try_into().ok()?))
}

/// `mvhd`: the movie's length in milliseconds.
fn movie_duration(mvhd: &[u8]) -> Option<u64> {
    let (scale, length) = match mvhd.first()? {
        0 => (u32_at(mvhd, 12)?, u64::from(u32_at(mvhd, 16)?)),
        1 => (
            u32_at(mvhd, 20)?,
            u64::from_be_bytes(mvhd.get(24..32)?.try_into().ok()?),
        ),
        _ => return None,
    };
    (scale > 0).then(|| length.saturating_mul(1000) / u64::from(scale))
}

/// Whether a `trak` is video: its `mdia/hdlr` says `vide`.
pub(crate) fn is_video(trak: &[u8]) -> bool {
    boxes(trak)
        .find(|(k, _)| k == b"mdia")
        .and_then(|(_, mdia)| boxes(mdia).find(|(k, _)| k == b"hdlr"))
        .is_some_and(|(_, hdlr)| hdlr.get(8..12) == Some(b"vide"))
}

/// `tkhd`: the track's size, turned upright when its matrix rotates it a
/// quarter turn, as phones record portrait videos.
fn track_size(tkhd: &[u8]) -> Option<(u32, u32)> {
    let matrix = match tkhd.first()? {
        0 => 40,
        1 => 52,
        _ => return None,
    };
    let a = u32_at(tkhd, matrix)? as i32;
    let b = u32_at(tkhd, matrix + 4)? as i32;
    let width = u32_at(tkhd, matrix + 36)? >> 16;
    let height = u32_at(tkhd, matrix + 40)? >> 16;
    if width == 0 || height == 0 {
        return None;
    }
    let quarter_turn = a == 0 && b.unsigned_abs() == 0x10000;
    Some(if quarter_turn { (height, width) } else { (width, height) })
}

/// Matroska's element IDs we look for.
pub(crate) const EBML: u64 = 0x1A45_DFA3;
pub(crate) const SEGMENT: u64 = 0x1853_8067;
const INFO: u64 = 0x1549_A966;
const TIMECODE_SCALE: u64 = 0x2A_D7B1;
const DURATION: u64 = 0x4489;
pub(crate) const TRACKS: u64 = 0x1654_AE6B;
pub(crate) const TRACK_ENTRY: u64 = 0xAE;
pub(crate) const TRACK_TYPE: u64 = 0x83;
const VIDEO: u64 = 0xE0;
const PIXEL_WIDTH: u64 = 0xB0;
const PIXEL_HEIGHT: u64 = 0xBA;

/// Width, height and length in milliseconds, when `data` is WebM or
/// Matroska with a video track. Live recordings may not say how long they
/// are; then there's no answer.
pub fn matroska_details(data: &[u8]) -> Option<(u32, u32, u64)> {
    let (id, _) = elements(data).next()?;
    if id != EBML {
        return None;
    }
    let segment = elements(data).find(|(id, _)| *id == SEGMENT)?.1;
    let mut scale = 1_000_000u64;
    let mut duration = None;
    let mut size = None;
    for (id, body) in elements(segment) {
        match id {
            INFO => {
                for (id, value) in elements(body) {
                    match id {
                        TIMECODE_SCALE => scale = uint(value)?,
                        DURATION => duration = float(value),
                        _ => {}
                    }
                }
            }
            TRACKS if size.is_none() => {
                size = elements(body)
                    .filter(|(id, _)| *id == TRACK_ENTRY)
                    .find_map(|(_, entry)| {
                        let is_video = elements(entry).any(|(id, v)| id == TRACK_TYPE && uint(v) == Some(1));
                        let video = elements(entry).find(|(id, _)| *id == VIDEO)?.1;
                        let get = |want| elements(video).find(|(id, _)| *id == want).and_then(|(_, v)| uint(v));
                        is_video.then_some(())?;
                        Some((
                            u32::try_from(get(PIXEL_WIDTH)?).ok()?,
                            u32::try_from(get(PIXEL_HEIGHT)?).ok()?,
                        ))
                    });
            }
            _ => {}
        }
        if size.is_some() && duration.is_some() {
            break;
        }
    }
    let (width, height) = size?;
    // Duration counts in ticks of `scale` nanoseconds.
    let ms = duration? * scale as f64 / 1_000_000.0;
    Some((width, height, ms as u64))
}

/// A variable-length number: its value, and how many bytes it took. IDs
/// keep their length marker; sizes drop it.
pub(crate) fn vint(data: &[u8], keep_marker: bool) -> Option<(u64, usize)> {
    let first = *data.first()?;
    let len = first.leading_zeros() as usize + 1;
    if len > 8 || data.len() < len {
        return None;
    }
    let mut value = if keep_marker {
        u64::from(first)
    } else {
        u64::from(first) & (0xFF >> len)
    };
    for &b in &data[1..len] {
        value = (value << 8) | u64::from(b);
    }
    Some((value, len))
}

/// The elements directly in `data`, as (ID, contents). One of unknown
/// size (as a live recording's segment is) runs to the end.
pub(crate) fn elements(mut data: &[u8]) -> impl Iterator<Item = (u64, &[u8])> {
    std::iter::from_fn(move || {
        let (id, id_len) = vint(data, true)?;
        let (size, size_len) = vint(&data[id_len..], false)?;
        let start = id_len + size_len;
        let unknown = size == (1u64 << (7 * size_len)) - 1;
        let end = if unknown {
            data.len()
        } else {
            start.checked_add(usize::try_from(size).ok()?)?.min(data.len())
        };
        let body = data.get(start..end)?;
        data = &data[end..];
        Some((id, body))
    })
}

pub(crate) fn uint(data: &[u8]) -> Option<u64> {
    (data.len() <= 8).then(|| data.iter().fold(0u64, |v, &b| (v << 8) | u64::from(b)))
}

fn float(data: &[u8]) -> Option<f64> {
    match data.len() {
        4 => Some(f64::from(f32::from_be_bytes(data.try_into().ok()?))),
        8 => Some(f64::from_be_bytes(data.try_into().ok()?)),
        _ => None,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn boxed(kind: &[u8; 4], body: &[u8]) -> Vec<u8> {
        let mut out = ((body.len() + 8) as u32).to_be_bytes().to_vec();
        out.extend_from_slice(kind);
        out.extend_from_slice(body);
        out
    }

    fn tkhd(width: u32, height: u32, rotated: bool) -> Vec<u8> {
        let mut body = vec![0u8; 84];
        let (a, b): (u32, u32) = if rotated { (0, 0x10000) } else { (0x10000, 0) };
        body[40..44].copy_from_slice(&a.to_be_bytes());
        body[44..48].copy_from_slice(&b.to_be_bytes());
        body[76..80].copy_from_slice(&(width << 16).to_be_bytes());
        body[80..84].copy_from_slice(&(height << 16).to_be_bytes());
        boxed(b"tkhd", &body)
    }

    fn movie(width: u32, height: u32, rotated: bool) -> Vec<u8> {
        let mut mvhd = vec![0u8; 100];
        mvhd[12..16].copy_from_slice(&600u32.to_be_bytes());
        mvhd[16..20].copy_from_slice(&(600u32 * 84).to_be_bytes());
        let mut hdlr = vec![0u8; 24];
        hdlr[8..12].copy_from_slice(b"vide");
        let mut sound = vec![0u8; 24];
        sound[8..12].copy_from_slice(b"soun");
        let audio = boxed(
            b"trak",
            &[tkhd(0, 0, false), boxed(b"mdia", &boxed(b"hdlr", &sound))].concat(),
        );
        let video = boxed(
            b"trak",
            &[tkhd(width, height, rotated), boxed(b"mdia", &boxed(b"hdlr", &hdlr))].concat(),
        );
        let moov = boxed(b"moov", &[boxed(b"mvhd", &mvhd), audio, video].concat());
        [boxed(b"ftyp", b"isom\0\0\0\0"), moov, boxed(b"mdat", &[0; 32])].concat()
    }

    #[test]
    fn size_and_length_come_from_the_headers() {
        assert_eq!(mp4_details(&movie(1920, 1080, false)), Some((1920, 1080, 84_000)));
    }

    #[test]
    fn portrait_phone_videos_are_turned_upright() {
        assert_eq!(mp4_details(&movie(1920, 1080, true)), Some((1080, 1920, 84_000)));
    }

    #[test]
    fn other_files_have_none() {
        assert_eq!(mp4_details(b"not a video at all"), None);
        assert_eq!(mp4_details(&boxed(b"ftyp", b"isom")), None);
    }

    fn element(id: &[u8], body: &[u8]) -> Vec<u8> {
        assert!(body.len() < 0x7F);
        [id, &[0x80 | body.len() as u8], body].concat()
    }

    fn webm(duration_ms: f64) -> Vec<u8> {
        let header = element(&[0x1A, 0x45, 0xDF, 0xA3], &element(&[0x42, 0x82], b"webm"));
        let info = element(
            &[0x15, 0x49, 0xA9, 0x66],
            &[
                element(&[0x2A, 0xD7, 0xB1], &[0x0F, 0x42, 0x40]),
                element(&[0x44, 0x89], &duration_ms.to_be_bytes()),
            ]
            .concat(),
        );
        let audio = element(&[0xAE], &element(&[0x83], &[2]));
        let video = element(
            &[0xAE],
            &[
                element(&[0x83], &[1]),
                element(
                    &[0xE0],
                    &[element(&[0xB0], &[0x02, 0x80]), element(&[0xBA], &[0x01, 0x68])].concat(),
                ),
            ]
            .concat(),
        );
        let tracks = element(&[0x16, 0x54, 0xAE, 0x6B], &[audio, video].concat());
        // A live recording's segment, of unknown size.
        let segment = [
            &[0x18, 0x53, 0x80, 0x67, 0x01, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF][..],
            &info,
            &tracks,
        ]
        .concat();
        [header, segment].concat()
    }

    #[test]
    fn webm_size_and_length_come_from_its_headers() {
        assert_eq!(details(&webm(84_000.0)), Some((640, 360, 84_000)));
    }

    #[test]
    fn matroska_isnt_mistaken_for_mp4_or_the_other_way() {
        assert_eq!(matroska_details(&movie(1920, 1080, false)), None);
        assert_eq!(mp4_details(&webm(1000.0)), None);
    }
}
