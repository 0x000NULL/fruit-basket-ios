//! Golden framebuffer hashes through fbcore's re-exports, for the free ROMs in `test-roms/`.
//! `Tests/FruitBasketTests/CoreTests.swift` checks the same values on the simulator, so a
//! mismatch between the two points at the platform, not the core.

use fbcore::{gba_ffi, nes_ffi};
use std::ptr::null;

/// FNV-1a 64, the same as `fnv1a64` in CoreTests.swift.
fn fnv1a64(bytes: &[u8]) -> u64 {
    bytes.iter().fold(0xcbf2_9ce4_8422_2325, |h, &b| {
        (h ^ b as u64).wrapping_mul(0x0000_0100_0000_01b3)
    })
}

pub const GBA_HELLO_FRAMES: usize = 120;
pub const GBA_HELLO_HASH: u64 = 0x62b7_6c0e_0223_a81c;

#[test]
fn gba_hello_framebuffer_hash() {
    let rom = std::fs::read(concat!(
        env!("CARGO_MANIFEST_DIR"),
        "/../../test-roms/gba/hello.gba"
    ))
    .unwrap();
    unsafe {
        let mut st = gba_ffi::FbStatus::ErrPanic;
        let core = gba_ffi::fb_gba_create(rom.as_ptr(), rom.len(), null(), 0, &mut st);
        assert!(!core.is_null(), "{st:?}");
        for _ in 0..GBA_HELLO_FRAMES {
            assert_eq!(gba_ffi::fb_gba_run_frame(core), gba_ffi::FbStatus::Ok);
        }
        let info = gba_ffi::fb_gba_info(core);
        let len = (info.width * info.height * 4) as usize;
        let px = std::slice::from_raw_parts(gba_ffi::fb_gba_framebuffer(core), len);
        let hash = fnv1a64(px);
        let distinct = px
            .chunks(4)
            .map(|p| u32::from_le_bytes(p.try_into().unwrap()))
            .collect::<std::collections::HashSet<_>>()
            .len();
        gba_ffi::fb_gba_destroy(core);
        eprintln!("hello.gba after {GBA_HELLO_FRAMES} frames: {hash:#018x} ({distinct} colours)");
        assert!(distinct > 1, "the ROM drew something");
        assert_eq!(hash, GBA_HELLO_HASH, "got {hash:#018x}");
    }
}

pub const NES_ACCURACYCOIN_FRAMES: usize = 120;
pub const NES_ACCURACYCOIN_HASH: u64 = 0x16b5_b204_31f5_1a16;

#[test]
fn nes_accuracycoin_framebuffer_hash() {
    let rom = std::fs::read(concat!(
        env!("CARGO_MANIFEST_DIR"),
        "/../../test-roms/nes/AccuracyCoin.nes"
    ))
    .unwrap();
    unsafe {
        let mut st = nes_ffi::FbStatus::ErrPanic;
        let core = nes_ffi::fb_nes_create(rom.as_ptr(), rom.len(), null(), 0, &mut st);
        assert!(!core.is_null(), "{st:?}");
        for _ in 0..NES_ACCURACYCOIN_FRAMES {
            assert_eq!(nes_ffi::fb_nes_run_frame(core), nes_ffi::FbStatus::Ok);
        }
        let info = nes_ffi::fb_nes_info(core);
        let len = (info.width * info.height * 4) as usize;
        let px = std::slice::from_raw_parts(nes_ffi::fb_nes_framebuffer(core), len);
        let hash = fnv1a64(px);
        let distinct = px
            .chunks(4)
            .map(|p| u32::from_le_bytes(p.try_into().unwrap()))
            .collect::<std::collections::HashSet<_>>()
            .len();
        nes_ffi::fb_nes_destroy(core);
        eprintln!(
            "AccuracyCoin.nes after {NES_ACCURACYCOIN_FRAMES} frames: {hash:#018x} ({distinct} colours)"
        );
        assert!(distinct > 1, "the ROM drew something");
        assert_eq!(hash, NES_ACCURACYCOIN_HASH, "got {hash:#018x}");
    }
}
