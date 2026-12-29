use bitcoin::{
    NetworkKind, base58,
    bip32::{ChainCode, ChildNumber, Fingerprint, Xpriv},
    secp256k1::SecretKey,
};
use zeroize::Zeroizing;

use crate::{Bip85Error, Bip85Network, Bip85Path, Bip85PathKind, derive_entropy};

pub fn derive_wif(root: &Xpriv, index: u32) -> Result<Zeroizing<String>, Bip85Error> {
    let entropy = derive_entropy(root, &Bip85Path::wif(index)?)?;
    format_wif(entropy.as_ref(), root.network.into())
}

pub(super) fn format_wif(
    entropy: &[u8],
    network: Bip85Network,
) -> Result<Zeroizing<String>, Bip85Error> {
    let bytes = entropy
        .first_chunk::<32>()
        .ok_or(Bip85Error::InvalidLength)?;
    let mut sk = validate_scalar(bytes)?;
    let mut payload = Zeroizing::new([0_u8; 34]);
    let [version, key @ .., compressed] = &mut *payload;
    *version = match network {
        Bip85Network::Mainnet => 0x80,
        Bip85Network::Testnet => 0xef,
    };
    *key = *bytes;
    *compressed = 1;
    sk.non_secure_erase();
    Ok(Zeroizing::new(base58::encode_check(payload.as_ref())))
}

/// Produces a depth-zero extended private key that can itself be used as a BIP-85 root.
pub fn derive_xprv(root: &Xpriv, index: u32) -> Result<Xpriv, Bip85Error> {
    let entropy = derive_entropy(root, &Bip85Path::xprv(index)?)?;
    format_xprv(&entropy, root.network)
}

pub fn derive_xprv_string(root: &Xpriv, index: u32) -> Result<Zeroizing<String>, Bip85Error> {
    derive_xprv(root, index).map(encode_xprv)
}

pub(super) fn encode_xprv(mut key: Xpriv) -> Zeroizing<String> {
    let payload = Zeroizing::new(key.encode());
    key.private_key.non_secure_erase();
    Zeroizing::new(base58::encode_check(payload.as_ref()))
}

pub(super) fn format_xprv(entropy: &[u8; 64], network: NetworkKind) -> Result<Xpriv, Bip85Error> {
    let (chain_code, key) = entropy
        .split_first_chunk::<32>()
        .ok_or(Bip85Error::InvalidLength)?;
    Ok(Xpriv {
        network,
        depth: 0,
        parent_fingerprint: Fingerprint::default(),
        child_number: ChildNumber::Normal { index: 0 },
        private_key: validate_scalar(key)?,
        chain_code: ChainCode::from(*chain_code),
    })
}

/// Encodes a validated 32-byte secp256k1 secret key as NIP-19 `nsec` (Bech32, not Bech32m).
pub fn nsec_encode(key: &[u8]) -> Result<Zeroizing<String>, Bip85Error> {
    let mut sk = validate_scalar(key)?;
    let encoded = encode_validated_nsec(key);
    sk.non_secure_erase();
    encoded
}

pub(super) fn encode_validated_nsec(key: &[u8]) -> Result<Zeroizing<String>, Bip85Error> {
    let hrp = bech32::Hrp::parse("nsec").map_err(|_| Bip85Error::EncodingFailed)?;
    bech32::encode::<bech32::Bech32>(hrp, key)
        .map(Zeroizing::new)
        .map_err(|_| Bip85Error::EncodingFailed)
}

fn validate_scalar(key: &[u8]) -> Result<SecretKey, Bip85Error> {
    if key.len() != 32 {
        return Err(Bip85Error::InvalidLength);
    }
    SecretKey::from_slice(key).map_err(|_| Bip85Error::InvalidScalar)
}

fn format_nostr_bytes(entropy: &[u8]) -> Result<Zeroizing<[u8; 32]>, Bip85Error> {
    let key = entropy
        .first_chunk::<32>()
        .ok_or(Bip85Error::InvalidLength)?;
    let mut sk = validate_scalar(key)?;
    let bytes = Zeroizing::new(*key);
    sk.non_secure_erase();
    Ok(bytes)
}

pub fn derive_nostr_bytes(
    root: &Xpriv,
    path: &Bip85Path,
) -> Result<Zeroizing<[u8; 32]>, Bip85Error> {
    if !matches!(path.kind(), Bip85PathKind::Nostr { .. }) {
        return Err(Bip85Error::ApplicationMismatch);
    }
    let entropy = derive_entropy(root, path)?;
    format_nostr_bytes(entropy.as_ref())
}

pub fn derive_nostr(root: &Xpriv, path: &Bip85Path) -> Result<Zeroizing<String>, Bip85Error> {
    encode_validated_nsec(derive_nostr_bytes(root, path)?.as_ref())
}

pub fn derive_nostr_from_indices(
    root: &Xpriv,
    identity: u32,
    index: u32,
) -> Result<Zeroizing<String>, Bip85Error> {
    derive_nostr(root, &Bip85Path::nostr(identity, index)?)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn invalid_scalars() -> [[u8; 32]; 2] {
        [[0; 32], [0xff; 32]]
    }

    #[test]
    fn wif_rejects_invalid_scalars() {
        for scalar in invalid_scalars() {
            for network in [Bip85Network::Mainnet, Bip85Network::Testnet] {
                assert_eq!(
                    format_wif(&scalar, network).err(),
                    Some(Bip85Error::InvalidScalar)
                );
            }
        }
    }

    #[test]
    fn xprv_rejects_invalid_scalars_in_its_second_half() {
        for scalar in invalid_scalars() {
            let mut entropy = [1; 64];
            if let Some((_, key)) = entropy.split_first_chunk_mut::<32>() {
                key.copy_from_slice(&scalar);
            }
            assert_eq!(
                format_xprv(&entropy, NetworkKind::Main),
                Err(Bip85Error::InvalidScalar)
            );
        }
    }

    #[test]
    fn nostr_and_nsec_reject_invalid_scalars() {
        for scalar in invalid_scalars() {
            assert_eq!(
                format_nostr_bytes(&scalar).err(),
                Some(Bip85Error::InvalidScalar)
            );
            assert_eq!(nsec_encode(&scalar).err(), Some(Bip85Error::InvalidScalar));
        }
    }
}
