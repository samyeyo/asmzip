# asmzip
# Copyright (c) 2027 Tine Samir
# MIT License

.intel_syntax noprefix

# -----| asmzip_io offsets
.equ IO_CTX,        0
.equ IO_READ_AT,    8
.equ IO_WRITE,      16
.equ IO_SEEK_WRITE, 24
.equ IO_SIZE,       32

# -----| reader state offsets
.equ R_IO,                0
.equ R_LIMITS,            8
.equ L_MAX_ENTRIES,       0
.equ L_MAX_NAME,          8
.equ L_MAX_ENTRY_SIZE,    16
.equ L_MAX_TOTAL,         24
.equ L_MAX_RATIO,         32
.equ L_MAX_EXTRA,         40
.equ R_FILE_SIZE,         56
.equ R_CD_OFFSET,         64
.equ R_CD_SIZE,           72
.equ R_ENTRY_COUNT,       80
.equ R_TOTAL_UNCOMP,      88
.equ R_SCAN_POS,          96
.equ R_SCAN_INDEX,        104
.equ R_CUR_INDEX,         112
.equ R_CUR_LOCAL_OFFSET,  120
.equ R_CUR_DATA_OFFSET,   128
.equ R_CUR_COMP_SIZE,     136
.equ R_CUR_UNCOMP_SIZE,   144
.equ R_CUR_OUT_TOTAL,     152
.equ R_CUR_IN_FETCHED,    160
.equ R_CUR_CRC,           168
.equ R_CUR_METHOD,        172
.equ R_CUR_FLAGS,         176
.equ R_CUR_ZIP64,         180
.equ R_STATE,             184
.equ R_CUR_DOS_TIME,      188
.equ R_CUR_DOS_DATE,      192
.equ R_CUR_EXTERNAL_ATTR, 196
.equ R_CUR_NAME_LEN,      200
.equ R_IN_LEN,            204
.equ R_IN_POS,            208
.equ R_RESERVED,          212
.equ R_INF,               216
.equ R_INBUF,             40272
.equ R_NAMEBUF,           106320
.equ R_OVERLAP_DONE,      171856
.equ R_OVERLAP_TABLE,     171864
.equ R_OVERLAP_FLAGS,     25337688
.equ R_SIZE,              26386264
.equ OVERLAP_CAP,         1048576

# -----| entry info offsets
.equ INFO_NAME,     0
.equ INFO_NAME_LEN, 8
.equ INFO_METHOD,   12
.equ INFO_FLAGS,    14
.equ INFO_CRC,      16
.equ INFO_TIME,     20
.equ INFO_DATE,     24
.equ INFO_ATTR,     28
.equ INFO_COMP,     32
.equ INFO_UNCOMP,   40
.equ INFO_DATAOFF,  48
.equ INFO_ISDIR,    56
.equ INFO_ISZIP64,  57
.equ INFO_ISSYM,    58

# -----| limits
.equ INBUF_SIZE,    66048

.text

# -----| read exactly n bytes at an absolute offset
# rdi = reader, rsi = offset, rdx = buf, rcx = n; returns 0 or ASMZIP_ERR_IO
.type r_read_at, @function
r_read_at:
    test rcx, rcx
    jz .Lra_ok
    push r14
    mov r14, rcx
    mov rax, qword ptr [rdi + R_IO]
    mov rdi, qword ptr [rax + IO_CTX]
    mov rax, qword ptr [rax + IO_READ_AT]
    call rax
    cmp rax, r14
    jne .Lra_fail
    xor eax, eax
    pop r14
    ret
.Lra_fail:
    mov eax, -2
    pop r14
    ret
.Lra_ok:
    xor eax, eax
    ret
.size r_read_at, .-r_read_at

# -----| find the central directory record of an entry
# rdi = reader, rsi = index; returns position or negative status
.type r_locate, @function
r_locate:
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi
    mov r12, rsi
    cmp r12, qword ptr [rbx + R_ENTRY_COUNT]
    jae .Llo_arg
    mov r13, qword ptr [rbx + R_SCAN_POS]
    mov r14, qword ptr [rbx + R_SCAN_INDEX]
    cmp r12, r14
    jae .Llo_go
    mov r13, qword ptr [rbx + R_CD_OFFSET]
    xor r14d, r14d
.Llo_go:
    cmp r14, r12
    jae .Llo_found
    mov rdi, rbx
    mov rsi, r13
    lea rdx, [rbx + R_INBUF]
    mov ecx, 46
    call r_read_at
    test eax, eax
    jnz .Llo_io
    lea r15, [rbx + R_INBUF]
    cmp dword ptr [r15], 0x02014b50
    jne .Llo_fmt
    movzx eax, word ptr [r15 + 28]
    movzx ecx, word ptr [r15 + 30]
    add rax, rcx
    movzx ecx, word ptr [r15 + 32]
    add rax, rcx
    add rax, 46
    add r13, rax
    mov rax, qword ptr [rbx + R_CD_OFFSET]
    add rax, qword ptr [rbx + R_CD_SIZE]
    cmp r13, rax
    ja .Llo_fmt
    inc r14
    jmp .Llo_go
.Llo_found:
    mov qword ptr [rbx + R_SCAN_POS], r13
    mov qword ptr [rbx + R_SCAN_INDEX], r14
    mov rax, r13
    jmp .Llo_ret
.Llo_arg:
    mov rax, -1
    jmp .Llo_ret
.Llo_io:
    mov rax, -2
    jmp .Llo_ret
.Llo_fmt:
    mov rax, -3
.Llo_ret:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
.size r_locate, .-r_locate

# -----| parse the ZIP64 extra field
# rdi = extra bytes, rsi = extra length, rdx = params block
# params block: [0] comp32, [4] uncomp32, [8] off32, [12] disk32,
#               [16] comp64 out, [24] uncomp64 out, [32] off64 out, [40] disk32 out
# returns 0 ok, -3 format, -4 unsupported disk number
.type r_z64_extra, @function
r_z64_extra:
    mov eax, dword ptr [rdx + 0]
    cmp eax, 0xFFFFFFFF
    je .Lzx_need
    mov eax, dword ptr [rdx + 4]
    cmp eax, 0xFFFFFFFF
    je .Lzx_need
    mov eax, dword ptr [rdx + 8]
    cmp eax, 0xFFFFFFFF
    je .Lzx_need
    mov eax, dword ptr [rdx + 12]
    cmp eax, 0xFFFF
    je .Lzx_need
    xor eax, eax
    ret
.Lzx_need:
    # cursor
    xor ecx, ecx
.Lzx_loop:
    lea r8, [rcx + 4]
    cmp r8, rsi
    ja .Lzx_bad
    movzx r9d, word ptr [rdi + rcx]
    movzx r10d, word ptr [rdi + rcx + 2]
    add r8, r10
    cmp r8, rsi
    ja .Lzx_bad
    cmp r9d, 1
    je .Lzx_found
    lea rcx, [rcx + r10 + 4]
    jmp .Lzx_loop
