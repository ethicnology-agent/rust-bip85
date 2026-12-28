use bitcoin::{
    base58,
    bip32::{ChildNumber, Fingerprint, Xpriv},
    hashes::{Hash, HashEngine, Hmac, HmacEngine, sha512},
    secp256k1::Scalar,
};
use zeroize::Zeroizing;

use crate::{Bip85Error, Bip85Path, PURPOSE};

/// Decodes a Base58Check xprv or tprv. An intermediate key may be used as a starting root.
pub fn parse_root(input: &str) -> Result<Xpriv, Bip85Error> {
    // A 78-byte BIP-32 payload plus its 4-byte checksum fits within 112 Base58 digits.
    if input.len() > 112 {
        return Err(Bip85Error::InvalidRootKey);
    }
    let payload =
        Zeroizing::new(base58::decode_check(input).map_err(|_| Bip85Error::InvalidRootKey)?);
    if payload.len() != 78 {
        return Err(Bip85Error::InvalidRootKey);
    }
    if !matches!(
        payload.get(..4),
        Some([0x04, 0x88, 0xad, 0xe4] | [0x04, 0x35, 0x83, 0x94])
    ) {
        return Err(Bip85Error::UnsupportedKeyVersion);
    }
    if let Some([0, metadata @ ..]) = payload.get(4..13)
        && metadata != [0; 8]
    {
        return Err(Bip85Error::InvalidMasterKeyMetadata);
    }
    if payload.get(45) != Some(&0) {
        return Err(Bip85Error::InvalidRootKey);
    }
    Xpriv::decode(&payload).map_err(|_| Bip85Error::InvalidRootKey)
}

fn validate_metadata(root: &Xpriv) -> Result<(), Bip85Error> {
    if root.depth == 0
        && (root.parent_fingerprint != Fingerprint::default()
            || root.child_number != (ChildNumber::Normal { index: 0 }))
    {
        return Err(Bip85Error::InvalidMasterKeyMetadata);
    }
    Ok(())
}

/// Derives the complete 64-byte HMAC output for any validated path.
///
/// The canonical path is relative to `root`, which need not have depth zero.
pub fn derive_entropy(root: &Xpriv, path: &Bip85Path) -> Result<Zeroizing<[u8; 64]>, Bip85Error> {
    let child_secret_bytes = derive_child_secret(root, path)?;
    let mut hmac = HmacEngine::<sha512::Hash>::new(b"bip-entropy-from-k");
    hmac.input(child_secret_bytes.as_ref());
    Ok(Zeroizing::new(Hmac::from_engine(hmac).to_byte_array()))
}

fn derive_child_secret(root: &Xpriv, path: &Bip85Path) -> Result<Zeroizing<[u8; 32]>, Bip85Error> {
    validate_metadata(root)?;
    let params = u16::try_from(path.params().len()).map_err(|_| Bip85Error::DepthOverflow)?;
    let depth = u16::from(root.depth)
        .checked_add(2)
        .and_then(|depth| depth.checked_add(params))
        .ok_or(Bip85Error::DepthOverflow)?;
    if depth > u16::from(u8::MAX) {
        return Err(Bip85Error::DepthOverflow);
    }

    let mut secret = root.private_key;
    let mut chain = Zeroizing::new(root.chain_code.to_bytes());
    for index in [PURPOSE, path.app_number()]
        .into_iter()
        .chain(path.params().iter().copied())
    {
        let child_number = index | 0x8000_0000;
        let mut hmac = HmacEngine::<sha512::Hash>::new(chain.as_ref());
        let child_secret_bytes = Zeroizing::new(secret.secret_bytes());
        hmac.input(&[0]);
        hmac.input(child_secret_bytes.as_ref());
        hmac.input(&child_number.to_be_bytes());
        let output = Zeroizing::new(Hmac::from_engine(hmac).to_byte_array());
        let (left, right) = output
            .split_first_chunk::<32>()
            .ok_or(Bip85Error::Bip32DerivationFailed)?;
        let tweak_bytes = Zeroizing::new(*left);
        // Xpriv::derive_priv expects these secp operations to succeed. Surface an invalid child instead of panicking or silently deriving another index.
        let tweak =
            Scalar::from_be_bytes(*tweak_bytes).map_err(|_| Bip85Error::Bip32DerivationFailed)?;
        secret = secret
            .add_tweak(&tweak)
            .map_err(|_| Bip85Error::Bip32DerivationFailed)?;
        chain.copy_from_slice(right);
    }

    Ok(Zeroizing::new(secret.secret_bytes()))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn official_bip32_child_key_vectors() -> Result<(), Bip85Error> {
        // The public fixture in BIP-85 v2.1.1. Raw child keys stay internal to this crate.
        let root = parse_root(
            "xprv9s21ZrQH143K2LBWUUQRFXhucrQqBpKdRRxNVq2zBqsx8HVqFk2uYo8kmbaLLHRdqtQpUm98uKfu3vca1LqdGhUtyoFnCNkfmXRyPXLjbKb",
        )?;
        for (index, expected) in [
            (
                0,
                "cca20ccb0e9a90feb0912870c3323b24874b0ca3d8018c4b96d0b97c0e82ded0",
            ),
            (
                1,
                "503776919131758bb7de7beb6c0ae24894f4ec042c26032890c29359216e21ba",
            ),
        ] {
            let key = derive_child_secret(&root, &Bip85Path::custom(0, &[index])?)?;
            let hex: String = key.iter().map(|byte| format!("{byte:02x}")).collect();
            assert_eq!(hex, expected);
        }
        Ok(())
    }
}
