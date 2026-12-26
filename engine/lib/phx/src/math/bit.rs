pub struct Bit;

#[luajit_ffi_gen::luajit_ffi]
impl Bit {
    // ----------------------
    // 64-bit operations
    // ----------------------
    pub fn and64(x: u64, y: u64) -> u64 {
        x & y
    }
    pub fn or64(x: u64, y: u64) -> u64 {
        x | y
    }
    pub fn not64(x: u64) -> u64 {
        !x
    }
    pub fn has64(x: u64, y: u64) -> bool {
        x & y == y
    }
    pub fn has_any64(x: u64, y: u64) -> bool {
        x & y != 0
    }
    pub fn bitmask64(pos: u32) -> u64 {
        1 << pos
    }
}