.Lzx_found:
    # data pointer and remaining bytes
    lea r8, [rdi + rcx + 4]
    mov r11, r10
    # uncompressed size
    mov eax, dword ptr [rdx + 4]
    cmp eax, 0xFFFFFFFF
    jne .Lzx_no_uncomp
    cmp r11, 8
    jb .Lzx_bad
    mov rax, qword ptr [r8]
    mov qword ptr [rdx + 24], rax
    add r8, 8
    sub r11, 8
.Lzx_no_uncomp:
    # compressed size
    mov eax, dword ptr [rdx + 0]
    cmp eax, 0xFFFFFFFF
    jne .Lzx_no_comp
    cmp r11, 8
    jb .Lzx_bad
    mov rax, qword ptr [r8]
    mov qword ptr [rdx + 16], rax
    add r8, 8
    sub r11, 8
.Lzx_no_comp:
    # local header offset
    mov eax, dword ptr [rdx + 8]
    cmp eax, 0xFFFFFFFF
    jne .Lzx_no_off
    cmp r11, 8
    jb .Lzx_bad
    mov rax, qword ptr [r8]
    mov qword ptr [rdx + 32], rax
    add r8, 8
    sub r11, 8
.Lzx_no_off:
    # disk number start
    mov eax, dword ptr [rdx + 12]
    cmp eax, 0xFFFF
    jne .Lzx_ok
    cmp r11, 4
    jb .Lzx_bad
    mov eax, dword ptr [r8]
    test eax, eax
    jnz .Lzx_disk
    mov dword ptr [rdx + 40], eax
.Lzx_ok:
    xor eax, eax
    ret
.Lzx_bad:
    mov eax, -3
    ret
.Lzx_disk:
    mov eax, -4
    ret
.size r_z64_extra, .-r_z64_extra

# -----| parse one central directory record, check fields and limits
# rdi = reader, rsi = CD record position
# Returns the CD record length (> 0) in rax, or a negative error in eax.
# Stores the parsed entry fields in the reader state (data offset is set by r_parse).
.type r_parse_cd, @function
r_parse_cd:
    test rdi, rdi
    jz .Lpc_arg_nopop
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 168
    mov rbx, rdi
    mov r12, rsi
    mov rax, qword ptr [rbx + R_CD_OFFSET]
    add rax, qword ptr [rbx + R_CD_SIZE]
    mov qword ptr [rsp + 120], rax
    # header must lie inside the central directory
    mov rdx, r12
    sub rdx, qword ptr [rbx + R_CD_OFFSET]
    jb .Lpc_fmt
    mov rax, qword ptr [rbx + R_CD_SIZE]
    cmp rdx, rax
    ja .Lpc_fmt
    sub rax, rdx
    cmp rax, 46
    jb .Lpc_fmt
    mov rdi, rbx
    mov rsi, r12
    lea rdx, [rbx + R_INBUF]
    mov ecx, 46
    call r_read_at
    test eax, eax
    jnz .Lpc_ret
    lea r13, [rbx + R_INBUF]
    cmp dword ptr [r13], 0x02014b50
    jne .Lpc_fmt
    movzx eax, word ptr [r13 + 8]
    mov dword ptr [rsp + 8], eax
    movzx eax, word ptr [r13 + 10]
    mov dword ptr [rsp + 12], eax
    movzx eax, word ptr [r13 + 12]
    mov dword ptr [rsp + 28], eax
    movzx eax, word ptr [r13 + 14]
    mov dword ptr [rsp + 32], eax
    mov eax, dword ptr [r13 + 16]
    mov dword ptr [rsp + 36], eax
    mov eax, dword ptr [r13 + 20]
    mov dword ptr [rsp + 72], eax
    mov eax, dword ptr [r13 + 24]
    mov dword ptr [rsp + 76], eax
    movzx eax, word ptr [r13 + 28]
    mov dword ptr [rsp + 16], eax
    movzx eax, word ptr [r13 + 30]
    mov dword ptr [rsp + 20], eax
    movzx eax, word ptr [r13 + 32]
    mov dword ptr [rsp + 24], eax
    movzx eax, word ptr [r13 + 34]
    mov dword ptr [rsp + 84], eax
    mov eax, dword ptr [r13 + 38]
    mov dword ptr [rsp + 40], eax
    mov eax, dword ptr [r13 + 42]
    mov dword ptr [rsp + 80], eax
    # name and extra lengths
    mov eax, dword ptr [rsp + 16]
    test eax, eax
    jz .Lpc_fmt
    cmp rax, qword ptr [rbx + R_LIMITS + L_MAX_NAME]
    ja .Lpc_limit
    mov eax, dword ptr [rsp + 20]
    cmp rax, qword ptr [rbx + R_LIMITS + L_MAX_EXTRA]
    ja .Lpc_limit
    # record bounds
    mov rax, 46
    mov ecx, dword ptr [rsp + 16]
    add rax, rcx
    jc .Lpc_fmt
    mov ecx, dword ptr [rsp + 20]
    add rax, rcx
    jc .Lpc_fmt
    mov ecx, dword ptr [rsp + 24]
    add rax, rcx
    jc .Lpc_fmt
    add rax, r12
    jc .Lpc_fmt
    cmp rax, qword ptr [rsp + 120]
    ja .Lpc_fmt
    # flags and method
    test dword ptr [rsp + 8], 0x2061
    jnz .Lpc_unsup
    cmp dword ptr [rsp + 12], 0
    je .Lpc_method_ok
    cmp dword ptr [rsp + 12], 8
    jne .Lpc_unsup
.Lpc_method_ok:
    mov eax, dword ptr [rsp + 84]
    test eax, eax
    jz .Lpc_disk_ok
    cmp eax, 0xFFFF
    jne .Lpc_unsup
.Lpc_disk_ok:
    # read the name
    mov eax, dword ptr [rsp + 16]
    mov rdi, rbx
    lea rsi, [r12 + 46]
    lea rdx, [rbx + R_NAMEBUF]
    mov ecx, eax
    call r_read_at
    test eax, eax
    jnz .Lpc_ret
    # default 64-bit values from the 32-bit fields
    mov eax, dword ptr [rsp + 72]
    mov qword ptr [rsp + 88], rax
    mov eax, dword ptr [rsp + 76]
    mov qword ptr [rsp + 96], rax
    mov eax, dword ptr [rsp + 80]
    mov qword ptr [rsp + 104], rax
    mov eax, dword ptr [rsp + 84]
    mov dword ptr [rsp + 112], eax
    mov dword ptr [rsp + 64], 0
    # ZIP64 markers
    mov eax, dword ptr [rsp + 72]
    cmp eax, 0xFFFFFFFF
    je .Lpc_need_extra
    mov eax, dword ptr [rsp + 76]
    cmp eax, 0xFFFFFFFF
    je .Lpc_need_extra
    mov eax, dword ptr [rsp + 80]
    cmp eax, 0xFFFFFFFF
    je .Lpc_need_extra
    mov eax, dword ptr [rsp + 84]
    cmp eax, 0xFFFF
    je .Lpc_need_extra
    jmp .Lpc_after_extra
