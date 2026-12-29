use bip85_extended::bitcoin::{
    NetworkKind, base58,
    bip32::{ChildNumber, Fingerprint},
};
use bip85_extended::zeroize::Zeroizing;
use bip85_extended::{
    Bip85Drng, Bip85Error, Bip85GpgSubKey, Bip85Language, Bip85Mnemonic, Bip85Output, Bip85Path,
    Bip85PathKind, Bip85WordCount, GPG_CREATION_TIMESTAMP, HardenedIndex, MAX_HARDENED_INDEX,
    MAX_SYNC_DICE_ROLLS, MAX_SYNC_DRNG_READ_BYTES, PURPOSE, derive, derive_dice, derive_entropy,
    derive_hex, derive_mnemonic, derive_nostr, derive_nostr_bytes, derive_nostr_from_indices,
    derive_password_base64, derive_password_base85, derive_wif, derive_xprv, derive_xprv_string,
    nsec_encode, open_dice, open_drng, parse_root,
};

// Public BIP-85 v2.1.1 fixture; not a production root.
const ROOT: &str = "xprv9s21ZrQH143K2LBWUUQRFXhucrQqBpKdRRxNVq2zBqsx8HVqFk2uYo8kmbaLLHRdqtQpUm98uKfu3vca1LqdGhUtyoFnCNkfmXRyPXLjbKb";
const WIF: &str = "Kzyv4uF39d4Jrw2W7UryTHwZr1zQVNk4dAFyqE6BuMrMh1Za7uhp";
const XPRV: &str = "xprv9s21ZrQH143K2srSbCSg4m4kLvPMzcWydgmKEnMmoZUurYuBuYG46c6P71UGXMzmriLzCCBvKQWBUv3vPB3m1SATMhp3uEjXHJ42jFg7myX";

fn hex(bytes: &[u8]) -> String {
    bytes.iter().map(|byte| format!("{byte:02x}")).collect()
}

#[test]
fn entropy_and_drng() -> Result<(), Bip85Error> {
    let root = parse_root(ROOT)?;
    let path = Bip85Path::parse("0'/0'")?;
    let seed = derive_entropy(&root, &path)?;
    assert_eq!(
        hex(seed.as_ref()),
        "efecfbccffea313214232d29e71563d941229afb4338c21f9517c41aaa0d16f00b83d2a09ef747e7a64e8e2bd5a14869e693da66ce94ac2da570ab7ee48618f7"
    );
    assert_eq!(
        derive(&root, &path)?,
        Bip85Output::CustomEntropy(seed.clone())
    );
    assert_eq!(
        hex(derive_entropy(&root, &Bip85Path::parse("m/83696968'/0'/1'")?)?.as_ref()),
        "70c6e3e8ebee8dc4c0dbba66076819bb8c09672527c4277ca8729532ad711872218f826919f6b67218adde99018a6df9095ab2b58d803b5b93ec9802085a690e"
    );
    let mut reader = open_drng(&root, &path)?;
    let mut first = [0; 7];
    let mut rest = [0; 73];
    reader.read(&mut first);
    reader.read(&mut []);
    reader.read(&mut rest);
    let mut whole = [0; 80];
    Bip85Drng::new(&seed).read(&mut whole);
    assert_eq!(
        whole.as_slice(),
        [first.as_slice(), rest.as_slice()].concat()
    );
    assert_eq!(
        hex(&whole),
        "b78b1ee6b345eae6836c2d53d33c64cdaf9a696487be81b03e822dc84b3f1cd883d7559e53d175f243e4c349e822a957bbff9224bc5dde9492ef54e8a439f6bc8c7355b87a925a37ee405a7502991111"
    );
    let mut continuation = [0; 25];
    reader.read(&mut continuation);
    assert_eq!(
        hex(&continuation),
        "cd2dddaf1883f4e962abf4fb4b31cd28d5cf6b14f6ddcc9c19"
    );
    Ok(())
}

