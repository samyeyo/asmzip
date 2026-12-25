# asmzip
# Copyright (c) 2027 Tine Samir
# MIT License

#include "macros.inc"

#ifdef __APPLE__
#define SYS_OPEN_N 5
#define SYS_CLOSE_N 6
#define SYS_READ_N 3
#define SYS_WRITE_N 4
#define SYS_FSTAT_N 189
#define SYS_UNLINK_N 10
#define ELOOP_ERR 62
#define O_RDONLY 0x1000000
#define O_OUT_FLAGS 0x1000701
#define STAT_MODE_OFF 8
#define STAT_MTIME_OFF 40
.macro SYS_CALL num
    mov x16, #\num
    svc #0x80
    b.cc 1f
    neg x0, x0
1:
.endm
.macro DO_OPEN path, flags, mode
    mov x0, \path
    MOV64 x1, \flags
    mov x2, \mode
    SYS_CALL SYS_OPEN_N
.endm
#else
#define SYS_OPENAT_N 56
#define SYS_CLOSE_N 57
#define SYS_READ_N 63
#define SYS_WRITE_N 64
#define SYS_FSTAT_N 80
#define SYS_UNLINKAT_N 35
#define ELOOP_ERR 40
#define O_RDONLY 0x80000
#define O_OUT_FLAGS 0x88241
#define STAT_MODE_OFF 16
#define STAT_MTIME_OFF 88
.macro SYS_CALL num
    mov x8, #\num
    svc #0
.endm
.macro DO_OPEN path, flags, mode
    mov x0, #-100
    mov x1, \path
    MOV64 x2, \flags
    mov x3, \mode
    SYS_CALL SYS_OPENAT_N
.endm
#endif

#define INFO_ISDIR 56
#define EO_STRUCT 0

#define CHUNK 65536
#define AT_FDCWD -100


TEXT_SECTION


.p2align 2
TYPE_FUNC(f_close)
# -----| close a file descriptor
# x0 = fd
f_close:
    SYS_CALL SYS_CLOSE_N
    ret
SIZE_FUNC(f_close)

.p2align 2
TYPE_FUNC(f_unlink)
# -----| remove a file by path
# x0 = path
f_unlink:
#ifdef __APPLE__
    SYS_CALL SYS_UNLINK_N
#else
    mov x1, x0
    mov x0, #AT_FDCWD
    mov x2, #0
    SYS_CALL SYS_UNLINKAT_N
#endif
    ret
SIZE_FUNC(f_unlink)

#define FR_PROD 72
#define FR_INFO 80
#define FR_BUF 144

.p2align 2
.globl SYM(asmzip_entry_fread)
TYPE_FUNC(asmzip_entry_fread)
# -----| extract one entry to a file with Linux or Darwin system calls
SYM(asmzip_entry_fread):
    cbz x0, .Lfr_arg_nopop
    cbz x2, .Lfr_arg_nopop
    MOV64 x9, CHUNK + 160
    sub sp, sp, x9
    stp x29, x30, [sp]
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]
    mov x19, x0
    mov x21, x1
    mov x20, x2
    # reject directory entries
    mov x0, x19
    mov x1, x21
    add x2, sp, #FR_INFO
    bl SYM(asmzip_reader_entry)
    cbnz w0, .Lfr_ret
    ldrb w9, [sp, #(FR_INFO + INFO_ISDIR)]
    cbnz w9, .Lfr_arg
    # open the output file without following symlinks
    DO_OPEN x20, O_OUT_FLAGS, 420
    cmp x0, #0
    b.lt .Lfr_open_fail
    mov x22, x0
    mov x0, x19
    mov x1, x21
    bl SYM(asmzip_entry_open)
    cbnz w0, .Lfr_cleanup
.Lfr_loop:
    mov x0, x19
    add x1, sp, #FR_BUF
    mov x2, #CHUNK
    add x3, sp, #FR_PROD
    bl SYM(asmzip_entry_read)
    mov w23, w0
    ldr x24, [sp, #FR_PROD]
    cbz x24, .Lfr_no_write
    mov x21, #0
.Lfr_write_loop:
    mov x0, x22
    add x1, sp, #FR_BUF
    add x1, x1, x21
    sub x2, x24, x21
    SYS_CALL SYS_WRITE_N
    cmp x0, #0
    b.lt .Lfr_io_fail
    add x21, x21, x0
    cmp x21, x24
    b.lo .Lfr_write_loop
.Lfr_no_write:
    cmp w23, #0
    b.lt .Lfr_err
    cmp w23, #1
    b.eq .Lfr_done
    cbz x24, .Lfr_io_fail
    b .Lfr_loop
.Lfr_done:
    mov x0, x22
    bl f_close
    mov x0, x19
    bl SYM(asmzip_entry_close)
    cbnz w0, .Lfr_ret
    mov w0, #0
    b .Lfr_ret
.Lfr_io_fail:
    mov w23, #-2
    b .Lfr_err
.Lfr_err:
    mov x0, x22
    bl f_close
    mov x0, x20
    bl f_unlink
    mov x0, x19
    bl SYM(asmzip_entry_close)
    mov w0, w23
    b .Lfr_ret
.Lfr_cleanup:
    mov w23, w0
    mov x0, x22
    bl f_close
    mov x0, x20
    bl f_unlink
    mov w0, w23
    b .Lfr_ret
.Lfr_open_fail:
    mov x9, #-ELOOP_ERR
    cmp x0, x9
    b.eq .Lfr_symlink
    mov w0, #-2
    b .Lfr_ret
.Lfr_symlink:
    mov w0, #-9
    b .Lfr_ret
.Lfr_arg:
    mov w0, #-1
.Lfr_ret:
    ldp x23, x24, [sp, #48]
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp]
    MOV64 x9, CHUNK + 160
    add sp, sp, x9
    ret
.Lfr_arg_nopop:
    mov w0, #-1
    ret
SIZE_FUNC(asmzip_entry_fread)

#define FW_EO 80
#define FW_STAT 112
#define FW_BUF 288


GNU_STACK_NOTE
