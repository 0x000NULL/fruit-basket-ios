//! Golden framebuffer hashes through fbcore's re-exports, for the free ROMs in `test-roms/`.
//! `Tests/FruitBasketTests/CoreTests.swift` checks the same values on the simulator, so a
//! mismatch between the two points at the platform, not the core.

use fbcore::{
    cherry_ffi, coconut_ffi, durian_ffi, fig_ffi, gba_ffi, kiwi_ffi, kumquat_ffi, nes_ffi,
    olive_ffi, pear_ffi, plum_ffi, snes_ffi, starfruit_ffi,
};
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

// Olive (Game Boy / Color, CORE-ABI v1.1): Matt Currie's MIT acid2 PPU tests.
pub const GB_ACID2_FRAMES: usize = 120;
pub const GB_DMG_ACID2_HASH: u64 = 0x1dac_1c5c_9f6a_5e95;
pub const GB_CGB_ACID2_HASH: u64 = 0x71a4_a863_fe5b_cde0;

/// Runs a Game Boy ROM through olive-ffi; returns (hash, distinct colours, is_color).
fn run_gb(file: &str, frames: usize) -> (u64, usize, bool) {
    let path = format!("{}/../../test-roms/gb/{file}", env!("CARGO_MANIFEST_DIR"));
    let rom = std::fs::read(&path).unwrap();
    unsafe {
        let mut st = olive_ffi::FbStatus::ErrPanic;
        let core = olive_ffi::fb_gb_create(rom.as_ptr(), rom.len(), null(), 0, &mut st);
        assert!(!core.is_null(), "{file}: {st:?}");

        // CORE-ABI v1.1 facts for Game Boy.
        let info = olive_ffi::fb_gb_info(core);
        assert_eq!(
            (
                info.width,
                info.height,
                info.fps_num,
                info.fps_den,
                info.sample_rate,
                info.ports
            ),
            (160, 144, 262_144, 4389, 48_000, 1)
        );
        let d = olive_ffi::fb_gb_display(core);
        assert_eq!(
            (
                d.base_width,
                d.base_height,
                d.max_width,
                d.max_height,
                d.tv_par_num,
                d.tv_par_den,
                d.flags
            ),
            (160, 144, 160, 144, 1, 1, 0)
        );

        for _ in 0..frames {
            assert_eq!(olive_ffi::fb_gb_run_frame(core), olive_ffi::FbStatus::Ok);
        }
        let (mut w, mut h) = (0u32, 0u32);
        olive_ffi::fb_gb_frame_size(core, &mut w, &mut h);
        assert_eq!((w, h), (160, 144));
        let px =
            std::slice::from_raw_parts(olive_ffi::fb_gb_framebuffer(core), (w * h * 4) as usize);
        let hash = fnv1a64(px);
        let distinct = px
            .chunks(4)
            .map(|p| u32::from_le_bytes(p.try_into().unwrap()))
            .collect::<std::collections::HashSet<_>>()
            .len();
        let color = olive_ffi::fb_gb_is_color(core);
        olive_ffi::fb_gb_destroy(core);
        (hash, distinct, color)
    }
}

#[test]
fn gb_dmg_acid2_framebuffer_hash() {
    let (hash, distinct, color) = run_gb("dmg-acid2.gb", GB_ACID2_FRAMES);
    eprintln!(
        "dmg-acid2.gb after {GB_ACID2_FRAMES} frames: {hash:#018x} ({distinct} colours, color={color})"
    );
    assert!(!color, "dmg-acid2 is a monochrome game");
    assert!(
        distinct > 1 && distinct <= 4,
        "four DMG shades at most, got {distinct}"
    );
    assert_eq!(hash, GB_DMG_ACID2_HASH, "got {hash:#018x}");
}

#[test]
fn gb_cgb_acid2_framebuffer_hash() {
    let (hash, distinct, color) = run_gb("cgb-acid2.gbc", GB_ACID2_FRAMES);
    eprintln!(
        "cgb-acid2.gbc after {GB_ACID2_FRAMES} frames: {hash:#018x} ({distinct} colours, color={color})"
    );
    assert!(color, "cgb-acid2 runs in CGB mode");
    assert!(distinct > 1);
    assert_eq!(hash, GB_CGB_ACID2_HASH, "got {hash:#018x}");
}

/// The DMG palette is applied (v1.1): another four shades change a monochrome picture, and the
/// result has only those shades.
#[test]
fn gb_dmg_palette_changes_the_picture() {
    let rom = std::fs::read(format!(
        "{}/../../test-roms/gb/dmg-acid2.gb",
        env!("CARGO_MANIFEST_DIR")
    ))
    .unwrap();
    let paper: [u8; 12] = [
        0xF4, 0xEF, 0xE3, 0xB8, 0xB0, 0xA0, 0x5A, 0x54, 0x48, 0x1A, 0x1A, 0x1A,
    ];
    unsafe {
        let mut st = olive_ffi::FbStatus::ErrPanic;
        let core = olive_ffi::fb_gb_create(rom.as_ptr(), rom.len(), null(), 0, &mut st);
        for _ in 0..GB_ACID2_FRAMES {
            olive_ffi::fb_gb_run_frame(core);
        }
        let before = fnv1a64(std::slice::from_raw_parts(
            olive_ffi::fb_gb_framebuffer(core),
            160 * 144 * 4,
        ));
        assert_eq!(
            olive_ffi::fb_gb_set_dmg_palette(core, paper.as_ptr()),
            olive_ffi::FbStatus::Ok
        );
        olive_ffi::fb_gb_run_frame(core);
        let px = std::slice::from_raw_parts(olive_ffi::fb_gb_framebuffer(core), 160 * 144 * 4);
        assert_ne!(fnv1a64(px), before, "the palette changed the picture");
        for p in px.chunks(4) {
            assert!(
                paper.chunks(3).any(|s| s == &p[..3]),
                "pixel {p:?} isn't one of the four shades"
            );
        }
        olive_ffi::fb_gb_destroy(core);
    }
}

pub const SNES_INIDISP_FRAMES: usize = 120;
pub const SNES_INIDISP_HASH: u64 = 0xdea0_5beb_39c0_2aa9;

/// SNES frames are packed at `fb_snes_frame_size` (here the base 256x224), not the 512x478
/// buffer, so the hash covers exactly the frame the app draws.
#[test]
fn snes_inidisp_framebuffer_hash() {
    let rom = std::fs::read(concat!(
        env!("CARGO_MANIFEST_DIR"),
        "/../../test-roms/snes/hdma-2100-glitch-2ch-0a.sfc"
    ))
    .unwrap();
    unsafe {
        let mut st = snes_ffi::FbStatus::ErrPanic;
        let core = snes_ffi::fb_snes_create(rom.as_ptr(), rom.len(), null(), 0, &mut st);
        assert!(!core.is_null(), "{st:?}");
        for _ in 0..SNES_INIDISP_FRAMES {
            assert_eq!(snes_ffi::fb_snes_run_frame(core), snes_ffi::FbStatus::Ok);
        }
        let (mut w, mut h) = (0, 0);
        snes_ffi::fb_snes_frame_size(core, &mut w, &mut h);
        assert_eq!((w, h), (256, 224));
        let len = (w * h * 4) as usize;
        let px = std::slice::from_raw_parts(snes_ffi::fb_snes_framebuffer(core), len);
        let hash = fnv1a64(px);
        let distinct = px
            .chunks(4)
            .map(|p| u32::from_le_bytes(p.try_into().unwrap()))
            .collect::<std::collections::HashSet<_>>()
            .len();
        let chip = std::ffi::CStr::from_ptr(snes_ffi::fb_snes_cart_chip(core)).to_owned();
        snes_ffi::fb_snes_destroy(core);
        eprintln!(
            "hdma-2100-glitch-2ch-0a.sfc after {SNES_INIDISP_FRAMES} frames: {hash:#018x} ({distinct} colours)"
        );
        assert!(distinct > 1, "the ROM drew something");
        assert!(chip.is_empty(), "no coprocessor: {chip:?}");
        assert_eq!(hash, SNES_INIDISP_HASH, "got {hash:#018x}");
    }
}

// Pear (Nintendo DS, CORE-ABI v1.2): Pear's own MIT hello.nds, vendored as pear-hello.nds. The hash is pear's golden
// (docs/ffi-v1.2.md, "The golden"), over the whole stacked 256x384 frame. The ROM counts frames
// on the top screen, so the frame count is part of the golden.
pub const NDS_HELLO_FRAMES: usize = 60;
pub const NDS_HELLO_HASH: u64 = 0xc3f6_e200_6a48_abcd;