#[test]
fn nostr_vectors_are_original_bech32() -> Result<(), Bip85Error> {
    let root = parse_root(ROOT)?;
    for (identity, index, expected_entropy, expected_nsec) in [
        (
            1,
            1,
            "ff6eb0fcdf1ef87a2a06b0d7884d495b486d0faa210e9f80f23fd649d6e114d27873d12f3b57c469f684e4dc9f4abf10beeacb59b385fde8e33f1947bc5c6c17",
            "nsec1lahtplxlrmu852sxkrtcsn2ftdyx6ra2yy8flq8j8ltyn4hpznfq23uvqz",
        ),
        (
            1,
            2,
            "917628689652288f6983c8a01db516d0697d5198dcf9de9010597f5e322fba6e435a731d85fbcc5768c06ff95ff34bf577f63f415cb170473659753acf14722d",
            "nsec1j9mzs6yk2g5g76vrezspmdgk6p5h65vcmnuaayqst9l4uv30hfhqje0jyh",
        ),
        (
            2,
            1,
            "fa2e784291b1fd347ba3624672e3090cb2cee34b8567180336e3aa290d02715b8f4b18f02f07cb2aa3023afd34735282cc6594370f47e6e1fa48d8d0dda93096",
            "nsec1lgh8ss53k87ng7arvfr89ccfpjevac6ts4n3sqekuw4zjrgzw9dsq3uelh",
        ),
    ] {
        let path = Bip85Path::nostr(identity, index)?;
        let nsec = derive_nostr(&root, &path)?;
        assert_eq!(nsec.as_str(), expected_nsec);
        assert_eq!(
            hex(derive_entropy(&root, &path)?.as_ref()),
            expected_entropy
        );
        let key = derive_nostr_bytes(&root, &path)?;
        assert_eq!(hex(key.as_ref()), expected_entropy[..64]);
        assert_eq!(nsec_encode(key.as_ref())?.as_str(), expected_nsec);
        assert_eq!(
            derive_nostr_from_indices(&root, identity, index)?.as_str(),
            expected_nsec
        );
        assert_eq!(derive(&root, &path)?, Bip85Output::Nostr(nsec.clone()));
        use bech32::{Bech32, Bech32m, primitives::decode::CheckedHrpstring};
        let parsed =
            CheckedHrpstring::new::<Bech32>(&nsec).map_err(|_| Bip85Error::EncodingFailed)?;
        assert_eq!(parsed.hrp().as_str(), "nsec");
        assert!(parsed.byte_iter().eq(key.iter().copied()));
        assert!(CheckedHrpstring::new::<Bech32m>(&nsec).is_err());
    }
    for (identity, index) in [(0, 1), (1, 0), (0, 0)] {
        assert_eq!(
            Bip85Path::nostr(identity, index),
            Err(Bip85Error::ReservedIndex)
        );
        assert_eq!(
            Bip85Path::parse(&format!("128002'/{identity}'/{index}'")),
            Err(Bip85Error::ReservedIndex)
        );
        assert_eq!(
            derive_nostr_from_indices(&root, identity, index).err(),
            Some(Bip85Error::ReservedIndex)
        );
    }
    for wrong in [
        Bip85Path::custom(0, &[0])?,
        Bip85Path::password_base85(12, 0)?,
    ] {
        assert_eq!(
            derive_nostr(&root, &wrong),
            Err(Bip85Error::ApplicationMismatch)
        );
        assert_eq!(
            derive_nostr_bytes(&root, &wrong).err(),
            Some(Bip85Error::ApplicationMismatch)
        );
    }
    for size in [0, 31, 33] {
        assert_eq!(
            nsec_encode(&vec![1; size]).err(),
            Some(Bip85Error::InvalidLength)
        );
    }
    Ok(())
}

#[test]
fn path_policy() -> Result<(), Bip85Error> {
    assert_eq!(
        Bip85Path::parse("m/83696968H/0h/0'")?.to_canonical_string(),
        "m/83696968'/0'/0'"
    );
    assert_eq!(
        Bip85Path::parse("83696968'/39'/0'/12'/0'"),
        Err(Bip85Error::InvalidPurpose)
    );
    assert_eq!(
        Bip85Path::parse("m/1'/0'/0'"),
        Err(Bip85Error::InvalidPurpose)
    );
    for invalid in ["128002'/0'/1'", "128002'/1'/0'"] {
        assert_eq!(Bip85Path::parse(invalid), Err(Bip85Error::ReservedIndex));
    }
    assert_eq!(
        Bip85Path::custom(128_002, &[1, 1]),
        Err(Bip85Error::ReservedApplicationNumber)
    );
    assert_eq!(
        Bip85Path::parse("707785'/9'/0'"),
        Err(Bip85Error::InvalidLength)
    );
    assert_eq!(
        Bip85Path::parse("0'/2147483648'"),
        Err(Bip85Error::IndexOutOfRange)
    );
    assert_eq!(Bip85Path::parse("0'/0"), Err(Bip85Error::NonHardenedIndex));
    for invalid in [
        "0'/00'", "0'/+1'", "0'/１'", "0'/0'/", "0'//0'", "M/0'/0'", "0'/ 0'",
    ] {
        assert_eq!(Bip85Path::parse(invalid), Err(Bip85Error::InvalidPath));
    }
    Ok(())
}

