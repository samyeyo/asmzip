# asmzip
# Copyright (c) 2027 Tine Samir
# MIT License

#include "macros.inc"

#ifdef __APPLE__
#define SYS_OPENAT_N 463
#define SYS_CLOSE_N 6
#define SYS_READ_N 3
#define SYS_WRITE_N 4
#define SYS_UNLINKAT_N 472
#define SYS_RENAMEAT_N 465
#define SYS_READLINKAT_N 473
#define ELOOP_ERR 62
#define AT_FDCWD -2
#define O_DIR_FLAGS 0x1100100
#define O_TMP_FLAGS 0x1000B01
#else
#define SYS_OPENAT_N 56
#define SYS_CLOSE_N 57
#define SYS_READ_N 63
#define SYS_WRITE_N 64
#define SYS_UNLINKAT_N 35
#define SYS_RENAMEAT_N 38
#define SYS_READLINKAT_N 78
#define ELOOP_ERR 40
#define AT_FDCWD -100
# O_DIRECTORY|O_NOFOLLOW|O_LARGEFILE|O_CLOEXEC (arm64 values)
#define O_DIR_FLAGS 0xAC000
# O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW|O_LARGEFILE|O_CLOEXEC
#define O_TMP_FLAGS 0xA80C1
#endif

.macro SYS_CALL num
#ifdef __APPLE__
    mov x16, #\num
    svc #0x80
    b.cc 1f
    neg x0, x0
1:
#else
    mov x8, #\num
    svc #0
#endif
.endm

#define INFO_ISDIR 56
#define EO_STRUCT 0

#define CHUNK 65536

