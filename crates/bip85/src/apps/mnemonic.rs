use bip39::{Language, Mnemonic};
use bitcoin::bip32::Xpriv;

use crate::{Bip85Error, Bip85Language, Bip85Mnemonic, Bip85Path, Bip85WordCount, derive_entropy};

pub fn derive_mnemonic(
    root: &Xpriv,
    language: Bip85Language,
    word_count: Bip85WordCount,
    index: u32,
) -> Result<Bip85Mnemonic, Bip85Error> {
    let entropy = derive_entropy(root, &Bip85Path::bip39(language, word_count, index)?)?;
    format_mnemonic(entropy.as_ref(), language, word_count)
}

pub(super) fn format_mnemonic(
    entropy: &[u8],
    language: Bip85Language,
    word_count: Bip85WordCount,
) -> Result<Bip85Mnemonic, Bip85Error> {
    let wordlist = match language {
        Bip85Language::English => Language::English,
        Bip85Language::Japanese => Language::Japanese,
        Bip85Language::Korean => Language::Korean,
        Bip85Language::Spanish => Language::Spanish,
        Bip85Language::SimplifiedChinese => Language::SimplifiedChinese,
        Bip85Language::TraditionalChinese => Language::TraditionalChinese,
        Bip85Language::French => Language::French,
        Bip85Language::Italian => Language::Italian,
        Bip85Language::Czech => Language::Czech,
        Bip85Language::Portuguese => Language::Portuguese,
    };
    let entropy = entropy
        .get(..word_count.entropy_bytes())
        .ok_or(Bip85Error::InvalidLength)?;
    let phrase =
        Mnemonic::from_entropy_in(wordlist, entropy).map_err(|_| Bip85Error::EncodingFailed)?;
    Ok(Bip85Mnemonic::new(
        phrase.words().map(str::to_owned).collect(),
        language,
        word_count,
    ))
}
