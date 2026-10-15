//! fbcore: the one Rust staticlib the iOS app links.
//!
//! It depends on `gba-ffi`, `nes-ffi` (CORE-ABI v1.0), `olive-ffi`, `snes-ffi` (v1.1),
//! `pear-ffi` (v1.2), `fig-ffi`, `coconut-ffi`, `kiwi-ffi`, `cherry-ffi`, `plum-ffi` (v1.3), `durian-ffi` (v1.4), `starfruit-ffi` (v1.5) and `kumquat-ffi` (v1.6) as rlibs and re-exports them. Their
//! `#[unsafe(no_mangle)] extern "C"` functions (`fb_gba_*`, `fb_nes_*`, `fb_gb_*`, `fb_snes_*`,
//! `fb_pear_*`, `fb_fig_*`, `fb_coconut_*`, `fb_kiwi_*`, `fb_cherry_*`, `fb_durian_*`, `fb_plum_*`, `fb_kumquat_*`, `fb_starfruit_*`) are kept in `libfbcore.a` because the crates are linked here.
//! `scripts/gen-header.sh` writes `include/fbcore.h` with one cbindgen run per crate.
//!
//! fbcore adds only a few `fbcore_*` functions that describe the build.

use std::ffi::c_char;

pub use cherry_ffi;
pub use coconut_ffi;
pub use durian_ffi;
pub use fig_ffi;
pub use gba_ffi;
pub use kiwi_ffi;
pub use kumquat_ffi;
pub use nes_ffi;
pub use olive_ffi;
pub use pear_ffi;
pub use plum_ffi;
pub use snes_ffi;
pub use starfruit_ffi;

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

/// v1.2 shared types: `FbScreenRect` (five u32) and `FbScreens` (a count and four rects, 84
/// bytes). The header takes them from the first v1.2 crate present; every v1.2 crate is listed.
macro_rules! assert_v1_2_types {
    ($($krate:ident),+) => {
        const _: () = {
            use std::mem::{align_of, offset_of, size_of};
            $(
                assert!($krate::FB_MAX_SCREENS == 4);
                assert!(size_of::<$krate::FbScreenRect>() == 5 * 4);
                assert!(align_of::<$krate::FbScreenRect>() == align_of::<u32>());
                assert!(offset_of!($krate::FbScreenRect, x) == 0);
                assert!(offset_of!($krate::FbScreenRect, y) == 4);
                assert!(offset_of!($krate::FbScreenRect, w) == 8);
                assert!(offset_of!($krate::FbScreenRect, h) == 12);
                assert!(offset_of!($krate::FbScreenRect, touch) == 16);
                assert!(size_of::<$krate::FbScreens>() == 21 * 4);
                assert!(align_of::<$krate::FbScreens>() == align_of::<u32>());
                assert!(offset_of!($krate::FbScreens, count) == 0);
                assert!(offset_of!($krate::FbScreens, screen) == 4);
            )+
        };
    };
}

/// v1.3 shared types: `FbFile` (a name pointer, a u64 size, a ctx pointer and a read callback, 32
/// bytes on 64-bit targets), `FbPadKind` and the `FB_DISPLAY_ASPECT_4_3` flag (a constant, not a
/// `FbDisplayFlags` variant). The header takes them from the first v1.3 crate present; every
/// v1.3 crate is listed.
macro_rules! assert_v1_3_types {
    ($($krate:ident),+) => {
        const _: () = {
            use std::mem::size_of;
            $(
                assert!($krate::FB_DISPLAY_ASPECT_4_3 == 1 << 1);
                assert!(size_of::<$krate::FbPadKind>() == size_of::<u32>());
                assert!($krate::FbPadKind::PadNone as u32 == 0);
                assert!($krate::FbPadKind::PadDigital as u32 == 1);
                assert!($krate::FbPadKind::PadDualshock as u32 == 2);
            )+
        };
        assert_fbfile!($($krate),+);
    };
}