#[test]
fn root_network_metadata_and_depth() -> Result<(), Bip85Error> {
    let main = parse_root(ROOT)?;
    let path = Bip85Path::parse("0'/0'")?;
    for (fingerprint, child) in [([1, 0, 0, 0], 0), ([0; 4], 1)] {
        let mut bad = main;
        bad.parent_fingerprint = fingerprint.into();
        bad.child_number = ChildNumber::from(child);
        assert_eq!(
            parse_root(&bad.to_string()),
            Err(Bip85Error::InvalidMasterKeyMetadata)
        );
        assert_eq!(
            derive_entropy(&bad, &path).err(),
            Some(Bip85Error::InvalidMasterKeyMetadata)
        );
    }
    let mut test = main;
    test.network = NetworkKind::Test;
    let test = parse_root(&test.to_string())?;
    assert_eq!(test.network, NetworkKind::Test);
    assert_eq!(
        *derive_entropy(&main, &path)?,
        *derive_entropy(&test, &path)?
    );
    for depth in 250..=255 {
        let mut deep = main;
        deep.depth = depth;
        deep.parent_fingerprint = [1, 2, 3, 4].into();
        deep.child_number = ChildNumber::Hardened { index: 7 };
        let deep = parse_root(&deep.to_string())?;
        assert_eq!(deep.depth, depth);
        for params in 1..=3 {
            let path = Bip85Path::custom(0, &vec![0; params])?;
            if usize::from(depth) + 2 + params <= 255 {
                assert_eq!(
                    *derive_entropy(&deep, &path)?,
                    *derive_entropy(&main, &path)?
                );
            } else {
                assert_eq!(
                    derive_entropy(&deep, &path).err(),
                    Some(Bip85Error::DepthOverflow)
                );
            }
        }
    }

    for version in [
        [0x04, 0x88, 0xb2, 0x1e],
        [0x04, 0x35, 0x87, 0xcf],
        [0x04, 0x9d, 0x78, 0x78],
        [0x04, 0xb2, 0x43, 0x0c],
        [0x04, 0x4a, 0x4e, 0x28],
        [0x04, 0x5f, 0x18, 0xbc],
    ] {
        let mut raw = main.encode();
        raw[..4].copy_from_slice(&version);
        assert_eq!(
            parse_root(&base58::encode_check(&raw)),
            Err(Bip85Error::UnsupportedKeyVersion)
        );
    }
    let mut raw = main.encode();
    raw[45] = 1;
    assert_eq!(
        parse_root(&base58::encode_check(&raw)),
        Err(Bip85Error::InvalidRootKey)
    );
    raw[45] = 0;
    for bad_scalar in [[0; 32], [255; 32]] {
        raw[46..].copy_from_slice(&bad_scalar);
        assert_eq!(
            parse_root(&base58::encode_check(&raw)),
            Err(Bip85Error::InvalidRootKey)
        );
    }
    assert_eq!(
        parse_root(&base58::encode_check(&raw[..77])),
        Err(Bip85Error::InvalidRootKey)
    );
    assert_eq!(parse_root("invalid"), Err(Bip85Error::InvalidRootKey));
    assert_eq!(
        parse_root(&format!("{}1", ROOT.trim_end_matches('b'))),
        Err(Bip85Error::InvalidRootKey)
    );
    assert_eq!(
        parse_root(&"1".repeat(113)),
        Err(Bip85Error::InvalidRootKey)
    );
    Ok(())
}

#[test]
fn official_paths_never_fall_back_to_custom() -> Result<(), Bip85Error> {
    for (app, params, error) in [
        (2, &[0, 0][..], Bip85Error::InvalidArity),
        (32, &[0, 0][..], Bip85Error::InvalidArity),
        (39, &[10, 12, 0][..], Bip85Error::InvalidLanguage),
        (39, &[0, 13, 0][..], Bip85Error::InvalidWordCount),
        (89_101, &[1, 1, 0][..], Bip85Error::InvalidSides),
        (89_101, &[2, 0, 0][..], Bip85Error::InvalidRollCount),
        (128_002, &[1, 0][..], Bip85Error::ReservedIndex),
        (128_169, &[65, 0][..], Bip85Error::InvalidLength),
        (707_764, &[19, 0][..], Bip85Error::InvalidLength),
        (707_785, &[81, 0][..], Bip85Error::InvalidLength),
        (828_365, &[4096, 0, 3][..], Bip85Error::InvalidGpgSubKey),
    ] {
        assert_eq!(Bip85Path::from_components(app, params), Err(error));
        let path = params
            .iter()
            .fold(format!("{app}'"), |path, child| format!("{path}/{child}'"));
        assert_eq!(Bip85Path::parse(&path), Err(error));
        assert_eq!(
            Bip85Path::from_components(app, &[]),
            Err(Bip85Error::InvalidArity)
        );
        assert_eq!(
            Bip85Path::from_components(app, &[0; 4]),
            Err(Bip85Error::InvalidArity)
        );
        assert_eq!(
            Bip85Path::custom(app, params),
            Err(Bip85Error::ReservedApplicationNumber)
        );
    }
    assert_eq!(
        Bip85Path::dice(MAX_HARDENED_INDEX + 1, 1, 0),
        Err(Bip85Error::IndexOutOfRange)
    );
    assert_eq!(
        Bip85Path::dice(2, MAX_HARDENED_INDEX + 1, 0),
        Err(Bip85Error::IndexOutOfRange)
    );
    assert_eq!(
        Bip85Path::nostr(MAX_HARDENED_INDEX + 1, 1),
        Err(Bip85Error::IndexOutOfRange)
    );
    assert!(Bip85Path::nostr(MAX_HARDENED_INDEX, MAX_HARDENED_INDEX).is_ok());
    assert_eq!(
        HardenedIndex::new(MAX_HARDENED_INDEX)?.get(),
        MAX_HARDENED_INDEX
    );
    assert_eq!(
        HardenedIndex::new(MAX_HARDENED_INDEX + 1),
        Err(Bip85Error::IndexOutOfRange)
    );
    Ok(())
}

