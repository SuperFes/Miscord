//! HEIC, the iPhone's photos, through the system's own decoder: its HEVC
//! codec isn't ours to ship. On Linux that's libheif, loaded when first
//! needed (most desktops have it, for their image viewers); on Windows,
//! WIC, with Microsoft's HEIF extension installed; on iOS and macOS,
//! ImageIO, which reads AVIF too (iOS 16, macOS 13), so AVIF goes this way
//! there (see Cargo.toml for why). On Android, Flutter's ImageDecoder.

use image::{DynamicImage, RgbaImage};

/// The picture in the HEIC `data`, the right way up, if the system can
/// decode it.
pub fn decode(data: &[u8]) -> Option<DynamicImage> {
    system_decode(data)
}

/// Any picture the system's decoder reads, the right way up.
pub fn system_decode(data: &[u8]) -> Option<DynamicImage> {
    let picture = system::decode(data);
    if picture.is_none() {
        tracing::debug!("the system can't decode this picture");
    }
    picture.map(DynamicImage::ImageRgba8)
}

#[cfg(target_os = "linux")]
mod system {
    use std::ffi::{c_int, c_void};
    use std::sync::OnceLock;

    use super::RgbaImage;

    #[repr(C)]
    struct HeifError {
        code: c_int,
        subcode: c_int,
        message: *const std::ffi::c_char,
    }

    // libheif's values: heif_colorspace_RGB, heif_chroma_interleaved_RGBA
    // and heif_channel_interleaved.
    const COLORSPACE_RGB: c_int = 1;
    const CHROMA_INTERLEAVED_RGBA: c_int = 11;
    const CHANNEL_INTERLEAVED: c_int = 10;

    struct Libheif {
        context_alloc: unsafe extern "C" fn() -> *mut c_void,
        context_free: unsafe extern "C" fn(*mut c_void),
        read_from_memory: unsafe extern "C" fn(*mut c_void, *const c_void, usize, *const c_void) -> HeifError,
        primary_handle: unsafe extern "C" fn(*mut c_void, *mut *mut c_void) -> HeifError,
        handle_release: unsafe extern "C" fn(*const c_void),
        decode_image: unsafe extern "C" fn(*const c_void, *mut *mut c_void, c_int, c_int, *const c_void) -> HeifError,
        image_release: unsafe extern "C" fn(*const c_void),
        primary_width: unsafe extern "C" fn(*const c_void) -> c_int,
        primary_height: unsafe extern "C" fn(*const c_void) -> c_int,
        plane: unsafe extern "C" fn(*const c_void, c_int, *mut c_int) -> *const u8,
        // Kept loaded for as long as the functions above are used.
        _library: libloading::Library,
    }

    fn libheif() -> Option<&'static Libheif> {
        static LIBHEIF: OnceLock<Option<Libheif>> = OnceLock::new();
        LIBHEIF
            .get_or_init(|| {
                // SAFETY: libheif's initialisers only set up its plugins; the
                // symbols are typed as its headers declare them (1.4 or later).
                unsafe {
                    let library = libloading::Library::new("libheif.so.1").ok()?;
                    macro_rules! symbol {
                        ($name:literal) => {
                            *library.get($name).ok()?
                        };
                    }
                    Some(Libheif {
                        context_alloc: symbol!(b"heif_context_alloc\0"),
                        context_free: symbol!(b"heif_context_free\0"),
                        read_from_memory: symbol!(b"heif_context_read_from_memory_without_copy\0"),
                        primary_handle: symbol!(b"heif_context_get_primary_image_handle\0"),
                        handle_release: symbol!(b"heif_image_handle_release\0"),
                        decode_image: symbol!(b"heif_decode_image\0"),
                        image_release: symbol!(b"heif_image_release\0"),
                        primary_width: symbol!(b"heif_image_get_primary_width\0"),
                        primary_height: symbol!(b"heif_image_get_primary_height\0"),
                        plane: symbol!(b"heif_image_get_plane_readonly\0"),
                        _library: library,
                    })
                }
            })
            .as_ref()
    }

    pub fn decode(data: &[u8]) -> Option<RgbaImage> {
        let heif = libheif()?;
        // SAFETY: every pointer libheif hands back is checked before use and
        // released once, in reverse order; `data` outlives the context that
        // reads it without copying.
        unsafe {
            let context = (heif.context_alloc)();
            if context.is_null() {
                return None;
            }
            let mut handle = std::ptr::null_mut();
            let mut image = std::ptr::null_mut();
            let picture = (|| {
                if (heif.read_from_memory)(context, data.as_ptr().cast(), data.len(), std::ptr::null()).code != 0 {
                    return None;
                }
                if (heif.primary_handle)(context, &mut handle).code != 0 || handle.is_null() {
                    return None;
                }
                let decoded = (heif.decode_image)(
                    handle,
                    &mut image,
                    COLORSPACE_RGB,
                    CHROMA_INTERLEAVED_RGBA,
                    std::ptr::null(),
                );
                if decoded.code != 0 || image.is_null() {
                    return None;
                }
                let width = u32::try_from((heif.primary_width)(image)).ok()?;
                let height = u32::try_from((heif.primary_height)(image)).ok()?;
                let mut stride: c_int = 0;
                let plane = (heif.plane)(image, CHANNEL_INTERLEAVED, &mut stride);
                let stride = usize::try_from(stride).ok()?;
                let row = width as usize * 4;
                if plane.is_null() || stride < row {
                    return None;
                }
                let mut pixels = Vec::with_capacity(row * height as usize);
                for y in 0..height as usize {
                    pixels.extend_from_slice(std::slice::from_raw_parts(plane.add(y * stride), row));
                }
                RgbaImage::from_raw(width, height, pixels)
            })();
            if !image.is_null() {
                (heif.image_release)(image);
            }
            if !handle.is_null() {
                (heif.handle_release)(handle);
            }
            (heif.context_free)(context);
            picture
        }
    }
}

