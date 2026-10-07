# Test ROMs

Free test ROMs that the Rust and XCTest suites run. No commercial ROMs, ever.

| File | From | Licence |
|---|---|---|
| `gba/hello.gba` (+ `hello.asm`) | [jsmolka/gba-tests](https://github.com/jsmolka/gba-tests) `ppu/hello`, commit a7113b6 | MIT (`gba/LICENSE-gba-tests`) |
| `nes/AccuracyCoin.nes` | [100thCoin/AccuracyCoin](https://github.com/100thCoin/AccuracyCoin), commit 673ef55 | MIT (`nes/LICENSE-AccuracyCoin`) |
| `gb/dmg-acid2.gb` | [mattcurrie/dmg-acid2](https://github.com/mattcurrie/dmg-acid2) v1.0 (source at 8a98ce7) | MIT, © 2020 Matt Currie (`gb/LICENSE-acid2`) |
| `gb/cgb-acid2.gbc` | [mattcurrie/cgb-acid2](https://github.com/mattcurrie/cgb-acid2) v1.1 (source at 04c6ca4) | MIT, © 2020 Matt Currie (`gb/LICENSE-acid2`) |
| `snes/hdma-2100-glitch-2ch-0a.sfc` | [undisbeliever/snes-test-roms](https://github.com/undisbeliever/snes-test-roms) INIDISP tests, via the [higan/snes-test-roms](https://gitlab.com/higan/snes-test-roms) mirror (`undisbeliever-inidisp/`, commit 26e8aa9). One of the variants that does not glitch on hardware, so the picture is fixed: "OBJ" over a brick BG | MIT, © 2019 Marcus Rowe (`snes/LICENSE-undisbeliever`) |
| `nds/pear-hello.nds` | Pear's own test ROM `tests/roms/hello` (`hello.nds`, renamed here so its Library title doesn't clash with `hello.gba`) ([0x000NULL/pear](https://github.com/0x000NULL/pear), tag v0.1.1), built with BlocksDS v1.24.0 and its default ARM7 core. Text consoles on both screens and a frame counter on the top one, so the golden depends on the exact frame count (60) | MIT, © 2026 Ethan Aldrich (`nds/LICENSE-pear`); the BlocksDS libraries inside the binary are listed in `nds/NOTICE` |

The golden framebuffer hashes (FNV-1a 64 over the RGBA8888 bytes after N frames) live in
`rust/fbcore/tests/golden.rs` and `Tests/FruitBasketTests/CoreTests.swift`, and the two must
stay equal.
