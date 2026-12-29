use std::sync::{Mutex, MutexGuard, TryLockError};

use bip85::{
    Bip85DiceReader, Bip85Drng, Bip85Error, Bip85Language, Bip85Path, Bip85WordCount,
    MAX_SYNC_DRNG_READ_BYTES, bitcoin::bip32::Xpriv, parse_root, zeroize::Zeroizing,
};
use flutter_rust_bridge::frb;

// With the Wasm worker pool disabled, FRB needs an explicit sync-only handler.
flutter_rust_bridge::for_generated::lazy_static! {
    pub static ref FLUTTER_RUST_BRIDGE_HANDLER:
        flutter_rust_bridge::DefaultHandler<flutter_rust_bridge::for_generated::SimpleThreadPool>
        = flutter_rust_bridge::DefaultHandler::new_simple(Default::default());
}

fn core_error(error: Bip85Error) -> String {
    error.code().to_owned()
}

fn with_parsed_root<T>(
    root: &str,
    run: impl FnOnce(&Xpriv) -> Result<T, String>,
) -> Result<T, String> {
    let mut parsed_root = parse_root(root).map_err(core_error)?;
    let result = run(&parsed_root);
    parsed_root.private_key.non_secure_erase();
    result
}

#[frb(sync)]
pub fn validate_root(root: String) -> Result<(), String> {
    let root = Zeroizing::new(root);
    with_parsed_root(&root, |_| Ok(()))
}

#[frb(sync)]
pub fn derive_entropy(root: String, app: u32, params: Vec<u32>) -> Result<Vec<u8>, String> {
    let root = Zeroizing::new(root);
    with_parsed_root(&root, |root| {
        let path = Bip85Path::from_components(app, &params).map_err(core_error)?;
        Ok(bip85::derive_entropy(root, &path)
            .map_err(core_error)?
            .to_vec())
    })
}

pub struct WireMnemonic {
    pub words: Vec<String>,
    pub language_code: u32,
    pub word_count: u32,
}

#[frb(sync)]
pub fn derive_mnemonic(
    root: String,
    language_code: u32,
    word_count: u32,
    index: u32,
) -> Result<WireMnemonic, String> {
    let root = Zeroizing::new(root);
    with_parsed_root(&root, |root| {
        let language = Bip85Language::from_bip85_code(language_code).map_err(core_error)?;
        let count = Bip85WordCount::from_words(word_count).map_err(core_error)?;
        let mnemonic = bip85::derive_mnemonic(root, language, count, index).map_err(core_error)?;
        Ok(WireMnemonic {
            words: mnemonic.words().to_vec(),
            language_code: mnemonic.language().bip85_code(),
            word_count: mnemonic.word_count().words(),
        })
    })
}

#[frb(sync)]
pub fn derive_wif(root: String, index: u32) -> Result<String, String> {
    let root = Zeroizing::new(root);
    with_parsed_root(&root, |root| {
        Ok(bip85::derive_wif(root, index)
            .map_err(core_error)?
            .to_string())
    })
}

#[frb(sync)]
pub fn derive_xprv(root: String, index: u32) -> Result<String, String> {
    let root = Zeroizing::new(root);
    with_parsed_root(&root, |root| {
        Ok(bip85::derive_xprv_string(root, index)
            .map_err(core_error)?
            .to_string())
    })
}

#[frb(sync)]
pub fn derive_hex(root: String, num_bytes: u32, index: u32) -> Result<String, String> {
    let root = Zeroizing::new(root);
    with_parsed_root(&root, |root| {
        Ok(bip85::derive_hex(root, num_bytes, index)
            .map_err(core_error)?
            .to_string())
    })
}

#[frb(sync)]
pub fn derive_password_base64(root: String, length: u32, index: u32) -> Result<String, String> {
    let root = Zeroizing::new(root);
    with_parsed_root(&root, |root| {
        Ok(bip85::derive_password_base64(root, length, index)
            .map_err(core_error)?
            .to_string())
    })
}

#[frb(sync)]
pub fn derive_password_base85(root: String, length: u32, index: u32) -> Result<String, String> {
    let root = Zeroizing::new(root);
    with_parsed_root(&root, |root| {
        Ok(bip85::derive_password_base85(root, length, index)
            .map_err(core_error)?
            .to_string())
    })
}

