//! A picture from the start of an H.264 MP4 or QuickTime video, decoded
//! with OpenH264, for the thumbnail a sent video carries. Other codecs and
//! containers give none, and the video goes without, as before.

use image::{DynamicImage, RgbImage};
use openh264::decoder::{DecodedYUV, Decoder};
use openh264::formats::YUVSource;

use crate::videos::{boxes, is_video, u32_at};

/// The most samples decoded looking for a picture that isn't black, and
/// how far into the video (in samples) to look.
pub(crate) const MOST_SAMPLES: usize = 90;
pub(crate) const FURTHEST_SAMPLE: usize = 900;

/// How bright (0–255 on average) a picture must be to stand for the video;
/// many start black and fade in.
pub(crate) const BRIGHT_ENOUGH: u64 = 24;

/// A picture from early in the video, upright: the first that isn't nearly
/// black among its first few seconds, or the last decoded.
pub fn first_frame(data: &[u8]) -> Option<DynamicImage> {
    let Some(track) = Track::find(data) else {
        // Not H.264 in MP4: WebM's VP8 or VP9, perhaps.
        return crate::webm_frames::first_frame(data).map(DynamicImage::ImageRgb8);
    };
    let mut setup = Vec::new();
    for unit in track.sps.iter().chain(&track.pps) {
        setup.extend_from_slice(&[0, 0, 0, 1]);
        setup.extend_from_slice(unit);
    }
    let fresh = || -> Option<Decoder> {
        let mut decoder = Decoder::new().ok()?;
        // The parameter sets alone make no picture.
        let _ = decoder.decode(&setup);
        Some(decoder)
    };
    let mut decoder = fresh()?;
    let mut last = None;
    let mut decoded = 0;
    // OpenH264 can't follow every stream (B-frames, which OBS and others
    // use, stop it): once it can't, only keyframes are tried, each by a
    // decoder of its own.
    let mut keyframes_only = false;
    for (index, (offset, size)) in track.samples(data, FURTHEST_SAMPLE).into_iter().enumerate() {
        if decoded >= MOST_SAMPLES {
            break;
        }
        if keyframes_only && !track.is_keyframe(index) {
            continue;
        }
        let Some(sample) = data.get(offset..offset + size) else { break };
        let Some(packet) = annex_b(sample, track.length_size) else { continue };
        decoded += 1;
        let picture = if keyframes_only {
            let Some(mut own) = fresh() else { break };
            match own.decode(&packet) {
                Ok(Some(yuv)) => rgb(&yuv),
                Ok(None) => own.flush_remaining().ok().and_then(|rest| rest.first().and_then(rgb)),
                Err(_) => None,
            }
        } else {
            match decoder.decode(&packet) {
                Ok(Some(yuv)) => rgb(&yuv),
                Ok(None) => None,
                Err(_) => {
                    keyframes_only = true;
                    None
                }
            }
        };
        let Some(picture) = picture else { continue };
        if brightness(&picture) >= BRIGHT_ENOUGH {
            return Some(track.upright(picture));
        }
        last = Some(picture);
    }
    if last.is_none()
        && let Ok(rest) = decoder.flush_remaining()
    {
        last = rest.first().and_then(rgb);
    }
    last.map(|p| track.upright(p))
}

fn rgb(yuv: &DecodedYUV<'_>) -> Option<RgbImage> {
    let (width, height) = yuv.dimensions();
    if width == 0 || height == 0 {
        return None;
    }
    let mut pixels = vec![0; yuv.rgb8_len()];
    yuv.write_rgb8(&mut pixels);
    RgbImage::from_raw(width as u32, height as u32, pixels)
}

/// The average of a sample of its pixels.
pub(crate) fn brightness(picture: &RgbImage) -> u64 {
    let pixels = picture.pixels().step_by(97);
    let (sum, count) = pixels.fold((0u64, 0u64), |(sum, count), p| {
        (sum + (u64::from(p[0]) + u64::from(p[1]) + u64::from(p[2])) / 3, count + 1)
    });
    sum.checked_div(count).unwrap_or(0)
}

/// A sample's length-prefixed NAL units as an Annex B stream.
fn annex_b(sample: &[u8], length_size: usize) -> Option<Vec<u8>> {
    let mut out = Vec::with_capacity(sample.len() + 16);
    let mut rest = sample;
    while !rest.is_empty() {
        let length = rest.get(..length_size)?.iter().fold(0usize, |n, b| n << 8 | usize::from(*b));
        let unit = rest.get(length_size..length_size + length)?;
        out.extend_from_slice(&[0, 0, 0, 1]);
        out.extend_from_slice(unit);
        rest = &rest[length_size + length..];
    }
    Some(out)
}