.Lpc_need_extra:
    mov dword ptr [rsp + 64], 1
    mov eax, dword ptr [rsp + 20]
    test eax, eax
    jz .Lpc_fmt
    mov eax, dword ptr [rsp + 16]
    lea rsi, [r12 + 46]
    add rsi, rax
    mov rdi, rbx
    lea rdx, [rbx + R_INBUF]
    mov ecx, dword ptr [rsp + 20]
    call r_read_at
    test eax, eax
    jnz .Lpc_ret
    lea rdi, [rbx + R_INBUF]
    mov esi, dword ptr [rsp + 20]
    lea rdx, [rsp + 72]
    call r_z64_extra
    test eax, eax
    jz .Lpc_after_extra
    cmp eax, -4
    je .Lpc_unsup
    jmp .Lpc_fmt
.Lpc_after_extra:
    # stored entries need equal sizes
    cmp dword ptr [rsp + 12], 0
    jne .Lpc_not_store
    mov rax, qword ptr [rsp + 88]
    cmp rax, qword ptr [rsp + 96]
    jne .Lpc_size
.Lpc_not_store:
    mov rax, qword ptr [rsp + 96]
    cmp rax, qword ptr [rbx + R_LIMITS + L_MAX_ENTRY_SIZE]
    ja .Lpc_limit
    cmp rax, 1048576
    jbe .Lpc_ratio_ok
    mov rcx, qword ptr [rsp + 88]
    test rcx, rcx
    jz .Lpc_limit
    mov rax, rcx
    mul qword ptr [rbx + R_LIMITS + L_MAX_RATIO]
    test rdx, rdx
    jnz .Lpc_ratio_ok
    cmp qword ptr [rsp + 96], rax
    ja .Lpc_limit
.Lpc_ratio_ok:
    # local header offset must leave room for the 30-byte header
    mov rax, qword ptr [rsp + 104]
    mov rcx, qword ptr [rbx + R_CD_OFFSET]
    cmp rax, rcx
    jae .Lpc_offset
    sub rcx, rax
    cmp rcx, 30
    jb .Lpc_offset
    # store the entry fields
    mov qword ptr [rbx + R_CUR_LOCAL_OFFSET], rax
    mov rax, qword ptr [rsp + 88]
    mov qword ptr [rbx + R_CUR_COMP_SIZE], rax
    mov rax, qword ptr [rsp + 96]
    mov qword ptr [rbx + R_CUR_UNCOMP_SIZE], rax
    mov eax, dword ptr [rsp + 36]
    mov dword ptr [rbx + R_CUR_CRC], eax
    mov eax, dword ptr [rsp + 12]
    mov dword ptr [rbx + R_CUR_METHOD], eax
    mov eax, dword ptr [rsp + 8]
    mov dword ptr [rbx + R_CUR_FLAGS], eax
    mov eax, dword ptr [rsp + 64]
    mov dword ptr [rbx + R_CUR_ZIP64], eax
    mov eax, dword ptr [rsp + 28]
    mov dword ptr [rbx + R_CUR_DOS_TIME], eax
    mov eax, dword ptr [rsp + 32]
    mov dword ptr [rbx + R_CUR_DOS_DATE], eax
    mov eax, dword ptr [rsp + 40]
    mov dword ptr [rbx + R_CUR_EXTERNAL_ATTR], eax
    mov eax, dword ptr [rsp + 16]
    mov dword ptr [rbx + R_CUR_NAME_LEN], eax
    # return the CD record length
    mov eax, dword ptr [rsp + 16]
    add rax, 46
    mov ecx, dword ptr [rsp + 20]
    add rax, rcx
    mov ecx, dword ptr [rsp + 24]
    add rax, rcx
    jmp .Lpc_ret
.Lpc_fmt:
    mov eax, -3
    jmp .Lpc_ret
.Lpc_unsup:
    mov eax, -4
    jmp .Lpc_ret
.Lpc_size:
    mov eax, -6
    jmp .Lpc_ret
.Lpc_limit:
    mov eax, -7
    jmp .Lpc_ret
.Lpc_offset:
    mov eax, -11
.Lpc_ret:
    add rsp, 168
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
.Lpc_arg_nopop:
    mov eax, -1
    ret
.size r_parse_cd, .-r_parse_cd

# -----| parse one central directory record and validate its local header
# rdi = reader, rsi = CD record position, rdx = info or NULL; returns 0 or error
.type r_parse, @function
r_parse:
    test rdi, rdi
    jz .Lrp_arg_nopop
    push rbx
    push r12
    push r13
    sub rsp, 16
    mov rbx, rdi
    mov r13, rdx
    xor edx, edx
    call r_parse_cd
    test eax, eax
    js .Lrp_ret
    mov r12, qword ptr [rbx + R_CUR_LOCAL_OFFSET]
    mov rdi, rbx
    mov rsi, r12
    lea rdx, [rbx + R_INBUF]
    mov ecx, 30
    call r_read_at
    test eax, eax
    jnz .Lrp_ret
    lea rdi, [rbx + R_INBUF]
    cmp dword ptr [rdi], 0x04034b50
    jne .Lrp_fmt
    movzx eax, word ptr [rdi + 8]
    cmp eax, dword ptr [rbx + R_CUR_METHOD]
    jne .Lrp_fmt
    movzx eax, word ptr [rdi + 26]
    cmp eax, dword ptr [rbx + R_CUR_NAME_LEN]
    jne .Lrp_fmt
    # data offset and bounds
    movzx ecx, word ptr [rdi + 28]
    lea rax, [r12 + 30]
    mov edx, dword ptr [rbx + R_CUR_NAME_LEN]
    add rax, rdx
    add rax, rcx
    jc .Lrp_offset
    mov rdx, qword ptr [rbx + R_CD_OFFSET]
    cmp rax, rdx
    ja .Lrp_offset
    sub rdx, rax
    cmp qword ptr [rbx + R_CUR_COMP_SIZE], rdx
    ja .Lrp_offset
    mov qword ptr [rsp + 0], rax
    # local name must match the central directory name
    mov rdi, rbx
    lea rsi, [r12 + 30]
    lea rdx, [rbx + R_INBUF]
    mov ecx, dword ptr [rbx + R_CUR_NAME_LEN]
    call r_read_at
    test eax, eax
    jnz .Lrp_ret
    lea rsi, [rbx + R_NAMEBUF]
    lea rdi, [rbx + R_INBUF]
    mov ecx, dword ptr [rbx + R_CUR_NAME_LEN]
    repe cmpsb
    jne .Lrp_fmt
    mov rax, qword ptr [rsp + 0]
    mov qword ptr [rbx + R_CUR_DATA_OFFSET], rax
    # optional info block
    test r13, r13
    jz .Lrp_ok
    lea rax, [rbx + R_NAMEBUF]
    mov qword ptr [r13 + INFO_NAME], rax
    mov eax, dword ptr [rbx + R_CUR_NAME_LEN]
    mov dword ptr [r13 + INFO_NAME_LEN], eax
    mov eax, dword ptr [rbx + R_CUR_METHOD]
    mov word ptr [r13 + INFO_METHOD], ax
    mov eax, dword ptr [rbx + R_CUR_FLAGS]
    mov word ptr [r13 + INFO_FLAGS], ax
    mov eax, dword ptr [rbx + R_CUR_CRC]
    mov dword ptr [r13 + INFO_CRC], eax
    mov eax, dword ptr [rbx + R_CUR_DOS_TIME]
    mov dword ptr [r13 + INFO_TIME], eax
    mov eax, dword ptr [rbx + R_CUR_DOS_DATE]
    mov dword ptr [r13 + INFO_DATE], eax
    mov eax, dword ptr [rbx + R_CUR_EXTERNAL_ATTR]
    mov dword ptr [r13 + INFO_ATTR], eax
    mov rax, qword ptr [rbx + R_CUR_COMP_SIZE]
    mov qword ptr [r13 + INFO_COMP], rax
    mov rax, qword ptr [rbx + R_CUR_UNCOMP_SIZE]
    mov qword ptr [r13 + INFO_UNCOMP], rax
    mov rax, qword ptr [rbx + R_CUR_DATA_OFFSET]
    mov qword ptr [r13 + INFO_DATAOFF], rax
    mov eax, dword ptr [rbx + R_CUR_ZIP64]
    mov byte ptr [r13 + INFO_ISZIP64], al
    xor eax, eax
    mov ecx, dword ptr [rbx + R_CUR_NAME_LEN]
    cmp byte ptr [rbx + rcx + R_NAMEBUF - 1], '/'
    je .Lrp_dir_set
    test dword ptr [rbx + R_CUR_EXTERNAL_ATTR], 0x10
    jz .Lrp_dir_store
