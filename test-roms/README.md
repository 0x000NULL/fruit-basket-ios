# Test ROMs

Free test ROMs that the Rust and XCTest suites run. No commercial ROMs, ever.

| File | From | Licence |
|---|---|---|
| `gba/hello.gba` (+ `hello.asm`) | [jsmolka/gba-tests](https://github.com/jsmolka/gba-tests) `ppu/hello`, commit a7113b6 | MIT (`gba/LICENSE-gba-tests`) |
| `nes/AccuracyCoin.nes` | [100thCoin/AccuracyCoin](https://github.com/100thCoin/AccuracyCoin), commit 673ef55 | MIT (`nes/LICENSE-AccuracyCoin`) |
| `gb/dmg-acid2.gb` | [mattcurrie/dmg-acid2](https://github.com/mattcurrie/dmg-acid2) v1.0 (source at 8a98ce7) | MIT, © 2020 Matt Currie (`gb/LICENSE-acid2`) |
| `gb/cgb-acid2.gbc` | [mattcurrie/cgb-acid2](https://github.com/mattcurrie/cgb-acid2) v1.1 (source at 04c6ca4) | MIT, © 2020 Matt Currie (`gb/LICENSE-acid2`) |

The golden framebuffer hashes (FNV-1a 64 over the RGBA8888 bytes after N frames) live in
`rust/fbcore/tests/golden.rs` and `Tests/FruitBasketTests/CoreTests.swift`, and the two must
stay equal.
