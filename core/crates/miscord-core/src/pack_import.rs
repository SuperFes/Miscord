//! Emoji packs from elsewhere, read before they're added: a zip of pictures
//! (each named from its file, as a Discord download or a folder anyone
//! zipped), Misskey's emoji export (`meta.json`), a Pleroma or Akkoma pack
//! (`pack.json`), or a pack already on Matrix as JSON (MSC2545's content,
//! or a maunium stickerpicker pack), whose pictures are re-used by their
//! mxc: links rather than uploaded again.

use std::collections::{HashMap, HashSet};
use std::io::{Cursor, Read};

use serde_json::Value;

use crate::emotes::{Pack, PackImage, valid_shortcode};

/// The most pictures read from one zip.
const MOST_PICTURES: usize = 2000;
/// The largest picture taken (a sticker can be big; an emoji rarely is).
const LARGEST_PICTURE: u64 = 16 * 1024 * 1024;
/// The most read from one zip, all told, against zips that unpack forever.
const MOST_IN_ALL: u64 = 512 * 1024 * 1024;
/// The largest JSON file inside a zip that says what's in it.
const LARGEST_LIST: u64 = 8 * 1024 * 1024;

/// A picture to upload under a shortcode.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Picture {
    pub shortcode: String,
    pub data: Vec<u8>,
    /// Its name in the zip, without folders.
    pub filename: String,
}

/// What a pack file holds.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum PackFile {
    /// Pictures to upload, the pack's name, and what was left out, with why.
    Pictures {
        name: String,
        pictures: Vec<Picture>,
        skipped: Vec<String>,
    },
    /// A pack already on Matrix.
    OnMatrix(Pack),
}

/// Reads a pack file: a zip, or a pack's JSON.
pub fn read(data: &[u8], filename: &str) -> Result<PackFile, String> {
    if data.starts_with(b"PK\x03\x04") || data.starts_with(b"PK\x05\x06") {
        return read_zip(data, filename);
    }
    match serde_json::from_slice::<Value>(data) {
        Ok(json) => read_json(&json, filename),
        Err(_) => Err(format!("{filename} isn't a zip of pictures or an emoji pack's JSON")),
    }
}

/// `name.zip` → `name`, folders dropped.
fn stem(path: &str) -> &str {
    let name = path.rsplit(['/', '\\']).next().unwrap_or(path);
    match name.rfind('.') {
        Some(dot) if dot > 0 => &name[..dot],
        _ => name,
    }
}

/// A pack's name from a file or folder name: `party_parrots` → `party parrots`.
fn pretty(name: &str) -> String {
    let words: Vec<&str> = name.split(['_', '-', ' ']).filter(|w| !w.is_empty()).collect();
    if words.is_empty() {
        "Imported".to_owned()
    } else {
        words.join(" ")
    }
}

/// A shortcode from a file's name, as the upload dialog makes them:
/// lowercase, anything but letters, digits, `_`, `-` and `+` as `_`.
pub fn shortcode_from(name: &str) -> String {
    let mut code = String::new();
    for c in stem(name).to_lowercase().chars() {
        if c.is_alphanumeric() || c == '-' || c == '+' {
            code.push(c);
        } else if !code.ends_with('_') {
            code.push('_');
        }
    }
    code.trim_matches('_').chars().take(64).collect()
}

/// `code`, or `code_2`, `code_3`… if it's taken; `fallback_n` when there's
/// nothing usable.
fn unique(code: &str, fallback: &str, taken: &mut HashSet<String>) -> String {
    let code = if valid_shortcode(code) {
        code.to_owned()
    } else {
        format!("{fallback}_{}", taken.len() + 1)
    };
    let mut out = code.clone();
    let mut n = 2;
    while taken.contains(&out) {
        out = format!("{code}_{n}");
        n += 1;
    }
    taken.insert(out.clone());
    out
}

fn is_picture(data: &[u8]) -> bool {
    matches!(
        imagesize::image_type(data),
        Ok(imagesize::ImageType::Png
            | imagesize::ImageType::Jpeg
            | imagesize::ImageType::Gif
            | imagesize::ImageType::Webp)
    )
}

/// Left out of every zip: folders, macOS's leftovers, hidden files.
fn ignored(path: &str) -> bool {
    path.ends_with('/') || path.split('/').any(|part| part.starts_with('.') || part == "__MACOSX")
}

fn folder_of(path: &str) -> &str {
    path.rfind('/').map_or("", |i| &path[..=i])
}