#[test]
fn custom_path_round_trip_and_arity() -> Result<(), Bip85Error> {
    let root = parse_root(ROOT)?;
    let explicit = Bip85Path::parse("m/83696968'/83696968'/2147483647'")?;
    assert_eq!(explicit, Bip85Path::custom(PURPOSE, &[MAX_HARDENED_INDEX])?);
    assert_eq!(explicit.app_number(), PURPOSE);
    assert_eq!(explicit.params(), &[MAX_HARDENED_INDEX]);
    assert_eq!(explicit.kind(), &Bip85PathKind::Custom);
    assert_eq!(explicit.to_string(), "m/83696968'/83696968'/2147483647'");
    assert_eq!(Bip85Path::parse("1608'"), Err(Bip85Error::InvalidArity));
    assert_eq!(Bip85Path::custom(1608, &[]), Err(Bip85Error::InvalidArity));
    assert_eq!(
        Bip85Path::custom(1608, &[0; 254]),
        Err(Bip85Error::DepthOverflow)
    );
    let longest = Bip85Path::custom(1608, &[0; 253])?;
    assert_eq!(Bip85Path::parse(&longest.to_string())?, longest);
    assert_eq!(
        Bip85Path::parse(&(longest.to_string() + "/0'")),
        Err(Bip85Error::DepthOverflow)
    );
    assert!(derive_entropy(&root, &longest).is_ok());
    Ok(())
}

#[test]
fn bip39_english_word_counts_and_official_entropy() -> Result<(), Bip85Error> {
    let root = parse_root(ROOT)?;
    for (count, entropy_bytes, expected_sentence, expected_entropy) in [
        (
            12,
            16,
            "girl mad pet galaxy egg matter matrix prison refuse sense ordinary nose",
            Some("6250b68daf746d12a24d58b4787a714b"),
        ),
        (
            15,
            20,
            "aerobic able grant hobby uncle boss filter auction tip exact mixed again soda race absorb",
            None,
        ),
        (
            18,
            24,
            "near account window bike charge season chef number sketch tomorrow excuse sniff circle vital hockey outdoor supply token",
            Some("938033ed8b12698449d4bbca3c853c66b293ea1b1ce9d9dc"),
        ),
        (
            21,
            28,
            "feed excite donkey pepper enhance box stock asset submit tomorrow quick divert frost setup cream elder unable harbor enlist fabric this",
            None,
        ),
        (
            24,
            32,
            "puppy ocean match cereal symbol another shed magic wrap hammer bulb intact gadget divorce twin tonight reason outdoor destroy simple truth cigar social volcano",
            Some("ae131e2312cdc61331542efe0d1077bac5ea803adf24b313a4f0e48e9c51f37f"),
        ),
    ] {
        let language = Bip85Language::English;
        let word_count = Bip85WordCount::from_words(count)?;
        assert_eq!(word_count.words(), count);
        assert_eq!(word_count.entropy_bytes(), entropy_bytes);
        let m = derive_mnemonic(&root, language, word_count, 0)?;
        assert_eq!(m.language(), language);
        assert_eq!(m.word_count(), word_count);
        assert_eq!(m.sentence(), expected_sentence);
        assert!(
            m.words()
                .iter()
                .map(String::as_str)
                .eq(expected_sentence.split(' '))
        );
        let path = Bip85Path::bip39(language, word_count, 0)?;
        if let Some(expected_entropy) = expected_entropy {
            assert_eq!(
                hex(&derive_entropy(&root, &path)?[..entropy_bytes]),
                expected_entropy
            );
        }
        assert_eq!(derive(&root, &path)?, Bip85Output::Mnemonic(m));
    }
    Ok(())
}

#[test]
fn bip39_all_languages_preserve_wordlists_and_separators() -> Result<(), Bip85Error> {
    let root = parse_root(ROOT)?;
    // Independently derived with BIP-32/HMAC, BIP-39 checksums, and each published wordlist.
    for (code, expected_language, words) in [
        (
            0,
            Bip85Language::English,
            "girl mad pet galaxy egg matter matrix prison refuse sense ordinary nose",
        ),
        (
            1,
            Bip85Language::Japanese,
            "おまいり にんてい こふん き\u{3099}んいろ にんい せ\u{3099}んこ\u{3099} ひめい まほう たたみ さとう さ\u{3099}いたく あてな",
        ),
        (
            2,
            Bip85Language::Korean,
            "분필 생활 밀리미터 차남 고객 연락 코끼리 휴일 범인 축하 예절 주먹",
        ),
        (
            3,
            Bip85Language::Spanish,
            "calor bau\u{301}l calor afinar oro trabajo parque osezno manejar pen\u{303}o\u{301}n pensar hierro",
        ),
        (
            4,
            Bip85Language::SimplifiedChinese,
            "色 尺 输 逐 瞧 动 闪 负 钻 孤 覆 耕",
        ),
        (
            5,
            Bip85Language::TraditionalChinese,
            "擋 袖 放 潑 映 禁 巨 矮 飾 免 奴 消",
        ),
        (
            6,
            Bip85Language::French,
            "guerrier gambader orange panache trancher embryon pulsar insulter analyse blinder guerrier sextuple",
        ),
        (
            7,
            Bip85Language::Italian,
            "smilzo opinione settimana sfoltire sospiro maretta verace mattone larga suonare lembo rispetto",
        ),
        (
            8,
            Bip85Language::Czech,
            "daleko rotmistr legie kroupa konina pozor vklad zajet obejmout odpor dohra okouzlit",
        ),
        (
            9,
            Bip85Language::Portuguese,
            "rota ossada infrator diocese tedioso ciranda arroba gelo oposto veicular visto creche",
        ),
    ] {
        let language = Bip85Language::from_bip85_code(code)?;
        assert_eq!(language, expected_language);
        assert_eq!(language.bip85_code(), code);
        let m = derive_mnemonic(&root, language, Bip85WordCount::Words12, 0)?;
        assert!(m.words().iter().map(String::as_str).eq(words.split(' ')));
        if language == Bip85Language::Japanese {
            assert_eq!(language.separator(), "\u{3000}");
            assert_eq!(m.sentence(), words.replace(' ', "\u{3000}"));
            assert_eq!(m.sentence().matches('\u{3000}').count(), 11);
            assert!(!m.sentence().contains(' '));
        } else {
            assert_eq!(language.separator(), " ");
            assert_eq!(m.sentence(), words);
        }
    }
    Ok(())
}