#[frb(sync)]
pub fn derive_nostr(root: String, identity: u32, index: u32) -> Result<String, String> {
    let root = Zeroizing::new(root);
    with_parsed_root(&root, |root| {
        Ok(bip85::derive_nostr_from_indices(root, identity, index)
            .map_err(core_error)?
            .to_string())
    })
}

#[frb(sync)]
pub fn derive_nostr_bytes(root: String, identity: u32, index: u32) -> Result<Vec<u8>, String> {
    let root = Zeroizing::new(root);
    with_parsed_root(&root, |root| {
        let path = Bip85Path::nostr(identity, index).map_err(core_error)?;
        Ok(bip85::derive_nostr_bytes(root, &path)
            .map_err(core_error)?
            .to_vec())
    })
}

#[frb(sync)]
pub fn nsec_encode(key_bytes: Vec<u8>) -> Result<String, String> {
    let key_bytes = Zeroizing::new(key_bytes);
    Ok(bip85::nsec_encode(&key_bytes)
        .map_err(core_error)?
        .to_string())
}

#[frb(sync)]
pub fn derive_dice(root: String, sides: u32, rolls: u32, index: u32) -> Result<Vec<u32>, String> {
    let root = Zeroizing::new(root);
    with_parsed_root(&root, |root| {
        Ok(bip85::derive_dice(root, sides, rolls, index)
            .map_err(core_error)?
            .to_vec())
    })
}

fn lock<T>(mutex: &Mutex<Option<T>>) -> Result<MutexGuard<'_, Option<T>>, String> {
    mutex.try_lock().map_err(|error| match error {
        TryLockError::WouldBlock => "ConcurrentAccess".to_owned(),
        TryLockError::Poisoned(_) => "HandlePoisoned".to_owned(),
    })
}

fn close<T>(mutex: &Mutex<Option<T>>) -> Result<(), String> {
    let mut guard = match mutex.try_lock() {
        Ok(guard) => guard,
        Err(TryLockError::Poisoned(error)) => error.into_inner(),
        Err(TryLockError::WouldBlock) => return Err("ConcurrentAccess".to_owned()),
    };
    let old = guard.take();
    mutex.clear_poison();
    drop(guard);
    drop(old);
    Ok(())
}

fn disposed() -> String {
    "DisposedHandle".to_owned()
}

#[frb(opaque)]
pub struct DrngHandle(Mutex<Option<Bip85Drng>>);

impl DrngHandle {
    #[frb(sync)]
    pub fn open(root: String, app: u32, params: Vec<u32>) -> Result<Self, String> {
        let root = Zeroizing::new(root);
        with_parsed_root(&root, |root| {
            let path = Bip85Path::from_components(app, &params).map_err(core_error)?;
            let reader = bip85::open_drng(root, &path).map_err(core_error)?;
            Ok(Self(Mutex::new(Some(reader))))
        })
    }

    // The runtime already exposes an `isDisposed` getter for its opaque pointer.
    #[frb(sync, name = "isReaderDisposed")]
    pub fn is_disposed(&self) -> Result<bool, String> {
        Ok(lock(&self.0)?.is_none())
    }

    #[frb(sync)]
    pub fn read(&self, count: u32) -> Result<Vec<u8>, String> {
        let mut guard = lock(&self.0)?;
        let reader = guard.as_mut().ok_or_else(disposed)?;
        if count > MAX_SYNC_DRNG_READ_BYTES {
            return Err(core_error(Bip85Error::ReadLimitExceeded));
        }
        if count == 0 {
            return Ok(Vec::new());
        }
        let mut output = vec![0; count as usize];
        reader.read(&mut output);
        Ok(output)
    }

    #[frb(sync)]
    pub fn close_reader(&self) -> Result<(), String> {
        close(&self.0)
    }
}

#[frb(opaque)]
pub struct DiceHandle(Mutex<Option<Bip85DiceReader>>);

impl DiceHandle {
    #[frb(sync)]
    pub fn open(root: String, sides: u32, rolls: u32, index: u32) -> Result<Self, String> {
        let root = Zeroizing::new(root);
        with_parsed_root(&root, |root| {
            let reader = bip85::open_dice(root, sides, rolls, index).map_err(core_error)?;
            Ok(Self(Mutex::new(Some(reader))))
        })
    }

    // The runtime already exposes an `isDisposed` getter for its opaque pointer.
    #[frb(sync, name = "isReaderDisposed")]
    pub fn is_disposed(&self) -> Result<bool, String> {
        Ok(lock(&self.0)?.is_none())
    }