fn read_zip(data: &[u8], filename: &str) -> Result<PackFile, String> {
    let mut zip = zip::ZipArchive::new(Cursor::new(data)).map_err(|e| format!("{filename}: {e}"))?;
    let mut files: HashMap<String, Vec<u8>> = HashMap::new();
    let mut lists: Vec<String> = Vec::new();
    let mut order: Vec<String> = Vec::new();
    let mut skipped = Vec::new();
    let mut read_in_all = 0u64;
    for i in 0..zip.len() {
        let mut entry = zip.by_index(i).map_err(|e| format!("{filename}: {e}"))?;
        let path = entry.name().map_err(|e| format!("{filename}: {e}"))?.replace('\\', "/");
        if ignored(&path) {
            continue;
        }
        let name = path.rsplit('/').next().unwrap_or(&path).to_owned();
        let list = name == "meta.json" || name == "pack.json";
        let largest = if list { LARGEST_LIST } else { LARGEST_PICTURE };
        if entry.size() > largest {
            skipped.push(format!("{name}: too big"));
            continue;
        }
        if order.len() >= MOST_PICTURES {
            skipped.push(format!("{name}: more than {MOST_PICTURES} pictures"));
            continue;
        }
        let mut bytes = Vec::new();
        // What the zip says a file's size is isn't trusted: read one past it.
        (&mut entry)
            .take(largest + 1)
            .read_to_end(&mut bytes)
            .map_err(|e| format!("{name}: {e}"))?;
        read_in_all += bytes.len() as u64;
        if bytes.len() as u64 > largest {
            skipped.push(format!("{name}: too big"));
            continue;
        }
        if read_in_all > MOST_IN_ALL {
            return Err(format!("{filename} holds more than {} MB", MOST_IN_ALL / 1024 / 1024));
        }
        if list {
            lists.push(path.clone());
            files.insert(path, bytes);
        } else if is_picture(&bytes) {
            order.push(path.clone());
            files.insert(path, bytes);
        } else if !name.eq_ignore_ascii_case("license") && !name.to_lowercase().ends_with(".txt") {
            skipped.push(format!("{name}: not a PNG, JPEG, GIF or WebP picture"));
        }
    }
    // The list nearest the top says what's what.
    lists.sort_by_key(|p| p.matches('/').count());
    let zip_name = stem(filename);
    for list in &lists {
        let Ok(json) = serde_json::from_slice::<Value>(&files[list]) else {
            continue;
        };
        let folder = folder_of(list);
        let named: Option<Vec<(String, String)>> = if list.ends_with("meta.json") {
            misskey(&json)
        } else {
            pleroma(&json)
        };
        let Some(named) = named else { continue };
        let pack_name = if list.ends_with("pack.json") && !folder.is_empty() {
            pretty(folder.trim_end_matches('/').rsplit('/').next().unwrap_or(zip_name))
        } else {
            pretty(zip_name)
        };
        let mut taken = HashSet::new();
        let mut pictures = Vec::new();
        for (code, file) in named {
            let path = format!("{folder}{}", file.trim_start_matches("./"));
            let file_name = path.rsplit('/').next().unwrap_or(&path).to_owned();
            match files.remove(&path) {
                Some(data) if is_picture(&data) => {
                    let shortcode = unique(&shortcode_from(&code), "emoji", &mut taken);
                    pictures.push(Picture {
                        shortcode,
                        data,
                        filename: file_name,
                    });
                }
                _ => skipped.push(format!(":{code}: ({file_name}) isn't in the zip")),
            }
        }
        if pictures.is_empty() {
            return Err(format!("{filename} names emoji, but none of their pictures are in it"));
        }
        return Ok(PackFile::Pictures {
            name: pack_name,
            pictures,
            skipped,
        });
    }
    // Plain pictures, each named from its file, in the zip's order by name.
    order.sort();
    if order.is_empty() {
        return Err(format!("{filename} has no PNG, JPEG, GIF or WebP pictures in it"));
    }
    // All in one folder: the folder's name is the pack's.
    let first = order[0].split('/').next().unwrap_or("");
    let one_folder = order
        .iter()
        .all(|p| p.contains('/') && p.split('/').next() == Some(first));
    let name = pretty(if one_folder { first } else { zip_name });
    let mut taken = HashSet::new();
    let pictures = order
        .into_iter()
        .filter_map(|path| {
            let data = files.remove(&path)?;
            let file_name = path.rsplit('/').next().unwrap_or(&path).to_owned();
            let shortcode = unique(&shortcode_from(&file_name), "emoji", &mut taken);
            Some(Picture {
                shortcode,
                data,
                filename: file_name,
            })
        })
        .collect();
    Ok(PackFile::Pictures {
        name,
        pictures,
        skipped,
    })
}