#[test]
fn nds_hello_framebuffer_hash() {
    let rom = std::fs::read(concat!(
        env!("CARGO_MANIFEST_DIR"),
        "/../../test-roms/nds/pear-hello.nds"
    ))
    .unwrap();
    unsafe {
        let mut st = pear_ffi::FbStatus::ErrPanic;
        let core = pear_ffi::fb_pear_create(rom.as_ptr(), rom.len(), null(), 0, &mut st);
        assert!(!core.is_null(), "{st:?}");

        // CORE-ABI facts for the DS: one stacked frame, fixed size, square pixels.
        let info = pear_ffi::fb_pear_info(core);
        assert_eq!(
            (
                info.width,
                info.height,
                info.fps_num,
                info.fps_den,
                info.sample_rate,
                info.ports
            ),
            (256, 384, 16_756_991, 280_095, 48_000, 1)
        );
        let d = pear_ffi::fb_pear_display(core);
        assert_eq!(
            (
                d.base_width,
                d.base_height,
                d.max_width,
                d.max_height,
                d.tv_par_num,
                d.tv_par_den,
                d.flags
            ),
            (256, 384, 256, 384, 1, 1, 0)
        );
        // v1.2: two screens, top then bottom; the bottom one takes touches.
        let s = pear_ffi::fb_pear_screens(core);
        assert_eq!(s.count, 2);
        let rect = |r: pear_ffi::FbScreenRect| (r.x, r.y, r.w, r.h, r.touch);
        assert_eq!(rect(s.screen[0]), (0, 0, 256, 192, 0));
        assert_eq!(rect(s.screen[1]), (0, 192, 256, 192, 1));
        assert_eq!(rect(s.screen[2]), (0, 0, 0, 0, 0));
        // A DS header doesn't give the save size: 0 until the game touches the chip.
        assert_eq!(pear_ffi::fb_pear_sram_size(core), 0);

        for _ in 0..NDS_HELLO_FRAMES {
            assert_eq!(pear_ffi::fb_pear_run_frame(core), pear_ffi::FbStatus::Ok);
        }
        let (mut w, mut h) = (0u32, 0u32);
        pear_ffi::fb_pear_frame_size(core, &mut w, &mut h);
        assert_eq!((w, h), (256, 384));
        let px =
            std::slice::from_raw_parts(pear_ffi::fb_pear_framebuffer(core), (w * h * 4) as usize);
        let hash = fnv1a64(px);
        let top = fnv1a64(&px[..px.len() / 2]);
        let bottom = fnv1a64(&px[px.len() / 2..]);
        pear_ffi::fb_pear_destroy(core);
        eprintln!(
            "pear-hello.nds after {NDS_HELLO_FRAMES} frames: {hash:#018x} (top {top:#018x}, bottom {bottom:#018x})"
        );
        assert_ne!(top, bottom, "each screen has its own console");
        assert_eq!(hash, NDS_HELLO_HASH, "got {hash:#018x}");
    }
}

/// v1.2 save restore (rule b): before the first frame, a standard size fixes the chip, so the
/// app's restore must not wait for `sram_size` to turn nonzero; any other length is refused and
/// leaves the chip unsized.
#[test]
fn nds_save_restores_before_the_size_is_known() {
    let rom = std::fs::read(concat!(
        env!("CARGO_MANIFEST_DIR"),
        "/../../test-roms/nds/pear-hello.nds"
    ))
    .unwrap();
    unsafe {
        let mut st = pear_ffi::FbStatus::ErrPanic;
        let core = pear_ffi::fb_pear_create(rom.as_ptr(), rom.len(), null(), 0, &mut st);
        assert!(!core.is_null(), "{st:?}");
        let odd = vec![0x5au8; 8192 + 122];
        assert_eq!(
            pear_ffi::fb_pear_sram_write(core, odd.as_ptr(), odd.len()),
            pear_ffi::FbStatus::ErrArg
        );
        assert_eq!(pear_ffi::fb_pear_sram_size(core), 0);
        let save: Vec<u8> = (0..8192u32).map(|i| (i * 7) as u8).collect();
        assert_eq!(
            pear_ffi::fb_pear_sram_write(core, save.as_ptr(), save.len()),
            pear_ffi::FbStatus::Ok
        );
        assert_eq!(pear_ffi::fb_pear_sram_size(core), save.len());
        let mut back = vec![0u8; save.len()];
        assert_eq!(
            pear_ffi::fb_pear_sram_read(core, back.as_mut_ptr(), back.len()),
            save.len()
        );
        assert_eq!(back, save);
        pear_ffi::fb_pear_destroy(core);
    }
}

// Fig (PlayStation, CORE-ABI v1.3): fig's own MIT hello.exe (the release asset, vendored as
// fig-hello.exe so its title doesn't clash with hello.gba) through fb_fig_create, and fig's test
// disc (a cue and two bins built from the same EXE) through fb_fig_create_disc and the FbFile
// read callback. The hash is fig's golden (docs/ffi-v1.3.md, "The golden").
pub const PS1_HELLO_FRAMES: usize = 60;
pub const PS1_HELLO_HASH: u64 = 0xbe9a_f558_b854_715b;

/// The vendored files, pinned (FNV-1a 64 of their bytes; test-roms/README.md has the sha256 of
/// each, as published with fig v0.1.0).
const PS1_FILES: [(&str, u64); 4] = [
    ("fig-hello.exe", 0x62cd_fbfb_080f_957a),
    ("fig-test-disc/fig-test-disc.cue", 0x8586_11a8_940c_75b3),
    (
        "fig-test-disc/fig-test-disc.track1.bin",
        0xcd2e_0dd6_b04a_64b4,
    ),
    (
        "fig-test-disc/fig-test-disc.track2.bin",
        0xf1c1_dcb3_74bf_e9b5,
    ),
];

fn ps1_file(name: &str) -> Vec<u8> {
    std::fs::read(format!(
        "{}/../../test-roms/ps1/{name}",
        env!("CARGO_MANIFEST_DIR")
    ))
    .unwrap()
}

/// The frame after `PS1_HELLO_FRAMES` frames: (hash, width, height).
unsafe fn ps1_frame(core: *mut fig_ffi::FbCore) -> (u64, u32, u32) {
    unsafe {
        for _ in 0..PS1_HELLO_FRAMES {
            assert_eq!(fig_ffi::fb_fig_run_frame(core), fig_ffi::FbStatus::Ok);
        }
        let (mut w, mut h) = (0u32, 0u32);
        fig_ffi::fb_fig_frame_size(core, &mut w, &mut h);
        let px =
            std::slice::from_raw_parts(fig_ffi::fb_fig_framebuffer(core), (w * h * 4) as usize);
        (fnv1a64(px), w, h)
    }
}

#[test]
fn ps1_files_are_the_pinned_ones() {
    for (name, want) in PS1_FILES {
        let got = fnv1a64(&ps1_file(name));
        eprintln!("{name}: {got:#018x}");
        assert_eq!(got, want, "{name} changed");
    }
}

#[test]
fn ps1_hello_exe_framebuffer_hash() {
    let exe = ps1_file("fig-hello.exe");
    unsafe {
        let mut st = fig_ffi::FbStatus::ErrPanic;
        let core = fig_ffi::fb_fig_create(exe.as_ptr(), exe.len(), null(), 0, &mut st);
        assert!(!core.is_null(), "{st:?}");

        // CORE-ABI facts for the PlayStation (NTSC: an EXE core always is).
        let info = fig_ffi::fb_fig_info(core);
        assert_eq!(
            (
                info.width,
                info.height,
                info.fps_num,
                info.fps_den,
                info.sample_rate,
                info.ports
            ),
            (320, 240, 645_120, 10_783, 48_000, 2)
        );
        let d = fig_ffi::fb_fig_display(core);
        assert_eq!(
            (
                d.base_width,
                d.base_height,
                d.max_width,
                d.max_height,
                d.tv_par_num,
                d.tv_par_den
            ),
            (320, 240, 640, 512, 1, 1)
        );
        assert_eq!(
            d.flags,
            fig_ffi::FbDisplayFlags::DisplayVariableSize as u32 | fig_ffi::FB_DISPLAY_ASPECT_4_3
        );
        // Card 1 is in from the start; an EXE core has no disc.
        assert_eq!(fig_ffi::fb_fig_sram_size(core), 131_072);
        assert_eq!(fig_ffi::fb_fig_card_size(core, 1), 0);
        assert_eq!(fig_ffi::fb_fig_disc_id(core, std::ptr::null_mut(), 0), 0);

        let (hash, w, h) = ps1_frame(core);
        fig_ffi::fb_fig_destroy(core);
        eprintln!("fig-hello.exe after {PS1_HELLO_FRAMES} frames: {hash:#018x} ({w}x{h})");
        assert_eq!((w, h), (320, 240));
        assert_eq!(hash, PS1_HELLO_HASH, "got {hash:#018x}");
    }
}

/// One file served to the core from memory, as the apps serve theirs from a file handle.
struct MemFile {
    bytes: Vec<u8>,
    reads: std::cell::Cell<usize>,
}

unsafe extern "C" fn mem_read(
    ctx: *mut std::ffi::c_void,
    offset: u64,
    buf: *mut u8,
    len: usize,
) -> i64 {
    let file = unsafe { &*(ctx as *const MemFile) };
    file.reads.set(file.reads.get() + 1);
    let start = (offset as usize).min(file.bytes.len());
    let n = len.min(file.bytes.len() - start);
    unsafe { std::ptr::copy_nonoverlapping(file.bytes.as_ptr().add(start), buf, n) };
    n as i64
}