.Lrp_dir_set:
    mov eax, 1
.Lrp_dir_store:
    mov byte ptr [r13 + INFO_ISDIR], al
    mov eax, dword ptr [rbx + R_CUR_EXTERNAL_ATTR]
    shr eax, 16
    and eax, 0xF000
    cmp eax, 0xA000
    sete al
    movzx eax, al
    mov byte ptr [r13 + INFO_ISSYM], al
    mov byte ptr [r13 + INFO_ISSYM + 1], 0
.Lrp_ok:
    xor eax, eax
    jmp .Lrp_ret
.Lrp_fmt:
    mov eax, -3
    jmp .Lrp_ret
.Lrp_offset:
    mov eax, -11
.Lrp_ret:
    add rsp, 16
    pop r13
    pop r12
    pop rbx
    ret
.Lrp_arg_nopop:
    mov eax, -1
    ret
.size r_parse, .-r_parse

.globl asmzip_reader_size
# -----| get reader state size in bytes
.type asmzip_reader_size, @function
asmzip_reader_size:
    mov eax, R_SIZE
    ret
.size asmzip_reader_size, .-asmzip_reader_size

.globl asmzip_reader_init
# -----| initialise reader state and read the central directory
.type asmzip_reader_init, @function
asmzip_reader_init:
    test rdi, rdi
    jz .Lri_arg_nopop
    test rsi, rsi
    jz .Lri_arg_nopop
    cmp qword ptr [rsi + IO_READ_AT], 0
    je .Lri_arg_nopop
    cmp qword ptr [rsi + IO_SIZE], 0
    je .Lri_arg_nopop
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 88
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov rdi, rbx
    xor eax, eax
    mov ecx, R_OVERLAP_TABLE
    rep stosb
    mov qword ptr [rbx + R_IO], r12
    mov qword ptr [rbx + R_LIMITS + L_MAX_ENTRIES], 1000000
    mov qword ptr [rbx + R_LIMITS + L_MAX_NAME], 4096
    mov qword ptr [rbx + R_LIMITS + L_MAX_ENTRY_SIZE], 1073741824
    mov rax, 4294967296
    mov qword ptr [rbx + R_LIMITS + L_MAX_TOTAL], rax
    mov qword ptr [rbx + R_LIMITS + L_MAX_RATIO], 1000
    mov qword ptr [rbx + R_LIMITS + L_MAX_EXTRA], 65535
    test r13, r13
    jz .Lri_limits_done
    mov rax, qword ptr [r13 + L_MAX_ENTRIES]
    test rax, rax
    jz .Lri_lim1
    mov qword ptr [rbx + R_LIMITS + L_MAX_ENTRIES], rax
.Lri_lim1:
    mov rax, qword ptr [r13 + L_MAX_NAME]
    test rax, rax
    jz .Lri_lim2
    mov qword ptr [rbx + R_LIMITS + L_MAX_NAME], rax
.Lri_lim2:
    mov rax, qword ptr [r13 + L_MAX_ENTRY_SIZE]
    test rax, rax
    jz .Lri_lim3
    mov qword ptr [rbx + R_LIMITS + L_MAX_ENTRY_SIZE], rax
.Lri_lim3:
    mov rax, qword ptr [r13 + L_MAX_TOTAL]
    test rax, rax
    jz .Lri_lim4
    mov qword ptr [rbx + R_LIMITS + L_MAX_TOTAL], rax
.Lri_lim4:
    mov rax, qword ptr [r13 + L_MAX_RATIO]
    test rax, rax
    jz .Lri_lim5
    mov qword ptr [rbx + R_LIMITS + L_MAX_RATIO], rax
.Lri_lim5:
    mov rax, qword ptr [r13 + L_MAX_EXTRA]
    test rax, rax
    jz .Lri_limits_done
    mov qword ptr [rbx + R_LIMITS + L_MAX_EXTRA], rax
.Lri_limits_done:
    cmp qword ptr [rbx + R_LIMITS + L_MAX_NAME], 65535
    jbe .Lri_name_ok
    mov qword ptr [rbx + R_LIMITS + L_MAX_NAME], 65535
.Lri_name_ok:
    cmp qword ptr [rbx + R_LIMITS + L_MAX_EXTRA], 65535
    jbe .Lri_extra_ok
    mov qword ptr [rbx + R_LIMITS + L_MAX_EXTRA], 65535
.Lri_extra_ok:
    # input size
    mov rax, qword ptr [r12 + IO_SIZE]
    mov rdi, qword ptr [r12 + IO_CTX]
    call rax
    cmp rax, 22
    jb .Lri_fmt
    mov qword ptr [rbx + R_FILE_SIZE], rax
    # read the tail for the end of central directory record
    mov ecx, 65557
    cmp rax, rcx
    jae .Lri_tail_size
    mov rcx, rax
.Lri_tail_size:
    mov r14, rcx
    mov rax, qword ptr [rbx + R_FILE_SIZE]
    sub rax, r14
    mov qword ptr [rsp + 64], rax
    mov rdi, rbx
    mov rsi, rax
    lea rdx, [rbx + R_INBUF]
    mov rcx, r14
    call r_read_at
    test eax, eax
    jnz .Lri_ret
    mov r15, r14
    sub r15, 22
.Lri_scan_loop:
    lea rax, [rbx + R_INBUF]
    cmp dword ptr [rax + r15], 0x06054b50
    jne .Lri_scan_next
    movzx ecx, word ptr [rax + r15 + 20]
    lea rdx, [r15 + 22]
    add rdx, rcx
    cmp rdx, r14
    je .Lri_scan_found