/// v1.3's `FbFile`, shared by every crate that reads files through callbacks (Fig's discs,
/// Durian's zip sets in v1.4): field order, offsets, size and the read callback's exact type.
macro_rules! assert_fbfile {
    ($($krate:ident),+) => {
        const _: () = {
            use std::ffi::{c_char, c_void};
            use std::mem::{align_of, offset_of, size_of};
            $(
                assert!(offset_of!($krate::FbFile, name) == 0);
                assert!(offset_of!($krate::FbFile, size) == size_of::<*const c_char>());
                assert!(offset_of!($krate::FbFile, ctx) == size_of::<*const c_char>() + 8);
                assert!(offset_of!($krate::FbFile, read) == size_of::<*const c_char>() + 8 + size_of::<*mut c_void>());
                assert!(size_of::<$krate::FbFile>() == 8 + 3 * size_of::<*const c_void>());
                assert!(align_of::<$krate::FbFile>() == align_of::<u64>());
                // The read callback's exact type: (ctx, offset, buf, len) -> bytes read or < 0.
                {
                    #[allow(dead_code)]
                    const fn read(f: &$krate::FbFile) -> Option<unsafe extern "C" fn(*mut c_void, u64, *mut u8, usize) -> i64> {
                        f.read
                    }
                }
            )+
        };
    };
}

assert_v1_types!(gba_ffi, nes_ffi, olive_ffi, snes_ffi, pear_ffi, fig_ffi, coconut_ffi, kiwi_ffi, cherry_ffi, durian_ffi, plum_ffi, kumquat_ffi, starfruit_ffi);
assert_v1_1_types!(olive_ffi, snes_ffi, pear_ffi, fig_ffi, coconut_ffi, kiwi_ffi, cherry_ffi, durian_ffi, plum_ffi, kumquat_ffi, starfruit_ffi);
assert_v1_2_types!(pear_ffi);
assert_v1_3_types!(fig_ffi);
// Coconut is v1.3 with only the 4:3 flag of its shared types (no discs, so no FbFile; no pad kinds).
const _: () = assert!(coconut_ffi::FB_DISPLAY_ASPECT_4_3 == 1 << 1);
// Durian (v1.4) shares v1.3's FbFile and 4:3 flag (no pad kinds); its FbDurianCab is its own.
assert_fbfile!(durian_ffi);
const _: () = assert!(durian_ffi::FB_DISPLAY_ASPECT_4_3 == 1 << 1);
const _: () = assert!(std::mem::size_of::<durian_ffi::FbDurianCab>() == 6 * 4);
// Plum is v1.3 with only the 4:3 flag of its shared types.
const _: () = assert!(plum_ffi::FB_DISPLAY_ASPECT_4_3 == 1 << 1);
// Kumquat (v1.6) shares v1.3's FbFile (UMD images); no pad kinds, and it sets no display flag.
assert_fbfile!(kumquat_ffi);
// Starfruit (v1.5) is v1.3 without FbFile (a cartridge is one file): the 4:3 flag and the pad kinds.
const _: () = {
    assert!(starfruit_ffi::FB_DISPLAY_ASPECT_4_3 == 1 << 1);
    assert!(std::mem::size_of::<starfruit_ffi::FbPadKind>() == std::mem::size_of::<u32>());
    assert!(starfruit_ffi::FbPadKind::PadNone as u32 == 0);
    assert!(starfruit_ffi::FbPadKind::PadDigital as u32 == 1);
    assert!(starfruit_ffi::FbPadKind::PadDualshock as u32 == 2);
};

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

/// The linked pear-ffi version, in the same format as `fbcore_gba_version`.
#[unsafe(no_mangle)]
pub extern "C" fn fbcore_pear_version() -> *const c_char {
    versions::PEAR_FFI.as_ptr().cast()
}

/// The linked fig-ffi version, in the same format as `fbcore_gba_version`.
#[unsafe(no_mangle)]
pub extern "C" fn fbcore_fig_version() -> *const c_char {
    versions::FIG_FFI.as_ptr().cast()
}

/// The linked coconut-ffi version, in the same format as `fbcore_gba_version`.
#[unsafe(no_mangle)]
pub extern "C" fn fbcore_coconut_version() -> *const c_char {
    versions::COCONUT_FFI.as_ptr().cast()
}