#[test]
fn ps1_test_disc_boots_through_the_read_callback() {
    let names = [
        "fig-test-disc.cue",
        "fig-test-disc.track1.bin",
        "fig-test-disc.track2.bin",
    ];
    let files: Vec<MemFile> = names
        .iter()
        .map(|n| MemFile {
            bytes: ps1_file(&format!("fig-test-disc/{n}")),
            reads: std::cell::Cell::new(0),
        })
        .collect();
    let cnames: Vec<std::ffi::CString> = names
        .iter()
        .map(|n| std::ffi::CString::new(*n).unwrap())
        .collect();
    let fb_files: Vec<fig_ffi::FbFile> = files
        .iter()
        .zip(&cnames)
        .map(|(f, n)| fig_ffi::FbFile {
            name: n.as_ptr(),
            size: f.bytes.len() as u64,
            ctx: f as *const MemFile as *mut std::ffi::c_void,
            read: Some(mem_read),
        })
        .collect();
    unsafe {
        let mut st = fig_ffi::FbStatus::ErrPanic;
        let core = fig_ffi::fb_fig_create_disc(fb_files.as_ptr(), fb_files.len(), &mut st);
        assert!(!core.is_null(), "{st:?}");
        drop(fb_files); // the array need only live for the call
        let mut id = [0 as std::ffi::c_char; 32];
        let n = fig_ffi::fb_fig_disc_id(core, id.as_mut_ptr(), id.len());
        let id = std::ffi::CStr::from_ptr(id.as_ptr())
            .to_str()
            .unwrap()
            .to_owned();
        assert_eq!((n, id.as_str()), (9, "HELLO.EXE"));
        let (hash, w, h) = ps1_frame(core);
        let reads = files[1].reads.get();
        fig_ffi::fb_fig_destroy(core);
        eprintln!(
            "fig-test-disc after {PS1_HELLO_FRAMES} frames: {hash:#018x} ({w}x{h}), {reads} reads of track 1"
        );
        assert!(reads > 0, "the data track came through the callback");
        assert_eq!(
            hash, PS1_HELLO_HASH,
            "the disc boots hello to the same picture; got {hash:#018x}"
        );
    }
}

/// CORE-ABI tests 3 and 4 for Fig, which the Swift CoreTests also run: about 48000 audio frames
/// per emulated second after a warm-up, and save, run, hash; load, run, the same hash.
#[test]
fn ps1_audio_rate_and_state_round_trip() {
    let exe = ps1_file("fig-hello.exe");
    unsafe {
        let mut st = fig_ffi::FbStatus::ErrPanic;
        let core = fig_ffi::fb_fig_create(exe.as_ptr(), exe.len(), null(), 0, &mut st);
        assert!(!core.is_null(), "{st:?}");

        let mut buf = vec![0i16; 1024 * 2];
        let (warm_up, frames) = (10, 120);
        let mut total = 0usize;
        for i in 0..warm_up + frames {
            assert_eq!(fig_ffi::fb_fig_run_frame(core), fig_ffi::FbStatus::Ok);
            loop {
                let n = fig_ffi::fb_fig_audio_read(core, buf.as_mut_ptr(), 1024);
                if i >= warm_up {
                    total += n;
                }
                if n < 1024 {
                    break;
                }
            }
        }
        let expected = 48_000.0 * frames as f64 * 10_783.0 / 645_120.0;
        eprintln!("fig audio: {total} frames, expected {expected:.0}");
        assert!((total as f64 - expected).abs() <= expected * 0.02);

        let hash_after = |core: *mut fig_ffi::FbCore| {
            for _ in 0..60 {
                assert_eq!(fig_ffi::fb_fig_run_frame(core), fig_ffi::FbStatus::Ok);
            }
            let (mut w, mut h) = (0u32, 0u32);
            fig_ffi::fb_fig_frame_size(core, &mut w, &mut h);
            fnv1a64(std::slice::from_raw_parts(
                fig_ffi::fb_fig_framebuffer(core),
                (w * h * 4) as usize,
            ))
        };
        let mut out: *mut u8 = std::ptr::null_mut();
        let mut len = 0usize;
        assert_eq!(
            fig_ffi::fb_fig_state_save(core, &mut out, &mut len),
            fig_ffi::FbStatus::Ok
        );
        let state = std::slice::from_raw_parts(out, len).to_vec();
        fig_ffi::fb_fig_buffer_free(out, len);
        let first = hash_after(core);
        assert_eq!(
            fig_ffi::fb_fig_state_load(core, state.as_ptr(), state.len()),
            fig_ffi::FbStatus::Ok
        );
        assert_eq!(
            hash_after(core),
            first,
            "a loaded state replays the same frames"
        );
        fig_ffi::fb_fig_destroy(core);
    }
}

// Coconut (Atari 2600, CORE-ABI v1.3 with the 4:3 flag and set_axes only): coconut's own MIT
// hello.a26 (the release asset of v1.0.0, vendored as coconut-hello.a26 so its title doesn't
// clash with hello.gba). The hash is coconut's golden (docs/ffi-v1.3.md, "The golden").
pub const A26_HELLO_FRAMES: usize = 60;
pub const A26_HELLO_HASH: u64 = 0xcabe_7fa3_0721_95f8;
/// FNV-1a 64 of the vendored file's bytes (sha256 in test-roms/README.md).
const A26_HELLO_FILE_HASH: u64 = 0xfa35_5b6d_260c_3b77;

fn a26_hello() -> Vec<u8> {
    let rom = std::fs::read(concat!(
        env!("CARGO_MANIFEST_DIR"),
        "/../../test-roms/a26/coconut-hello.a26"
    ))
    .unwrap();
    assert_eq!(fnv1a64(&rom), A26_HELLO_FILE_HASH, "coconut-hello.a26 changed");
    rom
}

#[test]
fn a26_hello_framebuffer_hash() {
    let rom = a26_hello();
    unsafe {
        let mut st = coconut_ffi::FbStatus::ErrPanic;
        let core = coconut_ffi::fb_coconut_create(rom.as_ptr(), rom.len(), null(), 0, &mut st);
        assert!(!core.is_null(), "{st:?}");

        // CORE-ABI facts for the 2600 (NTSC): the television's fixed 160x206 window, 4:3.
        let info = coconut_ffi::fb_coconut_info(core);
        assert_eq!(
            (
                info.width,
                info.height,
                info.fps_num,
                info.fps_den,
                info.sample_rate,
                info.ports
            ),
            (160, 206, 3_579_545, 59_736, 48_000, 2)
        );
        let d = coconut_ffi::fb_coconut_display(core);
        assert_eq!(
            (
                d.base_width,
                d.base_height,
                d.max_width,
                d.max_height,
                d.tv_par_num,
                d.tv_par_den,
                d.flags
            ),
            (160, 206, 160, 206, 103, 60, coconut_ffi::FB_DISPLAY_ASPECT_4_3)
        );
        // No saves on a 2600.
        assert_eq!(coconut_ffi::fb_coconut_sram_size(core), 0);

        for _ in 0..A26_HELLO_FRAMES {
            assert_eq!(coconut_ffi::fb_coconut_run_frame(core), coconut_ffi::FbStatus::Ok);
        }
        let (mut w, mut h) = (0u32, 0u32);
        coconut_ffi::fb_coconut_frame_size(core, &mut w, &mut h);
        let px = std::slice::from_raw_parts(
            coconut_ffi::fb_coconut_framebuffer(core),
            (w * h * 4) as usize,
        );
        let hash = fnv1a64(px);
        coconut_ffi::fb_coconut_destroy(core);
        eprintln!("coconut-hello.a26 after {A26_HELLO_FRAMES} frames: {hash:#018x} ({w}x{h})");
        assert_eq!((w, h), (160, 206));
        assert_eq!(hash, A26_HELLO_HASH, "got {hash:#018x}");
    }
}

/// CORE-ABI tests 3 and 4 for Coconut, which the Swift CoreTests also run: about 48000 audio
/// frames per emulated second after a warm-up, and save, run, hash; load, run, the same hash.
#[test]
fn a26_audio_rate_and_state_round_trip() {
    let rom = a26_hello();
    unsafe {
        let mut st = coconut_ffi::FbStatus::ErrPanic;
        let core = coconut_ffi::fb_coconut_create(rom.as_ptr(), rom.len(), null(), 0, &mut st);
        assert!(!core.is_null(), "{st:?}");

        let mut buf = vec![0i16; 1024 * 2];
        let (warm_up, frames) = (10, 120);
        let mut total = 0usize;
        for i in 0..warm_up + frames {
            assert_eq!(coconut_ffi::fb_coconut_run_frame(core), coconut_ffi::FbStatus::Ok);
            loop {
                let n = coconut_ffi::fb_coconut_audio_read(core, buf.as_mut_ptr(), 1024);
                if i >= warm_up {
                    total += n;
                }
                if n < 1024 {
                    break;
                }
            }
        }
        let expected = 48_000.0 * frames as f64 * 59_736.0 / 3_579_545.0;
        eprintln!("coconut audio: {total} frames, expected {expected:.0}");
        assert!((total as f64 - expected).abs() <= expected * 0.02);

        let hash_after = |core: *mut coconut_ffi::FbCore| {
            for _ in 0..60 {
                assert_eq!(coconut_ffi::fb_coconut_run_frame(core), coconut_ffi::FbStatus::Ok);
            }
            fnv1a64(std::slice::from_raw_parts(
                coconut_ffi::fb_coconut_framebuffer(core),
                160 * 206 * 4,
            ))
        };
        let mut out: *mut u8 = std::ptr::null_mut();
        let mut len = 0usize;
        assert_eq!(
            coconut_ffi::fb_coconut_state_save(core, &mut out, &mut len),
            coconut_ffi::FbStatus::Ok
        );
        let state = std::slice::from_raw_parts(out, len).to_vec();
        coconut_ffi::fb_coconut_buffer_free(out, len);
        let first = hash_after(core);
        assert_eq!(
            coconut_ffi::fb_coconut_state_load(core, state.as_ptr(), state.len()),
            coconut_ffi::FbStatus::Ok
        );
        assert_eq!(
            hash_after(core),
            first,
            "a loaded state replays the same frames"
        );
        coconut_ffi::fb_coconut_destroy(core);
    }
}