.Lri_scan_next:
    test r15, r15
    jz .Lri_fmt
    dec r15
    jmp .Lri_scan_loop
.Lri_scan_found:
    mov rax, qword ptr [rsp + 64]
    add rax, r15
    mov qword ptr [rsp + 0], rax
    lea r13, [rbx + R_INBUF]
    add r13, r15
    movzx eax, word ptr [r13 + 4]
    test eax, eax
    jnz .Lri_unsup
    movzx eax, word ptr [r13 + 6]
    test eax, eax
    jnz .Lri_unsup
    movzx eax, word ptr [r13 + 8]
    movzx ecx, word ptr [r13 + 10]
    cmp eax, ecx
    jne .Lri_unsup
    mov r14d, ecx
    mov r8d, dword ptr [r13 + 12]
    mov r9d, dword ptr [r13 + 16]
    cmp r14d, 0xFFFF
    je .Lri_eocd_z64
    cmp r8d, -1
    je .Lri_eocd_z64
    cmp r9d, -1
    je .Lri_eocd_z64
    mov qword ptr [rsp + 16], r14
    mov qword ptr [rsp + 32], r8
    mov qword ptr [rsp + 24], r9
    jmp .Lri_after_eocd
.Lri_eocd_z64:
    cmp qword ptr [rsp + 0], 20
    jb .Lri_fmt
    mov rax, qword ptr [rsp + 0]
    sub rax, 20
    mov qword ptr [rsp + 72], rax
    mov rdi, rbx
    mov rsi, rax
    lea rdx, [rbx + R_INBUF]
    mov ecx, 20
    call r_read_at
    test eax, eax
    jnz .Lri_ret
    lea r13, [rbx + R_INBUF]
    cmp dword ptr [r13], 0x07064b50
    jne .Lri_fmt
    cmp dword ptr [r13 + 4], 0
    jne .Lri_unsup
    mov r14, qword ptr [r13 + 8]
    cmp dword ptr [r13 + 16], 1
    jne .Lri_unsup
    mov rax, qword ptr [rsp + 72]
    cmp r14, rax
    jae .Lri_offset
    sub rax, r14
    cmp rax, 56
    jb .Lri_offset
    mov rdi, rbx
    mov rsi, r14
    lea rdx, [rbx + R_INBUF]
    mov ecx, 56
    call r_read_at
    test eax, eax
    jnz .Lri_ret
    lea r13, [rbx + R_INBUF]
    cmp dword ptr [r13], 0x06064b50
    jne .Lri_fmt
    mov rax, qword ptr [r13 + 4]
    cmp rax, 44
    jb .Lri_fmt
    mov rcx, qword ptr [rsp + 72]
    sub rcx, r14
    sub rcx, 12
    jc .Lri_fmt
    cmp rax, rcx
    ja .Lri_fmt
    cmp dword ptr [r13 + 16], 0
    jne .Lri_unsup
    cmp dword ptr [r13 + 20], 0
    jne .Lri_unsup
    mov rax, qword ptr [r13 + 24]
    cmp rax, qword ptr [r13 + 32]
    jne .Lri_unsup
    mov qword ptr [rsp + 16], rax
    mov r8, qword ptr [r13 + 40]
    mov r9, qword ptr [r13 + 48]
    mov qword ptr [rsp + 32], r8
    mov qword ptr [rsp + 24], r9
.Lri_after_eocd:
    mov rax, qword ptr [rsp + 16]
    cmp rax, qword ptr [rbx + R_LIMITS + L_MAX_ENTRIES]
    ja .Lri_limit
    mov r8, qword ptr [rsp + 24]
    mov r9, qword ptr [rsp + 32]
    mov rcx, qword ptr [rbx + R_FILE_SIZE]
    cmp r8, rcx
    ja .Lri_offset
    sub rcx, r8
    cmp r9, rcx
    ja .Lri_offset
    mov rax, r8
    add rax, r9
    jc .Lri_offset
    mov qword ptr [rsp + 8], rax
    cmp rax, qword ptr [rsp + 0]
    ja .Lri_offset
    mov qword ptr [rsp + 40], r8
    mov rax, qword ptr [rsp + 16]
    mov qword ptr [rsp + 48], rax
    mov qword ptr [rsp + 56], 0
    mov qword ptr [rbx + R_CD_OFFSET], r8
    mov qword ptr [rbx + R_CD_SIZE], r9
.Lri_cd_loop:
    cmp qword ptr [rsp + 48], 0
    je .Lri_cd_done
    mov rdi, rbx
    mov rsi, qword ptr [rsp + 40]
    xor edx, edx
    call r_parse_cd
    test eax, eax
    js .Lri_ret
    add qword ptr [rsp + 40], rax
    mov rax, qword ptr [rbx + R_CUR_UNCOMP_SIZE]
    add rax, qword ptr [rsp + 56]
    jc .Lri_limit
    cmp rax, qword ptr [rbx + R_LIMITS + L_MAX_TOTAL]
    ja .Lri_limit
    mov qword ptr [rsp + 56], rax
    dec qword ptr [rsp + 48]
    jmp .Lri_cd_loop
.Lri_cd_done:
    mov rax, qword ptr [rsp + 24]
    mov qword ptr [rbx + R_SCAN_POS], rax
    mov rax, qword ptr [rsp + 16]
    mov qword ptr [rbx + R_ENTRY_COUNT], rax
    mov rax, qword ptr [rsp + 56]
    mov qword ptr [rbx + R_TOTAL_UNCOMP], rax
    mov qword ptr [rbx + R_SCAN_INDEX], 0
    mov dword ptr [rbx + R_STATE], 0
    xor eax, eax
    jmp .Lri_ret
.Lri_fmt:
    mov eax, -3
    jmp .Lri_ret
.Lri_unsup:
    mov eax, -4
    jmp .Lri_ret
.Lri_size:
    mov eax, -6
    jmp .Lri_ret
.Lri_limit:
    mov eax, -7
    jmp .Lri_ret
.Lri_offset:
    mov eax, -11
.Lri_ret:
    add rsp, 88
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
.Lri_arg_nopop:
    mov eax, -1
    ret
.size asmzip_reader_init, .-asmzip_reader_init

.globl asmzip_reader_count
# -----| get the archive entry count
.type asmzip_reader_count, @function
asmzip_reader_count:
    test rdi, rdi
    jz .Lrc_zero
    mov rax, qword ptr [rdi + R_ENTRY_COUNT]
    ret
.Lrc_zero:
    xor eax, eax
    ret
.size asmzip_reader_count, .-asmzip_reader_count

.globl asmzip_reader_entry
# -----| get info for one entry
.type asmzip_reader_entry, @function
asmzip_reader_entry:
    test rdi, rdi
    jz .Lre_arg_nopop
    test rdx, rdx
    jz .Lre_arg_nopop
    push rbx
    push r12
    push r13
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    cmp dword ptr [rbx + R_STATE], 0
    jne .Lre_state
    mov rdi, rbx
    mov rsi, r12
    call r_locate
    test rax, rax
    js .Lre_ret
    mov rdi, rbx
    mov rsi, rax
    mov rdx, r13
    call r_parse
    jmp .Lre_ret
