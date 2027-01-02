//! ANYVIDS Rust core.
//!
//! Hand-written C ABI loaded from Dart via dart:ffi (no codegen step).
//! Every exported function returns a heap-allocated JSON string (UTF-8,
//! NUL-terminated). The caller MUST release each returned pointer with
//! `anyvids_free_string`.
//!
//! Vault file formats:
//!
//! AVENC1 (legacy, still decryptable):
//!   magic "AVENC1"
//!   per 4 MiB chunk: u32 LE ct_len | ciphertext | tag
//!   nonce = 0000 || u64 BE chunk_index  (UNSAFE across files under one key)
//!
//! AVENC2 (current):
//!   magic "AVENC2"
//!   file_id[16]   random, unique per file
//!   base_nonce[12] random, unique per file
//!   per 4 MiB chunk: u32 LE ct_len | ciphertext | tag
//!   nonce = base_nonce with last 8 bytes XOR chunk_index_be
//!   AAD = file_id || chunk_index_be
//!   Same vault key may encrypt many files without (key,nonce) reuse.

use std::ffi::{c_char, CStr, CString};
use std::fs;
use std::io::{BufReader, Read, Write};
use std::os::raw::c_uint;
use std::path::Path;

use aes_gcm::aead::{AeadInPlace, KeyInit};
use aes_gcm::{Aes256Gcm, Nonce};
use sha2::{Digest, Sha256};
use walkdir::WalkDir;

const MAGIC_V1: &[u8; 6] = b"AVENC1";
const MAGIC_V2: &[u8; 6] = b"AVENC2";
const CHUNK_SIZE: usize = 4 * 1024 * 1024;
const TAG_LEN: usize = 16;
const FILE_ID_LEN: usize = 16;
const BASE_NONCE_LEN: usize = 12;

const VIDEO_EXTS: &[&str] = &[
    "mp4", "mkv", "avi", "mov", "webm", "m4v", "3gp", "3gpp", "ts", "wmv",
    "flv", "mpg", "mpeg", "ogv", "vob", "rmvb", "asf",
];
const AUDIO_EXTS: &[&str] = &[
    "mp3", "m4a", "aac", "flac", "wav", "ogg", "oga", "opus", "wma", "amr",
    "aiff", "mid", "midi",
];

fn ptr_to_str<'a>(p: *const c_char) -> Result<&'a str, String> {
    if p.is_null() {
        return Err("null pointer argument".to_string());
    }
    unsafe { CStr::from_ptr(p) }
        .to_str()
        .map_err(|e| format!("invalid UTF-8 argument: {e}"))
}

fn json_out(value: serde_json::Value) -> *mut c_char {
    let s = CString::new(value.to_string()).unwrap_or_else(|_| CString::new("{}").unwrap());
    s.into_raw()
}

fn err_json(msg: &str) -> *mut c_char {
    json_out(serde_json::json!({ "error": msg }))
}

fn ext_of(path: &Path) -> String {
    path.extension()
        .map(|e| e.to_string_lossy().to_lowercase())
        .unwrap_or_default()
}

/// Allocate a JSON string response and return it to Dart.
#[no_mangle]
pub extern "C" fn anyvids_version() -> *mut c_char {
    json_out(serde_json::json!({
        "name": "anyvids_core",
        "version": env!("CARGO_PKG_VERSION"),
    }))
}

#[no_mangle]
pub extern "C" fn anyvids_free_string(ptr: *mut c_char) {
    if !ptr.is_null() {
        unsafe {
            drop(CString::from_raw(ptr));
        }
    }
}