// Kiwi (PC Engine, CORE-ABI v1.3 mapped with v1.0 and v1.1 calls plus two extras): kiwi's own
// MIT hello.pce (the release asset of v1.0.0, vendored as kiwi-hello.pce so its title doesn't
// clash with hello.gba). The hash is kiwi's golden (docs/ffi-v1.3.md, "The golden").
pub const PCE_HELLO_FRAMES: usize = 60;
pub const PCE_HELLO_HASH: u64 = 0xd43d_374f_f677_d59d;
/// FNV-1a 64 of the vendored file's bytes (sha256 in test-roms/README.md).
const PCE_HELLO_FILE_HASH: u64 = 0x16a3_0cf4_d88a_f71c;

fn pce_hello() -> Vec<u8> {
    let rom = std::fs::read(concat!(
        env!("CARGO_MANIFEST_DIR"),
        "/../../test-roms/pce/kiwi-hello.pce"
    ))
    .unwrap();
    assert_eq!(fnv1a64(&rom), PCE_HELLO_FILE_HASH, "kiwi-hello.pce changed");
    rom
}

#[test]
fn pce_hello_framebuffer_hash() {
    let rom = pce_hello();
    unsafe {
        let mut st = kiwi_ffi::FbStatus::ErrPanic;
        let core = kiwi_ffi::fb_kiwi_create(rom.as_ptr(), rom.len(), null(), 0, &mut st);
        assert!(!core.is_null(), "{st:?}");

        // CORE-ABI facts for the PC Engine: base 256x240, 8:7 pixels, variable size.
        let info = kiwi_ffi::fb_kiwi_info(core);
        assert_eq!(
            (
                info.width,
                info.height,
                info.fps_num,
                info.fps_den,
                info.sample_rate,
                info.ports
            ),
            (256, 240, 715_909, 11_921, 48_000, 1)
        );
        let d = kiwi_ffi::fb_kiwi_display(core);
        assert_eq!(
            (
                d.base_width,
                d.base_height,
                d.max_width,
                d.max_height,
                d.tv_par_num,
                d.tv_par_den,
                d.flags
            ),
            (
                256,
                240,
                512,
                263,
                8,
                7,
                kiwi_ffi::FbDisplayFlags::DisplayVariableSize as u32
            )
        );
        // The 2 KB backup RAM is always there.
        assert_eq!(kiwi_ffi::fb_kiwi_sram_size(core), 2048);

        for _ in 0..PCE_HELLO_FRAMES {
            assert_eq!(kiwi_ffi::fb_kiwi_run_frame(core), kiwi_ffi::FbStatus::Ok);
        }
        let (mut w, mut h) = (0u32, 0u32);
        kiwi_ffi::fb_kiwi_frame_size(core, &mut w, &mut h);
        let px =
            std::slice::from_raw_parts(kiwi_ffi::fb_kiwi_framebuffer(core), (w * h * 4) as usize);
        let hash = fnv1a64(px);
        kiwi_ffi::fb_kiwi_destroy(core);
        eprintln!("kiwi-hello.pce after {PCE_HELLO_FRAMES} frames: {hash:#018x} ({w}x{h})");
        assert_eq!((w, h), (256, 240));
        assert_eq!(hash, PCE_HELLO_HASH, "got {hash:#018x}");
    }
}

/// CORE-ABI tests 3 and 4 for Kiwi, which the Swift CoreTests also run: about 48000 audio
/// frames per emulated second after a warm-up, and save, run, hash; load, run, the same hash.
#[test]
fn pce_audio_rate_and_state_round_trip() {
    let rom = pce_hello();
    unsafe {
        let mut st = kiwi_ffi::FbStatus::ErrPanic;
        let core = kiwi_ffi::fb_kiwi_create(rom.as_ptr(), rom.len(), null(), 0, &mut st);
        assert!(!core.is_null(), "{st:?}");

        let mut buf = vec![0i16; 1024 * 2];
        let (warm_up, frames) = (10, 120);
        let mut total = 0usize;
        for i in 0..warm_up + frames {
            assert_eq!(kiwi_ffi::fb_kiwi_run_frame(core), kiwi_ffi::FbStatus::Ok);
            loop {
                let n = kiwi_ffi::fb_kiwi_audio_read(core, buf.as_mut_ptr(), 1024);
                if i >= warm_up {
                    total += n;
                }
                if n < 1024 {
                    break;
                }
            }
        }
        let expected = 48_000.0 * frames as f64 * 11_921.0 / 715_909.0;
        eprintln!("kiwi audio: {total} frames, expected {expected:.0}");
        assert!((total as f64 - expected).abs() <= expected * 0.02);

        let hash_after = |core: *mut kiwi_ffi::FbCore| {
            for _ in 0..60 {
                assert_eq!(kiwi_ffi::fb_kiwi_run_frame(core), kiwi_ffi::FbStatus::Ok);
            }
            let (mut w, mut h) = (0u32, 0u32);
            kiwi_ffi::fb_kiwi_frame_size(core, &mut w, &mut h);
            fnv1a64(std::slice::from_raw_parts(
                kiwi_ffi::fb_kiwi_framebuffer(core),
                (w * h * 4) as usize,
            ))
        };
        let mut out: *mut u8 = std::ptr::null_mut();
        let mut len = 0usize;
        assert_eq!(
            kiwi_ffi::fb_kiwi_state_save(core, &mut out, &mut len),
            kiwi_ffi::FbStatus::Ok
        );
        let state = std::slice::from_raw_parts(out, len).to_vec();
        kiwi_ffi::fb_kiwi_buffer_free(out, len);
        let first = hash_after(core);
        assert_eq!(
            kiwi_ffi::fb_kiwi_state_load(core, state.as_ptr(), state.len()),
            kiwi_ffi::FbStatus::Ok
        );
        assert_eq!(
            hash_after(core),
            first,
            "a loaded state replays the same frames"
        );
        kiwi_ffi::fb_kiwi_destroy(core);
    }
}

// Cherry (Master System / Game Gear, CORE-ABI v1.3 mapped with v1.0 and v1.1 calls plus
// create_named): cherry's own MIT hello.sms (the release asset of v1.0.0, vendored as
// cherry-hello.sms so its title doesn't clash with hello.gba). The frame is the 256x224 TV
// picture: the 192 VDP lines between two 16-line border bands. The hash is cherry's golden
// (docs/ffi-v1.3.md, "The golden").
pub const SMS_HELLO_FRAMES: usize = 60;
pub const SMS_HELLO_HASH: u64 = 0x8617_a352_0516_c09d;
/// FNV-1a 64 of the vendored file's bytes (sha256 in test-roms/README.md).
const SMS_HELLO_FILE_HASH: u64 = 0x43c3_9e1d_59fd_68f8;

fn sms_hello() -> Vec<u8> {
    let rom = std::fs::read(concat!(
        env!("CARGO_MANIFEST_DIR"),
        "/../../test-roms/sms/cherry-hello.sms"
    ))
    .unwrap();
    assert_eq!(fnv1a64(&rom), SMS_HELLO_FILE_HASH, "cherry-hello.sms changed");
    rom
}

#[test]
fn sms_hello_framebuffer_hash() {
    let rom = sms_hello();
    unsafe {
        let mut st = cherry_ffi::FbStatus::ErrPanic;
        let core = cherry_ffi::fb_cherry_create(rom.as_ptr(), rom.len(), null(), 0, &mut st);
        assert!(!core.is_null(), "{st:?}");

        // CORE-ABI facts for the Master System: a fixed 256x224 TV picture, 8:7 pixels.
        let info = cherry_ffi::fb_cherry_info(core);
        assert_eq!(
            (
                info.width,
                info.height,
                info.fps_num,
                info.fps_den,
                info.sample_rate,
                info.ports
            ),
            (256, 224, 3_579_545, 59_736, 48_000, 2)
        );
        let d = cherry_ffi::fb_cherry_display(core);
        assert_eq!(
            (
                d.base_width,
                d.base_height,
                d.max_width,
                d.max_height,
                d.tv_par_num,
                d.tv_par_den,
                d.flags
            ),
            (256, 224, 256, 224, 8, 7, 0)
        );
        // Cart RAM is always 32 KB; the game decides whether it is a battery save.
        assert_eq!(cherry_ffi::fb_cherry_sram_size(core), 32_768);

        for _ in 0..SMS_HELLO_FRAMES {
            assert_eq!(cherry_ffi::fb_cherry_run_frame(core), cherry_ffi::FbStatus::Ok);
        }
        let (mut w, mut h) = (0u32, 0u32);
        cherry_ffi::fb_cherry_frame_size(core, &mut w, &mut h);
        let px = std::slice::from_raw_parts(
            cherry_ffi::fb_cherry_framebuffer(core),
            (w * h * 4) as usize,
        );
        let hash = fnv1a64(px);
        cherry_ffi::fb_cherry_destroy(core);
        eprintln!("cherry-hello.sms after {SMS_HELLO_FRAMES} frames: {hash:#018x} ({w}x{h})");
        assert_eq!((w, h), (256, 224));
        assert_eq!(hash, SMS_HELLO_HASH, "got {hash:#018x}");
    }
}

