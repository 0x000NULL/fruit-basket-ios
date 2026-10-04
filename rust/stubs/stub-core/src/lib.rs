//! A fake core for the stand-in `gba-ffi` / `nes-ffi` crates, so fbcore and the app build and run
//! before the real FFI crates land. It honours the CORE-ABI shapes (sizes, rates, ports, NULL
//! handling, state round trips) but emulates nothing: the picture is a test pattern that moves
//! with the frame count and the input mask, and the audio is silence at 48 kHz.

const STATE_MAGIC: &[u8; 4] = b"FBST";
const AUDIO_CAP_FRAMES: usize = 48_000 / 5; // ~200 ms, as CORE-ABI says

pub struct StubCore {
    pub width: u32,
    pub height: u32,
    pub fps_num: u32,
    pub fps_den: u32,
    pub ports: u32,
    seed: u32,
    frame: u64,
    input: [u32; 2],
    rgba: Vec<u8>,
    audio_owed: u64, // in units of 1/fps_num frames
    audio_pending: usize,
    sram: Vec<u8>,
    sram_dirty: bool,
}

pub enum CreateError {
    Arg,
    Rom,
}

impl StubCore {
    pub fn new(
        rom: &[u8],
        width: u32,
        height: u32,
        fps: (u32, u32),
        ports: u32,
        sram_len: usize,
    ) -> Result<Self, CreateError> {
        if rom.is_empty() {
            return Err(CreateError::Arg);
        }
        if rom.len() < 16 {
            return Err(CreateError::Rom);
        }
        let seed = rom.iter().fold(0x811c_9dc5u32, |h, &b| (h ^ b as u32).wrapping_mul(0x0100_0193));
        let mut core = StubCore {
            width,
            height,
            fps_num: fps.0,
            fps_den: fps.1,
            ports,
            seed,
            frame: 0,
            input: [0; 2],
            rgba: vec![0; (width * height * 4) as usize],
            audio_owed: 0,
            audio_pending: 0,
            sram: vec![0xFF; sram_len],
            sram_dirty: false,
        };
        core.draw();
        Ok(core)
    }

    pub fn reset(&mut self) {
        self.frame = 0;
        self.audio_owed = 0;
        self.audio_pending = 0;
        self.draw();
    }

    pub fn run_frame(&mut self) {
        self.frame += 1;
        // 48000 * fps_den / fps_num frames of audio per video frame, carried exactly.
        self.audio_owed += 48_000 * self.fps_den as u64;
        let whole = (self.audio_owed / self.fps_num as u64) as usize;
        self.audio_owed %= self.fps_num as u64;
        self.audio_pending = (self.audio_pending + whole).min(AUDIO_CAP_FRAMES);
        if !self.sram.is_empty() && self.input[0] & 0b1000 != 0 {
            // Start pressed: pretend the game wrote its save.
            self.sram[0] = self.frame as u8;
            self.sram_dirty = true;
        }
        self.draw();
    }

    fn draw(&mut self) {
        let (w, h) = (self.width as usize, self.height as usize);
        let t = self.frame as usize;
        let tint = self.seed as usize ^ self.input[0] as usize;
        for y in 0..h {
            for x in 0..w {
                let i = (y * w + x) * 4;
                let checker = ((x + t) / 8 + y / 8).is_multiple_of(2);
                self.rgba[i] = if checker { 0xF4 } else { (tint & 0xFF) as u8 };
                self.rgba[i + 1] = if checker { 0xEF } else { (x * 255 / w) as u8 };
                self.rgba[i + 2] = if checker { 0xE3 } else { (y * 255 / h) as u8 };
                self.rgba[i + 3] = 0xFF;
            }
        }
    }

    pub fn framebuffer(&self) -> &[u8] {
        &self.rgba
    }

    pub fn audio_read(&mut self, out: &mut [i16]) -> usize {
        let n = self.audio_pending.min(out.len() / 2);
        out[..n * 2].fill(0);
        self.audio_pending -= n;
        n
    }

    pub fn set_input(&mut self, port: u32, mask: u32) {
        if port < self.ports.min(2) {
            self.input[port as usize] = mask & 0x3FF;
        }
    }

    pub fn sram_size(&self) -> usize {
        self.sram.len()
    }

    pub fn sram_read(&mut self, out: &mut [u8]) -> usize {
        let n = out.len().min(self.sram.len());
        out[..n].copy_from_slice(&self.sram[..n]);
        self.sram_dirty = false;
        n
    }

    pub fn sram_write(&mut self, data: &[u8]) -> bool {
        if self.sram.is_empty() || data.len() != self.sram.len() {
            return false;
        }
        self.sram.copy_from_slice(data);
        true
    }

    pub fn sram_dirty(&self) -> bool {
        self.sram_dirty
    }

    pub fn state_save(&self, tag: u8) -> Vec<u8> {
        let mut v = Vec::with_capacity(4 + 1 + 4 + 8);
        v.extend_from_slice(STATE_MAGIC);
        v.push(tag);
        v.extend_from_slice(&self.seed.to_le_bytes());
        v.extend_from_slice(&self.frame.to_le_bytes());
        v
    }

    pub fn state_load(&mut self, tag: u8, data: &[u8]) -> bool {
        if data.len() != 17 || &data[..4] != STATE_MAGIC || data[4] != tag {
            return false;
        }
        if u32::from_le_bytes(data[5..9].try_into().unwrap()) != self.seed {
            return false;
        }
        self.frame = u64::from_le_bytes(data[9..17].try_into().unwrap());
        self.draw();
        true
    }
}

/// Hands a Vec to C as (ptr, len); `free_boxed` takes it back.
pub fn into_raw(v: Vec<u8>) -> (*mut u8, usize) {
    let b = v.into_boxed_slice();
    let len = b.len();
    (Box::into_raw(b) as *mut u8, len)
}

/// # Safety
/// `ptr`/`len` must come from [`into_raw`] and not have been freed already.
pub unsafe fn free_boxed(ptr: *mut u8, len: usize) {
    if !ptr.is_null() {
        drop(unsafe { Box::from_raw(std::ptr::slice_from_raw_parts_mut(ptr, len)) });
    }
}
