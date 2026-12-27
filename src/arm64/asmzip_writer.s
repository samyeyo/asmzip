# asmzip
# Copyright (c) 2027 Tine Samir
# MIT License

#include "macros.inc"

#define IO_CTX 0
#define IO_READ_AT 8
#define IO_WRITE 16
#define IO_SEEK_WRITE 24
#define IO_SIZE 32

#define WO_DEFMETHOD 4
#define WO_LEVEL 5
#define WO_ZIP64 6
#define EO_STRUCT 0
#define EO_METHOD 4
#define EO_LEVEL 5
#define EO_DOS_TIME 8
#define EO_DOS_DATE 12
#define EO_EXTATTR 16
#define EO_FLAGS 20

#define REC_COMP 0
#define REC_UNCOMP 8
#define REC_LOCAL 16
#define REC_CRC 24
#define REC_TIME 28
#define REC_DATE 32
#define REC_ATTR 36
#define REC_NAME_OFF 40
#define REC_NAME_LEN 44
#define REC_METHOD 46
#define REC_FLAGS 48
#define REC_ISZIP64 50
#define REC_SIZE 56

#define W_DEF 0
#define W_IO 207240
#define W_OUT_POS 207248
#define W_LOCAL_OFFSET 207256
#define W_DATA_OFFSET 207264
#define W_COMP_SIZE 207272
#define W_UNCOMP_SIZE 207280
#define W_CD_OFFSET 207288
#define W_ENTRY_COUNT 207296
#define W_NAME_USED 207304
#define W_CRC 207312
#define W_STATE 207316
#define W_METHOD 207320
#define W_DOS_TIME 207324
#define W_DOS_DATE 207328
#define W_EXTERNAL_ATTR 207332
#define W_ZIP64_MODE 207336
#define W_OUTBUF_LEN 207340
#define W_ENTRY_FLAGS 207344
#define W_NAME_LEN 207346
#define W_LEVEL 207348
#define W_DEFAULT_METHOD 207349
#define W_CUR_ZIP64 207350
#define W_PATCH 207351
#define W_DESCRIPTOR 207352
#define W_IS_DIR 207353
#define W_DEF_STARTED 207354
#define W_ZIP64_ANY 207355
#define W_OUTBUF 207356
#define W_RECS 211456
#define W_NAMES 3881416
#define W_SIZE 4143560

#define IO_CHUNK 4096

TEXT_SECTION