/// create_named: a ".gg" name makes the same cart a Game Gear (160x144, one port).
#[test]
fn sms_hello_named_gg_is_a_game_gear() {
    let rom = sms_hello();
    let name = c"Hello (World).gg";
    unsafe {
        let mut st = cherry_ffi::FbStatus::ErrPanic;
        let core =
            cherry_ffi::fb_cherry_create_named(rom.as_ptr(), rom.len(), name.as_ptr(), &mut st);
        assert!(!core.is_null(), "{st:?}");
        let info = cherry_ffi::fb_cherry_info(core);
        assert_eq!((info.width, info.height, info.ports), (160, 144, 1));
        let d = cherry_ffi::fb_cherry_display(core);
        assert_eq!((d.tv_par_num, d.tv_par_den), (1, 1));
        cherry_ffi::fb_cherry_destroy(core);
    }
}

/// CORE-ABI tests 3 and 4 for Cherry, which the Swift CoreTests also run: about 48000 audio
/// frames per emulated second after a warm-up, and save, run, hash; load, run, the same hash.
#[test]
fn sms_audio_rate_and_state_round_trip() {
    let rom = sms_hello();
    unsafe {
        let mut st = cherry_ffi::FbStatus::ErrPanic;
        let core = cherry_ffi::fb_cherry_create(rom.as_ptr(), rom.len(), null(), 0, &mut st);
        assert!(!core.is_null(), "{st:?}");

        let mut buf = vec![0i16; 1024 * 2];
        let (warm_up, frames) = (10, 120);
        let mut total = 0usize;
        for i in 0..warm_up + frames {
            assert_eq!(cherry_ffi::fb_cherry_run_frame(core), cherry_ffi::FbStatus::Ok);
            loop {
                let n = cherry_ffi::fb_cherry_audio_read(core, buf.as_mut_ptr(), 1024);
                if i >= warm_up {
                    total += n;
                }
                if n < 1024 {
                    break;
                }
            }
        }
        let expected = 48_000.0 * frames as f64 * 59_736.0 / 3_579_545.0;
        eprintln!("cherry audio: {total} frames, expected {expected:.0}");
        assert!((total as f64 - expected).abs() <= expected * 0.02);

        let hash_after = |core: *mut cherry_ffi::FbCore| {
            for _ in 0..60 {
                assert_eq!(cherry_ffi::fb_cherry_run_frame(core), cherry_ffi::FbStatus::Ok);
            }
            fnv1a64(std::slice::from_raw_parts(
                cherry_ffi::fb_cherry_framebuffer(core),
                256 * 224 * 4,
            ))
        };
        let mut out: *mut u8 = std::ptr::null_mut();
        let mut len = 0usize;
        assert_eq!(
            cherry_ffi::fb_cherry_state_save(core, &mut out, &mut len),
            cherry_ffi::FbStatus::Ok
        );
        let state = std::slice::from_raw_parts(out, len).to_vec();
        cherry_ffi::fb_cherry_buffer_free(out, len);
        let first = hash_after(core);
        assert_eq!(
            cherry_ffi::fb_cherry_state_load(core, state.as_ptr(), state.len()),
            cherry_ffi::FbStatus::Ok
        );
        assert_eq!(
            hash_after(core),
            first,
            "a loaded state replays the same frames"
        );
        cherry_ffi::fb_cherry_destroy(core);
    }
}

// Durian (Neo Geo, CORE-ABI v1.4): durian's own MIT test sets, the release assets of v1.0.0
// (docs/ffi-v1.4.md, "The goldens and the release assets"). durian-hello.neo through create and
// durian-hello.zip through create_files reach the same frame; the clone durian-helloc.zip needs
// durian-hello.zip as its parent and greets differently.
pub const NEO_HELLO_FRAMES: usize = 60;
pub const NEO_HELLO_HASH: u64 = 0xfef1_1178_55f6_38ce;
pub const NEO_CLONE_HASH: u64 = 0xb280_1006_ca10_cdde;

/// The vendored files, pinned (FNV-1a 64 of their bytes; sha256 in test-roms/README.md).
const NEO_FILES: [(&str, u64); 3] = [
    ("durian-hello.neo", 0x6bd4_9651_3f40_5eeb),
    ("durian-hello.zip", 0xf02d_63ad_0574_dd3a),
    ("durian-helloc.zip", 0xead9_d84a_aec1_8f4b),
];

fn neo_file(name: &str) -> Vec<u8> {
    let bytes = std::fs::read(format!(
        "{}/../../test-roms/neo/{name}",
        env!("CARGO_MANIFEST_DIR")
    ))
    .unwrap();
    let want = NEO_FILES.iter().find(|(n, _)| *n == name).unwrap().1;
    assert_eq!(fnv1a64(&bytes), want, "{name} changed");
    bytes
}

/// The frame after `NEO_HELLO_FRAMES` frames: (hash, width, height).
unsafe fn neo_frame(core: *mut durian_ffi::FbCore) -> (u64, u32, u32) {
    unsafe {
        for _ in 0..NEO_HELLO_FRAMES {
            assert_eq!(durian_ffi::fb_durian_run_frame(core), durian_ffi::FbStatus::Ok);
        }
        let (mut w, mut h) = (0u32, 0u32);
        durian_ffi::fb_durian_frame_size(core, &mut w, &mut h);
        let px = std::slice::from_raw_parts(
            durian_ffi::fb_durian_framebuffer(core),
            (w * h * 4) as usize,
        );
        (fnv1a64(px), w, h)
    }
}

unsafe fn durian_string(
    core: *const durian_ffi::FbCore,
    f: unsafe extern "C" fn(*const durian_ffi::FbCore, *mut std::ffi::c_char, usize) -> usize,
) -> String {
    unsafe {
        let mut buf = [0 as std::ffi::c_char; 64];
        f(core, buf.as_mut_ptr(), buf.len());
        std::ffi::CStr::from_ptr(buf.as_ptr())
            .to_str()
            .unwrap()
            .to_owned()
    }
}

/// `create_files` over in-memory files, as the app passes them; returns the core (or the status)
/// and each file's read count.
unsafe fn neo_create_files(
    names: &[&str],
) -> (Result<*mut durian_ffi::FbCore, durian_ffi::FbStatus>, Vec<usize>) {
    let files: Vec<MemFile> = names
        .iter()
        .map(|n| MemFile {
            bytes: neo_file(n),
            reads: std::cell::Cell::new(0),
        })
        .collect();
    let cnames: Vec<std::ffi::CString> = names
        .iter()
        .map(|n| std::ffi::CString::new(*n).unwrap())
        .collect();
    let fb_files: Vec<durian_ffi::FbFile> = files
        .iter()
        .zip(&cnames)
        .map(|(f, n)| durian_ffi::FbFile {
            name: n.as_ptr(),
            size: f.bytes.len() as u64,
            ctx: f as *const MemFile as *mut std::ffi::c_void,
            read: Some(mem_read),
        })
        .collect();
    unsafe {
        let mut st = durian_ffi::FbStatus::ErrPanic;
        let core = durian_ffi::fb_durian_create_files(fb_files.as_ptr(), fb_files.len(), &mut st);
        let reads = files.iter().map(|f| f.reads.get()).collect();
        // v1.4: nothing is kept; the files and the array may go now.
        drop(fb_files);
        drop(files);
        (if core.is_null() { Err(st) } else { Ok(core) }, reads)
    }
}

#[test]
fn neo_hello_through_create() {
    let neo = neo_file("durian-hello.neo");
    unsafe {
        let mut st = durian_ffi::FbStatus::ErrPanic;
        let core = durian_ffi::fb_durian_create(neo.as_ptr(), neo.len(), null(), 0, &mut st);
        assert!(!core.is_null(), "{st:?}");
        let info = durian_ffi::fb_durian_info(core);
        assert_eq!(
            (
                info.width,
                info.height,
                info.fps_num,
                info.fps_den,
                info.sample_rate,
                info.ports
            ),
            (304, 224, 15_625, 264, 48_000, 2)
        );
        let d = durian_ffi::fb_durian_display(core);
        assert_eq!(
            (d.base_width, d.base_height, d.tv_par_num, d.tv_par_den, d.flags),
            (304, 224, 56, 57, durian_ffi::FB_DISPLAY_ASPECT_4_3)
        );
        assert_eq!(durian_ffi::fb_durian_sram_size(core), 67_584);
        assert_eq!(
            durian_string(core, durian_ffi::fb_durian_game_id),
            "neo-0999-eb6fa13e"
        );
        let (hash, w, h) = neo_frame(core);
        durian_ffi::fb_durian_destroy(core);
        eprintln!("durian-hello.neo after {NEO_HELLO_FRAMES} frames: {hash:#018x} ({w}x{h})");
        assert_eq!((w, h), (304, 224));
        assert_eq!(hash, NEO_HELLO_HASH, "got {hash:#018x}");
    }
}