/// Recursively discover media files under `root`.
/// Returns {"error"} or {"files": [{"path","size","mtime","ext","kind"}]}.
#[no_mangle]
pub extern "C" fn anyvids_scan_dir(root: *const c_char) -> *mut c_char {
    let root = match ptr_to_str(root) {
        Ok(s) => s,
        Err(e) => return err_json(&e),
    };
    let base = Path::new(root);
    if !base.is_dir() {
        return err_json("not a directory");
    }

    let mut files = Vec::new();
    for entry in WalkDir::new(base)
        .max_depth(8)
        .follow_links(false)
        .into_iter()
        .filter_entry(|e| {
            let name = e.file_name().to_string_lossy();
            // Skip hidden dirs and app-private noise.
            !(e.depth() > 0
                && (name.starts_with('.')
                    || name == "Android"
                    || name == "proc"
                    || name == "sys"))
        })
    {
        let entry = match entry {
            Ok(e) => e,
            Err(_) => continue,
        };
        if !entry.file_type().is_file() {
            continue;
        }
        let path = entry.path();
        let ext = ext_of(path);
        let kind = if VIDEO_EXTS.contains(&ext.as_str()) {
            "video"
        } else if AUDIO_EXTS.contains(&ext.as_str()) {
            "audio"
        } else {
            continue;
        };
        let meta = match entry.metadata() {
            Ok(m) => m,
            Err(_) => continue,
        };
        let mtime = meta
            .modified()
            .ok()
            .and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok())
            .map(|d| d.as_secs())
            .unwrap_or(0);
        files.push(serde_json::json!({
            "path": path.to_string_lossy(),
            "size": meta.len(),
            "mtime": mtime,
            "ext": ext,
            "kind": kind,
        }));
    }
    json_out(serde_json::json!({ "files": files }))
}

/// Streaming SHA-256 of a file. Returns {"sha256": hex} or {"error"}.
#[no_mangle]
pub extern "C" fn anyvids_sha256_file(path: *const c_char) -> *mut c_char {
    let path = match ptr_to_str(path) {
        Ok(s) => s,
        Err(e) => return err_json(&e),
    };
    let file = match fs::File::open(path) {
        Ok(f) => f,
        Err(e) => return err_json(&format!("open failed: {e}")),
    };
    let mut reader = BufReader::with_capacity(1024 * 1024, file);
    let mut hasher = Sha256::new();
    let mut buf = vec![0u8; 1024 * 1024];
    loop {
        let n = match reader.read(&mut buf) {
            Ok(0) => break,
            Ok(n) => n,
            Err(e) => return err_json(&format!("read failed: {e}")),
        };
        hasher.update(&buf[..n]);
    }
    let digest = hasher.finalize();
    let hex: String = digest.iter().map(|b| format!("{b:02x}")).collect();
    json_out(serde_json::json!({ "sha256": hex }))
}

/// PBKDF2-HMAC-SHA256. Returns {"key": hex64} or {"error"}.
#[no_mangle]
pub extern "C" fn anyvids_derive_key(
    pin: *const c_char,
    salt_hex: *const c_char,
    iters: c_uint,
) -> *mut c_char {
    let pin = match ptr_to_str(pin) {
        Ok(s) => s,
        Err(e) => return err_json(&e),
    };
    let salt_hex = match ptr_to_str(salt_hex) {
        Ok(s) => s,
        Err(e) => return err_json(&e),
    };
    let salt = match hex_decode(salt_hex) {
        Ok(v) => v,
        Err(e) => return err_json(&e),
    };
    if iters < 10_000 {
        return err_json("iteration count too low");
    }
    let mut key = [0u8; 32];
    pbkdf2::pbkdf2_hmac::<Sha256>(pin.as_bytes(), &salt, iters, &mut key);
    let hex: String = key.iter().map(|b| format!("{b:02x}")).collect();
    json_out(serde_json::json!({ "key": hex }))
}

fn hex_decode(s: &str) -> Result<Vec<u8>, String> {
    let s = s.trim();
    if s.len() % 2 != 0 {
        return Err("odd hex length".to_string());
    }
    (0..s.len() / 2)
        .map(|i| u8::from_str_radix(&s[2 * i..2 * i + 2], 16).map_err(|e| e.to_string()))
        .collect()
}

fn chunk_nonce_v1(index: u64) -> [u8; 12] {
    let mut n = [0u8; 12];
    n[4..12].copy_from_slice(&index.to_be_bytes());
    n
}

