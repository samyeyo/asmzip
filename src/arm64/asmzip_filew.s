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

#define CHUNK 16384
#define AT_FDCWD -100

CONST_SECTION

.p2align 1
.globl SYM(asmzip_month_len)
HIDDEN(asmzip_month_len)
TYPE_OBJ(asmzip_month_len)
SYM(asmzip_month_len):
    .byte 31,28,31,30,31,30,31,31,30,31,30,31
SIZE_OBJ(asmzip_month_len)

TEXT_SECTION

.p2align 2
TYPE_FUNC(unix_to_dos)
# -----| convert a unix time to MS-DOS time and date
# x0 = seconds; returns w0 = dos time, w1 = dos date (clamped to 1980..2107)
unix_to_dos:
    stp x19, x30, [sp, #-16]!
    cmp x0, #0
    b.ge .Lud_pos
    mov x0, #0
.Lud_pos:
    MOV64 x9, 4354819198
    cmp x0, x9
    b.ls .Lud_in_range
    mov x0, x9
.Lud_in_range:
    MOV64 x10, 86400
    udiv x11, x0, x10
    msub x12, x11, x10, x0
    cmp x11, #3652
    b.lo .Lud_1980
    sub x11, x11, #3652
    MOV64 x13, 3600
    udiv x14, x12, x13
    msub x15, x14, x13, x12
    mov x16, #60
    udiv x17, x15, x16
    msub x19, x17, x16, x15
    mov x9, #1980
.Lud_year:
    mov x10, #0
    tst x9, #3
    b.ne .Lud_no_leap
    cmp x9, #2100
    b.eq .Lud_no_leap
    mov x10, #1
.Lud_no_leap:
    add x12, x10, #365
    cmp x11, x12
    b.lo .Lud_year_ok
    sub x11, x11, x12
    add x9, x9, #1
    b .Lud_year
.Lud_year_ok:
    LOAD_ADDR x15, asmzip_month_len
    mov x13, #0
.Lud_month:
    add x0, x15, x13
    ldrb w16, [x0]
    cmp x13, #1
    b.ne .Lud_not_feb
    add w16, w16, w10
.Lud_not_feb:
    cmp x11, x16
    b.lo .Lud_month_ok
    sub x11, x11, x16
    add x13, x13, #1
    b .Lud_month
.Lud_month_ok:
    add x13, x13, #1
    sub w9, w9, #1980
    lsl w9, w9, #9
    lsl w0, w13, #5
    orr w9, w9, w0
    add w0, w11, #1
    orr w9, w9, w0
    mov w1, w9
    lsl w0, w14, #11
    lsl w13, w17, #5
    orr w0, w0, w13
    lsr w19, w19, #1
    orr w0, w0, w19
    ldp x19, x30, [sp], #16
    ret
.Lud_1980:
    mov w0, #0
    mov w1, #0x21
    ldp x19, x30, [sp], #16
    ret
SIZE_FUNC(unix_to_dos)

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


#define FW_EO 80
#define FW_STAT 112
#define FW_BUF 288

.p2align 2
.globl SYM(asmzip_entry_fwrite)
TYPE_FUNC(asmzip_entry_fwrite)
# -----| add a regular file as a new entry with Linux or Darwin system calls
SYM(asmzip_entry_fwrite):
    cbz x0, .Lfw_arg_nopop
    cbz x1, .Lfw_arg_nopop
    cbz x2, .Lfw_arg_nopop
    MOV64 x9, 16688
    sub sp, sp, x9
    stp x29, x30, [sp]
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]
    stp x25, x26, [sp, #64]
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    mov x23, x4
    # open the source file
    DO_OPEN x20, O_RDONLY, 0
    cmp x0, #0
    b.lt .Lfw_io_fail_nofd
    mov x24, x0
    # fstat
    mov x0, x24
    add x1, sp, #FW_STAT
    SYS_CALL SYS_FSTAT_N
    cmp x0, #0
    b.lt .Lfw_io_fail
    ldrh w9, [sp, #(FW_STAT + STAT_MODE_OFF)]
    and w9, w9, #0xF000
    cmp w9, #0x8000
    b.ne .Lfw_notreg
    cbz x23, .Lfw_default_opts
    ldr w9, [x23, #EO_STRUCT]
    cmp w9, #24
    b.ne .Lfw_badarg
    ldp x9, x10, [x23]
    ldp x11, x12, [x23, #16]
    stp x9, x10, [sp, #FW_EO]
    stp x11, x12, [sp, #(FW_EO + 16)]
    b .Lfw_opts_done
.Lfw_default_opts:
    mov w9, #24
    str w9, [sp, #FW_EO]
    str wzr, [sp, #(FW_EO + 4)]
    ldr x0, [sp, #(FW_STAT + STAT_MTIME_OFF)]
    bl unix_to_dos
    str w0, [sp, #(FW_EO + 8)]
    str w1, [sp, #(FW_EO + 12)]
    ldrh w9, [sp, #(FW_STAT + STAT_MODE_OFF)]
    and w9, w9, #0xFFFF
    lsl w9, w9, #16
    str w9, [sp, #(FW_EO + 16)]
    str wzr, [sp, #(FW_EO + 20)]
.Lfw_opts_done:
    mov x0, x19
    mov x1, x21
    mov x2, x22
    add x3, sp, #FW_EO
    bl SYM(asmzip_entry_begin)
    cbnz w0, .Lfw_err
.Lfw_loop:
    mov x0, x24
    add x1, sp, #FW_BUF
    mov x2, #CHUNK
    SYS_CALL SYS_READ_N
    cmp x0, #0
    b.lt .Lfw_io_fail_entry
    cbz x0, .Lfw_eof
    mov x2, x0
    mov x0, x19
    add x1, sp, #FW_BUF
    bl SYM(asmzip_entry_write)
    cbnz w0, .Lfw_err_entry
    b .Lfw_loop
.Lfw_eof:
    mov x0, x19
    bl SYM(asmzip_entry_end)
    cbnz w0, .Lfw_err
    mov x0, x24
    bl f_close
    mov w0, #0
    b .Lfw_ret
.Lfw_io_fail_entry:
    mov w25, #-2
    b .Lfw_err_entry_saved
.Lfw_err_entry:
    mov w25, w0
.Lfw_err_entry_saved:
    mov x0, x19
    mov w1, w25
    bl SYM(asmzip_writer_fail)
    mov w0, w25
    b .Lfw_err
.Lfw_notreg:
    mov w0, #-1
    b .Lfw_err
.Lfw_badarg:
    mov w0, #-1
    b .Lfw_err
.Lfw_io_fail:
    mov w0, #-2
    b .Lfw_err
.Lfw_err:
    mov w25, w0
    mov x0, x24
    bl f_close
    mov w0, w25
    b .Lfw_ret
.Lfw_io_fail_nofd:
    mov w0, #-2
.Lfw_ret:
    ldp x25, x26, [sp, #64]
    ldp x23, x24, [sp, #48]
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp]
    MOV64 x9, 16688
    add sp, sp, x9
    ret
.Lfw_arg_nopop:
    mov w0, #-1
    ret
SIZE_FUNC(asmzip_entry_fwrite)

GNU_STACK_NOTE
