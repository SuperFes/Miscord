//! Reading QR codes from the camera's frames, for verifying by scanning the
//! code another device shows. Only the frames' brightness is read: the
//! luma plane a camera frame already has.

use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};

use livekit::webrtc::prelude::VideoBuffer;

use crate::camera::{CameraFrame, Feed, FeedWatch};

/// The codes in a picture `width`×`height`, a byte of brightness a pixel,
/// rows `stride` bytes apart: each code's bytes as they were put in, which
/// for a verification code isn't text.
pub fn decode_luma(luma: &[u8], width: usize, height: usize, stride: usize) -> Vec<Vec<u8>> {
    if width == 0 || height == 0 || luma.len() < stride * (height - 1) + width {
        return Vec::new();
    }
    let mut picture = rqrr::PreparedImage::prepare_from_greyscale(width, height, |x, y| luma[y * stride + x]);
    picture
        .detect_grids()
        .into_iter()
        .filter_map(|grid| {
            let mut bytes = Vec::new();
            grid.decode_to(&mut bytes).ok().map(|_| bytes)
        })
        .collect()
}

/// Reads codes from every frame `feed` brings, one frame at a time off the
/// camera's thread (frames that come while one's being read are skipped),
/// and hands each code read to `found`, once until another's been read.
/// Stops when the [FeedWatch] is dropped.
pub fn watch(feed: &Feed, found: impl Fn(Vec<u8>) + Send + Sync + 'static) -> FeedWatch {
    let busy = Arc::new(AtomicBool::new(false));
    let last = Arc::new(std::sync::Mutex::new(None::<Vec<u8>>));
    let found = Arc::new(found);
    feed.watch_raw(move |frame: &CameraFrame| {
        if busy.swap(true, Ordering::AcqRel) {
            return;
        }
        let buffer = &frame.buffer;
        let (width, height) = (buffer.width() as usize, buffer.height() as usize);
        let (stride, _, _) = buffer.strides();
        let (luma, _, _) = buffer.data();
        let luma = luma.to_vec();
        let (busy, last, found) = (busy.clone(), last.clone(), found.clone());
        std::thread::spawn(move || {
            for code in decode_luma(&luma, width, height, stride as usize) {
                let mut last = last.lock().unwrap();
                if last.as_ref() != Some(&code) {
                    *last = Some(code.clone());
                    found(code);
                }
            }
            busy.store(false, Ordering::Release);
        });
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    /// `data` drawn as a code, each module `scale` pixels, with a quiet
    /// zone around it: (luma, side).
    fn drawn(data: &[u8], scale: usize) -> (Vec<u8>, usize) {
        let (modules, width) = crate::auth::qr_modules(data).unwrap();
        let width = width as usize;
        let side = (width + 8) * scale;
        let mut luma = vec![255u8; side * side];
        for y in 0..side {
            for x in 0..side {
                let (mx, my) = ((x / scale).wrapping_sub(4), (y / scale).wrapping_sub(4));
                if mx < width && my < width && modules[my * width + mx] {
                    luma[y * side + x] = 0;
                }
            }
        }
        (luma, side)
    }

    #[test]
    fn reads_back_binary_codes() {
        // As a verification code is: "MATRIX", then bytes that aren't text.
        let mut data = b"MATRIX\x02\x01".to_vec();
        data.extend((0..=255u8).cycle().take(90));
        let (luma, side) = drawn(&data, 4);
        assert_eq!(decode_luma(&luma, side, side, side), vec![data]);
    }

    #[test]
    fn reads_with_padded_rows_and_finds_nothing_in_noise() {
        let data = b"hello there".to_vec();
        let (luma, side) = drawn(&data, 3);
        let stride = side + 16;
        let mut padded = vec![0u8; stride * side];
        for y in 0..side {
            padded[y * stride..y * stride + side].copy_from_slice(&luma[y * side..(y + 1) * side]);
        }
        assert_eq!(decode_luma(&padded, side, side, stride), vec![data]);
        let noise: Vec<u8> = (0..200 * 200).map(|i| ((i * 7919) % 251) as u8).collect();
        assert!(decode_luma(&noise, 200, 200, 200).is_empty());
        assert!(decode_luma(&[], 0, 0, 0).is_empty());
        assert!(decode_luma(&[0; 10], 100, 100, 100).is_empty());
    }
}