    #[frb(sync)]
    pub fn remaining_rolls(&self) -> Result<u32, String> {
        Ok(lock(&self.0)?
            .as_ref()
            .ok_or_else(disposed)?
            .remaining_rolls())
    }

    #[frb(sync)]
    pub fn is_exhausted(&self) -> Result<bool, String> {
        Ok(lock(&self.0)?.as_ref().ok_or_else(disposed)?.is_exhausted())
    }

    #[frb(sync)]
    pub fn read_rolls(&self, max_count: u32) -> Result<Vec<u32>, String> {
        let mut guard = lock(&self.0)?;
        let reader = guard.as_mut().ok_or_else(disposed)?;
        Ok(reader.read_rolls(max_count).map_err(core_error)?.to_vec())
    }

    #[frb(sync)]
    pub fn close_reader(&self) -> Result<(), String> {
        close(&self.0)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    // Public BIP-85 test fixture.
    const ROOT: &str = "xprv9s21ZrQH143K2LBWUUQRFXhucrQqBpKdRRxNVq2zBqsx8HVqFk2uYo8kmbaLLHRdqtQpUm98uKfu3vca1LqdGhUtyoFnCNkfmXRyPXLjbKb";

    #[test]
    fn drng_handle_reports_contention_poison_and_disposal() -> Result<(), String> {
        let handle = DrngHandle::open(ROOT.to_owned(), 0, vec![0])?;
        std::thread::scope(|scope| -> Result<(), String> {
            let guard = lock(&handle.0)?;
            let result = scope
                .spawn(|| handle.read(0))
                .join()
                .map_err(|_| "contention thread panicked")?;
            assert_eq!(result.err().as_deref(), Some("ConcurrentAccess"));
            drop(guard);
            let poisoned = scope
                .spawn(|| -> Result<(), String> {
                    let _guard = lock(&handle.0)?;
                    std::panic::resume_unwind(Box::new("test-only poison"))
                })
                .join();
            assert!(poisoned.is_err());
            Ok(())
        })?;
        assert_eq!(handle.read(0).err().as_deref(), Some("HandlePoisoned"));
        handle.close_reader()?;
        assert_eq!(handle.read(0).err().as_deref(), Some("DisposedHandle"));
        Ok(())
    }

    #[test]
    fn dice_handle_reports_contention_poison_and_disposal() -> Result<(), String> {
        let handle = DiceHandle::open(ROOT.to_owned(), 6, 10, 0)?;
        std::thread::scope(|scope| -> Result<(), String> {
            let guard = lock(&handle.0)?;
            let result = scope
                .spawn(|| handle.read_rolls(0))
                .join()
                .map_err(|_| "contention thread panicked")?;
            assert_eq!(result.err().as_deref(), Some("ConcurrentAccess"));
            drop(guard);
            let poisoned = scope
                .spawn(|| -> Result<(), String> {
                    let _guard = lock(&handle.0)?;
                    std::panic::resume_unwind(Box::new("test-only poison"))
                })
                .join();
            assert!(poisoned.is_err());
            Ok(())
        })?;
        assert_eq!(
            handle.read_rolls(0).err().as_deref(),
            Some("HandlePoisoned")
        );
        handle.close_reader()?;
        assert_eq!(
            handle.read_rolls(0).err().as_deref(),
            Some("DisposedHandle")
        );
        Ok(())
    }

    #[test]
    fn lock_and_close_refuse_contention_without_changing_state() -> Result<(), String> {
        let mutex = Mutex::new(Some(7));
        let guard = lock(&mutex)?;
        assert_eq!(lock(&mutex).err().as_deref(), Some("ConcurrentAccess"));
        assert_eq!(close(&mutex).err().as_deref(), Some("ConcurrentAccess"));
        assert_eq!(*guard, Some(7));
        drop(guard);
        close(&mutex)?;
        assert!(lock(&mutex)?.is_none());
        close(&mutex)
    }

    #[test]
    fn close_removes_a_poisoned_value_and_clears_poison() -> Result<(), String> {
        let mutex = Mutex::new(Some(7));
        let poisoned = std::panic::catch_unwind(|| -> Result<(), String> {
            let _guard = lock(&mutex)?;
            std::panic::resume_unwind(Box::new("test-only poison"))
        });
        assert!(poisoned.is_err());
        assert_eq!(lock(&mutex).err().as_deref(), Some("HandlePoisoned"));
        close(&mutex)?;
        assert!(lock(&mutex)?.is_none());
        close(&mutex)
    }
}