.p2align 2
TYPE_FUNC(w_write)
# -----| write bytes and advance out_pos
# x0 = writer, x1 = buf, x2 = len; returns 0 or ASMZIP_ERR_IO
w_write:
    cbz x2, .Lww_ok
    stp x29, x30, [sp, #-32]!
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x2
    LDR64 x9, x19, W_IO
    LDR64 x10, x9, IO_WRITE
    LDR64 x0, x9, IO_CTX
    mov x2, x20
    blr x10
    cmp x0, x20
    b.ne .Lww_fail
    LDR64 x9, x19, W_OUT_POS
    add x9, x9, x20
    STR64 x9, x19, W_OUT_POS
    mov w0, #0
    b .Lww_ret
.Lww_fail:
    mov w9, #-2
    STR32 w9, x19, W_STATE
    mov w0, #-2
.Lww_ret:
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
.Lww_ok:
    mov w0, #0
    ret
SIZE_FUNC(w_write)

.p2align 2
TYPE_FUNC(w_seek)
# -----| move output position (needs io->seek_write)
# x0 = writer, x1 = offset; returns 0 or ASMZIP_ERR_IO
w_seek:
    stp x29, x30, [sp, #-32]!
    str x19, [sp, #16]
    mov x19, x0
    LDR64 x9, x19, W_IO
    LDR64 x10, x9, IO_SEEK_WRITE
    cbz x10, .Lws_fail
    LDR64 x0, x9, IO_CTX
    blr x10
    cbnz w0, .Lws_fail
    mov w0, #0
    b .Lws_ret
.Lws_fail:
    mov w9, #-2
    STR32 w9, x19, W_STATE
    mov w0, #-2
.Lws_ret:
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
SIZE_FUNC(w_seek)

.p2align 2
.globl SYM(asmzip_writer_fail)
TYPE_FUNC(asmzip_writer_fail)
# -----| mark writer failed; keep the first error
# x0 = writer, w1 = status; returns status or ASMZIP_ERR_ARG
SYM(asmzip_writer_fail):
    cbz x0, .Lwf_arg
    cmp w1, #0
    b.lt .Lwf_neg
    mov w1, #-1
.Lwf_neg:
    LDR32 w9, x0, W_STATE
    cmp w9, #0
    b.lt .Lwf_ret
    STR32 w1, x0, W_STATE
.Lwf_ret:
    mov w0, w1
    ret
.Lwf_arg:
    mov w0, #-1
    ret
SIZE_FUNC(asmzip_writer_fail)

.p2align 2
.globl SYM(asmzip_writer_size)
TYPE_FUNC(asmzip_writer_size)
# -----| get writer state size in bytes
SYM(asmzip_writer_size):
    MOV64 x0, W_SIZE
    ret
SIZE_FUNC(asmzip_writer_size)

.p2align 2
.globl SYM(asmzip_writer_init)
TYPE_FUNC(asmzip_writer_init)
# -----| initialise writer state
SYM(asmzip_writer_init):
    cbz x0, .Lwi_arg_nopop
    cbz x1, .Lwi_arg_nopop
    LDR64 x9, x1, IO_WRITE
    cbz x9, .Lwi_arg_nopop
    stp x29, x30, [sp, #-64]!
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, #8
    mov x23, #9
    mov x24, #0
    cbz x21, .Lwi_defaults
    LDR32 w9, x21, EO_STRUCT
    cmp w9, #8
    b.ne .Lwi_arg
    ldrb w9, [x21, #WO_DEFMETHOD]
    cmp w9, #8
    b.eq .Lwi_m_ok
    cbnz w9, .Lwi_arg
.Lwi_m_ok:
    mov x22, x9
    ldrb w9, [x21, #WO_LEVEL]
    cbz w9, .Lwi_l_ok
    cmp w9, #9
    b.hi .Lwi_arg
    mov x23, x9
.Lwi_l_ok:
    ldrb w9, [x21, #WO_ZIP64]
    cmp w9, #2
    b.hi .Lwi_arg
    mov x24, x9
.Lwi_defaults:
    # zero the writer state
    mov x9, x19
    MOV64 x10, (W_SIZE / 8)
    mov x11, #0
.Lwi_zero:
    str x11, [x9], #8
    subs x10, x10, #1
    b.ne .Lwi_zero
    STR64 x20, x19, W_IO
    STR8 w23, x19, W_LEVEL
    STR8 w22, x19, W_DEFAULT_METHOD
    STR32 w24, x19, W_ZIP64_MODE
    LDR64 x9, x20, IO_SEEK_WRITE
    cmp x9, #0
    cset w10, ne
    STR8 w10, x19, W_PATCH
    eor w11, w10, #1
    STR8 w11, x19, W_DESCRIPTOR
    cmp w24, #1
    cset w10, eq
    STR8 w10, x19, W_ZIP64_ANY
    mov w0, #0
    b .Lwi_ret
.Lwi_arg:
    mov w0, #-1
.Lwi_ret:
    ldp x23, x24, [sp, #48]
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #64
    ret
.Lwi_arg_nopop:
    mov w0, #-1
    ret
SIZE_FUNC(asmzip_writer_init)

#define LB_METHOD 96
#define LB_LEVEL 100
#define LB_TIME 104
#define LB_DATE 108
#define LB_ATTR 112
#define LB_FLAGS 116
#define LB_LOCAL 120
#define LB_HDR 128

.p2align 2
.globl SYM(asmzip_entry_begin)
TYPE_FUNC(asmzip_entry_begin)
# -----| start a new entry
SYM(asmzip_entry_begin):
    cbz x0, .Leb_arg_nopop
    stp x29, x30, [sp, #-208]!
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]
    stp x25, x26, [sp, #64]
    stp x27, x28, [sp, #80]
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    LDR32 w9, x19, W_STATE
    cbz w9, .Leb_ready
    cmp w9, #0
    b.gt .Leb_state
    mov w0, w9
    b .Leb_ret
.Leb_ready:
    cbz x20, .Leb_arg
    cbz x21, .Leb_arg
    cmp x21, #4096
    b.hi .Leb_arg
    mov x0, x20
    mov x1, x21
    bl SYM(asmzip_utf8_valid)
    cbz w0, .Leb_path
    mov x0, x20
    mov x1, x21
    bl SYM(asmzip_path_ok)
    cbz w0, .Leb_path
    LDR64 x9, x19, W_ENTRY_COUNT
    MOV64 x10, 65535
    cmp x9, x10
    b.hs .Leb_limit
    # parsed options
    LDR8 w9, x19, W_DEFAULT_METHOD
    str w9, [sp, #LB_METHOD]
    LDR8 w9, x19, W_LEVEL
    str w9, [sp, #LB_LEVEL]
    str wzr, [sp, #LB_TIME]
    mov w9, #0x21
    str w9, [sp, #LB_DATE]
    str wzr, [sp, #LB_ATTR]
    str wzr, [sp, #LB_FLAGS]
    cbz x22, .Leb_opts_done
    ldr w9, [x22, #EO_STRUCT]
    cmp w9, #24
    b.ne .Leb_arg
    ldrb w9, [x22, #EO_METHOD]
    cbz w9, .Leb_om_ok
    cmp w9, #8
    b.ne .Leb_arg
    str w9, [sp, #LB_METHOD]
.Leb_om_ok:
    ldrb w9, [x22, #EO_LEVEL]
    cbz w9, .Leb_ol_ok
    cmp w9, #9
    b.hi .Leb_arg
    str w9, [sp, #LB_LEVEL]
.Leb_ol_ok:
    ldr w9, [x22, #EO_DOS_TIME]
    str w9, [sp, #LB_TIME]
    ldr w9, [x22, #EO_DOS_DATE]
    str w9, [sp, #LB_DATE]
    ldr w9, [x22, #EO_EXTATTR]
    str w9, [sp, #LB_ATTR]
    ldr w9, [x22, #EO_FLAGS]
    mov w10, #3
    cmp w9, w10
    b.hi .Leb_arg
    str w9, [sp, #LB_FLAGS]
.Leb_opts_done:
    ldr w9, [sp, #LB_DATE]
    cbnz w9, .Leb_date_ok
    mov w9, #0x21
    str w9, [sp, #LB_DATE]
.Leb_date_ok:
    # directory detection
    mov x23, #0
    add x9, x20, x21
    ldrb w10, [x9, #-1]
    cmp w10, #'/'
    b.ne .Leb_not_slash
    mov x23, #1
    b .Leb_dir_done
.Leb_not_slash:
    ldr w9, [sp, #LB_FLAGS]
    tst w9, #1
    b.ne .Leb_arg
.Leb_dir_done:
    cbz x23, .Leb_not_dir
    str wzr, [sp, #LB_METHOD]
.Leb_not_dir:
    ldr w9, [sp, #LB_FLAGS]
    tst w9, #2
    b.eq .Leb_method_done
    str wzr, [sp, #LB_METHOD]
.Leb_method_done:
    # external attributes
    ldr w9, [sp, #LB_ATTR]
    cbnz w9, .Leb_attr_check
    MOV64 x9, 0x81A40000
    cbz x23, .Leb_attr_set
    MOV64 x9, 0x41ED0010
.Leb_attr_set:
    str w9, [sp, #LB_ATTR]
    b .Leb_attr_ok
.Leb_attr_check:
    lsr w10, w9, #16
    and w10, w10, #0xF000
    cmp w10, #0xA000
    b.eq .Leb_symlink
.Leb_attr_ok:
    # zip64 decision
    mov x24, #0
    LDR32 w9, x19, W_ZIP64_MODE
    cmp w9, #1
    cset w9, eq
    mov x24, x9
    LDR64 x25, x19, W_OUT_POS
    str x25, [sp, #LB_LOCAL]
    cbnz x24, .Leb_local_ok
    MOV64 x9, 0xFFFFFFFF
    cmp x25, x9
    b.hi .Leb_limit
.Leb_local_ok:
    LDR64 x9, x19, W_NAME_USED
    add x10, x9, x21
    MOV64 x11, 262144
    cmp x10, x11
    b.hi .Leb_limit
    # record pointer
    LDR64 x9, x19, W_ENTRY_COUNT
    mov x10, #REC_SIZE
    mul x9, x9, x10
    ADD_OFF x26, x19, W_RECS
    add x26, x26, x9
    # current entry fields
    ldr x9, [sp, #LB_LOCAL]
    STR64 x9, x19, W_LOCAL_OFFSET
    ldr w9, [sp, #LB_METHOD]
    STR32 w9, x19, W_METHOD
    STR16 w21, x19, W_NAME_LEN
    STR64 xzr, x19, W_COMP_SIZE
    STR64 xzr, x19, W_UNCOMP_SIZE
    STR32 wzr, x19, W_CRC
    STR8 w23, x19, W_IS_DIR
    STR8 w24, x19, W_CUR_ZIP64
    # flags: UTF-8 plus data descriptor when patching is not possible
    mov w9, #0x0800
    LDR8 w10, x19, W_DESCRIPTOR
    cbz w10, .Leb_no_desc
    orr w9, w9, #8
.Leb_no_desc:
    LDR16 w10, x19, W_ENTRY_FLAGS
    mov w10, w9
    STR16 w10, x19, W_ENTRY_FLAGS
    # fill record
    ldr x9, [sp, #LB_LOCAL]
    str x9, [x26, #REC_LOCAL]
    str wzr, [x26, #REC_CRC]
    ldr w9, [sp, #LB_TIME]
    str w9, [x26, #REC_TIME]
    ldr w9, [sp, #LB_DATE]
    str w9, [x26, #REC_DATE]
    ldr w9, [sp, #LB_ATTR]
    str w9, [x26, #REC_ATTR]
    LDR64 x9, x19, W_NAME_USED
    str w9, [x26, #REC_NAME_OFF]
    strh w21, [x26, #REC_NAME_LEN]
    ldr w9, [sp, #LB_METHOD]
    strh w9, [x26, #REC_METHOD]
    LDR16 w9, x19, W_ENTRY_FLAGS
    strh w9, [x26, #REC_FLAGS]
    strh w24, [x26, #REC_ISZIP64]
    # copy name into the arena
    LDR64 x9, x19, W_NAME_USED
    ADD_OFF x10, x19, W_NAMES
    add x10, x10, x9
    mov x11, #0
.Leb_copy:
    cmp x11, x21
    b.hs .Leb_copy_done
    ldrb w12, [x20, x11]
    strb w12, [x10, x11]
    add x11, x11, #1
    b .Leb_copy
.Leb_copy_done:
    add x9, x9, x21
    STR64 x9, x19, W_NAME_USED
    # build local file header
    add x26, sp, #LB_HDR
    MOV64 x9, 0x04034b50
    str w9, [x26]
    mov w9, #20
    cbz x24, .Leb_ver_done
    mov w9, #45
.Leb_ver_done:
    LDR16 w10, x19, W_ENTRY_FLAGS
    lsl w10, w10, #16
    orr w9, w9, w10
    str w9, [x26, #4]
    ldr w9, [sp, #LB_METHOD]
    ldr w10, [sp, #LB_TIME]
    lsl w10, w10, #16
    orr w9, w9, w10
    str w9, [x26, #8]
    ldr w9, [sp, #LB_DATE]
    strh w9, [x26, #12]
    str wzr, [x26, #14]
    mov x9, #0
    cbz x24, .Leb_sz32
    mov x9, #-1
.Leb_sz32:
    str x9, [x26, #18]
    mov w9, #0
    cbz x24, .Leb_ex_done
    mov w9, #20
.Leb_ex_done:
    lsl w9, w9, #16
    orr w9, w9, w21
    str w9, [x26, #26]
    cbz x24, .Leb_no_extra
    add x27, x26, #30
    MOV64 x9, 0x00100001
    str w9, [x27]
    str wzr, [x27, #4]
    str xzr, [x27, #8]
    str xzr, [x27, #16]
.Leb_no_extra:
    mov x0, x19
    mov x1, x26
    mov x2, #30
    bl w_write
    cbnz w0, .Leb_ret
    mov x0, x19
    mov x1, x20
    mov x2, x21
    bl w_write
    cbnz w0, .Leb_ret
    cbz x24, .Leb_no_extra_write
    mov x0, x19
    add x1, x26, #30
    mov x2, #20
    bl w_write
    cbnz w0, .Leb_ret
.Leb_no_extra_write:
    ldr w9, [sp, #LB_METHOD]
    cmp w9, #8
    b.ne .Leb_no_deflate
    ADD_OFF x0, x19, W_DEF
    ldr w1, [sp, #LB_LEVEL]
    mov w2, #2
    bl SYM(asmgz_deflate_init_format)
    cbnz w0, .Leb_def_err
.Leb_no_deflate:
    mov w9, #1
    STR32 w9, x19, W_STATE
    mov w0, #0
    b .Leb_ret
.Leb_def_err:
    mov w9, #-13
    STR32 w9, x19, W_STATE
    mov w0, #-13
    b .Leb_ret
.Leb_state:
    mov w0, #-12
    b .Leb_ret
.Leb_arg:
    mov w0, #-1
    b .Leb_ret
.Leb_path:
    mov w0, #-8
    b .Leb_ret
.Leb_symlink:
    mov w0, #-9
    b .Leb_ret
.Leb_limit:
    mov w0, #-7
.Leb_ret:
    ldp x27, x28, [sp, #80]
    ldp x25, x26, [sp, #64]
    ldp x23, x24, [sp, #48]
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #208
    ret
.Leb_arg_nopop:
    mov w0, #-1
    ret
SIZE_FUNC(asmzip_entry_begin)

#define EW_INP 96
#define EW_INLEFT 104
#define EW_OUTP 112
#define EW_OUTLEFT 120
#define EW_DATA 128
#define EW_LEN 136

.p2align 2
.globl SYM(asmzip_entry_write)
TYPE_FUNC(asmzip_entry_write)
# -----| write data to the current entry
SYM(asmzip_entry_write):
    cbz x0, .Lew_arg_nopop
    stp x29, x30, [sp, #-160]!
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]
    stp x25, x26, [sp, #64]
    mov x19, x0
    mov x20, x1
    mov x21, x2
    LDR32 w9, x19, W_STATE
    cmp w9, #1
    b.eq .Lew_ready
    cmp w9, #0
    b.ge .Lew_state
    mov w0, w9
    b .Lew_ret
.Lew_ready:
    cbz x21, .Lew_ok
    cbz x20, .Lew_arg
    LDR8 w9, x19, W_IS_DIR
    cbnz w9, .Lew_arg
    str x20, [sp, #EW_DATA]
    str x21, [sp, #EW_LEN]
    LDR32 w9, x19, W_METHOD
    cbnz w9, .Lew_deflate
    # stored
    LDR64 x9, x19, W_UNCOMP_SIZE
    adds x9, x9, x21
    b.cs .Lew_limit
    LDR8 w10, x19, W_CUR_ZIP64
    cbnz w10, .Lew_store_sz_ok
    MOV64 x11, 0xFFFFFFFF
    cmp x9, x11
    b.hi .Lew_limit
.Lew_store_sz_ok:
    mov x0, x19
    ldr x1, [sp, #EW_DATA]
    ldr x2, [sp, #EW_LEN]
    bl w_write
    cbnz w0, .Lew_ret
    LDR32 w0, x19, W_CRC
    ldr x1, [sp, #EW_DATA]
    ldr x2, [sp, #EW_LEN]
    bl SYM(asmgz_crc32_update)
    STR32 w0, x19, W_CRC
    ldr x9, [sp, #EW_LEN]
    LDR64 x10, x19, W_COMP_SIZE
    add x10, x10, x9
    STR64 x10, x19, W_COMP_SIZE
    LDR64 x10, x19, W_UNCOMP_SIZE
    add x10, x10, x9
    STR64 x10, x19, W_UNCOMP_SIZE
    b .Lew_ok
.Lew_deflate:
    ldr x9, [sp, #EW_DATA]
    str x9, [sp, #EW_INP]
    ldr x9, [sp, #EW_LEN]
    str x9, [sp, #EW_INLEFT]
    mov x25, #3
.Lew_dloop:
    cmp x25, #3
    b.eq .Lew_dcall
    ldr x9, [sp, #EW_INLEFT]
    cbz x9, .Lew_dloop_done
.Lew_dcall:
    ADD_OFF x9, x19, W_OUTBUF
    str x9, [sp, #EW_OUTP]
    mov x9, #IO_CHUNK
    str x9, [sp, #EW_OUTLEFT]
    ADD_OFF x0, x19, W_DEF
    add x1, sp, #EW_INP
    add x2, sp, #EW_INLEFT
    add x3, sp, #EW_OUTP
    add x4, sp, #EW_OUTLEFT
    mov w5, #0
    bl SYM(asmgz_deflate)
    mov x25, x0
    cmp w0, #0
    b.lt .Lew_def_err
    mov x9, #IO_CHUNK
    ldr x10, [sp, #EW_OUTLEFT]
    sub x9, x9, x10
    cbz x9, .Lew_dloop
    LDR64 x10, x19, W_COMP_SIZE
    add x10, x10, x9
    STR64 x10, x19, W_COMP_SIZE
    LDR8 w11, x19, W_CUR_ZIP64
    cbnz w11, .Lew_comp_ok
    MOV64 x12, 0xFFFFFFFF
    cmp x10, x12
    b.hi .Lew_limit
.Lew_comp_ok:
    mov x0, x19
    ADD_OFF x1, x19, W_OUTBUF
    mov x2, x9
    bl w_write
    cbnz w0, .Lew_ret
    b .Lew_dloop
.Lew_def_err:
    mov w9, #-13
    STR32 w9, x19, W_STATE
    mov w0, #-13
    b .Lew_ret
.Lew_dloop_done:
    LDR32 w0, x19, W_CRC
    ldr x1, [sp, #EW_DATA]
    ldr x2, [sp, #EW_LEN]
    bl SYM(asmgz_crc32_update)
    STR32 w0, x19, W_CRC
    ldr x9, [sp, #EW_LEN]
    LDR64 x10, x19, W_UNCOMP_SIZE
    adds x10, x10, x9
    STR64 x10, x19, W_UNCOMP_SIZE
    b.cs .Lew_limit
    LDR8 w11, x19, W_CUR_ZIP64
    cbnz w11, .Lew_ok
    MOV64 x12, 0xFFFFFFFF
    cmp x10, x12
    b.hi .Lew_limit
.Lew_ok:
    mov w0, #0
    b .Lew_ret
.Lew_state:
    mov w0, #-12
    b .Lew_ret
.Lew_arg:
    mov w0, #-1
    b .Lew_ret
.Lew_limit:
    mov w9, #-7
    STR32 w9, x19, W_STATE
    mov w0, #-7
.Lew_ret:
    ldp x25, x26, [sp, #64]
    ldp x23, x24, [sp, #48]
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #160
    ret
.Lew_arg_nopop:
    mov w0, #-1
    ret
SIZE_FUNC(asmzip_entry_write)

#define EE_INP 96
#define EE_INLEFT 104
#define EE_OUTP 112
#define EE_OUTLEFT 120
#define EE_SAVED 128
#define EE_BUF 136

.p2align 2
.globl SYM(asmzip_entry_end)
TYPE_FUNC(asmzip_entry_end)
# -----| end the current entry
SYM(asmzip_entry_end):
    cbz x0, .Lee_arg_nopop
    stp x29, x30, [sp, #-160]!
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]
    stp x25, x26, [sp, #64]
    mov x19, x0
    LDR32 w9, x19, W_STATE
    cmp w9, #1
    b.eq .Lee_ready
    cmp w9, #0
    b.ge .Lee_state
    mov w0, w9
    b .Lee_ret
.Lee_ready:
    LDR32 w9, x19, W_METHOD
    cmp w9, #8
    b.ne .Lee_after_deflate
    str xzr, [sp, #EE_INP]
    str xzr, [sp, #EE_INLEFT]
.Lee_floop:
    ADD_OFF x9, x19, W_OUTBUF
    str x9, [sp, #EE_OUTP]
    mov x9, #IO_CHUNK
    str x9, [sp, #EE_OUTLEFT]
    ADD_OFF x0, x19, W_DEF
    add x1, sp, #EE_INP
    add x2, sp, #EE_INLEFT
    add x3, sp, #EE_OUTP
    add x4, sp, #EE_OUTLEFT
    mov w5, #1
    bl SYM(asmgz_deflate)
    mov x25, x0
    cmp w0, #0
    b.lt .Lee_deferr
    mov x9, #IO_CHUNK
    ldr x10, [sp, #EE_OUTLEFT]
    sub x9, x9, x10
    cbz x9, .Lee_fno_out
    LDR64 x10, x19, W_COMP_SIZE
    add x10, x10, x9
    STR64 x10, x19, W_COMP_SIZE
    LDR8 w11, x19, W_CUR_ZIP64
    cbnz w11, .Lee_comp_ok
    MOV64 x12, 0xFFFFFFFF
    cmp x10, x12
    b.hi .Lee_limit
.Lee_comp_ok:
    mov x0, x19
    ADD_OFF x1, x19, W_OUTBUF
    mov x2, x9
    bl w_write
    cbnz w0, .Lee_ret
.Lee_fno_out:
    cmp x25, #1
    b.eq .Lee_after_deflate
    cmp x25, #2
    b.eq .Lee_deferr
    b .Lee_floop
.Lee_deferr:
    mov w9, #-13
    STR32 w9, x19, W_STATE
    mov w0, #-13
    b .Lee_ret
.Lee_after_deflate:
    LDR8 w9, x19, W_PATCH
    cbz w9, .Lee_descriptor
    LDR64 x9, x19, W_OUT_POS
    str x9, [sp, #EE_SAVED]
    # patch the local header
    mov x0, x19
    LDR64 x1, x19, W_LOCAL_OFFSET
    add x1, x1, #14
    bl w_seek
    cbnz w0, .Lee_ret
    add x26, sp, #EE_BUF
    LDR32 w9, x19, W_CRC
    str w9, [x26]
    LDR8 w10, x19, W_CUR_ZIP64
    cbnz w10, .Lee_patch_z64
    LDR64 x9, x19, W_COMP_SIZE
    str w9, [x26, #4]
    LDR64 x9, x19, W_UNCOMP_SIZE
    str w9, [x26, #8]
    mov x0, x19
    mov x1, x26
    mov x2, #12
    bl w_write
    cbnz w0, .Lee_ret
    b .Lee_patch_restore
.Lee_patch_z64:
    mov w9, #-1
    str w9, [x26, #4]
    str w9, [x26, #8]
    mov x0, x19
    mov x1, x26
    mov x2, #12
    bl w_write
    cbnz w0, .Lee_ret
    mov x0, x19
    LDR64 x1, x19, W_LOCAL_OFFSET
    add x1, x1, #30
    LDR16 w9, x19, W_NAME_LEN
    add x1, x1, x9
    add x1, x1, #4
    bl w_seek
    cbnz w0, .Lee_ret
    add x26, sp, #EE_BUF
    LDR64 x9, x19, W_UNCOMP_SIZE
    str x9, [x26, #16]
    LDR64 x9, x19, W_COMP_SIZE
    str x9, [x26, #24]
    mov x0, x19
    add x1, x26, #16
    mov x2, #16
    bl w_write
    cbnz w0, .Lee_ret
.Lee_patch_restore:
    mov x0, x19
    ldr x1, [sp, #EE_SAVED]
    bl w_seek
    cbnz w0, .Lee_ret
    ldr x9, [sp, #EE_SAVED]
    STR64 x9, x19, W_OUT_POS
    b .Lee_trailer_done
.Lee_descriptor:
    add x26, sp, #EE_BUF
    MOV64 x9, 0x08074b50
    str w9, [x26]
    LDR32 w9, x19, W_CRC
    str w9, [x26, #4]
    LDR8 w10, x19, W_CUR_ZIP64
    cbnz w10, .Lee_desc_z64
    LDR64 x9, x19, W_COMP_SIZE
    str w9, [x26, #8]
    LDR64 x9, x19, W_UNCOMP_SIZE
    str w9, [x26, #12]
    mov x0, x19
    mov x1, x26
    mov x2, #16
    bl w_write
    cbnz w0, .Lee_ret
    b .Lee_trailer_done
.Lee_desc_z64:
    LDR64 x9, x19, W_COMP_SIZE
    str x9, [x26, #8]
    LDR64 x9, x19, W_UNCOMP_SIZE
    str x9, [x26, #16]
    mov x0, x19
    mov x1, x26
    mov x2, #24
    bl w_write
    cbnz w0, .Lee_ret
.Lee_trailer_done:
    LDR64 x9, x19, W_ENTRY_COUNT
    mov x10, #REC_SIZE
    mul x9, x9, x10
    ADD_OFF x26, x19, W_RECS
    add x26, x26, x9
    LDR64 x10, x19, W_COMP_SIZE
    str x10, [x26, #REC_COMP]
    LDR64 x10, x19, W_UNCOMP_SIZE
    str x10, [x26, #REC_UNCOMP]
    LDR32 w10, x19, W_CRC
    str w10, [x26, #REC_CRC]
    LDR64 x9, x19, W_ENTRY_COUNT
    add x9, x9, #1
    STR64 x9, x19, W_ENTRY_COUNT
    STR32 wzr, x19, W_STATE
    mov w0, #0
    b .Lee_ret
.Lee_state:
    mov w0, #-12
    b .Lee_ret
.Lee_limit:
    mov w9, #-7
    STR32 w9, x19, W_STATE
    mov w0, #-7
.Lee_ret:
    ldp x25, x26, [sp, #64]
    ldp x23, x24, [sp, #48]
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #160
    ret
.Lee_arg_nopop:
    mov w0, #-1
    ret
SIZE_FUNC(asmzip_entry_end)

#define WD_CD 112
#define WD_EXTRA 160
#define WD_Z64 192
#define WD_LOC 248
#define WD_EOCD 272

.p2align 2
.globl SYM(asmzip_writer_done)
TYPE_FUNC(asmzip_writer_done)
# -----| finish the archive and write the central directory
SYM(asmzip_writer_done):
    cbz x0, .Lwd_arg_nopop
    stp x29, x30, [sp, #-320]!
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]
    stp x25, x26, [sp, #64]
    stp x27, x28, [sp, #80]
    mov x19, x0
    LDR32 w9, x19, W_STATE
    cbz w9, .Lwd_ready
    cmp w9, #0
    b.gt .Lwd_state
    mov w0, w9
    b .Lwd_ret
.Lwd_ready:
    # NEVER: reject before writing the central directory
    LDR32 w9, x19, W_ZIP64_MODE
    cmp w9, #2
    b.ne .Lwd_cd_start
    LDR64 x9, x19, W_ENTRY_COUNT
    MOV64 x10, 65535
    cmp x9, x10
    b.hs .Lwd_limit
    LDR64 x9, x19, W_OUT_POS
    MOV64 x10, 0xFFFFFFFF
    cmp x9, x10
    b.hi .Lwd_limit
.Lwd_cd_start:
    LDR64 x9, x19, W_OUT_POS
    STR64 x9, x19, W_CD_OFFSET
    mov x20, #0
.Lwd_cd_loop:
    LDR64 x9, x19, W_ENTRY_COUNT
    cmp x20, x9
    b.hs .Lwd_cd_done
    mov x9, #REC_SIZE
    mul x9, x20, x9
    ADD_OFF x21, x19, W_RECS
    add x21, x21, x9
    ldr w9, [x21, #REC_NAME_OFF]
    ADD_OFF x22, x19, W_NAMES
    add x22, x22, x9
    ldrh w23, [x21, #REC_NAME_LEN]
    ldrh w24, [x21, #REC_ISZIP64]
    # central directory header
    add x26, sp, #WD_CD
    MOV64 x9, 0x02014b50
    str w9, [x26]
    MOV64 x9, 0x031E
    mov x10, #20
    cbz w24, .Lwd_made_ok
    MOV64 x9, 0x032D
    mov x10, #45
.Lwd_made_ok:
    lsl w10, w10, #16
    orr w9, w9, w10
    str w9, [x26, #4]
    ldrh w9, [x21, #REC_METHOD]
    ldrh w10, [x21, #REC_FLAGS]
    lsl w9, w9, #16
    orr w9, w9, w10
    str w9, [x26, #8]
    ldr w9, [x21, #REC_DATE]
    lsl w9, w9, #16
    ldrh w10, [x21, #REC_TIME]
    orr w9, w9, w10
    str w9, [x26, #12]
    ldr w9, [x21, #REC_CRC]
    str w9, [x26, #16]
    cbnz w24, .Lwd_cd_z64
    ldr x9, [x21, #REC_COMP]
    str w9, [x26, #20]
    ldr x9, [x21, #REC_UNCOMP]
    str w9, [x26, #24]
    ldr x9, [x21, #REC_LOCAL]
    MOV64 x10, 0xFFFFFFFF
    cmp x9, x10
    b.hi .Lwd_cd_offset_bad
    add x27, x26, #42
    str w9, [x27]
    mov w9, #0
    b .Lwd_cd_sizes_done
.Lwd_cd_z64:
    mov w9, #-1
    str w9, [x26, #20]
    str w9, [x26, #24]
    add x27, x26, #42
    str w9, [x27]
    mov w9, #28
    b .Lwd_cd_sizes_done
.Lwd_cd_offset_bad:
    mov w9, #-7
    STR32 w9, x19, W_STATE
    mov w0, #-7
    b .Lwd_ret
.Lwd_cd_sizes_done:
    add x27, x26, #28
    strh w23, [x27]
    strh w9, [x27, #2]
    strh wzr, [x26, #32]
    strh wzr, [x26, #34]
    strh wzr, [x26, #36]
    add x27, x26, #38
    ldr w9, [x21, #REC_ATTR]
    str w9, [x27]
    mov x0, x19
    mov x1, x26
    mov x2, #46
    bl w_write
    cbnz w0, .Lwd_ret
    mov x0, x19
    mov x1, x22
    mov x2, x23
    bl w_write
    cbnz w0, .Lwd_ret
    cbz w24, .Lwd_cd_next
    add x26, sp, #WD_EXTRA
    MOV64 x9, 0x00180001
    str w9, [x26]
    ldr x9, [x21, #REC_UNCOMP]
    str x9, [x26, #4]
    ldr x9, [x21, #REC_COMP]
    str x9, [x26, #12]
    ldr x9, [x21, #REC_LOCAL]
    str x9, [x26, #20]
    mov x0, x19
    mov x1, x26
    mov x2, #28
    bl w_write
    cbnz w0, .Lwd_ret
.Lwd_cd_next:
    add x20, x20, #1
    b .Lwd_cd_loop
.Lwd_cd_done:
    # decide on ZIP64 end records
    mov x24, #0
    LDR32 w9, x19, W_ZIP64_MODE
    cmp w9, #1
    beq .Lwd_use_z64
    LDR8 w9, x19, W_ZIP64_ANY
    cbnz w9, .Lwd_use_z64
    LDR64 x20, x19, W_ENTRY_COUNT
    MOV64 x10, 65535
    cmp x20, x10
    b.hs .Lwd_use_z64
    LDR64 x21, x19, W_CD_OFFSET
    MOV64 x10, 0xFFFFFFFF
    cmp x21, x10
    b.hi .Lwd_use_z64
    LDR64 x22, x19, W_OUT_POS
    sub x22, x22, x21
    cmp x22, x10
    b.hi .Lwd_use_z64
    b .Lwd_eocd_classic
.Lwd_use_z64:
    LDR32 w9, x19, W_ZIP64_MODE
    cmp w9, #2
    beq .Lwd_limit
    LDR64 x22, x19, W_OUT_POS
    LDR64 x23, x19, W_OUT_POS
    LDR64 x21, x19, W_CD_OFFSET
    sub x23, x23, x21
    # ZIP64 end of central directory record
    add x26, sp, #WD_Z64
    MOV64 x9, 0x06064b50
    str w9, [x26]
    mov x9, #44
    str x9, [x26, #4]
    MOV64 x9, 0x002D032D
    str w9, [x26, #12]
    str xzr, [x26, #16]
    LDR64 x9, x19, W_ENTRY_COUNT
    str x9, [x26, #24]
    str x9, [x26, #32]
    str x23, [x26, #40]
    str x21, [x26, #48]
    mov x0, x19
    mov x1, x26
    mov x2, #56
    bl w_write
    cbnz w0, .Lwd_ret
    # ZIP64 end of central directory locator
    add x26, sp, #WD_LOC
    MOV64 x9, 0x07064b50
    str w9, [x26]
    str wzr, [x26, #4]
    str x22, [x26, #8]
    mov w9, #1
    str w9, [x26, #16]
    mov x0, x19
    mov x1, x26
    mov x2, #20
    bl w_write
    cbnz w0, .Lwd_ret
    # classic EOCD with ZIP64 markers
    add x26, sp, #WD_EOCD
    MOV64 x9, 0x06054b50
    str w9, [x26]
    str wzr, [x26, #4]
    mov w9, #-1
    str w9, [x26, #8]
    str w9, [x26, #12]
    str w9, [x26, #16]
    strh wzr, [x26, #20]
    mov x0, x19
    mov x1, x26
    mov x2, #22
    bl w_write
    cbnz w0, .Lwd_ret
    b .Lwd_finish
.Lwd_eocd_classic:
    add x26, sp, #WD_EOCD
    MOV64 x9, 0x06054b50
    str w9, [x26]
    str wzr, [x26, #4]
    LDR64 x9, x19, W_ENTRY_COUNT
    strh w9, [x26, #8]
    strh w9, [x26, #10]
    LDR64 x9, x19, W_OUT_POS
    LDR64 x10, x19, W_CD_OFFSET
    sub x9, x9, x10
    str w9, [x26, #12]
    str w10, [x26, #16]
    strh wzr, [x26, #20]
    mov x0, x19
    mov x1, x26
    mov x2, #22
    bl w_write
    cbnz w0, .Lwd_ret
.Lwd_finish:
    mov w9, #2
    STR32 w9, x19, W_STATE
    mov w0, #0
    b .Lwd_ret
.Lwd_state:
    mov w0, #-12
    b .Lwd_ret
.Lwd_limit:
    mov w9, #-7
    STR32 w9, x19, W_STATE
    mov w0, #-7
.Lwd_ret:
    ldp x27, x28, [sp, #80]
    ldp x25, x26, [sp, #64]
    ldp x23, x24, [sp, #48]
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #320
    ret
.Lwd_arg_nopop:
    mov w0, #-1
    ret
SIZE_FUNC(asmzip_writer_done)

GNU_STACK_NOTE
