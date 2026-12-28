mod dice;
mod keys;
mod mnemonic;
mod text;

use bitcoin::bip32::Xpriv;

use crate::{Bip85Error, Bip85Output, Bip85Path, Bip85PathKind, derive_entropy};

pub use dice::{Bip85DiceReader, derive_dice, open_dice};
pub use keys::{
    derive_nostr, derive_nostr_bytes, derive_nostr_from_indices, derive_wif, derive_xprv,
    derive_xprv_string, nsec_encode,
};
pub use mnemonic::derive_mnemonic;
pub use text::{derive_hex, derive_password_base64, derive_password_base85};

/// Derives the formatted output for a path's application.
///
/// RSA/GPG paths need an external key generator; use [`crate::open_drng`] to seed one.
pub fn derive(root: &Xpriv, path: &Bip85Path) -> Result<Bip85Output, Bip85Error> {
    use Bip85PathKind as Kind;
    let entropy = || derive_entropy(root, path);
    match *path.kind() {
        Kind::Bip39 {
            language,
            word_count,
            ..
        } => mnemonic::format_mnemonic(entropy()?.as_ref(), language, word_count)
            .map(Bip85Output::Mnemonic),
        Kind::Wif { .. } => {
            keys::format_wif(entropy()?.as_ref(), root.network.into()).map(Bip85Output::Wif)
        }
        Kind::Xprv { .. } => {
            let entropy = entropy()?;
            let key = keys::format_xprv(&entropy, root.network)?;
            Ok(Bip85Output::Xprv(keys::encode_xprv(&key)))
        }
        Kind::Hex { num_bytes, .. } => {
            text::format_hex(entropy()?.as_ref(), num_bytes).map(Bip85Output::Hex)
        }
        Kind::PasswordBase64 { length, .. } => {
            text::format_base64(entropy()?.as_ref(), length).map(Bip85Output::PasswordBase64)
        }
        Kind::PasswordBase85 { length, .. } => {
            text::format_base85(entropy()?.as_ref(), length).map(Bip85Output::PasswordBase85)
        }
        Kind::Nostr { .. } => keys::encode_validated_nsec(derive_nostr_bytes(root, path)?.as_ref())
            .map(Bip85Output::Nostr),
        Kind::Dice { sides, rolls, .. } => {
            dice::derive_dice_path(root, path, sides, rolls).map(Bip85Output::Dice)
        }
        Kind::Rsa { .. } => Err(Bip85Error::DrngOnlyApplication),
        Kind::Custom => entropy().map(Bip85Output::CustomEntropy),
    }
}
