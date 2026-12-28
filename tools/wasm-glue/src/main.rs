fn main() -> Result<(), Box<dyn std::error::Error>> {
    let mut args = std::env::args_os().skip(1);
    let input = args.next().ok_or("Wasm input path required")?;
    let output = std::path::PathBuf::from(args.next().ok_or("output directory required")?);
    wasm_bindgen_cli_support::Bindgen::new()
        .input_path(input)
        .out_name("bip85_ffi")
        .no_modules(true)?
        .no_modules_global("bip85_entropy_wasm_bindgen")?
        .generate(&output)?;
    use std::io::Write;
    let mut glue = std::fs::OpenOptions::new()
        .append(true)
        .open(output.join("bip85_ffi.js"))?;
    writeln!(
        glue,
        "\nglobalThis.bip85_entropy_wasm_bindgen = bip85_entropy_wasm_bindgen;"
    )?;
    Ok(())
}
