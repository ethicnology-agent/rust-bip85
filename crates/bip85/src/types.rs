use core::fmt;

use bitcoin::NetworkKind;
use zeroize::{Zeroize, Zeroizing};

use crate::{Bip85Error, MAX_HARDENED_INDEX};

/// A hardened child index, without the BIP-32 hardening bit.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct HardenedIndex(u32);

impl HardenedIndex {
    pub const fn new(index: u32) -> Result<Self, Bip85Error> {
        if index <= MAX_HARDENED_INDEX {
            Ok(Self(index))
        } else {
            Err(Bip85Error::IndexOutOfRange)
        }
    }

    pub const fn get(self) -> u32 {
        self.0
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Bip85Network {
    Mainnet,
    Testnet,
}

impl From<NetworkKind> for Bip85Network {
    fn from(network: NetworkKind) -> Self {
        match network {
            NetworkKind::Main => Self::Mainnet,
            NetworkKind::Test => Self::Testnet,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Bip85Language {
    English,
    Japanese,
    Korean,
    Spanish,
    SimplifiedChinese,
    TraditionalChinese,
    French,
    Italian,
    Czech,
    Portuguese,
}

impl Bip85Language {
    pub const fn from_bip85_code(code: u32) -> Result<Self, Bip85Error> {
        match code {
            0 => Ok(Self::English),
            1 => Ok(Self::Japanese),
            2 => Ok(Self::Korean),
            3 => Ok(Self::Spanish),
            4 => Ok(Self::SimplifiedChinese),
            5 => Ok(Self::TraditionalChinese),
            6 => Ok(Self::French),
            7 => Ok(Self::Italian),
            8 => Ok(Self::Czech),
            9 => Ok(Self::Portuguese),
            _ => Err(Bip85Error::InvalidLanguage),
        }
    }

    pub const fn bip85_code(self) -> u32 {
        match self {
            Self::English => 0,
            Self::Japanese => 1,
            Self::Korean => 2,
            Self::Spanish => 3,
            Self::SimplifiedChinese => 4,
            Self::TraditionalChinese => 5,
            Self::French => 6,
            Self::Italian => 7,
            Self::Czech => 8,
            Self::Portuguese => 9,
        }
    }

    pub const fn separator(self) -> &'static str {
        match self {
            Self::Japanese => "\u{3000}",
            _ => " ",
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Bip85WordCount {
    Words12,
    Words15,
    Words18,
    Words21,
    Words24,
}

impl Bip85WordCount {
    pub const fn from_words(words: u32) -> Result<Self, Bip85Error> {
        match words {
            12 => Ok(Self::Words12),
            15 => Ok(Self::Words15),
            18 => Ok(Self::Words18),
            21 => Ok(Self::Words21),
            24 => Ok(Self::Words24),
            _ => Err(Bip85Error::InvalidWordCount),
        }
    }

    pub const fn words(self) -> u32 {
        match self {
            Self::Words12 => 12,
            Self::Words15 => 15,
            Self::Words18 => 18,
            Self::Words21 => 21,
            Self::Words24 => 24,
        }
    }

    pub const fn entropy_bytes(self) -> usize {
        match self {
            Self::Words12 => 16,
            Self::Words15 => 20,
            Self::Words18 => 24,
            Self::Words21 => 28,
            Self::Words24 => 32,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Bip85GpgSubKey {
    Encryption = 0,
    Authentication = 1,
    Signature = 2,
}

impl Bip85GpgSubKey {
    pub const fn from_code(code: u32) -> Result<Self, Bip85Error> {
        match code {
            0 => Ok(Self::Encryption),
            1 => Ok(Self::Authentication),
            2 => Ok(Self::Signature),
            _ => Err(Bip85Error::InvalidGpgSubKey),
        }
    }

    pub const fn code(self) -> u32 {
        self as u32
    }
}

/// A derived phrase. Debug output never includes words or the sentence.
#[derive(PartialEq, Eq)]
pub struct Bip85Mnemonic {
    words: Vec<String>,
    sentence: String,
    language: Bip85Language,
    word_count: Bip85WordCount,
}

impl Bip85Mnemonic {
    pub(crate) fn new(
        words: Vec<String>,
        language: Bip85Language,
        word_count: Bip85WordCount,
    ) -> Self {
        let sentence = words.join(language.separator());
        Self {
            words,
            sentence,
            language,
            word_count,
        }
    }

    pub fn words(&self) -> &[String] {
        &self.words
    }

    pub fn sentence(&self) -> &str {
        &self.sentence
    }

    pub const fn language(&self) -> Bip85Language {
        self.language
    }

    pub const fn word_count(&self) -> Bip85WordCount {
        self.word_count
    }
}

impl Drop for Bip85Mnemonic {
    fn drop(&mut self) {
        self.words.zeroize();
        self.sentence.zeroize();
    }
}

impl fmt::Debug for Bip85Mnemonic {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("Bip85Mnemonic([redacted])")
    }
}

/// Formatted application output. All payloads, including dice, are secret.
#[derive(PartialEq, Eq)]
pub enum Bip85Output {
    Mnemonic(Bip85Mnemonic),
    Wif(Zeroizing<String>),
    Xprv(Zeroizing<String>),
    Hex(Zeroizing<String>),
    PasswordBase64(Zeroizing<String>),
    PasswordBase85(Zeroizing<String>),
    Nostr(Zeroizing<String>),
    Dice(Zeroizing<Vec<u32>>),
    CustomEntropy(Zeroizing<[u8; 64]>),
}

impl fmt::Debug for Bip85Output {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(match self {
            Self::Mnemonic(_) => "Mnemonic([redacted])",
            Self::Wif(_) => "Wif([redacted])",
            Self::Xprv(_) => "Xprv([redacted])",
            Self::Hex(_) => "Hex([redacted])",
            Self::PasswordBase64(_) => "PasswordBase64([redacted])",
            Self::PasswordBase85(_) => "PasswordBase85([redacted])",
            Self::Nostr(_) => "Nostr([redacted])",
            Self::Dice(_) => "Dice([redacted])",
            Self::CustomEntropy(_) => "CustomEntropy([redacted])",
        })
    }
}