#[cfg(windows)]
mod system {
    use windows::Win32::Graphics::Imaging::{
        CLSID_WICImagingFactory, GUID_WICPixelFormat32bppRGBA, IWICImagingFactory, WICConvertBitmapSource,
        WICDecodeMetadataCacheOnDemand,
    };
    use windows::Win32::System::Com::{CLSCTX_INPROC_SERVER, COINIT_MULTITHREADED, CoCreateInstance, CoInitializeEx};
    use windows::Win32::UI::Shell::SHCreateMemStream;

    use super::RgbaImage;

    pub fn decode(data: &[u8]) -> Option<RgbaImage> {
        // SAFETY: COM is set up for this thread first (a second call is
        // harmless), and every interface is released as it goes out of scope.
        unsafe {
            let _ = CoInitializeEx(None, COINIT_MULTITHREADED);
            let factory: IWICImagingFactory =
                CoCreateInstance(&CLSID_WICImagingFactory, None, CLSCTX_INPROC_SERVER).ok()?;
            let stream = SHCreateMemStream(Some(data))?;
            let decoder = factory
                .CreateDecoderFromStream(&stream, std::ptr::null(), WICDecodeMetadataCacheOnDemand)
                .ok()?;
            let frame = decoder.GetFrame(0).ok()?;
            let rgba = WICConvertBitmapSource(&GUID_WICPixelFormat32bppRGBA, &frame).ok()?;
            let (mut width, mut height) = (0, 0);
            rgba.GetSize(&mut width, &mut height).ok()?;
            let mut pixels = vec![0u8; width as usize * height as usize * 4];
            rgba.CopyPixels(std::ptr::null(), width * 4, &mut pixels).ok()?;
            RgbaImage::from_raw(width, height, pixels)
        }
    }
}

/// ImageIO, which reads HEIC everywhere and AVIF from iOS 16 and macOS 13:
/// decoded upright and drawn into RGBA.
#[cfg(any(target_os = "ios", target_os = "macos"))]
mod system {
    use std::ffi::c_void;

    use super::RgbaImage;

    type CFTypeRef = *const c_void;
    type CFIndex = isize;

    #[repr(C)]
    #[derive(Clone, Copy)]
    struct CGPoint {
        x: f64,
        y: f64,
    }
    #[repr(C)]
    #[derive(Clone, Copy)]
    struct CGSize {
        width: f64,
        height: f64,
    }
    #[repr(C)]
    #[derive(Clone, Copy)]
    struct CGRect {
        origin: CGPoint,
        size: CGSize,
    }

    #[link(name = "CoreFoundation", kind = "framework")]
    unsafe extern "C" {
        static kCFBooleanTrue: CFTypeRef;
        static kCFTypeDictionaryKeyCallBacks: c_void;
        static kCFTypeDictionaryValueCallBacks: c_void;
        fn CFDataCreate(allocator: CFTypeRef, bytes: *const u8, length: CFIndex) -> CFTypeRef;
        fn CFNumberCreate(allocator: CFTypeRef, kind: CFIndex, value: *const c_void) -> CFTypeRef;
        fn CFDictionaryCreate(
            allocator: CFTypeRef,
            keys: *const CFTypeRef,
            values: *const CFTypeRef,
            count: CFIndex,
            key_callbacks: *const c_void,
            value_callbacks: *const c_void,
        ) -> CFTypeRef;
        fn CFRelease(cf: CFTypeRef);
    }

    #[link(name = "ImageIO", kind = "framework")]
    unsafe extern "C" {
        static kCGImageSourceCreateThumbnailFromImageAlways: CFTypeRef;
        static kCGImageSourceCreateThumbnailWithTransform: CFTypeRef;
        static kCGImageSourceThumbnailMaxPixelSize: CFTypeRef;
        fn CGImageSourceCreateWithData(data: CFTypeRef, options: CFTypeRef) -> CFTypeRef;
        fn CGImageSourceCreateThumbnailAtIndex(source: CFTypeRef, index: usize, options: CFTypeRef) -> CFTypeRef;
    }

