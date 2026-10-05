//! fbcore: the one Rust staticlib the iOS app links.
//!
//! It depends on `gba-ffi`, `nes-ffi` (CORE-ABI v1.0) and `olive-ffi` (v1.1) as rlibs and
//! re-exports them. Their `#[unsafe(no_mangle)] extern "C"` functions (`fb_gba_*`, `fb_nes_*`,
//! `fb_gb_*`) are kept in `libfbcore.a` because the crates are linked here.
//! `scripts/gen-header.sh` writes `include/fbcore.h` with one cbindgen run per crate.
//!
//! fbcore adds only a few `fbcore_*` functions that describe the build.

use std::ffi::c_char;

pub use gba_ffi;
pub use nes_ffi;
pub use olive_ffi;
pub use snes_ffi;

#[allow(dead_code)] // build.rs writes a version string for every known core, linked or not
mod versions {
    include!(concat!(env!("OUT_DIR"), "/versions.rs"));
}

// Every crate defines the shared CORE-ABI types separately; fbcore.h declares them once (from
// gba-ffi for the v1.0 types, from the first v1.1 crate for the v1.1 ones). These checks make
// sure all definitions agree, so the single declaration is correct for every set of functions.
macro_rules! assert_v1_types {
    ($($krate:ident),+) => {
        const _: () = {
            use std::mem::{align_of, size_of};
            $(
                assert!(size_of::<$krate::FbInfo>() == 6 * 4);
                assert!(align_of::<$krate::FbInfo>() == align_of::<u32>());
                assert!(size_of::<$krate::FbStatus>() == size_of::<gba_ffi::FbStatus>());
                assert!($krate::FbStatus::Ok as u32 == 0);
                assert!($krate::FbStatus::ErrArg as u32 == 1);
                assert!($krate::FbStatus::ErrRom as u32 == 2);
                assert!($krate::FbStatus::ErrBios as u32 == 3);
                assert!($krate::FbStatus::ErrState as u32 == 4);
                assert!($krate::FbStatus::ErrSave as u32 == 5);
                assert!($krate::FbStatus::ErrPanic as u32 == 6);
            )+
        };
    };
}

/// v1.1 shared types: `FbDisplay` (seven u32) and `FbDisplayFlags`. The header takes them from
/// the first v1.1 crate present (gen-header.sh); every v1.1 crate is listed here.
macro_rules! assert_v1_1_types {
    ($($krate:ident),+) => {
        const _: () = {
            use std::mem::{align_of, size_of};
            $(
                assert!(size_of::<$krate::FbDisplay>() == 7 * 4);
                assert!(align_of::<$krate::FbDisplay>() == align_of::<u32>());
                assert!($krate::FbDisplayFlags::DisplayVariableSize as u32 == 1);
            )+
        };
    };
}

assert_v1_types!(gba_ffi, nes_ffi, olive_ffi, snes_ffi);
assert_v1_1_types!(olive_ffi, snes_ffi);

/// fbcore's own ABI version. Bumped together with CORE-ABI.
#[unsafe(no_mangle)]
pub extern "C" fn fbcore_abi_version() -> u32 {
    1
}

/// The linked gba-ffi version: "1.7.0+10de245" (crate version + short git rev).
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

/// The linked olive-ffi version, in the same format as `fbcore_gba_version`.
#[unsafe(no_mangle)]
pub extern "C" fn fbcore_gb_version() -> *const c_char {
    versions::OLIVE_FFI.as_ptr().cast()
}

/// The linked snes-ffi version, in the same format as `fbcore_gba_version`.
#[unsafe(no_mangle)]
pub extern "C" fn fbcore_snes_version() -> *const c_char {
    versions::SNES_FFI.as_ptr().cast()
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::ffi::CStr;
    use std::ptr;

    #[test]
    fn versions_are_c_strings() {
        for v in [
            fbcore_gba_version(),
            fbcore_nes_version(),
            fbcore_gb_version(),
            fbcore_snes_version(),
        ] {
            let s = unsafe { CStr::from_ptr(v) }.to_str().unwrap();
            // All are pinned by git rev, so all carry "+<short sha>".
            assert!(s.contains('+'), "{s}");
        }
    }

    #[test]
    fn snes_is_v1_1() {
        assert_eq!(snes_ffi::fb_snes_abi_version(), 1);
        assert_eq!(snes_ffi::fb_snes_abi_minor(), 1);
    }

    #[test]
    fn garbage_roms_are_refused_through_the_reexports() {
        let rom = vec![0u8; 1024];
        unsafe {
            assert_eq!(gba_ffi::fb_gba_abi_version(), 1);
            assert_eq!(nes_ffi::fb_nes_abi_version(), 1);
            assert_eq!(olive_ffi::fb_gb_abi_version(), 1);
            assert_eq!(olive_ffi::fb_gb_abi_minor(), 1);

            let mut st = gba_ffi::FbStatus::Ok;
            let g = gba_ffi::fb_gba_create(rom.as_ptr(), rom.len(), ptr::null(), 0, &mut st);
            assert!(g.is_null());
            assert_eq!(st, gba_ffi::FbStatus::ErrRom);

            let mut st = nes_ffi::FbStatus::Ok;
            let n = nes_ffi::fb_nes_create(rom.as_ptr(), rom.len(), ptr::null(), 0, &mut st);
            assert!(n.is_null());
            assert_eq!(st, nes_ffi::FbStatus::ErrRom);

            // CoreTests.swift uses 4096 zero bytes.
            let rom = vec![0u8; 4096];
            let mut st = snes_ffi::FbStatus::Ok;
            let s = snes_ffi::fb_snes_create(rom.as_ptr(), rom.len(), ptr::null(), 0, &mut st);
            assert!(s.is_null());
            assert_eq!(st, snes_ffi::FbStatus::ErrRom);
        }
    }

    #[test]
    fn null_core_is_harmless() {
        unsafe {
            assert_eq!(
                gba_ffi::fb_gba_run_frame(ptr::null_mut()),
                gba_ffi::FbStatus::ErrArg
            );
            assert!(gba_ffi::fb_gba_framebuffer(ptr::null()).is_null());
            assert_eq!(nes_ffi::fb_nes_sram_size(ptr::null()), 0);
            nes_ffi::fb_nes_destroy(ptr::null_mut());
            assert!(!olive_ffi::fb_gb_is_color(ptr::null()));
            olive_ffi::fb_gb_destroy(ptr::null_mut());
            assert!(
                CStr::from_ptr(snes_ffi::fb_snes_cart_chip(ptr::null()))
                    .to_bytes()
                    .is_empty()
            );
            let (mut w, mut h) = (1, 1);
            snes_ffi::fb_snes_frame_size(ptr::null(), &mut w, &mut h);
            assert_eq!((w, h), (0, 0));
            snes_ffi::fb_snes_destroy(ptr::null_mut());
        }
    }
}