.Lre_state:
    mov eax, -12
.Lre_ret:
    pop r13
    pop r12
    pop rbx
    ret
.Lre_arg_nopop:
    mov eax, -1
    ret
.size asmzip_reader_entry, .-asmzip_reader_entry

# -----| reject entries whose footprints overlap
# rdi = reader, rsi = chosen index, rdx = chosen start, rcx = chosen end
.type r_check_overlap, @function
r_check_overlap:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24
    mov rbx, rdi
    mov qword ptr [rsp + 0], rsi
    mov qword ptr [rsp + 8], rdx
    mov qword ptr [rsp + 16], rcx
    xor r12d, r12d
.Lco_loop:
    cmp r12, qword ptr [rbx + R_ENTRY_COUNT]
    jae .Lco_ok
    cmp r12, qword ptr [rsp + 0]
    je .Lco_next
    mov rdi, rbx
    mov rsi, r12
    call r_locate
    test rax, rax
    js .Lco_ret
    mov rdi, rbx
    mov rsi, rax
    xor edx, edx
    call r_parse
    test eax, eax
    jnz .Lco_ret
    mov r14, qword ptr [rbx + R_CUR_LOCAL_OFFSET]
    mov r15, qword ptr [rbx + R_CUR_DATA_OFFSET]
    add r15, qword ptr [rbx + R_CUR_COMP_SIZE]
    mov rax, qword ptr [rsp + 8]
    cmp rax, r15
    jae .Lco_next
    mov rax, qword ptr [rsp + 16]
    cmp r14, rax
    jae .Lco_next
    mov eax, -10
    jmp .Lco_ret
.Lco_next:
    inc r12
    jmp .Lco_loop
.Lco_ok:
    xor eax, eax
.Lco_ret:
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
.size r_check_overlap, .-r_check_overlap

# -----| sift down one entry in the overlap max-heap
# rdi = table base, rsi = root, rdx = count
.type r_ov_sift_down, @function
r_ov_sift_down:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
.Lsd_loop:
    lea r14, [r12 + r12 + 1]
    cmp r14, r13
    jae .Lsd_done
    lea r15, [r14 + 1]
    cmp r15, r13
    jae .Lsd_have
    lea rax, [r14 + r14*2]
    shl rax, 3
    add rax, rbx
    mov rcx, qword ptr [rax]
    mov rdx, qword ptr [rax + 24]
    cmp rcx, rdx
    jae .Lsd_have
    mov r14, r15
.Lsd_have:
    lea rax, [r14 + r14*2]
    shl rax, 3
    add rax, rbx
    lea rcx, [r12 + r12*2]
    shl rcx, 3
    add rcx, rbx
    mov rdx, qword ptr [rcx]
    mov rsi, qword ptr [rax]
    cmp rdx, rsi
    jae .Lsd_done
    mov r8, qword ptr [rcx]
    mov r9, qword ptr [rcx + 8]
    mov r10, qword ptr [rcx + 16]
    mov r11, qword ptr [rax]
    mov rsi, qword ptr [rax + 8]
    mov rdi, qword ptr [rax + 16]
    mov qword ptr [rcx], r11
    mov qword ptr [rcx + 8], rsi
    mov qword ptr [rcx + 16], rdi
    mov qword ptr [rax], r8
    mov qword ptr [rax + 8], r9
    mov qword ptr [rax + 16], r10
    mov r12, r14
    jmp .Lsd_loop
.Lsd_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
.size r_ov_sift_down, .-r_ov_sift_down

# -----| build sorted entry footprints and flag overlapping entries once
# rdi = reader; returns 0 or negative status
.type r_overlap_build, @function
r_overlap_build:
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 24
    mov rbx, rdi
    mov r12, qword ptr [rbx + R_ENTRY_COUNT]
    mov rax, OVERLAP_CAP
    cmp r12, rax
    ja .Lob_limit
    lea r13, [rbx + R_OVERLAP_TABLE]
    xor r14d, r14d
.Lob_fill:
    cmp r14, r12
    jae .Lob_filled
    mov rdi, rbx
    mov rsi, r14
    call r_locate
    test rax, rax
    js .Lob_fail
    mov rsi, rax
    mov rdi, rbx
    xor edx, edx
    call r_parse
    test eax, eax
    jnz .Lob_fail
    lea r9, [r14 + r14*2]
    shl r9, 3
    add r9, r13
    mov rax, qword ptr [rbx + R_CUR_LOCAL_OFFSET]
    mov qword ptr [r9], rax
    mov r10, qword ptr [rbx + R_CUR_DATA_OFFSET]
    add r10, qword ptr [rbx + R_CUR_COMP_SIZE]
    mov qword ptr [r9 + 8], r10
    mov qword ptr [r9 + 16], r14
    inc r14
    jmp .Lob_fill
.Lob_filled:
    mov r14, r12
    shr r14, 1
.Lob_heap:
    test r14, r14
    jz .Lob_heap_done
    dec r14
    mov rdi, r13
    mov rsi, r14
    mov rdx, r12
    call r_ov_sift_down
    jmp .Lob_heap
.Lob_heap_done:
    mov r14, r12
.Lob_sort:
    cmp r14, 1
    jbe .Lob_sorted
    dec r14
    lea r9, [r14 + r14*2]
    shl r9, 3
    add r9, r13
    mov r8, qword ptr [r13]
    mov r10, qword ptr [r13 + 8]
    mov r11, qword ptr [r13 + 16]
    mov rcx, qword ptr [r9]
    mov rdx, qword ptr [r9 + 8]
    mov rax, qword ptr [r9 + 16]
    mov qword ptr [r13], rcx
    mov qword ptr [r13 + 8], rdx
    mov qword ptr [r13 + 16], rax
    mov qword ptr [r9], r8
    mov qword ptr [r9 + 8], r10
    mov qword ptr [r9 + 16], r11
    mov rdi, r13
    xor esi, esi
    mov rdx, r14
    call r_ov_sift_down
    jmp .Lob_sort
.Lob_sorted:
    lea rbp, [rbx + R_OVERLAP_FLAGS]
    xor r14d, r14d
.Lob_zero:
    cmp r14, r12
    jae .Lob_sweep
    mov byte ptr [rbp + r14], 0
    inc r14
    jmp .Lob_zero
.Lob_sweep:
    test r12, r12
    jz .Lob_mark_done
    mov r14, qword ptr [r13 + 8]
    mov r15, qword ptr [r13 + 16]
    mov rcx, 1
.Lob_sweep_loop:
    cmp rcx, r12
    jae .Lob_mark_done
    lea r9, [rcx + rcx*2]
    shl r9, 3
    add r9, r13
    mov r8, qword ptr [r9]
    mov r10, qword ptr [r9 + 8]
    mov r11, qword ptr [r9 + 16]
    cmp r8, r14
    jae .Lob_no_mark
    mov byte ptr [rbp + r11], 1
    mov byte ptr [rbp + r15], 1
.Lob_no_mark:
    cmp r10, r14
    jbe .Lob_next
    mov r14, r10
    mov r15, r11