/// Derive per-chunk nonce from per-file base_nonce (AVENC2).
fn chunk_nonce_v2(base: &[u8; 12], index: u64) -> [u8; 12] {
    let mut n = *base;
    let idx = index.to_be_bytes();
    for i in 0..8 {
        n[4 + i] ^= idx[i];
    }
    n
}

fn random_bytes<const N: usize>() -> [u8; N] {
    use std::collections::hash_map::DefaultHasher;
    use std::hash::{Hash, Hasher};
    // Prefer getrandom via std if available; fall back to mixing time+pid.
    let mut out = [0u8; N];
    #[cfg(any(target_os = "linux", target_os = "android"))]
    {
        if let Ok(f) = std::fs::File::open("/dev/urandom") {
            use std::io::Read;
            let mut f = f;
            if f.read_exact(&mut out).is_ok() {
                return out;
            }
        }
    }
    // Last-resort mixer (should not run on Android/Linux with urandom).
    let mut h = DefaultHasher::new();
    std::time::SystemTime::now().hash(&mut h);
    std::process::id().hash(&mut h);
    let mut seed = h.finish();
    for b in out.iter_mut() {
        seed = seed.wrapping_mul(6364136223846793005).wrapping_add(1);
        *b = (seed >> 33) as u8;
    }
    out
}

/// Encrypt `input` into `output` with AES-256-GCM (key_hex = 64 hex chars).
/// Writes AVENC2 (unique file_id + base_nonce). Returns {"ok":true} or {"error"}.
#[no_mangle]
pub extern "C" fn anyvids_encrypt_file(
    input: *const c_char,
    output: *const c_char,
    key_hex: *const c_char,
) -> *mut c_char {
    let (input, output, key_hex) =
        match (ptr_to_str(input), ptr_to_str(output), ptr_to_str(key_hex)) {
            (Ok(a), Ok(b), Ok(c)) => (a, b, c),
            _ => return err_json("invalid argument"),
        };
    let key = match hex_decode(key_hex) {
        Ok(k) if k.len() == 32 => k,
        Ok(_) => return err_json("key must be 32 bytes"),
        Err(e) => return err_json(&e),
    };
    let cipher = match Aes256Gcm::new_from_slice(&key) {
        Ok(c) => c,
        Err(e) => return err_json(&format!("cipher init: {e}")),
    };
    let mut src = match fs::File::open(input) {
        Ok(f) => f,
        Err(e) => return err_json(&format!("open input failed: {e}")),
    };
    let mut dst = match fs::File::create(output) {
        Ok(f) => f,
        Err(e) => return err_json(&format!("create output failed: {e}")),
    };

    let file_id: [u8; FILE_ID_LEN] = random_bytes();
    let base_nonce: [u8; BASE_NONCE_LEN] = random_bytes();
    if dst.write_all(MAGIC_V2).is_err()
        || dst.write_all(&file_id).is_err()
        || dst.write_all(&base_nonce).is_err()
    {
        return err_json("write header failed");
    }

    let mut buf = vec![0u8; CHUNK_SIZE];
    let mut index: u64 = 0;
    loop {
        let mut n = 0;
        while n < buf.len() {
            let r = match src.read(&mut buf[n..]) {
                Ok(0) => break,
                Ok(r) => r,
                Err(e) => return err_json(&format!("read failed: {e}")),
            };
            n += r;
        }
        if n == 0 {
            break;
        }
        let nonce_bytes = chunk_nonce_v2(&base_nonce, index);
        let nonce = Nonce::from_slice(&nonce_bytes);
        let mut aad = [0u8; FILE_ID_LEN + 8];
        aad[..FILE_ID_LEN].copy_from_slice(&file_id);
        aad[FILE_ID_LEN..].copy_from_slice(&index.to_be_bytes());
        let tag = match cipher.encrypt_in_place_detached(nonce, &aad, &mut buf[..n]) {
            Ok(t) => t,
            Err(_) => return err_json("encryption failed"),
        };
        let ct_len = (n + TAG_LEN) as u32;
        if dst.write_all(&ct_len.to_le_bytes()).is_err()
            || dst.write_all(&buf[..n]).is_err()
            || dst.write_all(tag.as_slice()).is_err()
        {
            return err_json("write failed");
        }
        index += 1;
        if n < buf.len() {
            break;
        }
    }
    if let Err(e) = dst.flush() {
        return err_json(&format!("flush failed: {e}"));
    }
    json_out(serde_json::json!({ "ok": true }))
}