    #[link(name = "CoreGraphics", kind = "framework")]
    unsafe extern "C" {
        fn CGImageGetWidth(image: CFTypeRef) -> usize;
        fn CGImageGetHeight(image: CFTypeRef) -> usize;
        fn CGColorSpaceCreateDeviceRGB() -> CFTypeRef;
        fn CGBitmapContextCreate(
            data: *mut c_void,
            width: usize,
            height: usize,
            bits_per_component: usize,
            bytes_per_row: usize,
            space: CFTypeRef,
            bitmap_info: u32,
        ) -> CFTypeRef;
        fn CGContextDrawImage(context: CFTypeRef, rect: CGRect, image: CFTypeRef);
    }

    /// kCFNumberSInt64Type.
    const NUMBER_I64: CFIndex = 4;
    /// kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big: R, G, B, A.
    const RGBA: u32 = 1 | (4 << 12);
    /// No bigger than this a side; a phone's photos fit.
    const MAX_SIDE: i64 = 8192;

    /// Releases what Core Foundation made, when it goes.
    struct Owned(CFTypeRef);
    impl Drop for Owned {
        fn drop(&mut self) {
            // SAFETY: only made from a Create function's non-null result.
            unsafe { CFRelease(self.0) }
        }
    }
    fn owned(cf: CFTypeRef) -> Option<Owned> {
        (!cf.is_null()).then_some(Owned(cf))
    }

    pub fn decode(data: &[u8]) -> Option<RgbaImage> {
        // SAFETY: the functions are called as Apple's headers declare them,
        // with every object made here released by `Owned`, and the bitmap
        // drawn into a buffer of exactly height × width × 4 bytes.
        unsafe {
            let bytes = owned(CFDataCreate(std::ptr::null(), data.as_ptr(), data.len() as CFIndex))?;
            let source = owned(CGImageSourceCreateWithData(bytes.0, std::ptr::null()))?;
            let max = owned(CFNumberCreate(std::ptr::null(), NUMBER_I64, (&MAX_SIDE as *const i64).cast()))?;
            let keys = [
                kCGImageSourceCreateThumbnailFromImageAlways,
                kCGImageSourceCreateThumbnailWithTransform,
                kCGImageSourceThumbnailMaxPixelSize,
            ];
            let values = [kCFBooleanTrue, kCFBooleanTrue, max.0];
            let options = owned(CFDictionaryCreate(
                std::ptr::null(),
                keys.as_ptr(),
                values.as_ptr(),
                keys.len() as CFIndex,
                &kCFTypeDictionaryKeyCallBacks,
                &kCFTypeDictionaryValueCallBacks,
            ))?;
            let image = owned(CGImageSourceCreateThumbnailAtIndex(source.0, 0, options.0))?;
            let (width, height) = (CGImageGetWidth(image.0), CGImageGetHeight(image.0));
            if width == 0 || height == 0 {
                return None;
            }
            let mut pixels = vec![0u8; width * height * 4];
            let space = owned(CGColorSpaceCreateDeviceRGB())?;
            let context = owned(CGBitmapContextCreate(
                pixels.as_mut_ptr().cast(),
                width,
                height,
                8,
                width * 4,
                space.0,
                RGBA,
            ))?;
            let rect = CGRect {
                origin: CGPoint { x: 0.0, y: 0.0 },
                size: CGSize { width: width as f64, height: height as f64 },
            };
            CGContextDrawImage(context.0, rect, image.0);
            drop(context);
            unpremultiply(&mut pixels);
            RgbaImage::from_raw(width as u32, height as u32, pixels)
        }
    }

    /// Core Graphics draws with the colour multiplied by alpha; the image
    /// crate keeps them apart.
    fn unpremultiply(pixels: &mut [u8]) {
        for px in pixels.as_chunks_mut::<4>().0 {
            let a = px[3] as u32;
            if a != 0 && a != 255 {
                for c in &mut px[..3] {
                    *c = ((*c as u32 * 255 + a / 2) / a).min(255) as u8;
                }
            }
        }
    }
}

#[cfg(not(any(target_os = "linux", windows, target_os = "ios", target_os = "macos")))]
mod system {
    pub fn decode(_: &[u8]) -> Option<super::RgbaImage> {
        None
    }
}

#[cfg(test)]
mod tests {
    // Made with `magick`, through libheif's x265.
    const HEIC: &[u8] = include_bytes!("../tests/pictures/gradient.heic");

    #[test]
    fn heic_is_decoded_where_the_system_can() {
        assert_eq!(crate::formats::Kind::of(HEIC), Some(crate::formats::Kind::Heic));
        let Some(picture) = super::decode(HEIC) else {
            return eprintln!("no HEIC decoder here; nothing to check");
        };
        assert_eq!((picture.width(), picture.height()), (320, 200));
        let png = crate::formats::drawable(HEIC, None);
        assert_eq!(crate::formats::Kind::of(&png), Some(crate::formats::Kind::Png));
        let rgba = picture.to_rgba8();
        let (top, bottom) = (rgba.get_pixel(160, 2), rgba.get_pixel(160, 197));
        assert!(top[0] > 200 && bottom[2] > 200, "{top:?} {bottom:?}");
    }
}