#[test]
fn neo_hello_set_through_create_files() {
    unsafe {
        let (core, reads) = neo_create_files(&["durian-hello.zip"]);
        let core = core.unwrap();
        assert!(reads[0] > 0, "the zip came through the callback");
        assert_eq!(durian_string(core, durian_ffi::fb_durian_game_id), "durianhello");
        assert_eq!(durian_string(core, durian_ffi::fb_durian_title), "Durian Hello");
        let (hash, _, _) = neo_frame(core);
        durian_ffi::fb_durian_destroy(core);
        assert_eq!(hash, NEO_HELLO_HASH, "the set boots the same picture; got {hash:#018x}");
    }
}

#[test]
fn neo_clone_needs_its_parent() {
    unsafe {
        // The clone alone is refused: its parent isn't among the candidates.
        let (alone, _) = neo_create_files(&["durian-helloc.zip"]);
        assert_eq!(alone.err(), Some(durian_ffi::FbStatus::ErrRom));

        let (core, _) = neo_create_files(&["durian-helloc.zip", "durian-hello.zip"]);
        let core = core.unwrap();
        assert_eq!(durian_string(core, durian_ffi::fb_durian_game_id), "durianhelloc");
        let (hash, _, _) = neo_frame(core);
        durian_ffi::fb_durian_destroy(core);
        eprintln!("durian-helloc.zip after {NEO_HELLO_FRAMES} frames: {hash:#018x}");
        assert_eq!(hash, NEO_CLONE_HASH, "got {hash:#018x}");
    }
}

/// The core-less calls the Library uses: a zip's set name and the parent a clone needs.
#[test]
fn neo_set_and_parent_names() {
    let names = |name: &str| unsafe {
        let file = MemFile {
            bytes: neo_file(name),
            reads: std::cell::Cell::new(0),
        };
        let cname = std::ffi::CString::new(name).unwrap();
        let fb = durian_ffi::FbFile {
            name: cname.as_ptr(),
            size: file.bytes.len() as u64,
            ctx: &file as *const MemFile as *mut std::ffi::c_void,
            read: Some(mem_read),
        };
        let mut set = [0 as std::ffi::c_char; 64];
        let mut parent = [0 as std::ffi::c_char; 64];
        durian_ffi::fb_durian_set_name(&fb, set.as_mut_ptr(), set.len());
        durian_ffi::fb_durian_parent_set(&fb, parent.as_mut_ptr(), parent.len());
        let s = |b: &[std::ffi::c_char]| std::ffi::CStr::from_ptr(b.as_ptr()).to_str().unwrap().to_owned();
        (s(&set), s(&parent))
    };
    assert_eq!(names("durian-hello.zip"), ("durianhello".into(), "".into()));
    assert_eq!(names("durian-helloc.zip"), ("durianhelloc".into(), "durianhello".into()));
}

// Plum (Genesis / Mega Drive, CORE-ABI v1.3 with the 4:3 flag): plum's own MIT hello.md, the
// release asset plum-hello.md of v1.0.0. The hash is plum's golden (docs/ffi-v1.3.md, "The
// golden"), over the whole 320x224 frame.
pub const MD_HELLO_FRAMES: usize = 60;
pub const MD_HELLO_HASH: u64 = 0x01aa_248b_2266_abdd;
/// FNV-1a 64 of the vendored file's bytes (sha256 in test-roms/README.md).
const MD_HELLO_FILE_HASH: u64 = 0xdaf5_8b99_4f7d_3c49;

fn md_hello() -> Vec<u8> {
    let rom = std::fs::read(concat!(
        env!("CARGO_MANIFEST_DIR"),
        "/../../test-roms/md/plum-hello.md"
    ))
    .unwrap();
    assert_eq!(fnv1a64(&rom), MD_HELLO_FILE_HASH, "plum-hello.md changed");
    rom
}

#[test]
fn md_hello_framebuffer_hash() {
    let rom = md_hello();
    unsafe {
        let mut st = plum_ffi::FbStatus::ErrPanic;
        let core = plum_ffi::fb_plum_create(rom.as_ptr(), rom.len(), null(), 0, &mut st);
        assert!(!core.is_null(), "{st:?}");
        let info = plum_ffi::fb_plum_info(core);
        assert_eq!(
            (
                info.width,
                info.height,
                info.fps_num,
                info.fps_den,
                info.sample_rate,
                info.ports
            ),
            (320, 224, 3_579_545, 59_736, 48_000, 2)
        );
        let d = plum_ffi::fb_plum_display(core);
        assert_eq!(
            (
                d.base_width,
                d.base_height,
                d.max_width,
                d.max_height,
                d.tv_par_num,
                d.tv_par_den,
                d.flags
            ),
            (
                320,
                224,
                320,
                480,
                1,
                1,
                plum_ffi::FbDisplayFlags::DisplayVariableSize as u32 | plum_ffi::FB_DISPLAY_ASPECT_4_3
            )
        );
        assert_eq!(plum_ffi::fb_plum_sram_size(core), 0, "hello keeps no save");
        for _ in 0..MD_HELLO_FRAMES {
            assert_eq!(plum_ffi::fb_plum_run_frame(core), plum_ffi::FbStatus::Ok);
        }
        let (mut w, mut h) = (0u32, 0u32);
        plum_ffi::fb_plum_frame_size(core, &mut w, &mut h);
        let px =
            std::slice::from_raw_parts(plum_ffi::fb_plum_framebuffer(core), (w * h * 4) as usize);
        let hash = fnv1a64(px);
        plum_ffi::fb_plum_destroy(core);
        eprintln!("plum-hello.md after {MD_HELLO_FRAMES} frames: {hash:#018x} ({w}x{h})");
        assert_eq!((w, h), (320, 224));
        assert_eq!(hash, MD_HELLO_HASH, "got {hash:#018x}");
    }
}

/// CORE-ABI tests 3 and 4 for Plum, which the Swift CoreTests also run: about 48000 audio
/// frames per emulated second after a warm-up, and save, run, hash; load, run, the same hash.
#[test]
fn md_audio_rate_and_state_round_trip() {
    let rom = md_hello();
    unsafe {
        let mut st = plum_ffi::FbStatus::ErrPanic;
        let core = plum_ffi::fb_plum_create(rom.as_ptr(), rom.len(), null(), 0, &mut st);
        assert!(!core.is_null(), "{st:?}");

        let mut buf = vec![0i16; 1024 * 2];
        let (warm_up, frames) = (10, 120);
        let mut total = 0usize;
        for i in 0..warm_up + frames {
            assert_eq!(plum_ffi::fb_plum_run_frame(core), plum_ffi::FbStatus::Ok);
            loop {
                let n = plum_ffi::fb_plum_audio_read(core, buf.as_mut_ptr(), 1024);
                if i >= warm_up {
                    total += n;
                }
                if n < 1024 {
                    break;
                }
            }
        }
        let expected = 48_000.0 * frames as f64 * 59_736.0 / 3_579_545.0;
        eprintln!("plum audio: {total} frames, expected {expected:.0}");
        assert!((total as f64 - expected).abs() <= expected * 0.02);

        let hash_after = |core: *mut plum_ffi::FbCore| {
            for _ in 0..60 {
                assert_eq!(plum_ffi::fb_plum_run_frame(core), plum_ffi::FbStatus::Ok);
            }
            let (mut w, mut h) = (0u32, 0u32);
            plum_ffi::fb_plum_frame_size(core, &mut w, &mut h);
            fnv1a64(std::slice::from_raw_parts(
                plum_ffi::fb_plum_framebuffer(core),
                (w * h * 4) as usize,
            ))
        };
        let mut out: *mut u8 = std::ptr::null_mut();
        let mut len = 0usize;
        assert_eq!(
            plum_ffi::fb_plum_state_save(core, &mut out, &mut len),
            plum_ffi::FbStatus::Ok
        );
        let state = std::slice::from_raw_parts(out, len).to_vec();
        plum_ffi::fb_plum_buffer_free(out, len);
        let first = hash_after(core);
        assert_eq!(
            plum_ffi::fb_plum_state_load(core, state.as_ptr(), state.len()),
            plum_ffi::FbStatus::Ok
        );
        assert_eq!(
            hash_after(core),
            first,
            "a loaded state replays the same frames"
        );
        plum_ffi::fb_plum_destroy(core);
    }
}

// Kumquat (PSP, CORE-ABI v1.6): kumquat's own MIT test programs (tests/roms/bin at v1.0.0).
// hello.pbp after 60 frames is the frozen golden (docs/ffi-v1.6.md), with its game_id: its
// PARAM.SFO carries pspsdk's default DISC_ID, so the id is the executable's hash. stick.pbp makes
// a save through sceUtilitySavedata on the memory stick.
pub const PSP_HELLO_FRAMES: usize = 60;
pub const PSP_HELLO_HASH: u64 = 0x4ffb_41d1_7f97_02b5;
pub const PSP_HELLO_GAME_ID: &str = "psp-06494e2a2f2d5d8a";

fn psp_file(name: &str) -> Vec<u8> {
    std::fs::read(format!(
        "{}/../../test-roms/psp/{name}",
        env!("CARGO_MANIFEST_DIR")
    ))
    .unwrap()
}

fn psp_create(rom: &[u8]) -> *mut kumquat_ffi::FbCore {
    unsafe {
        let mut st = kumquat_ffi::FbStatus::ErrPanic;
        let core = kumquat_ffi::fb_kumquat_create(rom.as_ptr(), rom.len(), null(), 0, &mut st);
        assert!(!core.is_null(), "{st:?}");
        core
    }
}

