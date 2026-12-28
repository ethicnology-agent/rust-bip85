use core::fmt;

use crate::{Bip85Error, Bip85GpgSubKey, Bip85Language, Bip85WordCount, HardenedIndex, PURPOSE};

const WIF: u32 = 2;
const XPRV: u32 = 32;
const BIP39: u32 = 39;
const DICE: u32 = 89_101;
const NOSTR: u32 = 128_002;
const HEX: u32 = 128_169;
const BASE64: u32 = 707_764;
const BASE85: u32 = 707_785;
const RSA: u32 = 828_365;
const MAX_PARAMS: usize = 253;

fn is_official(app: u32) -> bool {
    matches!(
        app,
        WIF | XPRV | BIP39 | DICE | NOSTR | HEX | BASE64 | BASE85 | RSA
    )
}

/// Application and decoded parameters of a validated BIP-85 path.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Bip85PathKind {
    Bip39 {
        language: Bip85Language,
        word_count: Bip85WordCount,
        index: u32,
    },
    Wif {
        index: u32,
    },
    Xprv {
        index: u32,
    },
    Hex {
        num_bytes: u32,
        index: u32,
    },
    PasswordBase64 {
        length: u32,
        index: u32,
    },
    PasswordBase85 {
        length: u32,
        index: u32,
    },
    Dice {
        sides: u32,
        rolls: u32,
        index: u32,
    },
    Rsa {
        key_bits: u32,
        index: u32,
        sub_key: Option<Bip85GpgSubKey>,
    },
    Nostr {
        identity: u32,
        index: u32,
    },
    Custom,
}

/// An application path relative to the supplied starting extended private key.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Bip85Path {
    app: u32,
    params: Vec<u32>,
    kind: Bip85PathKind,
}

impl Bip85Path {
    pub fn bip39(
        language: Bip85Language,
        word_count: Bip85WordCount,
        index: u32,
    ) -> Result<Self, Bip85Error> {
        Self::from_components(BIP39, &[language.bip85_code(), word_count.words(), index])
    }

    pub fn wif(index: u32) -> Result<Self, Bip85Error> {
        Self::from_components(WIF, &[index])
    }

    pub fn xprv(index: u32) -> Result<Self, Bip85Error> {
        Self::from_components(XPRV, &[index])
    }

    pub fn hex(num_bytes: u32, index: u32) -> Result<Self, Bip85Error> {
        Self::from_components(HEX, &[num_bytes, index])
    }

    pub fn password_base64(length: u32, index: u32) -> Result<Self, Bip85Error> {
        Self::from_components(BASE64, &[length, index])
    }

    pub fn password_base85(length: u32, index: u32) -> Result<Self, Bip85Error> {
        Self::from_components(BASE85, &[length, index])
    }

    pub fn dice(sides: u32, rolls: u32, index: u32) -> Result<Self, Bip85Error> {
        Self::from_components(DICE, &[sides, rolls, index])
    }

    pub fn rsa(
        key_bits: u32,
        index: u32,
        sub_key: Option<Bip85GpgSubKey>,
    ) -> Result<Self, Bip85Error> {
        match sub_key {
            Some(sub_key) => Self::from_components(RSA, &[key_bits, index, sub_key.code()]),
            None => Self::from_components(RSA, &[key_bits, index]),
        }
    }

    pub fn nostr(identity: u32, index: u32) -> Result<Self, Bip85Error> {
        Self::from_components(NOSTR, &[identity, index])
    }

    pub fn custom(app: u32, indices: &[u32]) -> Result<Self, Bip85Error> {
        if is_official(app) {
            return Err(Bip85Error::ReservedApplicationNumber);
        }
        Self::from_components(app, indices)
    }

