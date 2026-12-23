# libltc (vendored)

- Upstream: https://github.com/x42/libltc, release 1.3.2 (`libltc-1.3.2.tar.gz`)
- Tarball SHA-256: `0a6d42cd6c21e925a27fa560dc45ac80057d275f23342102825909c02d3b1249` (computed at import)
- License: LGPL-3.0-or-later (`COPYING.LESSER`, with `COPYING`)
- Modifications: none. Only `src/*.c` and headers are copied; `ltc.h` sits in `include/`.

The library is built as a **separate dynamic library** and shipped in
`GordoLetras.app/Contents/Frameworks`, so it can be rebuilt and replaced
independently of the application (LGPL section 4).
