//! Deterministic BIP-85 entropy and application outputs from BIP-32 extended private keys.
//!
//! Local zeroization is best effort. External types, dependency internals, caller-owned copies and serialization buffers may retain secret material. In particular, do not log raw entropy, extended private keys, or the strings and bytes obtained from an output.
#![forbid(unsafe_code)]
#![deny(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing,
    clippy::arithmetic_side_effects
)]

mod apps;
mod drng;
mod error;
mod path;
mod root;
mod types;

pub use apps::{
    Bip85DiceReader, derive, derive_dice, derive_hex, derive_mnemonic, derive_nostr,
    derive_nostr_bytes, derive_nostr_from_indices, derive_password_base64, derive_password_base85,
    derive_wif, derive_xprv, derive_xprv_string, nsec_encode, open_dice,
};
pub use bitcoin;
pub use drng::{Bip85Drng, open_drng};
pub use error::Bip85Error;
pub use path::{Bip85Path, Bip85PathKind};
pub use root::{derive_entropy, parse_root};
pub use types::{
    Bip85GpgSubKey, Bip85Language, Bip85Mnemonic, Bip85Network, Bip85Output, Bip85WordCount,
    HardenedIndex,
};
pub use zeroize;

pub const PURPOSE: u32 = 83_696_968;
pub const MAX_HARDENED_INDEX: u32 = 0x7fff_ffff;
pub const GPG_CREATION_TIMESTAMP: u32 = 1_231_006_505;
pub const MAX_SYNC_DICE_ROLLS: u32 = 65_536;
/// Allocation bound for synchronous bridge reads. The Rust reader uses caller-owned buffers.
pub const MAX_SYNC_DRNG_READ_BYTES: u32 = 1_048_576;
