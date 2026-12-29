use core::fmt;

/// A BIP-85 failure without input data or key material.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Bip85Error {
    InvalidRootKey,
    UnsupportedKeyVersion,
    InvalidMasterKeyMetadata,
    DepthOverflow,
    Bip32DerivationFailed,
    InvalidPath,
    InvalidPurpose,
    NonHardenedIndex,
    IndexOutOfRange,
    InvalidArity,
    InvalidLanguage,
    InvalidWordCount,
    InvalidLength,
    InvalidSides,
    InvalidRollCount,
    RollCountExceedsSyncLimit,
    ReadLimitExceeded,
    InvalidGpgSubKey,
    ReservedIndex,
    ReservedApplicationNumber,
    DrngOnlyApplication,
    ApplicationMismatch,
    InvalidScalar,
    EncodingFailed,
}

impl Bip85Error {
    /// Stable, machine-readable identifier.
    pub const fn code(&self) -> &'static str {
        match self {
            Self::InvalidRootKey => "InvalidRootKey",
            Self::UnsupportedKeyVersion => "UnsupportedKeyVersion",
            Self::InvalidMasterKeyMetadata => "InvalidMasterKeyMetadata",
            Self::DepthOverflow => "DepthOverflow",
            Self::Bip32DerivationFailed => "Bip32DerivationFailed",
            Self::InvalidPath => "InvalidPath",
            Self::InvalidPurpose => "InvalidPurpose",
            Self::NonHardenedIndex => "NonHardenedIndex",
            Self::IndexOutOfRange => "IndexOutOfRange",
            Self::InvalidArity => "InvalidArity",
            Self::InvalidLanguage => "InvalidLanguage",
            Self::InvalidWordCount => "InvalidWordCount",
            Self::InvalidLength => "InvalidLength",
            Self::InvalidSides => "InvalidSides",
            Self::InvalidRollCount => "InvalidRollCount",
            Self::RollCountExceedsSyncLimit => "RollCountExceedsSyncLimit",
            Self::ReadLimitExceeded => "ReadLimitExceeded",
            Self::InvalidGpgSubKey => "InvalidGpgSubKey",
            Self::ReservedIndex => "ReservedIndex",
            Self::ReservedApplicationNumber => "ReservedApplicationNumber",
            Self::DrngOnlyApplication => "DrngOnlyApplication",
            Self::ApplicationMismatch => "ApplicationMismatch",
            Self::InvalidScalar => "InvalidScalar",
            Self::EncodingFailed => "EncodingFailed",
        }
    }
}

impl fmt::Display for Bip85Error {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(self.code())
    }
}

impl std::error::Error for Bip85Error {}
