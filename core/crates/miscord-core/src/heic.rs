//! HEIC, the iPhone's photos, through the system's own decoder: its HEVC
//! codec isn't ours to ship. On Linux that's libheif, loaded when first
//! needed (most desktops have it, for their image viewers); on Windows,
//! WIC, with Microsoft's HEIF extension installed. Elsewhere the app's own
//! platform decodes it: Android's ImageDecoder through Flutter, iOS's
//! ImageIO.

use image::{DynamicImage, RgbaImage};

/// The picture in the HEIC `data`, the right way up, if the system can
/// decode it.
pub fn decode(data: &[u8]) -> Option<DynamicImage> {
    let picture = system::decode(data);
    if picture.is_none() {
        tracing::debug!("this system can't decode HEIC");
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

#[cfg(not(any(target_os = "linux", windows)))]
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
