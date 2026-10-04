//! fbcore: the one Rust staticlib the iOS app links.
//!
//! It depends on `gba-ffi` and `nes-ffi` (rlibs, CORE-ABI v1) and re-exports them. Their
//! `#[unsafe(no_mangle)] extern "C"` functions (`fb_gba_*`, `fb_nes_*`) are kept in
//! `libfbcore.a` because the crates are linked here. cbindgen parses both crates and writes
//! `include/fbcore.h` (see `cbindgen.toml` and `scripts/gen-header.sh`).
//!
//! fbcore adds only a few `fbcore_*` functions that describe the build.

use std::ffi::c_char;

pub use gba_ffi;
pub use nes_ffi;

mod versions {
    include!(concat!(env!("OUT_DIR"), "/versions.rs"));
}

// Both crates define the shared CORE-ABI types separately; fbcore.h declares them once. These
// checks make sure both definitions agree, so the single declaration in the header is correct
// for both sets of functions.
const _: () = {
    use std::mem::{align_of, size_of};
    assert!(size_of::<gba_ffi::FbInfo>() == size_of::<nes_ffi::FbInfo>());
    assert!(align_of::<gba_ffi::FbInfo>() == align_of::<nes_ffi::FbInfo>());
    assert!(size_of::<gba_ffi::FbInfo>() == 6 * 4);
    assert!(size_of::<gba_ffi::FbStatus>() == size_of::<nes_ffi::FbStatus>());
    assert!(gba_ffi::FbStatus::Ok as u32 == 0 && nes_ffi::FbStatus::Ok as u32 == 0);
    assert!(gba_ffi::FbStatus::ErrArg as u32 == 1 && nes_ffi::FbStatus::ErrArg as u32 == 1);
    assert!(gba_ffi::FbStatus::ErrRom as u32 == 2 && nes_ffi::FbStatus::ErrRom as u32 == 2);
    assert!(gba_ffi::FbStatus::ErrBios as u32 == 3 && nes_ffi::FbStatus::ErrBios as u32 == 3);
    assert!(gba_ffi::FbStatus::ErrState as u32 == 4 && nes_ffi::FbStatus::ErrState as u32 == 4);
    assert!(gba_ffi::FbStatus::ErrSave as u32 == 5 && nes_ffi::FbStatus::ErrSave as u32 == 5);
    assert!(gba_ffi::FbStatus::ErrPanic as u32 == 6 && nes_ffi::FbStatus::ErrPanic as u32 == 6);
};

// With a `stub-*` feature on, that FFI crate must be the stand-in (it exports `STUB`). Against
// the real crate this fails to compile, a reminder to drop the feature from `default`.
#[cfg(feature = "stub-gba")]
const _: bool = gba_ffi::STUB;
#[cfg(feature = "stub-nes")]
const _: bool = nes_ffi::STUB;

/// fbcore's own ABI version. Bumped together with CORE-ABI.
#[unsafe(no_mangle)]
pub extern "C" fn fbcore_abi_version() -> u32 {
    1
}

/// True when the linked gba-ffi is the in-repo stand-in (test pattern, silence). Tests that
/// need real emulation skip themselves when this is true.
#[unsafe(no_mangle)]
pub extern "C" fn fbcore_gba_is_stub() -> bool {
    cfg!(feature = "stub-gba")
}

/// True when the linked nes-ffi is the in-repo stand-in.
#[unsafe(no_mangle)]
pub extern "C" fn fbcore_nes_is_stub() -> bool {
    cfg!(feature = "stub-nes")
}

/// The linked gba-ffi version: "1.7.0+9dae5a0" for a git rev, "0.1.0-stub" for the stand-in.
/// A static NUL-terminated string; never free it.
#[unsafe(no_mangle)]
pub extern "C" fn fbcore_gba_version() -> *const c_char {
    versions::GBA_FFI.as_ptr().cast()
}

/// The linked nes-ffi version, in the same format as `fbcore_gba_version`.
#[unsafe(no_mangle)]
pub extern "C" fn fbcore_nes_version() -> *const c_char {
    versions::NES_FFI.as_ptr().cast()
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::ffi::CStr;
    use std::ptr;

    #[test]
    fn versions_are_c_strings() {
        let g = unsafe { CStr::from_ptr(fbcore_gba_version()) }.to_str().unwrap();
        let n = unsafe { CStr::from_ptr(fbcore_nes_version()) }.to_str().unwrap();
        assert!(!g.is_empty() && !n.is_empty(), "{g} / {n}");
        assert_eq!(g.ends_with("-stub"), fbcore_gba_is_stub(), "{g}");
        assert_eq!(n.ends_with("-stub"), fbcore_nes_is_stub(), "{n}");
    }

    #[test]
    fn both_cores_run_through_the_reexports() {
        let rom = vec![0u8; 1024];
        unsafe {
            assert_eq!(gba_ffi::fb_gba_abi_version(), 1);
            assert_eq!(nes_ffi::fb_nes_abi_version(), 1);
            // Garbage in: the real core refuses it cleanly, the stand-in accepts anything.
            let mut st = gba_ffi::FbStatus::ErrPanic;
            let g = gba_ffi::fb_gba_create(rom.as_ptr(), rom.len(), ptr::null(), 0, &mut st);
            if fbcore_gba_is_stub() {
                assert_eq!(st, gba_ffi::FbStatus::Ok);
            } else {
                assert!(g.is_null() || st == gba_ffi::FbStatus::Ok, "{st:?}");
            }
            gba_ffi::fb_gba_destroy(g);

            let mut st = nes_ffi::FbStatus::ErrPanic;
            let n = nes_ffi::fb_nes_create(rom.as_ptr(), rom.len(), ptr::null(), 0, &mut st);
            assert!(!n.is_null());
            let info = nes_ffi::fb_nes_info(n);
            assert_eq!((info.width, info.height, info.ports), (256, 240, 2));
            nes_ffi::fb_nes_destroy(n);
        }
    }

    #[test]
    fn null_core_is_harmless() {
        unsafe {
            assert_eq!(gba_ffi::fb_gba_run_frame(ptr::null_mut()), gba_ffi::FbStatus::ErrArg);
            assert!(gba_ffi::fb_gba_framebuffer(ptr::null()).is_null());
            assert_eq!(nes_ffi::fb_nes_sram_size(ptr::null()), 0);
            nes_ffi::fb_nes_destroy(ptr::null_mut());
        }
    }
}
