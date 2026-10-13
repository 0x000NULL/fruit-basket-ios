# Test ROMs

Free test ROMs that the Rust and XCTest suites run. No commercial ROMs, ever.

| File | From | Licence |
|---|---|---|
| `gba/hello.gba` (+ `hello.asm`) | [jsmolka/gba-tests](https://github.com/jsmolka/gba-tests) `ppu/hello`, commit a7113b6 | MIT (`gba/LICENSE-gba-tests`) |
| `nes/AccuracyCoin.nes` | [100thCoin/AccuracyCoin](https://github.com/100thCoin/AccuracyCoin), commit 673ef55 | MIT (`nes/LICENSE-AccuracyCoin`) |
| `gb/dmg-acid2.gb` | [mattcurrie/dmg-acid2](https://github.com/mattcurrie/dmg-acid2) v1.0 (source at 8a98ce7) | MIT, © 2020 Matt Currie (`gb/LICENSE-acid2`) |
| `gb/cgb-acid2.gbc` | [mattcurrie/cgb-acid2](https://github.com/mattcurrie/cgb-acid2) v1.1 (source at 04c6ca4) | MIT, © 2020 Matt Currie (`gb/LICENSE-acid2`) |
| `snes/hdma-2100-glitch-2ch-0a.sfc` | [undisbeliever/snes-test-roms](https://github.com/undisbeliever/snes-test-roms) INIDISP tests, via the [higan/snes-test-roms](https://gitlab.com/higan/snes-test-roms) mirror (`undisbeliever-inidisp/`, commit 26e8aa9). One of the variants that does not glitch on hardware, so the picture is fixed: "OBJ" over a brick BG | MIT, © 2019 Marcus Rowe (`snes/LICENSE-undisbeliever`) |
| `nds/pear-hello.nds` | Pear's own test ROM `tests/roms/hello` (`hello.nds`, renamed here so its Library title doesn't clash with `hello.gba`) ([0x000NULL/pear](https://github.com/0x000NULL/pear), byte-identical at tags v0.1.1 and v0.2.0), built with BlocksDS v1.24.0 and the Maxmod ARM7 core. Text consoles on both screens and a frame counter on the top one, so the golden depends on the exact frame count (60) | MIT, © 2026 Ethan Aldrich (`nds/LICENSE-pear`); `nds/NOTICE` is pear's `tests/roms/NOTICE` (also `hello.nds.NOTICE.txt` on pear's releases), listing the libraries inside the binary |
| `ps1/fig-hello.exe` | Fig's own test program `tests/roms/hello` ([0x000NULL/fig](https://github.com/0x000NULL/fig)), the release asset `hello.exe` of tag v0.1.0, renamed here so its Library title doesn't clash with `hello.gba`. sha256 `d1884142e58b63df5ce8b0b7e9f4fe074a067f7ad91f688cb42f904af1838b4e` | MIT, © 2026 Ethan Aldrich (`ps1/LICENSE-fig`); links libpsn00b (MPL-2.0), see `ps1/fig-test-disc.NOTICE.txt` |
| `ps1/fig-test-disc/` (`fig-test-disc.cue`, `.track1.bin`, `.track2.bin`) | Fig's test disc, release assets of tag v0.1.0, built by `fig-make-test-disc` from the same `hello.exe`: track 1 an ISO9660 data track (SYSTEM.CNF, HELLO.EXE), track 2 five seconds of a 441 Hz tone. sha256: cue `0fdfc2e36e18bdae80906e8cba24bdecff37a8b05a53c2c01cbe5b1293c5c242`, track 1 `c25e1a1ecd403cc0f1b142dfc4c485418bc56e6bfb9527215c6c6b6a5fd321b8`, track 2 `3a1d1a712de3ce2f1273e4f4c15afc172bbd3c2093306ae2c0df2983e77ccd12`. The cue and the notice keep their CRLF bytes (`.gitattributes`) | MIT (`ps1/LICENSE-fig`); `ps1/fig-test-disc.NOTICE.txt` (sha256 `0f9b87d2f7438ae519efbdf885f200f377c4cf562bb01775d4d65855d5f0302a`). No Sony software or data |
| `a26/coconut-hello.a26` | Coconut's own test ROM `tests/roms/hello` ([0x000NULL/coconut](https://github.com/0x000NULL/coconut)), the release asset `hello.a26` of tag v1.0.0, assembled with dasm 2.20.14.1, renamed here so its Library title doesn't clash with `hello.gba`. 4 KiB. sha256 `55765c959e278dfb25dd4d2f65644d395660eef2e4f6d013cbe49bf3b4a53a46` | MIT, © 2026 Ethan Aldrich (`a26/LICENSE-coconut`); `a26/coconut-hello.NOTICE.txt` is the release's `hello.a26.NOTICE.txt` (no third-party code or data) |

The golden framebuffer hashes (FNV-1a 64 over the RGBA8888 bytes after N frames) live in
`rust/fbcore/tests/golden.rs` and `Tests/FruitBasketTests/CoreTests.swift`, and the two must
stay equal.
