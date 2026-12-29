use bitcoin::{
    base58,
    bip32::{ChildNumber, Fingerprint, Xpriv},
    hashes::{Hash, HashEngine, Hmac, HmacEngine, sha512},
    secp256k1::{Scalar, SecretKey},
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
        let child = apply_hardened_tweak(secret, &output);
        secret.non_secure_erase();
        let (child_secret, child_chain) = child?;
        secret = child_secret;
        chain = child_chain;
    }

    let bytes = Zeroizing::new(secret.secret_bytes());
    secret.non_secure_erase();
    Ok(bytes)
}

fn apply_hardened_tweak(
    mut secret: SecretKey,
    hmac_output: &[u8; 64],
) -> Result<(SecretKey, Zeroizing<[u8; 32]>), Bip85Error> {
    let result = (|| {
        let (left, right) = hmac_output
            .split_first_chunk::<32>()
            .ok_or(Bip85Error::Bip32DerivationFailed)?;
        let right: &[u8; 32] = right
            .try_into()
            .map_err(|_| Bip85Error::Bip32DerivationFailed)?;
        let tweak_bytes = Zeroizing::new(*left);
        // Surface an invalid child instead of panicking or deriving a different index.
        let mut tweak =
            Scalar::from_be_bytes(*tweak_bytes).map_err(|_| Bip85Error::Bip32DerivationFailed)?;
        let child = secret.add_tweak(&tweak);
        tweak.non_secure_erase();
        child
            .map(|child_secret| (child_secret, Zeroizing::new(*right)))
            .map_err(|_| Bip85Error::Bip32DerivationFailed)
    })();
    secret.non_secure_erase();
    result
}

#[cfg(test)]
mod tests {
    use super::*;

    fn unit_secret() -> Result<SecretKey, Bip85Error> {
        let mut bytes = [0; 32];
        if let Some(last) = bytes.last_mut() {
            *last = 1;
        }
        SecretKey::from_slice(&bytes).map_err(|_| Bip85Error::InvalidScalar)
    }

    #[test]
    fn hardened_tweak_rejects_left_above_curve_order() -> Result<(), Bip85Error> {
        let mut output = [0; 64];
        if let Some((left, _)) = output.split_first_chunk_mut::<32>() {
            *left = [0xff; 32];
        }
        assert!(matches!(
            apply_hardened_tweak(unit_secret()?, &output),
            Err(Bip85Error::Bip32DerivationFailed)
        ));
        Ok(())
    }

    #[test]
    fn hardened_tweak_rejects_zero_child_secret() -> Result<(), Bip85Error> {
        let mut output = [0; 64];
        if let Some((left, _)) = output.split_first_chunk_mut::<32>() {
            // For a secret of 1, the negated secret is n - 1.
            *left = unit_secret()?.negate().secret_bytes();
        }
        assert!(matches!(
            apply_hardened_tweak(unit_secret()?, &output),
            Err(Bip85Error::Bip32DerivationFailed)
        ));
        Ok(())
    }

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
