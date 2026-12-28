use lib_flutter_rust_bridge_codegen::codegen::{self, Config, MetaConfig};

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let root = std::env::args().nth(1).ok_or("workspace path required")?;
    codegen::generate(
        Config {
            base_dir: Some(root.clone()),
            rust_root: Some(format!("{root}/crates/bip85-ffi")),
            rust_input: Some("crate::api".into()),
            rust_output: Some(format!("{root}/crates/bip85-ffi/src/frb_generated.rs")),
            dart_root: Some(format!("{root}/packages/bip85_entropy")),
            dart_output: Some(format!(
                "{root}/packages/bip85_entropy/lib/src/frb_generated"
            )),
            default_external_library_loader_web_prefix: Some("./".into()),
            wasm_bindgen_name: Some("bip85_entropy_wasm_bindgen".into()),
            full_dep: Some(false),
            deps_check: Some(false),
            build_runner: Some(false),
            dart_fix: Some(false),
            auto_upgrade_dependency: Some(false),
            stop_on_error: Some(true),
            ..Config::default()
        },
        MetaConfig { watch: false },
    )?;
    // Match the workspace edition: FRB invokes rustfmt with its default edition.
    let status = std::process::Command::new("rustfmt")
        .args(["--edition", "2024"])
        .arg(format!("{root}/crates/bip85-ffi/src/frb_generated.rs"))
        .status()?;
    if !status.success() {
        return Err("rustfmt failed to format generated Rust bindings".into());
    }
    Ok(())
}
