//! A video's size and length from its MP4 or QuickTime headers, without
//! decoding it, for the event other clients size their players by.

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
fn boxes(mut data: &[u8]) -> impl Iterator<Item = ([u8; 4], &[u8])> {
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

fn u32_at(data: &[u8], at: usize) -> Option<u32> {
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
fn is_video(trak: &[u8]) -> bool {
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
}