#[test]
fn compressed_wif_preserves_root_network() -> Result<(), Bip85Error> {
    let main = parse_root(ROOT)?;
    let mut test = main;
    test.network = NetworkKind::Test;
    let test = parse_root(&test.to_string())?;
    let path = Bip85Path::wif(0)?;
    assert_eq!(
        hex(&derive_entropy(&main, &path)?[..32]),
        "7040bb53104f27367f317558e78a994ada7296c6fde36a364e5baf206e502bb1"
    );
    for (root, version, expected) in [
        (main, 0x80, WIF),
        (
            test,
            0xef,
            "cRLuXpEtagka2NVmVtg6pcSdUFHp9pqkhCQSweYhQUWMwkdaaVsk",
        ),
    ] {
        let wif = derive_wif(&root, 0)?;
        assert_eq!(wif.as_str(), expected);
        let bytes = base58::decode_check(&wif).map_err(|_| Bip85Error::EncodingFailed)?;
        assert!(
            matches!(bytes.as_slice(), [prefix, key @ .., 1] if *prefix == version && key.len() == 32)
        );
        assert_eq!(derive(&root, &path)?, Bip85Output::Wif(wif));
    }
    Ok(())
}

#[test]
fn xprv_key_order_metadata_network_and_recursion() -> Result<(), Bip85Error> {
    let root = parse_root(ROOT)?;
    let mut test_root = root;
    test_root.network = NetworkKind::Test;
    let path = Bip85Path::xprv(0)?;
    let entropy = derive_entropy(&root, &path)?;
    for (root, expected) in [
        (root, XPRV),
        (
            test_root,
            "tprv8ZgxMBicQKsPdh5yFmJBEQgjf3oaE8YyyEgS7CnEHXyPe9eGtubocMTq2BdvXjP6E9smCHogUm5ywmbfWPPhpVS3tM2MZbTaCPoTB1Yq51L",
        ),
    ] {
        let key = derive_xprv(&root, 0)?;
        let text = derive_xprv_string(&root, 0)?;
        assert_eq!(text.as_str(), expected);
        assert_eq!(parse_root(&text)?, key);
        assert_eq!(key.network, root.network);
        assert_eq!(key.depth, 0);
        assert_eq!(key.parent_fingerprint, Fingerprint::default());
        assert_eq!(key.child_number, ChildNumber::Normal { index: 0 });
        assert_eq!(key.chain_code.as_bytes(), &entropy[..32]);
        assert_eq!(key.private_key.secret_bytes(), &entropy[32..]);
        assert_eq!(
            hex(&key.private_key.secret_bytes()),
            "ead0b33988a616cf6a497f1c169d9e92562604e38305ccd3fc96f2252c177682"
        );
        assert_eq!(derive(&root, &path)?, Bip85Output::Xprv(text));
        assert_eq!(
            hex(derive_entropy(&key, &Bip85Path::custom(0, &[0])?)?.as_ref()),
            "3e907835cbdc9c36cc690b6025ff494291722f4015133a654e770158756b97a39cb16ef836830c44668bd89477326f6348744b90b89954132c5c2eb42d135263"
        );
    }
    Ok(())
}

#[test]
fn hex_lowercase_and_length_bounds() -> Result<(), Bip85Error> {
    let root = parse_root(ROOT)?;
    for (length, expected) in [
        (16, "3c678a761e24067fecc41c328a3d253d"),
        (
            64,
            "492db4698cf3b73a5a24998aa3e9d7fa96275d85724a91e71aa2d645442f878555d078fd1f1f67e368976f04137b1f7a0d19232136ca50c44614af72b5582a5c",
        ),
    ] {
        let output = derive_hex(&root, length, 0)?;
        assert_eq!(output.as_str(), expected);
        assert_eq!(
            derive(&root, &Bip85Path::hex(length, 0)?)?,
            Bip85Output::Hex(output)
        );
    }
    for bad in [15, 65] {
        assert_eq!(
            derive_hex(&root, bad, 0).err(),
            Some(Bip85Error::InvalidLength)
        );
    }
    Ok(())
}

