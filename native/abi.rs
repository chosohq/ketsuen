use sha1dc::Hasher;

#[unsafe(no_mangle)]
pub extern "C" fn ketsuen_sha1_new() -> *mut Hasher {
    Box::into_raw(Box::new(Hasher::new()))
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn ketsuen_sha1_free(state: *mut Hasher) {
    drop(unsafe { Box::from_raw(state) });
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn ketsuen_sha1_update(state: &mut Hasher, bytes: *const u8, len: usize) {
    state.update(unsafe { std::slice::from_raw_parts(bytes, len) });
}

#[unsafe(no_mangle)]
pub extern "C" fn ketsuen_sha1_finish(state: &mut Hasher, out: &mut [u8; 20]) -> i32 {
    match state.finalize_reset() {
        Ok(digest) => {
            *out = digest.to_bytes();
            1
        }
        Err(_) => 0,
    }
}