.Lob_next:
    inc rcx
    jmp .Lob_sweep_loop
.Lob_mark_done:
    mov qword ptr [rbx + R_OVERLAP_DONE], 1
    xor eax, eax
    jmp .Lob_ret
.Lob_limit:
    mov eax, -7
.Lob_fail:
    movsxd rax, eax
    mov qword ptr [rbx + R_OVERLAP_DONE], rax
.Lob_ret:
    add rsp, 24
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
.size r_overlap_build, .-r_overlap_build

.globl asmzip_entry_open
# -----| open one entry for extraction
.type asmzip_entry_open, @function
asmzip_entry_open:
    test rdi, rdi
    jz .Leo_arg_nopop
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 72
    mov rbx, rdi
    mov qword ptr [rsp + 0], rsi
    cmp dword ptr [rbx + R_STATE], 0
    jne .Leo_state
    mov rdi, rbx
    mov rsi, qword ptr [rsp + 0]
    call r_locate
    test rax, rax
    js .Leo_ret
    mov rdi, rbx
    mov rsi, rax
    xor edx, edx
    call r_parse
    test eax, eax
    jnz .Leo_ret
    # path safety
    lea rdi, [rbx + R_NAMEBUF]
    mov esi, dword ptr [rbx + R_CUR_NAME_LEN]
    call asmzip_path_ok
    test eax, eax
    jz .Leo_path
    test dword ptr [rbx + R_CUR_FLAGS], 0x0800
    jz .Leo_utf8_ok
    lea rdi, [rbx + R_NAMEBUF]
    mov esi, dword ptr [rbx + R_CUR_NAME_LEN]
    call asmzip_utf8_valid
    test eax, eax
    jz .Leo_path
.Leo_utf8_ok:
    # symlink check
    mov eax, dword ptr [rbx + R_CUR_EXTERNAL_ATTR]
    shr eax, 16
    and eax, 0xF000
    cmp eax, 0xA000
    je .Leo_symlink
    # overlap check: built once per archive
    mov rax, qword ptr [rbx + R_OVERLAP_DONE]
    test rax, rax
    jz .Leo_ov_build
    cmp rax, 1
    je .Leo_ov_ready
    jmp .Leo_ret
.Leo_ov_build:
    mov rdi, rbx
    call r_overlap_build
    test eax, eax
    jnz .Leo_ret
.Leo_ov_ready:
    mov rsi, qword ptr [rsp + 0]
    lea rax, [rbx + R_OVERLAP_FLAGS]
    cmp byte ptr [rax + rsi], 0
    jne .Leo_overlap
    # reload the chosen entry after the scan
    mov rdi, rbx
    mov rsi, qword ptr [rsp + 0]
    call r_locate
    test rax, rax
    js .Leo_ret
    mov rdi, rbx
    mov rsi, rax
    xor edx, edx
    call r_parse
    test eax, eax
    jnz .Leo_ret
    cmp dword ptr [rbx + R_CUR_METHOD], 8
    jne .Leo_no_inflate
    lea rdi, [rbx + R_INF]
    mov esi, 2
    call asmgz_inflate_init_format
    test eax, eax
    jnz .Leo_deflate
.Leo_no_inflate:
    mov qword ptr [rbx + R_CUR_OUT_TOTAL], 0
    mov qword ptr [rbx + R_CUR_IN_FETCHED], 0
    mov dword ptr [rbx + R_IN_LEN], 0
    mov dword ptr [rbx + R_IN_POS], 0
    mov dword ptr [rbx + R_RESERVED], 0
    mov dword ptr [rbx + R_STATE], 1
    xor eax, eax
    jmp .Leo_ret
.Leo_path:
    mov eax, -8
    jmp .Leo_ret
.Leo_overlap:
    mov eax, -10
    jmp .Leo_ret
.Leo_symlink:
    mov eax, -9
    jmp .Leo_ret
.Leo_state:
    mov eax, -12
    jmp .Leo_ret
.Leo_deflate:
    mov eax, -13
.Leo_ret:
    add rsp, 72
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
.Leo_arg_nopop:
    mov eax, -1
    ret
.size asmzip_entry_open, .-asmzip_entry_open

.globl asmzip_entry_read
# -----| read uncompressed data from the open entry
.type asmzip_entry_read, @function
asmzip_entry_read:
    test rdi, rdi
    jz .Ler_arg_nopop
    test rcx, rcx
    jz .Ler_arg_nopop
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 72
    mov rbx, rdi
    mov qword ptr [rsp + 0], rsi
    mov qword ptr [rsp + 8], rdx
    mov qword ptr [rsp + 16], rcx
    mov qword ptr [rcx], 0
    mov eax, dword ptr [rbx + R_STATE]
    cmp eax, 2
    je .Ler_done_zero
    cmp eax, 1
    jne .Ler_state
    test rdx, rdx
    jz .Ler_arg
    test rsi, rsi
    jz .Ler_arg
    cmp dword ptr [rbx + R_CUR_METHOD], 0
    jne .Ler_deflate
    # stored entry
    mov r12, qword ptr [rbx + R_CUR_COMP_SIZE]
    sub r12, qword ptr [rbx + R_CUR_OUT_TOTAL]
    jnz .Ler_store_copy
    mov eax, dword ptr [rbx + R_RESERVED]
    cmp eax, dword ptr [rbx + R_CUR_CRC]
    jne .Ler_crc
    mov rax, qword ptr [rbx + R_CUR_OUT_TOTAL]
    cmp rax, qword ptr [rbx + R_CUR_UNCOMP_SIZE]
    jne .Ler_size
    mov dword ptr [rbx + R_STATE], 2
    jmp .Ler_done_zero
.Ler_store_copy:
    mov r13, qword ptr [rsp + 8]
    cmp r13, r12
    jbe .Ler_store_n_ok
    mov r13, r12
.Ler_store_n_ok:
    mov rdi, rbx
    mov rsi, qword ptr [rbx + R_CUR_DATA_OFFSET]
    add rsi, qword ptr [rbx + R_CUR_OUT_TOTAL]
    mov rdx, qword ptr [rsp + 0]
    mov rcx, r13
    call r_read_at
    test eax, eax
    jnz .Ler_ret
    mov edi, dword ptr [rbx + R_RESERVED]
    mov rsi, qword ptr [rsp + 0]
    mov rdx, r13
    call asmgz_crc32_update
    mov dword ptr [rbx + R_RESERVED], eax
    add qword ptr [rbx + R_CUR_OUT_TOTAL], r13
    mov rcx, qword ptr [rsp + 16]
    mov qword ptr [rcx], r13
    mov rax, qword ptr [rbx + R_CUR_OUT_TOTAL]
    cmp rax, qword ptr [rbx + R_CUR_COMP_SIZE]
    jne .Ler_ok
    mov eax, dword ptr [rbx + R_RESERVED]
    cmp eax, dword ptr [rbx + R_CUR_CRC]
    jne .Ler_crc
    mov rax, qword ptr [rbx + R_CUR_OUT_TOTAL]
    cmp rax, qword ptr [rbx + R_CUR_UNCOMP_SIZE]
    jne .Ler_size
    mov dword ptr [rbx + R_STATE], 2
    mov eax, 1
    jmp .Ler_ret