#[test]
fn password_base64_uses_standard_alphabet_and_no_padding() -> Result<(), Bip85Error> {
    let root = parse_root(ROOT)?;
    assert_eq!(
        hex(derive_entropy(&root, &Bip85Path::password_base64(21, 0)?)?.as_ref()),
        "74a2e87a9ba0cdd549bdd2f9ea880d554c6c355b08ed25088cfa88f3f1c4f74632b652fd4a8f5fda43074c6f6964a3753b08bb5210c8f5e75c07a4c2a20bf6e9"
    );
    for (length, expected) in [
        (20, "RrH7uVI0XlpddCbiuYV+"),
        (21, "dKLoepugzdVJvdL56ogNV"),
        (
            86,
            "CWjr5L/WrSdDTlCK4oOq01Gz6jCmx3feszswVa9Yg+TiecCLZk+DOiTJM/CnNcPFkHZka7suxM0D53RpP0eNRw",
        ),
    ] {
        let output = derive_password_base64(&root, length, 0)?;
        assert_eq!(output.as_str(), expected);
        assert!(!output.contains(['=', '\r', '\n']));
        assert_eq!(
            derive(&root, &Bip85Path::password_base64(length, 0)?)?,
            Bip85Output::PasswordBase64(output)
        );
    }
    for bad in [19, 87] {
        assert_eq!(
            derive_password_base64(&root, bad, 0).err(),
            Some(Bip85Error::InvalidLength)
        );
    }
    Ok(())
}

#[test]
fn password_base85_matches_python_b85encode_including_full_length() -> Result<(), Bip85Error> {
    let root = parse_root(ROOT)?;
    assert_eq!(
        hex(derive_entropy(&root, &Bip85Path::password_base85(12, 0)?)?.as_ref()),
        "f7cfe56f63dca2490f65fcbf9ee63dcd85d18f751b6b5e1c1b8733af6459c904a75e82b4a22efff9b9e69de2144b293aa8714319a054b6cb55826a8e51425209"
    );
    for (length, expected) in [
        (10, "@;HdO2<rpP"),
        (12, "_s`{TW89)i4`"),
        (
            80,
            "k^@w(83#3OSs+62bP*XZ`MlP7>sG_Gp19h(e@*9s#CEYCmY>doQ{d@B8o}u#Q2Q#z2#$7^fFrCH&toB6",
        ),
    ] {
        let output = derive_password_base85(&root, length, 0)?;
        assert_eq!(output.as_str(), expected);
        assert_eq!(
            derive(&root, &Bip85Path::password_base85(length, 0)?)?,
            Bip85Output::PasswordBase85(output)
        );
    }
    for bad in [9, 81] {
        assert_eq!(
            derive_password_base85(&root, bad, 0).err(),
            Some(Bip85Error::InvalidLength)
        );
    }
    Ok(())
}

#[test]
fn official_dice_vector_and_integer_sampling_boundaries() -> Result<(), Bip85Error> {
    let root = parse_root(ROOT)?;
    let path = Bip85Path::dice(6, 10, 0)?;
    assert_eq!(
        hex(derive_entropy(&root, &path)?.as_ref()),
        "5e41f8f5d5d9ac09a20b8a5797a3172b28c806aead00d27e36609e2dd116a59176a738804236586f668da8a51b90c708a4226d7f92259c69f64c51124b6f6cd2"
    );
    let expected = [1, 0, 0, 2, 0, 1, 5, 5, 2, 4];
    assert_eq!(derive_dice(&root, 6, 10, 0)?.as_slice(), expected);
    assert_eq!(
        derive(&root, &path)?,
        Bip85Output::Dice(Zeroizing::new(expected.to_vec()))
    );
    // Independently computed with Python hashlib.shake_256 and integer MSB rejection sampling.
    for (sides, first_four) in [
        (2, [1, 0, 1, 0]),
        (3, [0, 0, 2, 1]),
        (4, [2, 3, 3, 1]),
        (255, [123, 251, 34, 225]),
        (256, [176, 134, 121, 255]),
        (257, [147, 63, 143, 225]),
        (65_535, [61_345, 8_431, 56_785, 32_202]),
        (65_536, [61_064, 51_703, 8_129, 32_996]),
        (1 << 30, [39_496_182, 194_462_236, 688_091_514, 404_380_626]),
        (
            MAX_HARDENED_INDEX,
            [819_746_439, 193_781_941, 1_492_763_222, 87_536_107],
        ),
    ] {
        let expected = derive_dice(&root, sides, 13, 0)?;
        assert_eq!(&expected[..4], &first_four);
        assert_eq!(expected.len(), 13);
        assert!(expected.iter().all(|&roll| roll < sides));
        let mut reader = open_dice(&root, sides, 13, 0)?;
        assert!(!reader.is_exhausted());
        assert!(reader.read_rolls(0)?.is_empty());
        assert_eq!(reader.remaining_rolls(), 13);
        let first = reader.read_rolls(4)?;
        assert_eq!(reader.remaining_rolls(), 9);
        let second = reader.read_rolls(10)?;
        assert!(first.iter().chain(second.iter()).eq(expected.iter()));
        assert_eq!(reader.remaining_rolls(), 0);
        assert!(reader.is_exhausted());
        assert!(reader.read_rolls(1)?.is_empty());
    }
    Ok(())
}

