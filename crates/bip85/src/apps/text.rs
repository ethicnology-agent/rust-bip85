use core::fmt::Write;

use base64::{Engine, engine::general_purpose::STANDARD};
use bitcoin::bip32::Xpriv;
use zeroize::Zeroizing;

use crate::{Bip85Error, Bip85Path, derive_entropy};

const BASE85_ALPHABET: &[u8; 85] =
    b"0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz!#$%&()*+-;<=>?@^_`{|}~";

pub fn derive_hex(
    root: &Xpriv,
    num_bytes: u32,
    index: u32,
) -> Result<Zeroizing<String>, Bip85Error> {
    let entropy = derive_entropy(root, &Bip85Path::hex(num_bytes, index)?)?;
    format_hex(entropy.as_ref(), num_bytes)
}

pub(super) fn format_hex(entropy: &[u8], num_bytes: u32) -> Result<Zeroizing<String>, Bip85Error> {
    let length = usize::try_from(num_bytes).map_err(|_| Bip85Error::InvalidLength)?;
    let prefix = entropy.get(..length).ok_or(Bip85Error::InvalidLength)?;
    let mut hex = Zeroizing::new(String::with_capacity(length.saturating_mul(2)));
    for byte in prefix {
        write!(hex, "{byte:02x}").map_err(|_| Bip85Error::EncodingFailed)?;
    }
    Ok(hex)
}

pub fn derive_password_base64(
    root: &Xpriv,
    length: u32,
    index: u32,
) -> Result<Zeroizing<String>, Bip85Error> {
    let entropy = derive_entropy(root, &Bip85Path::password_base64(length, index)?)?;
    format_base64(entropy.as_ref(), length)
}

pub(super) fn format_base64(entropy: &[u8], length: u32) -> Result<Zeroizing<String>, Bip85Error> {
    let encoded = Zeroizing::new(STANDARD.encode(entropy));
    encoded_prefix(&encoded, length)
}

pub fn derive_password_base85(
    root: &Xpriv,
    length: u32,
    index: u32,
) -> Result<Zeroizing<String>, Bip85Error> {
    let entropy = derive_entropy(root, &Bip85Path::password_base85(length, index)?)?;
    format_base85(entropy.as_ref(), length)
}

pub(super) fn format_base85(entropy: &[u8], length: u32) -> Result<Zeroizing<String>, Bip85Error> {
    let mut output = Zeroizing::new(String::with_capacity(80));
    for block in entropy.as_chunks::<4>().0 {
        let mut value = u32::from_be_bytes(*block);
        let mut encoded = Zeroizing::new([0_u8; 5]);
        for digit in encoded.iter_mut().rev() {
            let i = value.checked_rem(85).ok_or(Bip85Error::EncodingFailed)?;
            let i = usize::try_from(i).map_err(|_| Bip85Error::EncodingFailed)?;
            *digit = *BASE85_ALPHABET.get(i).ok_or(Bip85Error::EncodingFailed)?;
            value = value.checked_div(85).ok_or(Bip85Error::EncodingFailed)?;
        }
        output.extend(encoded.iter().copied().map(char::from));
    }
    encoded_prefix(&output, length)
}

fn encoded_prefix(encoded: &str, length: u32) -> Result<Zeroizing<String>, Bip85Error> {
    let length = usize::try_from(length).map_err(|_| Bip85Error::InvalidLength)?;
    encoded
        .get(..length)
        .map(|prefix| Zeroizing::new(prefix.to_owned()))
        .ok_or(Bip85Error::InvalidLength)
}