    /// Classifies official numbers first, including malformed official paths.
    pub fn from_components(app: u32, params: &[u32]) -> Result<Self, Bip85Error> {
        HardenedIndex::new(app)?;
        if params.is_empty() || (is_official(app) && params.len() > 3) {
            return Err(Bip85Error::InvalidArity);
        }
        if params.len() > MAX_PARAMS {
            return Err(Bip85Error::DepthOverflow);
        }
        for &param in params {
            HardenedIndex::new(param)?;
        }

        use Bip85PathKind as Kind;
        let kind = match (app, params) {
            (BIP39, &[language, words, index]) => Kind::Bip39 {
                language: Bip85Language::from_bip85_code(language)?,
                word_count: Bip85WordCount::from_words(words)?,
                index,
            },
            (WIF, &[index]) => Kind::Wif { index },
            (XPRV, &[index]) => Kind::Xprv { index },
            (HEX, &[num_bytes, index]) if (16..=64).contains(&num_bytes) => {
                Kind::Hex { num_bytes, index }
            }
            (BASE64, &[length, index]) if (20..=86).contains(&length) => {
                Kind::PasswordBase64 { length, index }
            }
            (BASE85, &[length, index]) if (10..=80).contains(&length) => {
                Kind::PasswordBase85 { length, index }
            }
            (HEX | BASE64 | BASE85, [_, _]) => return Err(Bip85Error::InvalidLength),
            (DICE, &[sides, rolls, index]) => {
                if sides < 2 {
                    return Err(Bip85Error::InvalidSides);
                }
                if rolls == 0 {
                    return Err(Bip85Error::InvalidRollCount);
                }
                Kind::Dice {
                    sides,
                    rolls,
                    index,
                }
            }
            (RSA, &[key_bits, index]) => Kind::Rsa {
                key_bits,
                index,
                sub_key: None,
            },
            (RSA, &[key_bits, index, sub_key]) => Kind::Rsa {
                key_bits,
                index,
                sub_key: Some(Bip85GpgSubKey::from_code(sub_key)?),
            },
            (NOSTR, [0, _] | [_, 0]) => return Err(Bip85Error::ReservedIndex),
            (NOSTR, &[identity, index]) => Kind::Nostr { identity, index },
            (app, _) if is_official(app) => return Err(Bip85Error::InvalidArity),
            _ => Kind::Custom,
        };
        Ok(Self {
            app,
            params: params.to_vec(),
            kind,
        })
    }

    /// Parses a rooted or application-relative ASCII path. `h`/`H` are accepted as suffixes.
    pub fn parse(input: &str) -> Result<Self, Bip85Error> {
        let (rooted, tail) = match input.strip_prefix("m/") {
            Some(tail) => (true, tail),
            None => (false, input),
        };
        let mut components = tail.split('/').map(parse_component);
        let first = components.next().ok_or(Bip85Error::InvalidPath)??;
        let app = if rooted {
            if first != PURPOSE {
                return Err(Bip85Error::InvalidPurpose);
            }
            components.next().ok_or(Bip85Error::InvalidArity)??
        } else {
            if first == PURPOSE {
                return Err(Bip85Error::InvalidPurpose);
            }
            first
        };
        let mut params = Vec::new();
        for component in components {
            if params.len() == MAX_PARAMS {
                return Err(if is_official(app) {
                    Bip85Error::InvalidArity
                } else {
                    Bip85Error::DepthOverflow
                });
            }
            params.push(component?);
        }
        Self::from_components(app, &params)
    }

    pub const fn app_number(&self) -> u32 {
        self.app
    }

    pub fn params(&self) -> &[u32] {
        &self.params
    }

    pub const fn kind(&self) -> &Bip85PathKind {
        &self.kind
    }

    pub fn to_canonical_string(&self) -> String {
        self.to_string()
    }
}

impl fmt::Display for Bip85Path {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "m/{PURPOSE}'/{}'", self.app)?;
        for index in &self.params {
            write!(f, "/{index}'")?;
        }
        Ok(())
    }
}

fn parse_component(component: &str) -> Result<u32, Bip85Error> {
    let (digits, hardened) = match component.strip_suffix(['\'', 'h', 'H']) {
        Some(digits) => (digits, true),
        None => (component, false),
    };
    if digits.is_empty()
        || (digits.len() > 1 && digits.starts_with('0'))
        || !digits.bytes().all(|byte| byte.is_ascii_digit())
    {
        return Err(Bip85Error::InvalidPath);
    }
    if !hardened {
        return Err(Bip85Error::NonHardenedIndex);
    }
    let index = digits.parse().map_err(|_| Bip85Error::IndexOutOfRange)?;
    Ok(HardenedIndex::new(index)?.get())
}