/// Decrypt AVENC1 or AVENC2. Returns {"ok":true} or {"error"}.
#[no_mangle]
pub extern "C" fn anyvids_decrypt_file(
    input: *const c_char,
    output: *const c_char,
    key_hex: *const c_char,
) -> *mut c_char {
    let (input, output, key_hex) =
        match (ptr_to_str(input), ptr_to_str(output), ptr_to_str(key_hex)) {
            (Ok(a), Ok(b), Ok(c)) => (a, b, c),
            _ => return err_json("invalid argument"),
        };
    let key = match hex_decode(key_hex) {
        Ok(k) if k.len() == 32 => k,
        Ok(_) => return err_json("key must be 32 bytes"),
        Err(e) => return err_json(&e),
    };
    let cipher = match Aes256Gcm::new_from_slice(&key) {
        Ok(c) => c,
        Err(e) => return err_json(&format!("cipher init: {e}")),
    };
    let mut src = match fs::File::open(input) {
        Ok(f) => f,
        Err(e) => return err_json(&format!("open input failed: {e}")),
    };
    let mut magic = [0u8; 6];
    if src.read_exact(&mut magic).is_err() {
        return err_json("not an ANYVIDS encrypted file");
    }
    let is_v2 = &magic == MAGIC_V2;
    let is_v1 = &magic == MAGIC_V1;
    if !is_v1 && !is_v2 {
        return err_json("not an ANYVIDS encrypted file");
    }

    let mut file_id = [0u8; FILE_ID_LEN];
    let mut base_nonce = [0u8; BASE_NONCE_LEN];
    if is_v2 {
        if src.read_exact(&mut file_id).is_err() || src.read_exact(&mut base_nonce).is_err() {
            return err_json("corrupt AVENC2 header");
        }
    }

    let mut dst = match fs::File::create(output) {
        Ok(f) => f,
        Err(e) => return err_json(&format!("create output failed: {e}")),
    };

    let mut len_buf = [0u8; 4];
    let mut index: u64 = 0;
    loop {
        match src.read_exact(&mut len_buf) {
            Ok(()) => {}
            Err(e) if e.kind() == std::io::ErrorKind::UnexpectedEof => break,
            Err(e) => return err_json(&format!("read length failed: {e}")),
        }
        let ct_len = u32::from_le_bytes(len_buf) as usize;
        if ct_len < TAG_LEN || ct_len > CHUNK_SIZE + TAG_LEN {
            return err_json("corrupt chunk length");
        }
        let mut ct = vec![0u8; ct_len];
        if let Err(e) = src.read_exact(&mut ct) {
            return err_json(&format!("read chunk failed: {e}"));
        }
        let split = ct_len - TAG_LEN;
        let mut tag = [0u8; TAG_LEN];
        tag.copy_from_slice(&ct[split..]);
        let nonce_bytes = if is_v2 {
            chunk_nonce_v2(&base_nonce, index)
        } else {
            chunk_nonce_v1(index)
        };
        let nonce = Nonce::from_slice(&nonce_bytes);
        let plain = if is_v2 {
            let mut aad = [0u8; FILE_ID_LEN + 8];
            aad[..FILE_ID_LEN].copy_from_slice(&file_id);
            aad[FILE_ID_LEN..].copy_from_slice(&index.to_be_bytes());
            match cipher.decrypt_in_place_detached(nonce, &aad, &mut ct[..split], &tag.into()) {
                Ok(()) => ct[..split].to_vec(),
                Err(_) => {
                    return err_json("decryption failed (wrong PIN or corrupted file)")
                }
            }
        } else {
            let aad = index.to_be_bytes();
            match cipher.decrypt_in_place_detached(nonce, &aad, &mut ct[..split], &tag.into()) {
                Ok(()) => ct[..split].to_vec(),
                Err(_) => {
                    return err_json("decryption failed (wrong PIN or corrupted file)")
                }
            }
        };
        if dst.write_all(&plain).is_err() {
            return err_json("write failed");
        }
        index += 1;
    }
    if let Err(e) = dst.flush() {
        return err_json(&format!("flush failed: {e}"));
    }
    json_out(serde_json::json!({ "ok": true }))
}



