use core::fmt;

use bitcoin::bip32::Xpriv;
use sha3::{
    Shake256, Shake256Reader,
    digest::{ExtendableOutput, Update, XofReader},
};
use zeroize::Zeroizing;

use crate::{Bip85Error, Bip85Path, derive_entropy};

/// A continuous SHAKE256 stream absorbing the full BIP-85 entropy.
///
/// With the locked `sha3` 0.10.9 `zeroize` feature, the internal Keccak state is cleared on drop. This does not clear the separate `digest` reader buffer or caller output automatically.
pub struct Bip85Drng(Shake256Reader);

impl Bip85Drng {
    pub fn new(seed: &Zeroizing<[u8; 64]>) -> Self {
        let mut sponge = Shake256::default();
        sponge.update(seed.as_ref());
        Self(sponge.finalize_xof())
    }

    /// Fills a caller-owned buffer without allocation or restarting the stream.
    pub fn read(&mut self, output: &mut [u8]) {
        self.0.read(output);
    }
}

impl fmt::Debug for Bip85Drng {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("Bip85Drng([redacted])")
    }
}

/// Opens a stream for any application, including RSA/GPG.
///
/// A matching entropy stream or creation timestamp alone does not ensure matching RSA keys or OpenPGP fingerprints across generators.
pub fn open_drng(root: &Xpriv, path: &Bip85Path) -> Result<Bip85Drng, Bip85Error> {
    let seed = derive_entropy(root, path)?;
    Ok(Bip85Drng::new(&seed))
}