.Ler_deflate:
    mov qword ptr [rsp + 24], 0
.Ler_df_loop:
    mov rax, qword ptr [rsp + 8]
    sub rax, qword ptr [rsp + 24]
    jz .Ler_df_ok
    mov qword ptr [rsp + 56], rax
    mov rax, qword ptr [rsp + 0]
    add rax, qword ptr [rsp + 24]
    mov qword ptr [rsp + 48], rax
    mov eax, dword ptr [rbx + R_IN_POS]
    mov ecx, dword ptr [rbx + R_IN_LEN]
    sub ecx, eax
    jnz .Ler_df_have_in
    mov rdx, qword ptr [rbx + R_CUR_COMP_SIZE]
    sub rdx, qword ptr [rbx + R_CUR_IN_FETCHED]
    jz .Ler_df_have_in
    mov rcx, INBUF_SIZE
    cmp rcx, rdx
    jbe .Ler_df_fetch_n
    mov rcx, rdx
.Ler_df_fetch_n:
    mov r13, rcx
    mov rdi, rbx
    mov rsi, qword ptr [rbx + R_CUR_DATA_OFFSET]
    add rsi, qword ptr [rbx + R_CUR_IN_FETCHED]
    lea rdx, [rbx + R_INBUF]
    mov rcx, r13
    call r_read_at
    test eax, eax
    jnz .Ler_df_err_done
    add qword ptr [rbx + R_CUR_IN_FETCHED], r13
    mov dword ptr [rbx + R_IN_LEN], r13d
    mov dword ptr [rbx + R_IN_POS], 0
    xor eax, eax
    mov ecx, r13d
.Ler_df_have_in:
    mov qword ptr [rsp + 40], rcx
    mov eax, dword ptr [rbx + R_IN_POS]
    lea rax, [rbx + rax + R_INBUF]
    mov qword ptr [rsp + 32], rax
    lea rdi, [rbx + R_INF]
    lea rsi, [rsp + 32]
    lea rdx, [rsp + 40]
    lea rcx, [rsp + 48]
    lea r8, [rsp + 56]
    call asmgz_inflate
    mov r15d, eax
    mov ecx, dword ptr [rbx + R_IN_LEN]
    sub rcx, qword ptr [rsp + 40]
    mov dword ptr [rbx + R_IN_POS], ecx
    mov rax, qword ptr [rsp + 8]
    sub rax, qword ptr [rsp + 24]
    sub rax, qword ptr [rsp + 56]
    mov r14, rax
    test r14, r14
    jz .Ler_df_no_out
    mov edi, dword ptr [rbx + R_RESERVED]
    mov rsi, qword ptr [rsp + 0]
    add rsi, qword ptr [rsp + 24]
    mov rdx, r14
    call asmgz_crc32_update
    mov dword ptr [rbx + R_RESERVED], eax
    add qword ptr [rsp + 24], r14
    add qword ptr [rbx + R_CUR_OUT_TOTAL], r14
    mov rax, qword ptr [rbx + R_CUR_OUT_TOTAL]
    cmp rax, qword ptr [rbx + R_CUR_UNCOMP_SIZE]
    ja .Ler_df_size
    cmp rax, qword ptr [rbx + R_LIMITS + L_MAX_ENTRY_SIZE]
    ja .Ler_df_limit
.Ler_df_no_out:
    test r15d, r15d
    js .Ler_df_deflate_err
    cmp r15d, 1
    je .Ler_df_done
    cmp qword ptr [rsp + 24], 0
    jne .Ler_df_ok
    cmp r15d, 2
    je .Ler_df_need_input
    cmp r15d, 3
    je .Ler_df_need_input
    jmp .Ler_df_loop
.Ler_df_need_input:
    mov rax, qword ptr [rbx + R_CUR_IN_FETCHED]
    cmp rax, qword ptr [rbx + R_CUR_COMP_SIZE]
    jae .Ler_df_format
    jmp .Ler_df_loop
.Ler_df_done:
    mov ecx, dword ptr [rbx + R_IN_LEN]
    sub ecx, dword ptr [rbx + R_IN_POS]
    mov rax, qword ptr [rbx + R_CUR_IN_FETCHED]
    sub rax, rcx
    cmp rax, qword ptr [rbx + R_CUR_COMP_SIZE]
    jne .Ler_df_size
    mov rax, qword ptr [rbx + R_CUR_OUT_TOTAL]
    cmp rax, qword ptr [rbx + R_CUR_UNCOMP_SIZE]
    jne .Ler_df_size
    mov eax, dword ptr [rbx + R_RESERVED]
    cmp eax, dword ptr [rbx + R_CUR_CRC]
    jne .Ler_df_crc
    mov dword ptr [rbx + R_STATE], 2
    mov rcx, qword ptr [rsp + 16]
    mov rax, qword ptr [rsp + 24]
    mov qword ptr [rcx], rax
    mov eax, 1
    jmp .Ler_ret
.Ler_df_ok:
    mov rcx, qword ptr [rsp + 16]
    mov rax, qword ptr [rsp + 24]
    mov qword ptr [rcx], rax
    xor eax, eax
    jmp .Ler_ret
.Ler_df_deflate_err:
    mov eax, -13
    jmp .Ler_df_err_done
.Ler_df_format:
    mov eax, -3
    jmp .Ler_df_err_done
.Ler_df_size:
    mov eax, -6
    jmp .Ler_df_err_done
.Ler_df_crc:
    mov eax, -5
    jmp .Ler_df_err_done
.Ler_df_limit:
    mov eax, -7
.Ler_df_err_done:
    mov rcx, qword ptr [rsp + 16]
    mov rdx, qword ptr [rsp + 24]
    mov qword ptr [rcx], rdx
    jmp .Ler_ret
.Ler_done_zero:
    mov eax, 1
    jmp .Ler_ret
.Ler_ok:
    xor eax, eax
    jmp .Ler_ret
.Ler_state:
    mov eax, -12
    jmp .Ler_ret
.Ler_arg:
    mov eax, -1
    jmp .Ler_ret
.Ler_crc:
    mov eax, -5
    jmp .Ler_ret
.Ler_size:
    mov eax, -6
.Ler_ret:
    add rsp, 72
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
.Ler_arg_nopop:
    mov eax, -1
    ret
.size asmzip_entry_read, .-asmzip_entry_read

.globl asmzip_entry_close
# -----| close the open entry
.type asmzip_entry_close, @function
asmzip_entry_close:
    test rdi, rdi
    jz .Lec_arg
    mov eax, dword ptr [rdi + R_STATE]
    cmp eax, 1
    je .Lec_ok
    cmp eax, 2
    je .Lec_ok
    mov eax, -12
    ret
.Lec_ok:
    mov dword ptr [rdi + R_STATE], 0
    xor eax, eax
    ret
.Lec_arg:
    mov eax, -1
    ret
.size asmzip_entry_close, .-asmzip_entry_close

.section .note.GNU-stack,"",@progbits
