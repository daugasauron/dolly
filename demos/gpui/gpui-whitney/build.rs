//! whitney.h's link line, whose Mojo runtime Dolly's `max` package has.
fn main() {
    println!("cargo:rerun-if-changed=build.rs");
    println!("cargo:rustc-link-lib=whitney");
    if std::env::var("CARGO_CFG_TARGET_OS").as_deref() == Ok("emscripten") {
        for library in ["tina", "mojo-rt", "mojo-gpu", "m"] {
            println!("cargo:rustc-link-lib={library}");
        }
    }
}