#[test]
fn dice_sync_cap_and_chunk_cap_do_not_truncate_or_advance() -> Result<(), Bip85Error> {
    let root = parse_root(ROOT)?;
    assert_eq!(MAX_SYNC_DICE_ROLLS, 65_536);
    assert_eq!(derive_dice(&root, 2, MAX_SYNC_DICE_ROLLS, 0)?.len(), 65_536);
    let rolls = MAX_SYNC_DICE_ROLLS + 1;
    let path = Bip85Path::dice(2, rolls, 0)?;
    assert_eq!(
        derive_dice(&root, 2, rolls, 0),
        Err(Bip85Error::RollCountExceedsSyncLimit)
    );
    assert_eq!(
        derive(&root, &path),
        Err(Bip85Error::RollCountExceedsSyncLimit)
    );
    let mut reader = open_dice(&root, 2, rolls, 0)?;
    let mut control = open_dice(&root, 2, rolls, 0)?;
    assert_eq!(reader.read_rolls(rolls), Err(Bip85Error::ReadLimitExceeded));
    assert_eq!(reader.remaining_rolls(), rolls);
    let next = reader.read_rolls(MAX_SYNC_DICE_ROLLS)?;
    assert_eq!(next.len(), 65_536);
    assert_eq!(next, control.read_rolls(MAX_SYNC_DICE_ROLLS)?);
    assert_eq!(reader.remaining_rolls(), 1);
    assert_eq!(reader.read_rolls(1)?, control.read_rolls(1)?);
    assert!(reader.is_exhausted());
    let very_large = open_dice(&root, 2, MAX_HARDENED_INDEX, 0)?;
    assert_eq!(very_large.remaining_rolls(), MAX_HARDENED_INDEX);
    Ok(())
}

#[test]
fn rsa_and_gpg_paths_are_drng_only() -> Result<(), Bip85Error> {
    let root = parse_root(ROOT)?;
    let mut streams = Vec::new();
    for (key_bits, sub_key) in [
        (4096, None),
        (4096, Some(Bip85GpgSubKey::Encryption)),
        (4096, Some(Bip85GpgSubKey::Authentication)),
        (4096, Some(Bip85GpgSubKey::Signature)),
        (0, None),
        (MAX_HARDENED_INDEX, None),
    ] {
        let path = Bip85Path::rsa(key_bits, 0, sub_key)?;
        assert_eq!(Bip85Path::parse(&path.to_string())?, path);
        assert_eq!(
            path.kind(),
            &Bip85PathKind::Rsa {
                key_bits,
                index: 0,
                sub_key
            }
        );
        assert_eq!(derive(&root, &path), Err(Bip85Error::DrngOnlyApplication));
        let seed = derive_entropy(&root, &path)?;
        let mut stream = [0; 64];
        open_drng(&root, &path)?.read(&mut stream);
        let mut same = [0; 64];
        Bip85Drng::new(&seed).read(&mut same);
        assert_eq!(stream, same);
        assert!(!streams.contains(&stream));
        streams.push(stream);
    }
    for (code, sub_key) in [
        (0, Bip85GpgSubKey::Encryption),
        (1, Bip85GpgSubKey::Authentication),
        (2, Bip85GpgSubKey::Signature),
    ] {
        assert_eq!(Bip85GpgSubKey::from_code(code)?, sub_key);
        assert_eq!(sub_key.code(), code);
    }
    assert_eq!(GPG_CREATION_TIMESTAMP, 1_231_006_505);
    assert_eq!(MAX_SYNC_DRNG_READ_BYTES, 1_048_576);
    Ok(())
}

#[test]
fn rsa_and_gpg_entropy_and_drng_vectors() -> Result<(), Bip85Error> {
    let root = parse_root(ROOT)?;
    // Independently derived using BIP-32/HMAC and Python hashlib.shake_256.
    for (path, expected_entropy, expected_drng) in [
        (
            "828365'/4096'/0'",
            "12a499947a142ee3ede9c0960061383f2564b5cc569327d0dd22f7887094676f2e5d5785cd4eb683990d12209ebf6f39a5c1b5e217ea66710260e99fbe4b2be3",
            "6e1f47ee8ac4145a0e2ff0a0fbe8ee271ab9a351a4c8c6e039d0b50f592204a399862a637c3ee3bcff64f8ed6be76af611a3aa4de534c63a68fe73975e202a48",
        ),
        (
            "828365'/4096'/0'/0'",
            "c68d6242e4c696ab0b3171101db65dd51bf20d7f8bb95b9aba14bb509cd04dbc1901219ed5753b2eb12fd2a9f777d12f41dde619aaa8ca5616db21ba5eb2bfea",
            "8a7b749777f053c54d60f2216bc132d0507d2b54518858f531ead186d58317b98c2d18312692fc3fda97f7b40c66fd934dbd1f0a8de8a8858d01fb5f49e1c97b",
        ),
    ] {
        let path = Bip85Path::parse(path)?;
        assert_eq!(
            hex(derive_entropy(&root, &path)?.as_ref()),
            expected_entropy
        );
        let mut stream = [0; 64];
        open_drng(&root, &path)?.read(&mut stream);
        assert_eq!(hex(&stream), expected_drng);
    }
    Ok(())
}