#[cfg(test)]
mod tests {
    use super::*;
    use std::io::Write;

    fn hex32() -> String {
        "00112233445566778899aabbccddeeff00112233445566778899aabbccddeeff".into()
    }

    #[test]
    fn avenc2_roundtrip_and_distinct_nonces() {
        let dir = std::env::temp_dir().join("anyvids_test_vault");
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).unwrap();
        let a = dir.join("a.bin");
        let b = dir.join("b.bin");
        let ea = dir.join("a.avenc");
        let eb = dir.join("b.avenc");
        let da = dir.join("a.out");
        let db = dir.join("b.out");
        fs::write(&a, b"hello vault file A - unique payload").unwrap();
        fs::write(&b, b"hello vault file B - different data!!").unwrap();

        let key = hex32();
        let key_c = CString::new(key.clone()).unwrap();
        let a_c = CString::new(a.to_str().unwrap()).unwrap();
        let ea_c = CString::new(ea.to_str().unwrap()).unwrap();
        let b_c = CString::new(b.to_str().unwrap()).unwrap();
        let eb_c = CString::new(eb.to_str().unwrap()).unwrap();

        let r1 = anyvids_encrypt_file(a_c.as_ptr(), ea_c.as_ptr(), key_c.as_ptr());
        let s1 = unsafe { CStr::from_ptr(r1) }.to_string_lossy().into_owned();
        anyvids_free_string(r1);
        assert!(s1.contains("\"ok\""), "{s1}");

        let r2 = anyvids_encrypt_file(b_c.as_ptr(), eb_c.as_ptr(), key_c.as_ptr());
        let s2 = unsafe { CStr::from_ptr(r2) }.to_string_lossy().into_owned();
        anyvids_free_string(r2);
        assert!(s2.contains("\"ok\""), "{s2}");

        // Headers must differ (file_id + base_nonce)
        let ha = fs::read(&ea).unwrap();
        let hb = fs::read(&eb).unwrap();
        assert_eq!(&ha[..6], MAGIC_V2);
        assert_eq!(&hb[..6], MAGIC_V2);
        assert_ne!(&ha[6..34], &hb[6..34], "file_id+nonce must differ across files");

        let da_c = CString::new(da.to_str().unwrap()).unwrap();
        let db_c = CString::new(db.to_str().unwrap()).unwrap();
        let d1 = anyvids_decrypt_file(ea_c.as_ptr(), da_c.as_ptr(), key_c.as_ptr());
        let ds1 = unsafe { CStr::from_ptr(d1) }.to_string_lossy().into_owned();
        anyvids_free_string(d1);
        assert!(ds1.contains("\"ok\""), "{ds1}");
        assert_eq!(fs::read(&da).unwrap(), fs::read(&a).unwrap());

        let d2 = anyvids_decrypt_file(eb_c.as_ptr(), db_c.as_ptr(), key_c.as_ptr());
        let ds2 = unsafe { CStr::from_ptr(d2) }.to_string_lossy().into_owned();
        anyvids_free_string(d2);
        assert!(ds2.contains("\"ok\""), "{ds2}");
        assert_eq!(fs::read(&db).unwrap(), fs::read(&b).unwrap());

        let _ = fs::remove_dir_all(&dir);
    }
}
