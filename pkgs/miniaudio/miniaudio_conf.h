// The configuration of miniaudio on modus (src/md/c_packages.md). The entry
// includes this header before miniaudio.h: it keeps the data conversion, the
// volume and clipping functions and the resampler of miniaudio, and compiles
// out each part that needs a device, a thread, a file, a clock or a dynamic
// library, so miniaudio reads no header of a host C library.
#ifndef MINIAUDIO_CONF_H
#define MINIAUDIO_CONF_H

#include "modus_thin_libc.h"

// No device, thread, dynamic library, codec, resource manager, node graph,
// engine or generator: a module of modus has none of these services.
// miniaudio 0.11.21 has no MA_NO_STDIO: the patch 0001 handles its stdio
// files.
#define MA_NO_DEVICE_IO
#define MA_NO_THREADING
#define MA_NO_RUNTIME_LINKING
#define MA_NO_ENCODING
#define MA_NO_DECODING
#define MA_NO_RESOURCE_MANAGER
#define MA_NO_NODE_GRAPH
#define MA_NO_ENGINE
#define MA_NO_GENERATION

// miniaudio takes each target that is not Win32 as POSIX. Without this macro
// its header includes pthread.h for the types of its threads, which
// MA_NO_THREADING does not use.
#define MA_NO_PTHREAD_IN_HEADER

// The patch 0001 of the source reads this macro: the C library is the thin
// libc of modus, so the implementation includes no POSIX header (sched.h,
// sys/time.h, pthread.h, sys/stat.h) and no stdalign.h, strings.h or wchar.h.
#define MA_GLUE_THIN_LIBC

// The scalar code of miniaudio: the headers of the intrinsics are headers of
// the compiler, which a module of C does not read (-nostdinc), and the choice
// of code at run time reads cpuid, which a module does not run.
#define MA_NO_SSE2
#define MA_NO_AVX2
#define MA_NO_NEON
#define MA_NO_CPUID
#define MA_NO_XGETBV

#endif