/// The linked kiwi-ffi version, in the same format as `fbcore_gba_version`.
#[unsafe(no_mangle)]
pub extern "C" fn fbcore_kiwi_version() -> *const c_char {
    versions::KIWI_FFI.as_ptr().cast()
}

/// The linked cherry-ffi version, in the same format as `fbcore_gba_version`.
#[unsafe(no_mangle)]
pub extern "C" fn fbcore_cherry_version() -> *const c_char {
    versions::CHERRY_FFI.as_ptr().cast()
}

/// The linked durian-ffi version, in the same format as `fbcore_gba_version`.
#[unsafe(no_mangle)]
pub extern "C" fn fbcore_durian_version() -> *const c_char {
    versions::DURIAN_FFI.as_ptr().cast()
}

/// The linked plum-ffi version, in the same format as `fbcore_gba_version`.
#[unsafe(no_mangle)]
pub extern "C" fn fbcore_plum_version() -> *const c_char {
    versions::PLUM_FFI.as_ptr().cast()
}

/// The linked kumquat-ffi version, in the same format as `fbcore_gba_version`.
#[unsafe(no_mangle)]
pub extern "C" fn fbcore_kumquat_version() -> *const c_char {
    versions::KUMQUAT_FFI.as_ptr().cast()
}

/// The linked starfruit-ffi version, in the same format as `fbcore_gba_version`.
#[unsafe(no_mangle)]
pub extern "C" fn fbcore_starfruit_version() -> *const c_char {
    versions::STARFRUIT_FFI.as_ptr().cast()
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
            fbcore_pear_version(),
            fbcore_fig_version(),
            fbcore_coconut_version(),
            fbcore_kiwi_version(),
            fbcore_cherry_version(),
            fbcore_durian_version(),
            fbcore_plum_version(),
            fbcore_kumquat_version(),
            fbcore_starfruit_version(),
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
    fn pear_is_v1_2() {
        assert_eq!(pear_ffi::fb_pear_abi_version(), 1);
        assert_eq!(pear_ffi::fb_pear_abi_minor(), 2);
    }

    #[test]
    fn fig_is_v1_3() {
        assert_eq!(fig_ffi::fb_fig_abi_version(), 1);
        assert_eq!(fig_ffi::fb_fig_abi_minor(), 3);
    }

    #[test]
    fn coconut_is_v1_3() {
        assert_eq!(coconut_ffi::fb_coconut_abi_version(), 1);
        assert_eq!(coconut_ffi::fb_coconut_abi_minor(), 3);
    }

    #[test]
    fn kiwi_is_v1_3() {
        assert_eq!(kiwi_ffi::fb_kiwi_abi_version(), 1);
        assert_eq!(kiwi_ffi::fb_kiwi_abi_minor(), 3);
    }

    #[test]
    fn cherry_is_v1_3() {
        assert_eq!(cherry_ffi::fb_cherry_abi_version(), 1);
        assert_eq!(cherry_ffi::fb_cherry_abi_minor(), 3);
    }

    #[test]
    fn durian_is_v1_4() {
        assert_eq!(durian_ffi::fb_durian_abi_version(), 1);
        assert_eq!(durian_ffi::fb_durian_abi_minor(), 4);
    }

    #[test]
    fn plum_is_v1_3() {
        assert_eq!(plum_ffi::fb_plum_abi_version(), 1);
        assert_eq!(plum_ffi::fb_plum_abi_minor(), 3);
    }

    #[test]
    fn kumquat_is_v1_6() {
        assert_eq!(kumquat_ffi::fb_kumquat_abi_version(), 1);
        assert_eq!(kumquat_ffi::fb_kumquat_abi_minor(), 6);
    }

    #[test]
    fn starfruit_is_v1_5() {
        assert_eq!(starfruit_ffi::fb_starfruit_abi_version(), 1);
        assert_eq!(starfruit_ffi::fb_starfruit_abi_minor(), 5);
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

            // The same 4096 zero bytes: pear validates the header from v0.2.0.
            let mut st = pear_ffi::FbStatus::Ok;
            let p = pear_ffi::fb_pear_create(rom.as_ptr(), rom.len(), ptr::null(), 0, &mut st);
            assert!(p.is_null());
            assert_eq!(st, pear_ffi::FbStatus::ErrRom);

            // Not a PS-X EXE.
            let mut st = fig_ffi::FbStatus::Ok;
            let f = fig_ffi::fb_fig_create(rom.as_ptr(), rom.len(), ptr::null(), 0, &mut st);
            assert!(f.is_null());
            assert_eq!(st, fig_ffi::FbStatus::ErrRom);
            // No files at all: no cue and no image.
            let mut st = fig_ffi::FbStatus::Ok;
            let d = fig_ffi::fb_fig_create_disc(ptr::null(), 0, &mut st);
            assert!(d.is_null());
            assert_ne!(st, fig_ffi::FbStatus::Ok);

            // The same 4096 zero bytes: the reset vector $0000 points outside the cartridge.
            let mut st = coconut_ffi::FbStatus::Ok;
            let c = coconut_ffi::fb_coconut_create(rom.as_ptr(), rom.len(), ptr::null(), 0, &mut st);
            assert!(c.is_null());
            assert_eq!(st, coconut_ffi::FbStatus::ErrRom);

            // The same 4096 zero bytes: not whole 8 KB banks.
            let mut st = kiwi_ffi::FbStatus::Ok;
            let k = kiwi_ffi::fb_kiwi_create(rom.as_ptr(), rom.len(), ptr::null(), 0, &mut st);
            assert!(k.is_null());
            assert_eq!(st, kiwi_ffi::FbStatus::ErrRom);

            // The same 4096 zero bytes: under 8 KB.
            let mut st = cherry_ffi::FbStatus::Ok;
            let c = cherry_ffi::fb_cherry_create(rom.as_ptr(), rom.len(), ptr::null(), 0, &mut st);
            assert!(c.is_null());
            assert_eq!(st, cherry_ffi::FbStatus::ErrRom);

            // The same 4096 zero bytes: not a .neo.
            let mut st = durian_ffi::FbStatus::Ok;
            let d = durian_ffi::fb_durian_create(rom.as_ptr(), rom.len(), ptr::null(), 0, &mut st);
            assert!(d.is_null());
            assert_eq!(st, durian_ffi::FbStatus::ErrRom);
            // No files at all.
            let mut st = durian_ffi::FbStatus::Ok;
            let f = durian_ffi::fb_durian_create_files(ptr::null(), 0, &mut st);
            assert!(f.is_null());
            assert_eq!(st, durian_ffi::FbStatus::ErrArg);

            // The same 4096 zero bytes: no "SEGA" at $100.
            let mut st = plum_ffi::FbStatus::Ok;
            let m = plum_ffi::fb_plum_create(rom.as_ptr(), rom.len(), ptr::null(), 0, &mut st);
            assert!(m.is_null());
            assert_eq!(st, plum_ffi::FbStatus::ErrRom);

            // The same 4096 zero bytes: neither a PBP nor an ELF.
            let mut st = kumquat_ffi::FbStatus::Ok;
            let k =
                kumquat_ffi::fb_kumquat_create(rom.as_ptr(), rom.len(), ptr::null(), 0, &mut st);
            assert!(k.is_null());
            assert_eq!(st, kumquat_ffi::FbStatus::ErrRom);
            // No files at all: no image.
            let mut st = kumquat_ffi::FbStatus::Ok;
            let d = kumquat_ffi::fb_kumquat_create_disc(ptr::null(), 0, &mut st);
            assert!(d.is_null());
            assert_ne!(st, kumquat_ffi::FbStatus::Ok);

            // The same 4096 zero bytes: no N64 byte-order word (CORE-ABI v1.5 says so by name).
            let mut st = starfruit_ffi::FbStatus::Ok;
            let s = starfruit_ffi::fb_starfruit_create(rom.as_ptr(), rom.len(), ptr::null(), 0, &mut st);
            assert!(s.is_null());
            assert_eq!(st, starfruit_ffi::FbStatus::ErrRom);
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
            assert_eq!(pear_ffi::fb_pear_screens(ptr::null()).count, 0);
            pear_ffi::fb_pear_set_touch(ptr::null_mut(), true, 0, 0);
            pear_ffi::fb_pear_set_lid(ptr::null_mut(), true);
            pear_ffi::fb_pear_destroy(ptr::null_mut());
            assert_eq!(fig_ffi::fb_fig_disc_id(ptr::null(), ptr::null_mut(), 0), 0);
            assert_eq!(fig_ffi::fb_fig_card_size(ptr::null(), 0), 0);
            assert!(!fig_ffi::fb_fig_pad_analog(ptr::null(), 0));
            fig_ffi::fb_fig_set_axes(ptr::null_mut(), 0, ptr::null(), 0);
            fig_ffi::fb_fig_destroy(ptr::null_mut());
            assert_eq!(coconut_ffi::fb_coconut_sram_size(ptr::null()), 0);
            coconut_ffi::fb_coconut_set_axes(ptr::null_mut(), 0, ptr::null(), 0);
            coconut_ffi::fb_coconut_destroy(ptr::null_mut());
            kiwi_ffi::fb_kiwi_set_region(ptr::null_mut(), false);
            kiwi_ffi::fb_kiwi_set_six_button(ptr::null_mut(), true);
            assert_eq!(kiwi_ffi::fb_kiwi_sram_size(ptr::null()), 0);
            kiwi_ffi::fb_kiwi_destroy(ptr::null_mut());
            assert_eq!(cherry_ffi::fb_cherry_sram_size(ptr::null()), 0);
            cherry_ffi::fb_cherry_destroy(ptr::null_mut());
            assert_eq!(durian_ffi::fb_durian_game_id(ptr::null(), ptr::null_mut(), 0), 0);
            assert_eq!(durian_ffi::fb_durian_parent_set(ptr::null(), ptr::null_mut(), 0), 0);
            durian_ffi::fb_durian_set_rtc(ptr::null_mut(), 0);
            durian_ffi::fb_durian_destroy(ptr::null_mut());
            assert_eq!(plum_ffi::fb_plum_sram_size(ptr::null()), 0);
            plum_ffi::fb_plum_destroy(ptr::null_mut());
            assert_eq!(kumquat_ffi::fb_kumquat_sram_size(ptr::null()), 0);
            assert_eq!(kumquat_ffi::fb_kumquat_memstick_writes(ptr::null()), 0);
            assert_eq!(
                kumquat_ffi::fb_kumquat_game_id(ptr::null(), ptr::null_mut(), 0),
                0
            );
            assert_eq!(
                kumquat_ffi::fb_kumquat_set_memstick(ptr::null_mut(), ptr::null()),
                kumquat_ffi::FbStatus::ErrArg
            );
            assert_eq!(
                kumquat_ffi::fb_kumquat_probe(
                    ptr::null(),
                    ptr::null_mut(),
                    0,
                    ptr::null_mut(),
                    0,
                    ptr::null_mut()
                ),
                kumquat_ffi::FbStatus::ErrArg
            );
            kumquat_ffi::fb_kumquat_set_axes(ptr::null_mut(), 0, ptr::null(), 0);
            kumquat_ffi::fb_kumquat_destroy(ptr::null_mut());
            assert_eq!(starfruit_ffi::fb_starfruit_sram_size(ptr::null()), 0);
            assert_eq!(starfruit_ffi::fb_starfruit_game_id(ptr::null(), ptr::null_mut(), 0), 0);
            assert_eq!(
                starfruit_ffi::fb_starfruit_set_expansion(ptr::null_mut(), true),
                starfruit_ffi::FbStatus::ErrArg
            );
            starfruit_ffi::fb_starfruit_set_pak(ptr::null_mut(), 0, 1);
            starfruit_ffi::fb_starfruit_set_axes(ptr::null_mut(), 0, ptr::null(), 0);
            starfruit_ffi::fb_starfruit_destroy(ptr::null_mut());
        }
    }
}