/// An snprintf-style string call, read whole.
fn psp_string(call: impl Fn(*mut std::ffi::c_char, usize) -> usize) -> String {
    let n = call(std::ptr::null_mut(), 0);
    let mut buf = vec![0u8; n + 1];
    assert_eq!(call(buf.as_mut_ptr().cast(), buf.len()), n);
    String::from_utf8(buf[..n].to_vec()).unwrap()
}

#[test]
fn psp_hello_framebuffer_hash() {
    let core = psp_create(&psp_file("kumquat-hello.pbp"));
    unsafe {
        assert_eq!(kumquat_ffi::fb_kumquat_abi_minor(), 6);
        let info = kumquat_ffi::fb_kumquat_info(core);
        assert_eq!(
            (
                info.width,
                info.height,
                info.fps_num,
                info.fps_den,
                info.sample_rate,
                info.ports
            ),
            (480, 272, 2997, 50, 48000, 1)
        );
        let d = kumquat_ffi::fb_kumquat_display(core);
        assert_eq!((d.tv_par_num, d.tv_par_den, d.flags), (1, 1, 0));
        assert_eq!(
            kumquat_ffi::fb_kumquat_sram_size(core),
            0,
            "saves live on the stick"
        );
        for _ in 0..PSP_HELLO_FRAMES {
            assert_eq!(
                kumquat_ffi::fb_kumquat_run_frame(core),
                kumquat_ffi::FbStatus::Ok
            );
        }
        let px =
            std::slice::from_raw_parts(kumquat_ffi::fb_kumquat_framebuffer(core), 480 * 272 * 4);
        let hash = fnv1a64(px);
        let id = psp_string(|p, n| kumquat_ffi::fb_kumquat_game_id(core, p, n));
        let title = psp_string(|p, n| kumquat_ffi::fb_kumquat_title(core, p, n));
        kumquat_ffi::fb_kumquat_destroy(core);
        eprintln!(
            "kumquat-hello.pbp after {PSP_HELLO_FRAMES} frames: {hash:#018x}, {id}, {title:?}"
        );
        assert_eq!(hash, PSP_HELLO_HASH, "got {hash:#018x}");
        assert_eq!(id, PSP_HELLO_GAME_ID);
        assert_eq!(title, "Kumquat hello");
    }
}

struct PspMem(Vec<u8>);

unsafe extern "C" fn psp_mem_read(
    ctx: *mut std::ffi::c_void,
    offset: u64,
    buf: *mut u8,
    len: usize,
) -> i64 {
    let file = unsafe { &*(ctx as *const PspMem) };
    let start = (offset as usize).min(file.0.len());
    let n = len.min(file.0.len() - start);
    unsafe { std::ptr::copy_nonoverlapping(file.0.as_ptr().add(start), buf, n) };
    n as i64
}

/// What the app's Library does: the core-less probe on the file, through the read callback.
#[test]
fn psp_probe_matches_the_running_game() {
    let mem = PspMem(psp_file("kumquat-hello.pbp"));
    let name = std::ffi::CString::new("kumquat-hello.pbp").unwrap();
    let file = kumquat_ffi::FbFile {
        name: name.as_ptr(),
        size: mem.0.len() as u64,
        ctx: &mem as *const PspMem as *mut std::ffi::c_void,
        read: Some(psp_mem_read),
    };
    unsafe {
        let mut encrypted = true;
        let mut id = [0u8; 33];
        let mut title = [0u8; 128];
        assert_eq!(
            kumquat_ffi::fb_kumquat_probe(
                &file,
                id.as_mut_ptr().cast(),
                id.len(),
                title.as_mut_ptr().cast(),
                title.len(),
                &mut encrypted
            ),
            kumquat_ffi::FbStatus::Ok
        );
        let id = std::ffi::CStr::from_bytes_until_nul(&id)
            .unwrap()
            .to_str()
            .unwrap();
        let title = std::ffi::CStr::from_bytes_until_nul(&title)
            .unwrap()
            .to_str()
            .unwrap();
        assert_eq!(
            (id, title, encrypted),
            (PSP_HELLO_GAME_ID, "Kumquat hello", false)
        );

        // Garbage is refused, without a crash.
        let junk = PspMem(vec![0u8; 4096]);
        let file = kumquat_ffi::FbFile {
            ctx: &junk as *const PspMem as *mut std::ffi::c_void,
            size: 4096,
            ..file
        };
        let st = kumquat_ffi::fb_kumquat_probe(
            &file,
            std::ptr::null_mut(),
            0,
            std::ptr::null_mut(),
            0,
            std::ptr::null_mut(),
        );
        assert_eq!(st, kumquat_ffi::FbStatus::ErrRom);
    }
}

/// CORE-ABI tests 3 and 4 for Kumquat, which the Swift CoreTests also run: 48 kHz audio paced by
/// emulated time, and save, run, hash; load, run, the same hash.
#[test]
fn psp_audio_rate_and_state_round_trip() {
    let core = psp_create(&psp_file("kumquat-hello.pbp"));
    unsafe {
        let mut buf = vec![0i16; 1024 * 2];
        let (warm_up, frames) = (10, 120);
        let mut total = 0usize;
        for i in 0..warm_up + frames {
            assert_eq!(
                kumquat_ffi::fb_kumquat_run_frame(core),
                kumquat_ffi::FbStatus::Ok
            );
            loop {
                let n = kumquat_ffi::fb_kumquat_audio_read(core, buf.as_mut_ptr(), 1024);
                if i >= warm_up {
                    total += n;
                }
                if n < 1024 {
                    break;
                }
            }
        }
        let expected = 48_000.0 * frames as f64 * 50.0 / 2997.0;
        eprintln!("kumquat audio: {total} frames, expected {expected:.0}");
        assert!((total as f64 - expected).abs() <= expected * 0.02);

        let hash_after = |core: *mut kumquat_ffi::FbCore| {
            for _ in 0..60 {
                assert_eq!(
                    kumquat_ffi::fb_kumquat_run_frame(core),
                    kumquat_ffi::FbStatus::Ok
                );
            }
            fnv1a64(std::slice::from_raw_parts(
                kumquat_ffi::fb_kumquat_framebuffer(core),
                480 * 272 * 4,
            ))
        };
        let mut out: *mut u8 = std::ptr::null_mut();
        let mut len = 0usize;
        assert_eq!(
            kumquat_ffi::fb_kumquat_state_save(core, &mut out, &mut len),
            kumquat_ffi::FbStatus::Ok
        );
        let state = std::slice::from_raw_parts(out, len).to_vec();
        kumquat_ffi::fb_kumquat_buffer_free(out, len);
        let first = hash_after(core);
        assert_eq!(
            kumquat_ffi::fb_kumquat_state_load(core, state.as_ptr(), state.len()),
            kumquat_ffi::FbStatus::Ok
        );
        assert_eq!(
            hash_after(core),
            first,
            "a loaded state replays the same frames"
        );
        // Garbage is refused and changes nothing.
        let junk = [0u8; 64];
        assert_eq!(
            kumquat_ffi::fb_kumquat_state_load(core, junk.as_ptr(), junk.len()),
            kumquat_ffi::FbStatus::ErrState
        );
        kumquat_ffi::fb_kumquat_destroy(core);
    }
}

/// The memory stick as the app sets it: a folder before the first frame, and stick.pbp's save
/// lands in it, counted by memstick_writes. A folder that doesn't exist is refused.
#[test]
fn psp_stick_save_lands_in_the_folder() {
    let dir = std::env::temp_dir().join(format!("fbcore-psp-stick-{}", std::process::id()));
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(&dir).unwrap();
    let core = psp_create(&psp_file("kumquat-stick.pbp"));
    unsafe {
        let missing = std::ffi::CString::new(dir.join("missing").to_str().unwrap()).unwrap();
        assert_eq!(
            kumquat_ffi::fb_kumquat_set_memstick(core, missing.as_ptr()),
            kumquat_ffi::FbStatus::ErrArg
        );
        let path = std::ffi::CString::new(dir.to_str().unwrap()).unwrap();
        assert_eq!(
            kumquat_ffi::fb_kumquat_set_memstick(core, path.as_ptr()),
            kumquat_ffi::FbStatus::Ok
        );
        assert_eq!(kumquat_ffi::fb_kumquat_memstick_writes(core), 0);
        for _ in 0..120 {
            assert_eq!(
                kumquat_ffi::fb_kumquat_run_frame(core),
                kumquat_ffi::FbStatus::Ok
            );
        }
        let writes = kumquat_ffi::fb_kumquat_memstick_writes(core);
        kumquat_ffi::fb_kumquat_destroy(core);
        eprintln!("kumquat-stick.pbp: {writes} stick writes");
        assert_eq!(writes, 8);
    }
    assert!(dir.join("PSP/SAVEDATA/KQST00001SLOT0/PARAM.SFO").is_file());
    let _ = std::fs::remove_dir_all(&dir);
}

