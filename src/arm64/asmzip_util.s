# asmzip
# Copyright (c) 2027 Tine Samir
# MIT License

#include "macros.inc"

TEXT_SECTION

.p2align 2
.globl SYM(asmzip_utf8_valid)
HIDDEN(asmzip_utf8_valid)
TYPE_FUNC(asmzip_utf8_valid)
# -----| return 1 for valid UTF-8 and 0 otherwise
SYM(asmzip_utf8_valid):
    mov x2, #0
.Luv_loop:
    cmp x2, x1
    b.hs .Luv_ok
    ldrb w3, [x0, x2]
    cmp w3, #0x80
    b.lo .Luv_ascii
    cmp w3, #0xc2
    b.lo .Luv_bad
    cmp w3, #0xdf
    b.ls .Luv_two
    cmp w3, #0xef
    b.ls .Luv_three
    cmp w3, #0xf4
    b.ls .Luv_four
    b .Luv_bad
.Luv_ascii:
    add x2, x2, #1
    b .Luv_loop
.Luv_two:
    add x4, x2, #1
    cmp x4, x1
    b.hs .Luv_bad
    ldrb w4, [x0, x4]
    and w4, w4, #0xc0
    cmp w4, #0x80
    b.ne .Luv_bad
    add x2, x2, #2
    b .Luv_loop
.Luv_three:
    add x4, x2, #2
    cmp x4, x1
    b.hs .Luv_bad
    add x5, x2, #1
    ldrb w6, [x0, x5]
    ldrb w7, [x0, x4]
    and w7, w7, #0xc0
    cmp w7, #0x80
    b.ne .Luv_bad
    cmp w3, #0xe0
    b.eq .Luv_e0
    cmp w3, #0xed
    b.eq .Luv_ed
    and w8, w6, #0xc0
    cmp w8, #0x80
    b.ne .Luv_bad
    b .Luv_three_ok
.Luv_e0:
    cmp w6, #0xa0
    b.lo .Luv_bad
    cmp w6, #0xbf
    b.hi .Luv_bad
    b .Luv_three_ok
.Luv_ed:
    cmp w6, #0x80
    b.lo .Luv_bad
    cmp w6, #0x9f
    b.hi .Luv_bad
.Luv_three_ok:
    add x2, x2, #3
    b .Luv_loop
.Luv_four:
    add x4, x2, #3
    cmp x4, x1
    b.hs .Luv_bad
    add x5, x2, #1
    add x8, x2, #2
    ldrb w6, [x0, x5]
    ldrb w7, [x0, x8]
    ldrb w9, [x0, x4]
    and w7, w7, #0xc0
    cmp w7, #0x80
    b.ne .Luv_bad
    and w9, w9, #0xc0
    cmp w9, #0x80
    b.ne .Luv_bad
    cmp w3, #0xf0
    b.eq .Luv_f0
    cmp w3, #0xf4
    b.eq .Luv_f4
    and w8, w6, #0xc0
    cmp w8, #0x80
    b.ne .Luv_bad
    b .Luv_four_ok
.Luv_f0:
    cmp w6, #0x90
    b.lo .Luv_bad
    cmp w6, #0xbf
    b.hi .Luv_bad
    b .Luv_four_ok
.Luv_f4:
    cmp w6, #0x80
    b.lo .Luv_bad
    cmp w6, #0x8f
    b.hi .Luv_bad
.Luv_four_ok:
    add x2, x2, #4
    b .Luv_loop
.Luv_ok:
    mov w0, #1
    ret
.Luv_bad:
    mov w0, #0
    ret
SIZE_FUNC(asmzip_utf8_valid)

.p2align 2
.globl SYM(asmzip_path_ok)
HIDDEN(asmzip_path_ok)
TYPE_FUNC(asmzip_path_ok)
# -----| return 1 when the entry name is a safe relative path, 0 otherwise
# Rejects: empty, leading '/', backslash, control bytes, drive letters,
# empty path parts, "." and ".." parts. A trailing '/' is allowed.
SYM(asmzip_path_ok):
    cbz x1, .Lpo_bad
    ldrb w2, [x0]
    cmp w2, #'/'
    b.eq .Lpo_bad
    cmp w2, #'\\'
    b.eq .Lpo_bad
    cmp x1, #2
    b.lo .Lpo_scan_start
    ldrb w3, [x0, #1]
    cmp w3, #':'
    b.ne .Lpo_scan_start
    orr w2, w2, #0x20
    cmp w2, #'a'
    b.lo .Lpo_scan_start
    cmp w2, #'z'
    b.ls .Lpo_bad
.Lpo_scan_start:
    # index and part start
    mov x2, #0
    mov x3, #0
.Lpo_byte:
    cmp x2, x1
    b.eq .Lpo_end_part
    ldrb w4, [x0, x2]
    cbz w4, .Lpo_bad
    cmp w4, #0x20
    b.lo .Lpo_bad
    cmp w4, #0x7f
    b.eq .Lpo_bad
    cmp w4, #'\\'
    b.eq .Lpo_bad
    cmp w4, #'/'
    b.eq .Lpo_slash
    add x2, x2, #1
    b .Lpo_byte
.Lpo_slash:
    # part is s[start..index)
    sub x5, x2, x3
    cbz x5, .Lpo_bad
    cmp x5, #1
    b.ne .Lpo_chk2
    ldrb w6, [x0, x3]
    cmp w6, #'.'
    b.eq .Lpo_bad
    b .Lpo_part_ok
.Lpo_chk2:
    cmp x5, #2
    b.ne .Lpo_part_ok
    ldrb w6, [x0, x3]
    cmp w6, #'.'
    b.ne .Lpo_part_ok
    add x7, x3, #1
    ldrb w6, [x0, x7]
    cmp w6, #'.'
    b.eq .Lpo_bad
.Lpo_part_ok:
    add x3, x2, #1
    add x2, x2, #1
    cmp x3, x1
    b.lo .Lpo_byte
    b .Lpo_ok
.Lpo_end_part:
    # last part (no trailing slash)
    sub x5, x2, x3
    cbz x5, .Lpo_bad
    cmp x5, #1
    b.ne .Lpo_end_chk2
    ldrb w6, [x0, x3]
    cmp w6, #'.'
    b.eq .Lpo_bad
    b .Lpo_ok
.Lpo_end_chk2:
    cmp x5, #2
    b.ne .Lpo_ok
    ldrb w6, [x0, x3]
    cmp w6, #'.'
    b.ne .Lpo_ok
    add x7, x3, #1
    ldrb w6, [x0, x7]
    cmp w6, #'.'
    b.eq .Lpo_bad
.Lpo_ok:
    mov w0, #1
    ret
.Lpo_bad:
    mov w0, #0
    ret
SIZE_FUNC(asmzip_path_ok)

GNU_STACK_NOTE
