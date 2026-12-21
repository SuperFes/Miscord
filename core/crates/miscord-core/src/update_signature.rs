//! Releases' own signature: each release's SHA256SUMS is signed with
//! Miscord's Ed25519 key (the release workflow, from a secret), as
//! SHA256SUMS.sig, and an update is put in place only if its checksums
//! carry that signature. Whoever could change a release's files could
//! change its checksums too, but not sign them.

use base64::Engine;
use ed25519_dalek::{Signature, VerifyingKey};

/// The public half of Miscord's update key (the private half is the
/// UPDATE_SIGNING_KEY secret, and in the maintainer's keyring).
const PUBLIC_KEY: [u8; 32] = [
    0xbc, 0xd2, 0xa3, 0x8a, 0xa8, 0x1f, 0x14, 0x4b, 0x0d, 0x73, 0xeb, 0xd6, 0x9f, 0x3a, 0xaa, 0xdd, 0x5c, 0x2c, 0x30,
    0xcb, 0xe6, 0x43, 0xae, 0xb5, 0x28, 0x61, 0x41, 0x73, 0xac, 0xd5, 0xef, 0x77,
];

/// Whether `signature` (base64, as SHA256SUMS.sig holds it) is Miscord's
/// key's over `message`.
pub fn verify(message: &[u8], signature: &str) -> bool {
    verify_with(&PUBLIC_KEY, message, signature)
}

fn verify_with(key: &[u8; 32], message: &[u8], signature: &str) -> bool {
    let Ok(key) = VerifyingKey::from_bytes(key) else { return false };
    let Ok(bytes) = base64::engine::general_purpose::STANDARD.decode(signature.trim()) else {
        return false;
    };
    let Ok(signature) = Signature::from_slice(&bytes) else { return false };
    key.verify_strict(message, &signature).is_ok()
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Made with the key itself: `printf hello | openssl pkeyutl -sign -rawin …`.
    const HELLO: &str = "JGLbuxoxHdmpz/LDaooh22/JTRsnRFunCmrLAjRac4HFkWMm/jxmvQrS3hk3/0SymnW5Svo365VRAUeuATtzBg==";

    #[test]
    fn only_our_signature_over_the_same_message_passes() {
        assert!(verify(b"hello", HELLO));
        assert!(verify(b"hello", &format!("{HELLO}\n")), "as the file has it");
        assert!(!verify(b"hello!", HELLO));
        assert!(!verify(b"hello", "not base64"));
        assert!(!verify(b"hello", ""));
        let mut other = PUBLIC_KEY;
        other[0] ^= 1;
        assert!(!verify_with(&other, b"hello", HELLO));
    }
}