/// Misskey's (and Sharkey's, Firefish's) export: `emojis`, each with a
/// `fileName` and the emoji's `name`.
fn misskey(json: &Value) -> Option<Vec<(String, String)>> {
    let emojis = json.get("emojis")?.as_array()?;
    Some(
        emojis
            .iter()
            .filter_map(|e| {
                let file = e.get("fileName")?.as_str()?;
                let name = e
                    .get("emoji")
                    .and_then(|m| m.get("name"))
                    .and_then(Value::as_str)
                    .unwrap_or(file);
                Some((name.to_owned(), file.to_owned()))
            })
            .collect(),
    )
}

/// A Pleroma or Akkoma pack: `files`, shortcode to the picture's path.
fn pleroma(json: &Value) -> Option<Vec<(String, String)>> {
    let files = json.get("files")?.as_object()?;
    Some(
        files
            .iter()
            .filter_map(|(code, file)| Some((code.clone(), file.as_str()?.to_owned())))
            .collect(),
    )
}

fn read_json(json: &Value, filename: &str) -> Result<PackFile, String> {
    let name = pretty(stem(filename));
    // MSC2545's content, as a room or account keeps it.
    if json.get("images").is_some_and(Value::is_object) {
        return crate::emotes::parse(json, String::new(), None, String::new(), &name)
            .map(PackFile::OnMatrix)
            .ok_or_else(|| format!("{filename} has no pictures on Matrix in it"));
    }
    // maunium's stickerpicker: `stickers`, each an m.sticker's content.
    if let Some(stickers) = json.get("stickers").and_then(Value::as_array) {
        let title = json
            .get("title")
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|t| !t.is_empty());
        let fallback = shortcode_from(title.unwrap_or(stem(filename)));
        let fallback = if fallback.is_empty() {
            "sticker".to_owned()
        } else {
            fallback
        };
        let mut taken = HashSet::new();
        let images: Vec<PackImage> = stickers
            .iter()
            .filter_map(|s| {
                let url = s.get("url")?.as_str().filter(|u| u.starts_with("mxc://"))?;
                let body = s.get("body").and_then(Value::as_str);
                let dim = |k| {
                    s.get("info")
                        .and_then(|i| i.get(k))
                        .and_then(Value::as_u64)
                        .and_then(|v| u32::try_from(v).ok())
                };
                Some(PackImage {
                    shortcode: unique(&shortcode_from(body.unwrap_or("")), &fallback, &mut taken),
                    url: url.to_owned(),
                    body: body.map(str::to_owned),
                    width: dim("w"),
                    height: dim("h"),
                    emoticon: false,
                    sticker: true,
                })
            })
            .collect();
        if images.is_empty() {
            return Err(format!("{filename} has no stickers on Matrix in it"));
        }
        return Ok(PackFile::OnMatrix(Pack {
            id: String::new(),
            name: title.map_or(name, str::to_owned),
            avatar_url: None,
            room_id: None,
            state_key: String::new(),
            images,
        }));
    }
    Err(format!("{filename} isn't an emoji pack Miscord knows"))
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::Write;

    /// A 1×1 PNG.
    const PNG: &[u8] = &[
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, 0x00, 0x00,
        0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
        0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00, 0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D,
        0xB4, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
    ];

    fn zip_of(files: &[(&str, &[u8])]) -> Vec<u8> {
        let mut out = Cursor::new(Vec::new());
        let mut zip = zip::ZipWriter::new(&mut out);
        let options = zip::write::SimpleFileOptions::default().compression_method(zip::CompressionMethod::Deflated);
        for (name, data) in files {
            zip.start_file(*name, options).unwrap();
            zip.write_all(data).unwrap();
        }
        zip.finish().unwrap();
        out.into_inner()
    }

    fn pictures(file: PackFile) -> (String, Vec<(String, String)>, Vec<String>) {
        match file {
            PackFile::Pictures {
                name,
                pictures,
                skipped,
            } => (
                name,
                pictures.into_iter().map(|p| (p.shortcode, p.filename)).collect(),
                skipped,
            ),
            other => panic!("pictures, not {other:?}"),
        }
    }

    #[test]
    fn plain_pictures_named_from_their_files() {
        let zip = zip_of(&[
            ("Party Parrot.gif", b"GIF89a\x01\x00\x01\x00\x00\x00\x00;"),
            ("blob-cat.png", PNG),
            ("blob_cat.PNG", PNG),
            ("readme.md", b"hello"),
            ("LICENSE", b"CC0"),
            ("__MACOSX/._blob-cat.png", b"junk"),
            (".DS_Store", b"junk"),
        ]);
        let (name, got, skipped) = pictures(read(&zip, "party_pack.zip").unwrap());
        assert_eq!(name, "party pack");
        assert_eq!(
            got,
            [
                ("party_parrot".to_owned(), "Party Parrot.gif".to_owned()),
                ("blob-cat".to_owned(), "blob-cat.png".to_owned()),
                ("blob_cat".to_owned(), "blob_cat.PNG".to_owned()),
            ]
        );
        assert_eq!(skipped, ["readme.md: not a PNG, JPEG, GIF or WebP picture"]);
    }

    #[test]
    fn one_folder_names_the_pack_and_clashes_are_numbered() {
        let zip = zip_of(&[("blobcats/wave.png", PNG), ("blobcats/sub/wave.png", PNG)]);
        let (name, got, _) = pictures(read(&zip, "download (3).zip").unwrap());
        assert_eq!(name, "blobcats");
        let codes: Vec<_> = got.into_iter().map(|(c, _)| c).collect();
        assert_eq!(codes, ["wave", "wave_2"]);
    }

    #[test]
    fn misskey_export() {
        let meta = br#"{"metaVersion":2,"host":"example.social","emojis":[
            {"fileName":"a1b2.png","downloaded":true,"emoji":{"name":"blobcat_heart","category":"blobs"}},
            {"fileName":"gone.png","downloaded":false,"emoji":{"name":"missing"}}]}"#;
        let zip = zip_of(&[("meta.json", meta), ("a1b2.png", PNG)]);
        let (name, got, skipped) = pictures(read(&zip, "emojis.zip").unwrap());
        assert_eq!(name, "emojis");
        assert_eq!(got, [("blobcat_heart".to_owned(), "a1b2.png".to_owned())]);
        assert_eq!(skipped, [":missing: (gone.png) isn't in the zip"]);
    }

    #[test]
    fn pleroma_pack_in_its_folder() {
        let pack =
            br#"{"files":{"neofox":"neofox.png","neofox_hug":"hug/neofox_hug.png"},"pack":{"license":"CC BY-NC-SA"}}"#;
        let zip = zip_of(&[
            ("neofox/pack.json", pack),
            ("neofox/neofox.png", PNG),
            ("neofox/hug/neofox_hug.png", PNG),
        ]);
        let (name, mut got, skipped) = pictures(read(&zip, "x.zip").unwrap());
        got.sort();
        assert_eq!(name, "neofox");
        assert_eq!(
            got,
            [
                ("neofox".to_owned(), "neofox.png".to_owned()),
                ("neofox_hug".to_owned(), "neofox_hug.png".to_owned())
            ]
        );
        assert!(skipped.is_empty());
    }

    #[test]
    fn a_matrix_pack_reuses_its_pictures() {
        let json = br#"{"pack":{"display_name":"Cats"},"images":{"cat":{"url":"mxc://a.b/c"}}}"#;
        let PackFile::OnMatrix(pack) = read(json, "cats.json").unwrap() else {
            panic!()
        };
        assert_eq!(pack.name, "Cats");
        assert_eq!(pack.images[0].url, "mxc://a.b/c");
    }

    #[test]
    fn a_stickerpicker_pack() {
        let json = r#"{"title":"Doggos","id":"tg_doggos","stickers":[
            {"body":"😀","url":"mxc://a.b/1","info":{"w":256,"h":256}},
            {"body":"wave","url":"mxc://a.b/2"},
            {"body":"no","url":"https://not.mxc/3"}]}"#;
        let PackFile::OnMatrix(pack) = read(json.as_bytes(), "doggos.json").unwrap() else {
            panic!()
        };
        assert_eq!(pack.name, "Doggos");
        let codes: Vec<_> = pack.images.iter().map(|i| i.shortcode.as_str()).collect();
        assert_eq!(codes, ["doggos_1", "wave"]);
        assert!(pack.images.iter().all(|i| i.sticker && !i.emoticon));
        assert_eq!(pack.images[0].width, Some(256));
    }

    #[test]
    fn not_a_pack() {
        assert!(read(b"hello", "notes.txt").is_err());
        assert!(read(br#"{"a":1}"#, "x.json").is_err());
        assert!(read(&zip_of(&[("readme.md", b"hi")]), "x.zip").is_err());
    }

    #[test]
    fn a_picture_that_says_it_is_small_but_is_not() {
        let big = vec![0u8; (LARGEST_PICTURE + 10) as usize];
        let zip = zip_of(&[("huge.png", &big), ("ok.png", PNG)]);
        let (_, got, skipped) = pictures(read(&zip, "x.zip").unwrap());
        assert_eq!(got.len(), 1);
        assert_eq!(skipped, ["huge.png: too big"]);
    }
}
