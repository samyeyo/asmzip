# asmzip
# Copyright (c) 2027 Tine Samir
# MIT License

.intel_syntax noprefix

.macro LOAD_ADDR reg, symbol
    call 9f
9:  pop \reg
    add \reg, offset _GLOBAL_OFFSET_TABLE_ + 1
    lea \reg, \symbol@GOTOFF[\reg]
.endm

.macro DEF name
\name:
.endm

.macro GLBL name
.globl \name
.type \name, @function
.endm

.macro HIDE name
.hidden \name
.endm

.macro FSIZE name
.size \name, .-\name
.endm

.macro XCALL name
    call \name
.endm

.macro GNU_STACK
.section .note.GNU-stack,"",@progbits
.endm

.macro ENTER nloc
    push ebp
    mov ebp, esp
    and esp, -16
    sub esp, \nloc + 16
    mov dword ptr [ebp - 4], ebx
    mov dword ptr [ebp - 8], esi
    mov dword ptr [ebp - 12], edi
.endm

.macro LEAVE
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret
.endm

# -----| asmzip_io offsets
.equ IO_CTX,        0
.equ IO_READ_AT,    4
.equ IO_WRITE,      8
.equ IO_SEEK_WRITE, 12
.equ IO_SIZE,       16

# -----| option struct offsets
.equ WO_DEFMETHOD,  4
.equ WO_LEVEL,      5
.equ WO_ZIP64,      6
.equ EO_STRUCT,     0
.equ EO_METHOD,     4
.equ EO_LEVEL,      5
.equ EO_DOS_TIME,   8
.equ EO_DOS_DATE,   12
.equ EO_EXTATTR,    16
.equ EO_FLAGS,      20

# -----| writer record offsets
.equ REC_COMP,      0
.equ REC_UNCOMP,    8
.equ REC_LOCAL,     16
.equ REC_CRC,       24
.equ REC_TIME,      28
.equ REC_DATE,      32
.equ REC_ATTR,      36
.equ REC_NAME_OFF,  40
.equ REC_NAME_LEN,  44
.equ REC_METHOD,    46
.equ REC_FLAGS,     48
.equ REC_ISZIP64,   50
.equ REC_SIZE,      56

# -----| writer state offsets
.equ W_DEF,           0
.equ W_IO,            207224
.equ W_OUT_POS,       207228
.equ W_LOCAL_OFFSET,  207236
.equ W_DATA_OFFSET,   207244
.equ W_COMP_SIZE,     207252
.equ W_UNCOMP_SIZE,   207260
.equ W_CD_OFFSET,     207268
.equ W_ENTRY_COUNT,   207276
.equ W_NAME_USED,     207284
.equ W_CRC,           207292
.equ W_STATE,         207296
.equ W_METHOD,        207300
.equ W_DOS_TIME,      207304
.equ W_DOS_DATE,      207308
.equ W_EXTERNAL_ATTR, 207312
.equ W_ZIP64_MODE,    207316
.equ W_OUTBUF_LEN,    207320
.equ W_ENTRY_FLAGS,   207324
.equ W_NAME_LEN,      207326
.equ W_LEVEL,         207328
.equ W_DEFAULT_METHOD,207329
.equ W_CUR_ZIP64,     207330
.equ W_PATCH,         207331
.equ W_DESCRIPTOR,    207332
.equ W_IS_DIR,        207333
.equ W_DEF_STARTED,   207334
.equ W_ZIP64_ANY,     207335
.equ W_OUTBUF,        207336
.equ W_RECS,          211432
.equ W_NAMES,         3881392
.equ W_SIZE,          4143536

.equ IO_CHUNK,        4096

# -----| reader state offsets
.equ R_IO,                0
.equ R_LIMITS,            4
.equ L_MAX_ENTRIES,       0
.equ L_MAX_NAME,          8
.equ L_MAX_ENTRY_SIZE,    16
.equ L_MAX_TOTAL,         24
.equ L_MAX_RATIO,         32
.equ L_MAX_EXTRA,         40
.equ R_FILE_SIZE,         52
.equ R_CD_OFFSET,         60
.equ R_CD_SIZE,           68
.equ R_ENTRY_COUNT,       76
.equ R_TOTAL_UNCOMP,      84
.equ R_SCAN_POS,          92
.equ R_SCAN_INDEX,        100
.equ R_CUR_INDEX,         108
.equ R_CUR_LOCAL_OFFSET,  116
.equ R_CUR_DATA_OFFSET,   124
.equ R_CUR_COMP_SIZE,     132
.equ R_CUR_UNCOMP_SIZE,   140
.equ R_CUR_OUT_TOTAL,     148
.equ R_CUR_IN_FETCHED,    156
.equ R_CUR_CRC,           164
.equ R_CUR_METHOD,        168
.equ R_CUR_FLAGS,         172
.equ R_CUR_ZIP64,         176
.equ R_STATE,             180
.equ R_CUR_DOS_TIME,      184
.equ R_CUR_DOS_DATE,      188
.equ R_CUR_EXTERNAL_ATTR, 192
.equ R_CUR_NAME_LEN,      196
.equ R_IN_LEN,            200
.equ R_IN_POS,            204
.equ R_RESERVED,          208
.equ R_INF,               212
.equ R_INBUF,             40248
.equ R_NAMEBUF,           106296
.equ R_OVERLAP_DONE,      171832
.equ R_OVERLAP_TABLE,     171840
.equ R_OVERLAP_FLAGS,     25337664
.equ R_SIZE,              26386240
.equ OVERLAP_CAP,         1048576

# -----| entry info offsets
.equ INFO_NAME,     0
.equ INFO_NAME_LEN, 4
.equ INFO_METHOD,   8
.equ INFO_FLAGS,    10
.equ INFO_CRC,      12
.equ INFO_TIME,     16
.equ INFO_DATE,     20
.equ INFO_ATTR,     24
.equ INFO_COMP,     28
.equ INFO_UNCOMP,   36
.equ INFO_DATAOFF,  44
.equ INFO_ISDIR,    52
.equ INFO_ISZIP64,  53
.equ INFO_ISSYM,    54

.equ INBUF_SIZE,    66048

# -----| deflate state offsets
.equ D_INPTR,       72
.equ D_INLEFT,      76
.equ D_OUTPTR,      80
.equ D_OUTLEFT,     84