/// The H.264 video track: its parameter sets, where its samples are, and
/// how it's turned.
struct Track<'a> {
    sps: Vec<&'a [u8]>,
    pps: Vec<&'a [u8]>,
    length_size: usize,
    /// Quarter turns clockwise to stand it upright.
    turns: u8,
    sizes: Sizes<'a>,
    chunks: Vec<u64>,
    /// (first chunk, counted from 1; samples in each chunk from there).
    per_chunk: Vec<(u32, u32)>,
    /// The keyframes, counted from 1; none listed means every sample is one.
    keyframes: Option<Vec<u32>>,
}

enum Sizes<'a> {
    All(u32),
    Each(&'a [u8]),
}

impl<'a> Track<'a> {
    fn find(data: &'a [u8]) -> Option<Self> {
        let moov = boxes(data).find(|(kind, _)| kind == b"moov")?.1;
        let trak = boxes(moov).find(|(kind, body)| kind == b"trak" && is_video(body))?.1;
        let turns = boxes(trak).find(|(k, _)| k == b"tkhd").map_or(0, |(_, tkhd)| turns(tkhd));
        let mdia = child(trak, b"mdia")?;
        let stbl = child(child(mdia, b"minf")?, b"stbl")?;

        // stsd: its first entry, which must be H.264 (avc1, or avc3 with the
        // parameter sets in the samples as well).
        let stsd = child(stbl, b"stsd")?;
        let (kind, entry) = boxes(stsd.get(8..)?).next()?;
        if &kind != b"avc1" && &kind != b"avc3" {
            return None;
        }
        // A visual sample entry's own fields come before its boxes.
        let avcc = child(entry.get(78..)?, b"avcC")?;
        let length_size = usize::from(avcc.get(4)? & 3) + 1;
        let mut at = 5;
        let sets = |at: &mut usize, mask: u8| -> Option<Vec<&'a [u8]>> {
            let count = avcc.get(*at)? & mask;
            *at += 1;
            let mut out = Vec::new();
            for _ in 0..count {
                let length = usize::from(u16::from_be_bytes(avcc.get(*at..*at + 2)?.try_into().ok()?));
                out.push(avcc.get(*at + 2..*at + 2 + length)?);
                *at += 2 + length;
            }
            Some(out)
        };
        let sps = sets(&mut at, 0x1f)?;
        let pps = sets(&mut at, 0xff)?;

        let stsz = child(stbl, b"stsz")?;
        let sizes = match u32_at(stsz, 4)? {
            0 => Sizes::Each(stsz.get(12..)?),
            all => Sizes::All(all),
        };
        let chunks = if let Some(stco) = child(stbl, b"stco") {
            let count = u32_at(stco, 4)? as usize;
            (0..count).map_while(|i| u32_at(stco, 8 + i * 4).map(u64::from)).collect()
        } else {
            let co64 = child(stbl, b"co64")?;
            let count = u32_at(co64, 4)? as usize;
            (0..count)
                .map_while(|i| Some(u64::from_be_bytes(co64.get(8 + i * 8..16 + i * 8)?.try_into().ok()?)))
                .collect()
        };
        let stsc = child(stbl, b"stsc")?;
        let count = u32_at(stsc, 4)? as usize;
        let per_chunk =
            (0..count).map_while(|i| Some((u32_at(stsc, 8 + i * 12)?, u32_at(stsc, 12 + i * 12)?))).collect();
        let keyframes = child(stbl, b"stss").and_then(|stss| {
            let count = u32_at(stss, 4)? as usize;
            Some((0..count).map_while(|i| u32_at(stss, 8 + i * 4)).collect())
        });
        Some(Self { sps, pps, length_size, turns, sizes, chunks, per_chunk, keyframes })
    }

    /// Whether the sample at `index` (from 0) is a keyframe.
    fn is_keyframe(&self, index: usize) -> bool {
        self.keyframes.as_ref().is_none_or(|k| k.binary_search(&(index as u32 + 1)).is_ok())
    }

    fn size(&self, sample: usize) -> Option<usize> {
        match self.sizes {
            Sizes::All(size) => Some(size as usize),
            Sizes::Each(table) => u32_at(table, sample * 4).map(|s| s as usize),
        }
    }

    /// Where the first `most` samples are in the file, as (offset, size).
    fn samples(&self, data: &[u8], most: usize) -> Vec<(usize, usize)> {
        let mut out = Vec::new();
        let mut sample = 0;
        for (chunk, &start) in self.chunks.iter().enumerate() {
            // The last stsc entry starting at or before this chunk (they
            // count chunks from 1).
            let in_chunk =
                self.per_chunk.iter().rev().find(|(first, _)| *first as usize <= chunk + 1).map_or(0, |(_, n)| *n);
            let mut offset = start as usize;
            for _ in 0..in_chunk {
                let Some(size) = self.size(sample) else { return out };
                if offset + size > data.len() {
                    return out;
                }
                out.push((offset, size));
                offset += size;
                sample += 1;
                if out.len() >= most {
                    return out;
                }
            }
        }
        out
    }

    fn upright(&self, picture: RgbImage) -> DynamicImage {
        let picture = DynamicImage::ImageRgb8(picture);
        match self.turns {
            1 => picture.rotate90(),
            2 => picture.rotate180(),
            3 => picture.rotate270(),
            _ => picture,
        }
    }
}

