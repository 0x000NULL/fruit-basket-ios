# Where the files in licences/extra came from

Each folder holds the upstream licence files of a crate whose published package carries none
(or, for `fbcore` and `rust-std`, of an entry Cargo cannot see). Fetched 2026-10-16, the same
files fruit-basket-android carries.

| Folder | Files | Upstream |
|---|---|---|
| `chd` | `LICENSE.md` (BSD-3-Clause) | https://github.com/SnowflakePowered/chd-rs/blob/master/LICENSE.md |
| `rust-std` | `LICENSE-MIT`, `LICENSE-APACHE` | https://github.com/rust-lang/rust (master) |
| `fbcore` | `LICENSE` (MIT) | Fruit Basket's own licence, as in the launcher repo |

`rusty_h264-common` borrows the files of `rusty_h264-decoder` (the same upstream repo) through
`same-as` in `licences/notes.toml`.
