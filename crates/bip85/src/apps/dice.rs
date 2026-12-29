use core::fmt;

use bitcoin::bip32::Xpriv;
use zeroize::Zeroizing;

use crate::{Bip85Drng, Bip85Error, Bip85Path, MAX_SYNC_DICE_ROLLS, open_drng};

/// A deterministic stream of zero-based dice rolls. Reading does not rederive the path.
pub struct Bip85DiceReader {
    drng: Bip85Drng,
    sides: u32,
    remaining: u32,
    byte_offset: usize,
    excess_bits: u32,
}

impl Bip85DiceReader {
    fn new(root: &Xpriv, path: &Bip85Path, sides: u32, rolls: u32) -> Result<Self, Bip85Error> {
        // `sides` is validated by the path classifier before construction.
        let max_roll = sides.checked_sub(1).ok_or(Bip85Error::InvalidSides)?;
        let bits_per_roll = u32::BITS
            .checked_sub(max_roll.leading_zeros())
            .ok_or(Bip85Error::InvalidSides)?;
        let bytes_per_roll = bits_per_roll.div_ceil(8);
        let padded_bits = bytes_per_roll
            .checked_mul(8)
            .ok_or(Bip85Error::InvalidSides)?;
        let excess_bits = padded_bits
            .checked_sub(bits_per_roll)
            .ok_or(Bip85Error::InvalidSides)?;
        let bytes_per_roll =
            usize::try_from(bytes_per_roll).map_err(|_| Bip85Error::InvalidSides)?;
        let byte_offset = 4_usize
            .checked_sub(bytes_per_roll)
            .ok_or(Bip85Error::InvalidSides)?;
        Ok(Self {
            drng: open_drng(root, path)?,
            sides,
            remaining: rolls,
            byte_offset,
            excess_bits,
        })
    }

    pub const fn remaining_rolls(&self) -> u32 {
        self.remaining
    }

    pub const fn is_exhausted(&self) -> bool {
        self.remaining == 0
    }

    /// Returns up to `max_count` rolls without emitting more than the original path requested.
    pub fn read_rolls(&mut self, max_count: u32) -> Result<Zeroizing<Vec<u32>>, Bip85Error> {
        if max_count > MAX_SYNC_DICE_ROLLS {
            return Err(Bip85Error::ReadLimitExceeded);
        }
        let count = max_count.min(self.remaining);
        let capacity = usize::try_from(count).map_err(|_| Bip85Error::ReadLimitExceeded)?;
        let mut rolls = Zeroizing::new(Vec::with_capacity(capacity));
        let mut bytes = Zeroizing::new([0_u8; 4]);
        while rolls.len() < capacity {
            let sample = bytes
                .get_mut(self.byte_offset..)
                .ok_or(Bip85Error::InvalidSides)?;
            self.drng.read(sample);
            let trial = u32::from_be_bytes(*bytes)
                .checked_shr(self.excess_bits)
                .ok_or(Bip85Error::InvalidSides)?;
            if trial < self.sides {
                rolls.push(trial);
            }
        }
        self.remaining = self
            .remaining
            .checked_sub(count)
            .ok_or(Bip85Error::InvalidRollCount)?;
        Ok(rolls)
    }
}

impl fmt::Debug for Bip85DiceReader {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("Bip85DiceReader([redacted])")
    }
}

pub fn derive_dice(
    root: &Xpriv,
    sides: u32,
    rolls: u32,
    index: u32,
) -> Result<Zeroizing<Vec<u32>>, Bip85Error> {
    let path = Bip85Path::dice(sides, rolls, index)?;
    derive_dice_path(root, &path, sides, rolls)
}

pub(super) fn derive_dice_path(
    root: &Xpriv,
    path: &Bip85Path,
    sides: u32,
    rolls: u32,
) -> Result<Zeroizing<Vec<u32>>, Bip85Error> {
    if rolls > MAX_SYNC_DICE_ROLLS {
        return Err(Bip85Error::RollCountExceedsSyncLimit);
    }
    Bip85DiceReader::new(root, path, sides, rolls)?.read_rolls(rolls)
}

/// Opens a chunked reader, including for paths above the synchronous roll limit.
pub fn open_dice(
    root: &Xpriv,
    sides: u32,
    rolls: u32,
    index: u32,
) -> Result<Bip85DiceReader, Bip85Error> {
    let path = Bip85Path::dice(sides, rolls, index)?;
    Bip85DiceReader::new(root, &path, sides, rolls)
}