fn child<'a>(data: &'a [u8], kind: &[u8; 4]) -> Option<&'a [u8]> {
    boxes(data).find(|(k, _)| k == kind).map(|(_, body)| body)
}

/// Quarter turns clockwise in a `tkhd`'s matrix, as phones record portrait
/// videos: (a, b) of (0, 1) is a quarter turn, (-1, 0) a half, (0, -1)
/// three quarters.
fn turns(tkhd: &[u8]) -> u8 {
    let matrix = match tkhd.first() {
        Some(0) => 40,
        Some(1) => 52,
        _ => return 0,
    };
    let (Some(a), Some(b)) = (u32_at(tkhd, matrix), u32_at(tkhd, matrix + 4)) else { return 0 };
    match (a as i32, b as i32) {
        (0, 0x10000) => 1,
        (-0x10000, 0) => 2,
        (0, -0x10000) => 3,
        _ => 0,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn length_prefixed_units_become_annex_b() {
        let sample = [0, 0, 0, 2, 0x65, 0xAA, 0, 0, 0, 1, 0x06];
        assert_eq!(annex_b(&sample, 4).unwrap(), [0, 0, 0, 1, 0x65, 0xAA, 0, 0, 0, 1, 0x06]);
        assert!(annex_b(&[0, 0, 0, 9, 1], 4).is_none(), "a unit longer than the sample");
    }

    #[test]
    fn not_a_video_gives_no_frame() {
        assert!(first_frame(b"not a video at all").is_none());
        assert!(first_frame(include_bytes!("../tests/videos/not-h264.mp4")).is_none(), "MPEG-4 Part 2");
    }

    fn colour(picture: &DynamicImage, x: u32, y: u32) -> [u8; 3] {
        let p = picture.to_rgb8();
        let p = p.get_pixel(x, y);
        [p[0], p[1], p[2]]
    }

    fn near(got: [u8; 3], want: [u8; 3]) -> bool {
        got.iter().zip(want).all(|(g, w)| g.abs_diff(w) < 24)
    }

    #[test]
    fn a_video_that_fades_in_gives_its_first_frame_that_isnt_black() {
        // A second of black, then red, a keyframe every 15; with B-frames,
        // which OpenH264 stops at, so the red comes from a keyframe.
        let picture = first_frame(include_bytes!("../tests/videos/fades-in.mp4")).unwrap();
        assert_eq!((picture.width(), picture.height()), (160, 90));
        assert!(near(colour(&picture, 80, 45), [0xD0, 0x20, 0x20]), "{:?}", colour(&picture, 80, 45));
    }

    #[test]
    fn a_turned_video_comes_out_upright_as_players_show_it() {
        // Red on the left and blue on the right, turned a quarter
        // anticlockwise when played: blue above, red below, as ffmpeg shows.
        let picture = first_frame(include_bytes!("../tests/videos/portrait.mp4")).unwrap();
        assert_eq!((picture.width(), picture.height()), (90, 160));
        assert!(near(colour(&picture, 45, 5), [0x20, 0x40, 0xD0]), "top {:?}", colour(&picture, 45, 5));
        assert!(near(colour(&picture, 45, 150), [0xD0, 0x20, 0x20]), "bottom {:?}", colour(&picture, 45, 150));
    }
}

