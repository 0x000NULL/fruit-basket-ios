# Fruit Basket for iOS

One iOS app with the Fruit Basket emulators built in: Strawberry (Game Boy Advance) and Crabapple
(NES / Famicom). SwiftUI screens styled from the Fruit Basket mobile mockups, a Metal view for the
game picture, and the Rust cores linked in-process behind a C ABI. No PS2 for now.

Status: planning. See [docs/PLAN.md](docs/PLAN.md) for the architecture, work split and
milestones, and [docs/exploration/](docs/exploration/) for the read-only survey of the cores, the
shared crates, the launcher and the mockups it was based on.

Design input: [design/fruit-basket-mobile.zip](design/fruit-basket-mobile.zip) (26 phone mockups, 390×844 / 844×390).

Builds need macOS and Xcode; CI runs on the self-hosted Mac runner.