# stack frame layout (saved x19..x28 at 16..95)
#define FR_INFO 96
#define FR_PROD 160
#define FR_BUF 176
#define FR_PATH 65712
#define FR_TMP 69808
#define FR_FRAME 69840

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
.globl SYM(asmzip_entry_fread)
TYPE_FUNC(asmzip_entry_fread)
# -----| extract one entry to a file with Linux or Darwin system calls
SYM(asmzip_entry_fread):
    cbz x0, .Lfr_arg_nopop
    cbz x2, .Lfr_arg_nopop
    MOV64 x9, FR_FRAME
    sub sp, sp, x9
    stp x29, x30, [sp]
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]
    stp x25, x26, [sp, #64]
    stp x27, x28, [sp, #80]
    mov x19, x0
    mov x20, x1
    mov x26, x2
    ADD_OFF x27, sp, FR_PATH
    # reject directory entries
    mov x0, x19
    mov x1, x20
    ADD_OFF x2, sp, FR_INFO
    bl SYM(asmzip_reader_entry)
    cbnz w0, .Lfr_ret
    ldrb w9, [sp, #(FR_INFO + INFO_ISDIR)]
    cbnz w9, .Lfr_arg
    # validate the entry before any file-system change
    mov x0, x19
    mov x1, x20
    bl SYM(asmzip_entry_open)
    cbnz w0, .Lfr_ret
    # copy fs_path to the stack buffer
    mov x9, #0
.Lfr_copy:
    ldrb w10, [x26, x9]
    cbz w10, .Lfr_copied
    cmp x9, #4095
    b.hs .Lfr_path_err
    strb w10, [x27, x9]
    add x9, x9, #1
    b .Lfr_copy
.Lfr_copied:
    strb wzr, [x27, x9]
    ADD_OFF x28, sp, FR_TMP
    # absolute or relative path
    ldrb w10, [x27]
    cmp w10, #0x2f
    b.ne .Lfr_rel
    cmp x9, #1
    b.ls .Lfr_path_err
    add x0, x27, #1
    sub x1, x9, #1
    bl SYM(asmzip_path_ok)
    cbz w0, .Lfr_path_err
    # put "/" in the temp buffer and open the root directory
    mov w10, #0x2f
    strb w10, [x28]
    strb wzr, [x28, #1]
    mov x0, #AT_FDCWD
    mov x1, x28
    MOV64 x2, O_DIR_FLAGS
    mov x3, #0
    SYS_CALL SYS_OPENAT_N
    cmp x0, #0
    b.lt .Lfr_dir_fail_nodir
    mov x21, x0
    mov x22, #1
    add x26, x27, #1
    b .Lfr_split
.Lfr_rel:
    mov x0, x27
    mov x1, x9
    bl SYM(asmzip_path_ok)
    cbz w0, .Lfr_path_err
    mov x21, #AT_FDCWD
    mov x22, #0
    mov x26, x27
.Lfr_split:
    # find next '/' or NUL
    mov x11, x26
.Lfr_find:
    ldrb w12, [x11]
    cbz w12, .Lfr_last
    cmp w12, #0x2f
    b.eq .Lfr_sep
    add x11, x11, #1
    b .Lfr_find
.Lfr_sep:
    mov x9, x26
    strb wzr, [x11]
    add x26, x11, #1
    mov x0, x21
    mov x1, x9
    MOV64 x2, O_DIR_FLAGS
    mov x3, #0
    SYS_CALL SYS_OPENAT_N
    cmp x0, #0
    b.lt .Lfr_dir_fail
    mov x23, x0
    cbz x22, .Lfr_no_old_dir
    mov x0, x21
    bl f_close
.Lfr_no_old_dir:
    mov x21, x23
    mov x22, #1
    b .Lfr_split
.Lfr_last:
    mov x24, x26
    # reject a symlink at the final name
    mov x0, x21
    mov x1, x24
    mov x2, x28
    mov x3, #1
    SYS_CALL SYS_READLINKAT_N
    cmp x0, #0
    b.ge .Lfr_final_symlink
    # create a temporary file in the same directory
    MOV64 x9, 0x5f70697a6d73612e
    str x9, [x28]
    MOV64 x9, 0x5f706d74
    str w9, [x28, #8]
    mov w26, #0x30
.Lfr_tmp_try:
    strb w26, [x28, #12]
    strb wzr, [x28, #13]
    mov x0, x21
    mov x1, x28
    MOV64 x2, O_TMP_FLAGS
    mov x3, #420
    SYS_CALL SYS_OPENAT_N
    cmp x0, #0
    b.ge .Lfr_tmp_ok
    mov x9, #-17
    cmp x0, x9
    b.ne .Lfr_tmp_fail
    add w26, w26, #1
    cmp w26, #0x3a
    b.lt .Lfr_tmp_try
    b .Lfr_tmp_fail
.Lfr_tmp_ok:
    mov x23, x0
.Lfr_loop:
    mov x0, x19
    ADD_OFF x1, sp, FR_BUF
    mov x2, #CHUNK
    ADD_OFF x3, sp, FR_PROD
    bl SYM(asmzip_entry_read)
    mov w25, w0
    ldr x20, [sp, #FR_PROD]
    cbz x20, .Lfr_no_write
    mov x26, #0
.Lfr_write_loop:
    mov x0, x23
    ADD_OFF x1, sp, FR_BUF
    add x1, x1, x26
    sub x2, x20, x26
    SYS_CALL SYS_WRITE_N
    cmp x0, #0
    b.lt .Lfr_io_fail
    add x26, x26, x0
    cmp x26, x20
    b.lo .Lfr_write_loop
.Lfr_no_write:
    cmp w25, #0
    b.lt .Lfr_read_err
    cmp w25, #1
    b.eq .Lfr_done
    cbz x20, .Lfr_io_fail
    b .Lfr_loop
.Lfr_io_fail:
    mov w25, #-2
    b .Lfr_read_err
.Lfr_done:
    mov x0, x23
    bl f_close
    mov x0, x21
    mov x1, x28
    mov x2, x21
    mov x3, x24
    SYS_CALL SYS_RENAMEAT_N
    cmp x0, #0
    b.ge .Lfr_rename_ok
    mov x0, x21
    mov x1, x28
    mov x2, #0
    SYS_CALL SYS_UNLINKAT_N
    mov w25, #-2
    b .Lfr_close_dir_entry
.Lfr_rename_ok:
    mov w25, #0
    b .Lfr_close_dir_entry
.Lfr_read_err:
    mov x0, x23
    bl f_close
    mov x0, x21
    mov x1, x28
    mov x2, #0
    SYS_CALL SYS_UNLINKAT_N
    b .Lfr_close_dir_entry
.Lfr_tmp_fail:
    mov w25, #-2
    b .Lfr_close_dir_entry
.Lfr_final_symlink:
    mov w25, #-9
    b .Lfr_close_dir_entry
.Lfr_dir_fail_nodir:
    mov w25, #-2
    b .Lfr_close_entry
.Lfr_dir_fail:
    # the open failed: check whether the failed component is a symlink
    mov x0, x21
    mov x1, x9
    mov x2, x28
    mov x3, #1
    SYS_CALL SYS_READLINKAT_N
    cmp x0, #0
    b.ge .Lfr_dir_sym
    mov w25, #-2
    b .Lfr_close_dir_entry
.Lfr_dir_sym:
    mov w25, #-9
    b .Lfr_close_dir_entry
.Lfr_path_err:
    mov w25, #-8
    b .Lfr_close_entry
.Lfr_close_dir_entry:
    cbz x22, .Lfr_close_entry
    mov x0, x21
    bl f_close
.Lfr_close_entry:
    mov x0, x19
    bl SYM(asmzip_entry_close)
    mov w0, w25
    b .Lfr_ret
.Lfr_arg:
    mov w0, #-1
.Lfr_ret:
    ldp x27, x28, [sp, #80]
    ldp x25, x26, [sp, #64]
    ldp x23, x24, [sp, #48]
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp]
    MOV64 x9, FR_FRAME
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