#[test]
fn output_variants_can_be_moved_by_value() -> Result<(), Bip85Error> {
    let root = parse_root(ROOT)?;
    let path = Bip85Path::bip39(Bip85Language::English, Bip85WordCount::Words12, 0)?;
    let Bip85Output::Mnemonic(mnemonic) = derive(&root, &path)? else {
        return Err(Bip85Error::ApplicationMismatch);
    };
    let mnemonic: Bip85Mnemonic = mnemonic;
    assert_eq!(mnemonic.words().len(), 12);

    let path = Bip85Path::dice(6, 10, 0)?;
    let Bip85Output::Dice(rolls) = derive(&root, &path)? else {
        return Err(Bip85Error::ApplicationMismatch);
    };
    let rolls: Zeroizing<Vec<u32>> = rolls;
    assert_eq!(rolls.as_slice(), [1, 0, 0, 2, 0, 1, 5, 5, 2, 4]);
    Ok(())
}

#[test]
fn debug_and_display_never_render_secret_payloads() -> Result<(), Bip85Error> {
    let root = parse_root(ROOT)?;
    let m = derive_mnemonic(&root, Bip85Language::English, Bip85WordCount::Words12, 0)?;
    assert_eq!(format!("{m:?}"), "Bip85Mnemonic([redacted])");
    for (output, secret, rendered) in [
        (Bip85Output::Mnemonic(m), "girl mad", "Mnemonic([redacted])"),
        (derive(&root, &Bip85Path::wif(0)?)?, WIF, "Wif([redacted])"),
        (
            derive(&root, &Bip85Path::xprv(0)?)?,
            XPRV,
            "Xprv([redacted])",
        ),
        (
            derive(&root, &Bip85Path::hex(16, 0)?)?,
            "3c678a76",
            "Hex([redacted])",
        ),
        (
            derive(&root, &Bip85Path::password_base64(21, 0)?)?,
            "dKLoep",
            "PasswordBase64([redacted])",
        ),
        (
            derive(&root, &Bip85Path::password_base85(12, 0)?)?,
            "_s`{TW",
            "PasswordBase85([redacted])",
        ),
        (
            derive(&root, &Bip85Path::nostr(1, 1)?)?,
            "nsec1la",
            "Nostr([redacted])",
        ),
        (
            derive(&root, &Bip85Path::dice(6, 10, 0)?)?,
            "[1, 0, 0",
            "Dice([redacted])",
        ),
        (
            derive(&root, &Bip85Path::custom(0, &[0])?)?,
            "[239, 236,",
            "CustomEntropy([redacted])",
        ),
    ] {
        assert_eq!(format!("{output:?}"), rendered);
        assert!(!rendered.contains(secret));
    }
    assert_eq!(
        format!("{:?}", open_drng(&root, &Bip85Path::custom(0, &[0])?)?),
        "Bip85Drng([redacted])"
    );
    assert_eq!(
        format!("{:?}", open_dice(&root, 6, 10, 0)?),
        "Bip85DiceReader([redacted])"
    );
    for error in [
        Bip85Error::InvalidRootKey,
        Bip85Error::UnsupportedKeyVersion,
        Bip85Error::InvalidMasterKeyMetadata,
        Bip85Error::DepthOverflow,
        Bip85Error::Bip32DerivationFailed,
        Bip85Error::InvalidPath,
        Bip85Error::InvalidPurpose,
        Bip85Error::NonHardenedIndex,
        Bip85Error::IndexOutOfRange,
        Bip85Error::InvalidArity,
        Bip85Error::InvalidLanguage,
        Bip85Error::InvalidWordCount,
        Bip85Error::InvalidLength,
        Bip85Error::InvalidSides,
        Bip85Error::InvalidRollCount,
        Bip85Error::RollCountExceedsSyncLimit,
        Bip85Error::ReadLimitExceeded,
        Bip85Error::InvalidGpgSubKey,
        Bip85Error::ReservedIndex,
        Bip85Error::ReservedApplicationNumber,
        Bip85Error::DrngOnlyApplication,
        Bip85Error::ApplicationMismatch,
        Bip85Error::InvalidScalar,
        Bip85Error::EncodingFailed,
    ] {
        assert_eq!(error.code(), format!("{error:?}"));
        assert_eq!(error.to_string(), error.code());
    }
    let err = parse_root(&format!("not-a-root:{ROOT}")).err();
    assert_eq!(err, Some(Bip85Error::InvalidRootKey));
    assert!(!format!("{err:?}").contains(ROOT));
    Ok(())
}