// Starfruit (Nintendo 64, CORE-ABI v1.5): starfruit's own MIT hello.z64 (tests/roms/bin at
// v1.0.0, the release asset starfruit-hello.z64), built with libdragon. After 60 frames with no
// input and the default Expansion Pak it is the frozen golden (docs/ffi-v1.5.md). Its header has a
// blank game code and zero CRCs, so its game_id is the FNV-1a 64 of the whole big-endian image
// (rule (c)): the same number as the file hash below.
pub const N64_HELLO_FRAMES: usize = 60;
pub const N64_HELLO_HASH: u64 = 0xd48b_2152_7211_f159;
pub const N64_HELLO_GAME_ID: &str = "n64-2db94bd5470db650";
/// FNV-1a 64 of the vendored file's bytes (sha256 in test-roms/README.md).
const N64_HELLO_FILE_HASH: u64 = 0x2db9_4bd5_470d_b650;

fn n64_hello() -> Vec<u8> {
    let rom = std::fs::read(concat!(
        env!("CARGO_MANIFEST_DIR"),
        "/../../test-roms/n64/starfruit-hello.z64"
    ))
    .unwrap();
    assert_eq!(fnv1a64(&rom), N64_HELLO_FILE_HASH, "starfruit-hello.z64 changed");
    rom
}

/// The image in the other two byte orders: `.v64` swaps each 16-bit pair, `.n64` reverses each
/// 32-bit word (CORE-ABI v1.5: the core reads the order from the first word).
fn n64_reordered(z64: &[u8], ext: &str) -> Vec<u8> {
    match ext {
        "v64" => z64.chunks(2).flat_map(|c| [c[1], c[0]]).collect(),
        "n64" => z64.chunks(4).flat_map(|c| [c[3], c[2], c[1], c[0]]).collect(),
        _ => z64.to_vec(),
    }
}

fn n64_create(rom: &[u8]) -> *mut starfruit_ffi::FbCore {
    unsafe {
        let mut st = starfruit_ffi::FbStatus::ErrPanic;
        let core = starfruit_ffi::fb_starfruit_create(rom.as_ptr(), rom.len(), null(), 0, &mut st);
        assert!(!core.is_null(), "{st:?}");
        core
    }
}

fn n64_game_id(core: *const starfruit_ffi::FbCore) -> String {
    unsafe {
        let n = starfruit_ffi::fb_starfruit_game_id(core, std::ptr::null_mut(), 0);
        let mut buf = vec![0u8; n + 1];
        starfruit_ffi::fb_starfruit_game_id(core, buf.as_mut_ptr().cast(), buf.len());
        buf.truncate(n);
        String::from_utf8(buf).unwrap()
    }
}

fn n64_frame_hash(core: *mut starfruit_ffi::FbCore, frames: usize) -> (u64, u32, u32) {
    unsafe {
        for _ in 0..frames {
            assert_eq!(
                starfruit_ffi::fb_starfruit_run_frame(core),
                starfruit_ffi::FbStatus::Ok
            );
        }
        let (mut w, mut h) = (0u32, 0u32);
        starfruit_ffi::fb_starfruit_frame_size(core, &mut w, &mut h);
        let px = std::slice::from_raw_parts(
            starfruit_ffi::fb_starfruit_framebuffer(core),
            (w * h * 4) as usize,
        );
        (fnv1a64(px), w, h)
    }
}

#[test]
fn n64_hello_framebuffer_hash() {
    let rom = n64_hello();
    let core = n64_create(&rom);
    unsafe {
        let info = starfruit_ffi::fb_starfruit_info(core);
        assert_eq!(
            (
                info.width,
                info.height,
                info.fps_num,
                info.fps_den,
                info.sample_rate,
                info.ports
            ),
            (320, 240, 2_863_636, 47_775, 48_000, 4)
        );
        let d = starfruit_ffi::fb_starfruit_display(core);
        assert_eq!(
            (
                d.base_width,
                d.base_height,
                d.max_width,
                d.max_height,
                d.tv_par_num,
                d.tv_par_den,
                d.flags
            ),
            (
                320,
                240,
                640,
                576,
                1,
                1,
                starfruit_ffi::FbDisplayFlags::DisplayVariableSize as u32
                    | starfruit_ffi::FB_DISPLAY_ASPECT_4_3
            )
        );
        assert!(starfruit_ffi::fb_starfruit_pad_analog(core, 0), "port 0 is plugged in");
        assert!(!starfruit_ffi::fb_starfruit_pad_analog(core, 1), "ports 1-3 start unplugged");
    }
    assert_eq!(n64_game_id(core), N64_HELLO_GAME_ID);
    let (hash, w, h) = n64_frame_hash(core, N64_HELLO_FRAMES);
    unsafe { starfruit_ffi::fb_starfruit_destroy(core) };
    eprintln!("starfruit-hello.z64 after {N64_HELLO_FRAMES} frames: {hash:#018x} ({w}x{h})");
    assert_eq!((w, h), (320, 237));
    assert_eq!(hash, N64_HELLO_HASH, "got {hash:#018x}");
}

/// The app keys saves and states on the game_id and names the files by it, so a `.v64` or `.n64`
/// of the same cartridge must give the same id (and play the same frames).
#[test]
fn n64_byte_orders_share_the_game_id_and_the_golden() {
    let rom = n64_hello();
    for ext in ["v64", "n64"] {
        let core = n64_create(&n64_reordered(&rom, ext));
        assert_eq!(n64_game_id(core), N64_HELLO_GAME_ID, "{ext}");
        let (hash, _, _) = n64_frame_hash(core, N64_HELLO_FRAMES);
        unsafe { starfruit_ffi::fb_starfruit_destroy(core) };
        assert_eq!(hash, N64_HELLO_HASH, "{ext}: got {hash:#018x}");
    }
}

/// CORE-ABI tests 3 and 4 for Starfruit, which the Swift CoreTests also run: 48000 audio frames
/// per emulated second, and save, run, hash; load, run, the same hash.
#[test]
fn n64_audio_rate_and_state_round_trip() {
    let rom = n64_hello();
    let core = n64_create(&rom);
    unsafe {
        let mut buf = vec![0i16; 1024 * 2];
        let (warm_up, frames) = (10, 120);
        let mut total = 0usize;
        for i in 0..warm_up + frames {
            assert_eq!(
                starfruit_ffi::fb_starfruit_run_frame(core),
                starfruit_ffi::FbStatus::Ok
            );
            loop {
                let n = starfruit_ffi::fb_starfruit_audio_read(core, buf.as_mut_ptr(), 1024);
                if i >= warm_up {
                    total += n;
                }
                if n < 1024 {
                    break;
                }
            }
        }
        let expected = 48_000.0 * frames as f64 * 47_775.0 / 2_863_636.0;
        eprintln!("starfruit audio: {total} frames, expected {expected:.0}");
        assert!((total as f64 - expected).abs() <= expected * 0.02);

        let mut out: *mut u8 = std::ptr::null_mut();
        let mut len = 0usize;
        assert_eq!(
            starfruit_ffi::fb_starfruit_state_save(core, &mut out, &mut len),
            starfruit_ffi::FbStatus::Ok
        );
        let state = std::slice::from_raw_parts(out, len).to_vec();
        starfruit_ffi::fb_starfruit_buffer_free(out, len);
        eprintln!("starfruit state: {len} bytes");
        let first = n64_frame_hash(core, 60);
        assert_eq!(
            starfruit_ffi::fb_starfruit_state_load(core, state.as_ptr(), state.len()),
            starfruit_ffi::FbStatus::Ok
        );
        assert_eq!(
            n64_frame_hash(core, 60),
            first,
            "a loaded state replays the same frames"
        );
        starfruit_ffi::fb_starfruit_destroy(core);
    }
}

/// The Controller Pak as the app uses it (CORE-ABI v1.5 `card_*`, slot = port): 32 KiB addressed
/// whether or not a pak is plugged in, so the `.mpk` is restored right after create and read
/// back unchanged; the pak choice through set_pak keeps it. hello never touches a save chip.
#[test]
fn n64_controller_pak_round_trip() {
    let rom = n64_hello();
    let core = n64_create(&rom);
    unsafe {
        assert_eq!(starfruit_ffi::fb_starfruit_card_size(core, 0), 32768);
        let mpk: Vec<u8> = (0..32768u32).map(|i| (i * 7 + 3) as u8).collect();
        assert_eq!(
            starfruit_ffi::fb_starfruit_card_write(core, 0, mpk.as_ptr(), mpk.len()),
            starfruit_ffi::FbStatus::Ok
        );
        starfruit_ffi::fb_starfruit_set_pak(core, 0, 1);
        let _ = n64_frame_hash(core, 10);
        // A Rumble Pak in its place and back: the Controller Pak's bytes survive (rule (a)).
        starfruit_ffi::fb_starfruit_set_pak(core, 0, 2);
        starfruit_ffi::fb_starfruit_set_pak(core, 0, 1);
        let mut back = vec![0u8; 32768];
        assert_eq!(
            starfruit_ffi::fb_starfruit_card_read(core, 0, back.as_mut_ptr(), back.len()),
            32768
        );
        assert_eq!(back, mpk);
        let mut motor = [9u8; 2];
        starfruit_ffi::fb_starfruit_rumble(core, 0, motor.as_mut_ptr());
        assert_eq!(motor, [0, 0], "no motor without a Rumble Pak running");
        assert_eq!(starfruit_ffi::fb_starfruit_sram_size(core), 0, "hello keeps no save");
        starfruit_ffi::fb_starfruit_destroy(core);
    }
}
