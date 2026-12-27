; asmzip
; Copyright (c) 2027 Tine Samir
; MIT License

        OPTION CASEMAP:NONE

        EXTERN asmgz_crc32_update:PROC
        EXTERN asmgz_deflate:PROC
        EXTERN asmgz_deflate_init_format:PROC
        EXTERN asmgz_inflate:PROC
        EXTERN asmgz_inflate_init_format:PROC
        EXTERN CreateFileA:PROC
        EXTERN ReadFile:PROC
        EXTERN WriteFile:PROC
        EXTERN GetFileTime:PROC
        EXTERN GetFileAttributesA:PROC
        EXTERN CloseHandle:PROC
        EXTERN DeleteFileA:PROC
        EXTERN i_asmzip_utf8_valid:PROC
        EXTERN i_asmzip_path_ok:PROC

        ; asmzip
        ; Copyright (c) 2027 Tine Samir
        ; MIT License


        ; -----| asmzip_io offsets
IO_CTX EQU 0
IO_READ_AT EQU 8
IO_WRITE EQU 16
IO_SEEK_WRITE EQU 24
IO_SIZE EQU 32

        ; -----| option struct offsets
WO_DEFMETHOD EQU 4
WO_LEVEL EQU 5
WO_ZIP64 EQU 6
EO_STRUCT EQU 0
EO_METHOD EQU 4
EO_LEVEL EQU 5
EO_DOS_TIME EQU 8
EO_DOS_DATE EQU 12
EO_EXTATTR EQU 16
EO_FLAGS EQU 20

        ; -----| writer record offsets
REC_COMP EQU 0
REC_UNCOMP EQU 8
REC_LOCAL EQU 16
REC_CRC EQU 24
REC_TIME EQU 28
REC_DATE EQU 32
REC_ATTR EQU 36
REC_NAME_OFF EQU 40
REC_NAME_LEN EQU 44
REC_METHOD EQU 46
REC_FLAGS EQU 48
REC_ISZIP64 EQU 50
REC_SIZE EQU 56

        ; -----| writer state offsets
W_DEF EQU 0
W_IO EQU 207240
W_OUT_POS EQU 207248
W_LOCAL_OFFSET EQU 207256
W_DATA_OFFSET EQU 207264
W_COMP_SIZE EQU 207272
W_UNCOMP_SIZE EQU 207280
W_CD_OFFSET EQU 207288
W_ENTRY_COUNT EQU 207296
W_NAME_USED EQU 207304
W_CRC EQU 207312
W_STATE EQU 207316
W_METHOD EQU 207320
W_DOS_TIME EQU 207324
W_DOS_DATE EQU 207328
W_EXTERNAL_ATTR EQU 207332
W_ZIP64_MODE EQU 207336
W_OUTBUF_LEN EQU 207340
W_ENTRY_FLAGS EQU 207344
W_NAME_LEN EQU 207346
W_LEVEL EQU 207348
W_DEFAULT_METHOD EQU 207349
W_CUR_ZIP64 EQU 207350
W_PATCH EQU 207351
W_DESCRIPTOR EQU 207352
W_IS_DIR EQU 207353
W_DEF_STARTED EQU 207354
W_ZIP64_ANY EQU 207355
W_OUTBUF EQU 207356
W_RECS EQU 211456
W_NAMES EQU 3881416
W_SIZE EQU 4143560

IO_CHUNK EQU 4096

.code

        ; -----| write bytes and advance out_pos
        ; rdi = writer, rsi = buf, rdx = len; returns 0 or ASMZIP_ERR_IO
i_w_write:
    test rdx, rdx
    jz Lww_ok
    push rbx
    push r13
    sub rsp, 8
    mov rbx, rdi
    mov r13, rdx
    mov rax, qword ptr [rbx + W_IO]
    mov rdi, qword ptr [rax + IO_CTX]
    mov rax, qword ptr [rax + IO_WRITE]
    mov r10, rax
    mov r8, rdx
    mov rcx, rdi
    mov rdx, rsi
    sub rsp, 32
    call r10
    add rsp, 32
    cmp rax, r13
    jne Lww_fail
    add qword ptr [rbx + W_OUT_POS], r13
    xor eax, eax
    add rsp, 8
    pop r13
    pop rbx
    ret
Lww_fail:
    mov dword ptr [rbx + W_STATE], -2
    mov eax, -2
    add rsp, 8
    pop r13
    pop rbx
    ret
Lww_ok:
    xor eax, eax
    ret

        ; -----| move output position (needs io->seek_write)
        ; rdi = writer, rsi = offset; returns 0 or ASMZIP_ERR_IO
i_w_seek:
    push rbx
    mov rbx, rdi
    mov rax, qword ptr [rbx + W_IO]
    mov rdi, qword ptr [rax + IO_CTX]
    mov rax, qword ptr [rax + IO_SEEK_WRITE]
    test rax, rax
    jz Lws_fail
    mov r10, rax
    mov rdx, rsi
    mov rcx, rdi
    sub rsp, 32
    call r10
    add rsp, 32
    test eax, eax
    jnz Lws_fail
    xor eax, eax
    pop rbx
    ret
Lws_fail:
    mov dword ptr [rbx + W_STATE], -2
    mov eax, -2
    pop rbx
    ret

        PUBLIC i_asmzip_writer_fail
        ; -----| mark writer failed; keep the first error
i_asmzip_writer_fail:
    test rdi, rdi
    jz Lwf_arg
    test esi, esi
    js Lwf_neg
    mov esi, -1
Lwf_neg:
    cmp dword ptr [rdi + W_STATE], 0
    jl Lwf_ret
    mov dword ptr [rdi + W_STATE], esi
Lwf_ret:
    mov eax, esi
    ret
Lwf_arg:
    mov eax, -1
    ret

        PUBLIC i_asmzip_writer_size
        ; -----| get writer state size in bytes
i_asmzip_writer_size:
    mov eax, W_SIZE
    ret

        PUBLIC i_asmzip_writer_init
        ; -----| initialise writer state
i_asmzip_writer_init:
    test rdi, rdi
    jz Lwi_arg_nopop
    test rsi, rsi
    jz Lwi_arg_nopop
    cmp qword ptr [rsi + IO_WRITE], 0
    je Lwi_arg_nopop
    push rbx
    push r12
    push r13
    push r14
    push r15
    mov rbx, rdi
    mov r12, rsi
    mov r13d, 8
    mov r14d, 9
    xor r15d, r15d
    test rdx, rdx
    jz Lwi_defaults
    cmp dword ptr [rdx + EO_STRUCT], 8
    jne Lwi_arg
    movzx eax, byte ptr [rdx + WO_DEFMETHOD]
    cmp eax, 8
    je Lwi_m_ok
    test eax, eax
    jnz Lwi_arg
Lwi_m_ok:
    mov r13d, eax
    movzx eax, byte ptr [rdx + WO_LEVEL]
    test eax, eax
    jz Lwi_l_ok
    cmp eax, 9
    ja Lwi_arg
    mov r14d, eax
Lwi_l_ok:
    movzx eax, byte ptr [rdx + WO_ZIP64]
    cmp eax, 2
    ja Lwi_arg
    mov r15d, eax
Lwi_defaults:
    mov rdi, rbx
    xor eax, eax
    mov ecx, W_SIZE
    rep stosb
    mov qword ptr [rbx + W_IO], r12
    mov byte ptr [rbx + W_LEVEL], r14b
    mov byte ptr [rbx + W_DEFAULT_METHOD], r13b
    mov dword ptr [rbx + W_ZIP64_MODE], r15d
    xor eax, eax
    cmp qword ptr [r12 + IO_SEEK_WRITE], 0
    setne al
    mov byte ptr [rbx + W_PATCH], al
    xor ecx, ecx
    test eax, eax
    setz cl
    mov byte ptr [rbx + W_DESCRIPTOR], cl
    xor ecx, ecx
    cmp r15d, 1
    sete cl
    mov byte ptr [rbx + W_ZIP64_ANY], cl
    xor eax, eax
    jmp Lwi_ret
Lwi_arg:
    mov eax, -1
Lwi_ret:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret
Lwi_arg_nopop:
    mov eax, -1
    ret

        PUBLIC i_asmzip_entry_begin
        ; -----| start a new entry
i_asmzip_entry_begin:
    test rdi, rdi
    jz Leb_arg_nopop
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 120
    mov rbx, rdi
    mov r12, rsi
    mov r13, rdx
    mov r14, rcx
    mov eax, dword ptr [rbx + W_STATE]
    test eax, eax
    jz Leb_ready
    js Leb_ret
    jmp Leb_state
Leb_ready:
    test r12, r12
    jz Leb_arg
    test r13, r13
    jz Leb_arg
    cmp r13, 4096
    ja Leb_arg
    mov rdi, r12
    mov rsi, r13
    call i_asmzip_utf8_valid
    test eax, eax
    jz Leb_path
    mov rdi, r12
    mov rsi, r13
    call i_asmzip_path_ok
    test eax, eax
    jz Leb_path
    cmp qword ptr [rbx + W_ENTRY_COUNT], 65535
    jae Leb_limit
        ; parsed options
    movzx eax, byte ptr [rbx + W_DEFAULT_METHOD]
    mov dword ptr [rsp + 64], eax
    movzx eax, byte ptr [rbx + W_LEVEL]
    mov dword ptr [rsp + 68], eax
    mov dword ptr [rsp + 72], 0
    mov dword ptr [rsp + 76], 21h
    mov dword ptr [rsp + 80], 0
    mov dword ptr [rsp + 84], 0
    test r14, r14
    jz Leb_opts_done
    cmp dword ptr [r14 + EO_STRUCT], 24
    jne Leb_arg
    movzx eax, byte ptr [r14 + EO_METHOD]
    test eax, eax
    jz Leb_om_ok
    cmp eax, 8
    jne Leb_arg
    mov dword ptr [rsp + 64], eax
Leb_om_ok:
    movzx eax, byte ptr [r14 + EO_LEVEL]
    test eax, eax
    jz Leb_ol_ok
    cmp eax, 9
    ja Leb_arg
    mov dword ptr [rsp + 68], eax
Leb_ol_ok:
    mov eax, dword ptr [r14 + EO_DOS_TIME]
    mov dword ptr [rsp + 72], eax
    mov eax, dword ptr [r14 + EO_DOS_DATE]
    mov dword ptr [rsp + 76], eax
    mov eax, dword ptr [r14 + EO_EXTATTR]
    mov dword ptr [rsp + 80], eax
    mov eax, dword ptr [r14 + EO_FLAGS]
    mov ecx, eax
    and ecx, 0FFFFFFFCh
    jnz Leb_arg
    mov dword ptr [rsp + 84], eax
Leb_opts_done:
    cmp dword ptr [rsp + 76], 0
    jne Leb_date_ok
    mov dword ptr [rsp + 76], 21h
Leb_date_ok:
        ; directory detection
    xor r15d, r15d
    cmp byte ptr [r12 + r13 - 1], 2Fh
    jne Leb_not_slash
    mov r15d, 1
    jmp Leb_dir_done
Leb_not_slash:
    test dword ptr [rsp + 84], 1
    jnz Leb_arg
Leb_dir_done:
    test r15d, r15d
    jz Leb_not_dir
    mov dword ptr [rsp + 64], 0
Leb_not_dir:
    mov eax, dword ptr [rsp + 84]
    and eax, 2
    jz Leb_method_done
    mov dword ptr [rsp + 64], 0
Leb_method_done:
        ; external attributes
    mov eax, dword ptr [rsp + 80]
    test eax, eax
    jz Leb_attr_default
    mov ecx, eax
    shr ecx, 16
    and ecx, 0F000h
    cmp ecx, 0A000h
    je Leb_symlink
    jmp Leb_attr_ok
Leb_attr_default:
    mov eax, 81A40000h
    test r15d, r15d
    jz Leb_attr_set
    mov eax, 41ED0010h
Leb_attr_set:
    mov dword ptr [rsp + 80], eax
Leb_attr_ok:
        ; zip64 decision
    xor r14d, r14d
    cmp dword ptr [rbx + W_ZIP64_MODE], 1
    sete r14b
    mov rax, qword ptr [rbx + W_OUT_POS]
    mov qword ptr [rsp + 88], rax
    test r14d, r14d
    jnz Leb_local_ok
    mov rcx, 0FFFFFFFFh
    cmp rax, rcx
    ja Leb_limit
Leb_local_ok:
    mov rax, qword ptr [rbx + W_NAME_USED]
    lea rcx, [rax + r13]
    cmp rcx, 262144
    ja Leb_limit
        ; record pointer
    mov rbp, qword ptr [rbx + W_ENTRY_COUNT]
    imul rbp, rbp, REC_SIZE
    lea rbp, [rbx + rbp + W_RECS]
        ; current entry fields
    mov rax, qword ptr [rsp + 88]
    mov qword ptr [rbx + W_LOCAL_OFFSET], rax
    mov eax, dword ptr [rsp + 64]
    mov dword ptr [rbx + W_METHOD], eax
    mov word ptr [rbx + W_NAME_LEN], r13w
    mov qword ptr [rbx + W_COMP_SIZE], 0
    mov qword ptr [rbx + W_UNCOMP_SIZE], 0
    mov dword ptr [rbx + W_CRC], 0
    mov byte ptr [rbx + W_IS_DIR], r15b
    mov byte ptr [rbx + W_CUR_ZIP64], r14b
        ; flags: UTF-8 plus data descriptor when patching is not possible
    mov eax, 0800h
    cmp byte ptr [rbx + W_DESCRIPTOR], 0
    je Leb_no_desc
    or eax, 8
Leb_no_desc:
    mov word ptr [rbx + W_ENTRY_FLAGS], ax
        ; fill record (name bytes are written below)
    mov rax, qword ptr [rsp + 88]
    mov qword ptr [rbp + REC_LOCAL], rax
    mov dword ptr [rbp + REC_CRC], 0
    mov eax, dword ptr [rsp + 72]
    mov dword ptr [rbp + REC_TIME], eax
    mov eax, dword ptr [rsp + 76]
    mov dword ptr [rbp + REC_DATE], eax
    mov eax, dword ptr [rsp + 80]
    mov dword ptr [rbp + REC_ATTR], eax
    mov eax, dword ptr [rbx + W_NAME_USED]
    mov dword ptr [rbp + REC_NAME_OFF], eax
    mov word ptr [rbp + REC_NAME_LEN], r13w
    mov eax, dword ptr [rsp + 64]
    mov word ptr [rbp + REC_METHOD], ax
    mov ax, word ptr [rbx + W_ENTRY_FLAGS]
    mov word ptr [rbp + REC_FLAGS], ax
    mov word ptr [rbp + REC_ISZIP64], r14w
        ; copy name into the arena
    mov rax, qword ptr [rbx + W_NAME_USED]
    lea rdi, [rbx + rax + W_NAMES]
    mov rsi, r12
    mov rcx, r13
    rep movsb
    mov rax, qword ptr [rbx + W_NAME_USED]
    add rax, r13
    mov qword ptr [rbx + W_NAME_USED], rax
        ; local file header at [rsp+0]
    mov dword ptr [rsp + 0], 04034b50h
    mov eax, 20
    test r14d, r14d
    jz Leb_ver_done
    mov eax, 45
Leb_ver_done:
    movzx ecx, word ptr [rbx + W_ENTRY_FLAGS]
    shl ecx, 16
    or eax, ecx
    mov dword ptr [rsp + 4], eax
    movzx ecx, word ptr [rsp + 72]
    shl ecx, 16
    or ecx, dword ptr [rsp + 64]
    mov dword ptr [rsp + 8], ecx
    mov eax, dword ptr [rsp + 76]
    mov word ptr [rsp + 12], ax
    mov dword ptr [rsp + 14], 0
    xor eax, eax
    test r14d, r14d
    jz Leb_sz32
    mov eax, 0FFFFFFFFh
Leb_sz32:
    mov rcx, rax
    shl rcx, 32
    or rax, rcx
    mov qword ptr [rsp + 18], rax
    xor ecx, ecx
    test r14d, r14d
    jz Leb_ex_done
    mov ecx, 20
Leb_ex_done:
    shl ecx, 16
    mov eax, r13d
    and eax, 0FFFFh
    or ecx, eax
    mov dword ptr [rsp + 26], ecx
    test r14d, r14d
    jz Leb_no_extra
    mov dword ptr [rsp + 30], 00100001h
    pxor xmm0, xmm0
    movdqu xmmword ptr [rsp + 34], xmm0
Leb_no_extra:
    mov rdi, rbx
    lea rsi, [rsp + 0]
    mov edx, 30
    call i_w_write
    test eax, eax
    jnz Leb_ret
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    call i_w_write
    test eax, eax
    jnz Leb_ret
    test r14d, r14d
    jz Leb_no_extra_write
    mov rdi, rbx
    lea rsi, [rsp + 30]
    mov edx, 20
    call i_w_write
    test eax, eax
    jnz Leb_ret
Leb_no_extra_write:
    cmp dword ptr [rsp + 64], 8
    jne Leb_no_deflate
    lea rdi, [rbx + W_DEF]
    mov esi, dword ptr [rsp + 68]
    mov edx, 2
    call win_asmgz_deflate_init_format
    test eax, eax
    jnz Leb_def_err
Leb_no_deflate:
    mov dword ptr [rbx + W_STATE], 1
    xor eax, eax
    jmp Leb_ret
Leb_def_err:
    mov dword ptr [rbx + W_STATE], -13
    mov eax, -13
    jmp Leb_ret
Leb_state:
    mov eax, -12
    jmp Leb_ret
Leb_arg:
    mov eax, -1
    jmp Leb_ret
Leb_path:
    mov eax, -8
    jmp Leb_ret
Leb_symlink:
    mov eax, -9
    jmp Leb_ret
Leb_limit:
    mov eax, -7
Leb_ret:
    add rsp, 120
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
Leb_arg_nopop:
    mov eax, -1
    ret

        PUBLIC i_asmzip_entry_write
        ; -----| write data to the current entry
i_asmzip_entry_write:
    test rdi, rdi
    jz Lew_arg_nopop
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 72
    mov rbx, rdi
    mov eax, dword ptr [rbx + W_STATE]
    cmp eax, 1
    je Lew_ready
    test eax, eax
    js Lew_ret
    jmp Lew_state
Lew_ready:
    test rdx, rdx
    jz Lew_ok
    test rsi, rsi
    jz Lew_arg
    cmp byte ptr [rbx + W_IS_DIR], 0
    jne Lew_arg
    mov qword ptr [rsp + 32], rsi
    mov qword ptr [rsp + 40], rdx
    cmp dword ptr [rbx + W_METHOD], 0
    jne Lew_deflate
        ; stored
    mov rax, qword ptr [rbx + W_UNCOMP_SIZE]
    add rax, rdx
    jc Lew_limit
    cmp byte ptr [rbx + W_CUR_ZIP64], 0
    jne Lew_store_sz_ok
    mov rcx, 0FFFFFFFFh
    cmp rax, rcx
    ja Lew_limit
Lew_store_sz_ok:
    mov rdi, rbx
    mov rsi, qword ptr [rsp + 32]
    mov rdx, qword ptr [rsp + 40]
    call i_w_write
    test eax, eax
    jnz Lew_ret
    mov edi, dword ptr [rbx + W_CRC]
    mov rsi, qword ptr [rsp + 32]
    mov rdx, qword ptr [rsp + 40]
    call win_asmgz_crc32_update
    mov dword ptr [rbx + W_CRC], eax
    mov rax, qword ptr [rsp + 40]
    add qword ptr [rbx + W_COMP_SIZE], rax
    add qword ptr [rbx + W_UNCOMP_SIZE], rax
    jmp Lew_ok
Lew_deflate:
    mov rax, qword ptr [rsp + 32]
    mov qword ptr [rsp + 0], rax
    mov rax, qword ptr [rsp + 40]
    mov qword ptr [rsp + 8], rax
    mov r15d, 3
Lew_dloop:
    cmp r15d, 3
    je Lew_dcall
    cmp qword ptr [rsp + 8], 0
    je Lew_dloop_done
Lew_dcall:
    lea rax, [rbx + W_OUTBUF]
    mov qword ptr [rsp + 16], rax
    mov qword ptr [rsp + 24], IO_CHUNK
    lea rdi, [rbx + W_DEF]
    lea rsi, [rsp + 0]
    lea rdx, [rsp + 8]
    lea rcx, [rsp + 16]
    lea r8, [rsp + 24]
    xor r9d, r9d
    call win_asmgz_deflate
    mov r15d, eax
    test eax, eax
    js Lew_def_err
    mov rdx, IO_CHUNK
    sub rdx, qword ptr [rsp + 24]
    jz Lew_dloop
    add qword ptr [rbx + W_COMP_SIZE], rdx
    cmp byte ptr [rbx + W_CUR_ZIP64], 0
    jne Lew_comp_ok
    mov rcx, 0FFFFFFFFh
    cmp qword ptr [rbx + W_COMP_SIZE], rcx
    ja Lew_limit
Lew_comp_ok:
    mov rdi, rbx
    lea rsi, [rbx + W_OUTBUF]
    call i_w_write
    test eax, eax
    jnz Lew_ret
    jmp Lew_dloop
Lew_def_err:
    mov dword ptr [rbx + W_STATE], -13
    mov eax, -13
    jmp Lew_ret
Lew_dloop_done:
    mov edi, dword ptr [rbx + W_CRC]
    mov rsi, qword ptr [rsp + 32]
    mov rdx, qword ptr [rsp + 40]
    call win_asmgz_crc32_update
    mov dword ptr [rbx + W_CRC], eax
    mov rax, qword ptr [rsp + 40]
    add qword ptr [rbx + W_UNCOMP_SIZE], rax
    jc Lew_limit
    cmp byte ptr [rbx + W_CUR_ZIP64], 0
    jne Lew_ok
    mov rcx, 0FFFFFFFFh
    cmp qword ptr [rbx + W_UNCOMP_SIZE], rcx
    ja Lew_limit
Lew_ok:
    xor eax, eax
    jmp Lew_ret
Lew_state:
    mov eax, -12
    jmp Lew_ret
Lew_arg:
    mov eax, -1
    jmp Lew_ret
Lew_limit:
    mov dword ptr [rbx + W_STATE], -7
    mov eax, -7
Lew_ret:
    add rsp, 72
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
Lew_arg_nopop:
    mov eax, -1
    ret

        PUBLIC i_asmzip_entry_end
        ; -----| end the current entry
i_asmzip_entry_end:
    test rdi, rdi
    jz Lee_arg_nopop
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 88
    mov rbx, rdi
    mov eax, dword ptr [rbx + W_STATE]
    cmp eax, 1
    je Lee_ready
    test eax, eax
    js Lee_ret
    jmp Lee_state
Lee_ready:
    cmp dword ptr [rbx + W_METHOD], 8
    jne Lee_after_deflate
    mov qword ptr [rsp + 8], 0
Lee_floop:
    lea rax, [rbx + W_OUTBUF]
    mov qword ptr [rsp + 16], rax
    mov qword ptr [rsp + 24], IO_CHUNK
    lea rdi, [rbx + W_DEF]
    lea rsi, [rsp + 0]
    lea rdx, [rsp + 8]
    lea rcx, [rsp + 16]
    lea r8, [rsp + 24]
    mov r9d, 1
    call win_asmgz_deflate
    mov r15d, eax
    test eax, eax
    js Lee_deferr
    mov rdx, IO_CHUNK
    sub rdx, qword ptr [rsp + 24]
    jz Lee_fno_out
    add qword ptr [rbx + W_COMP_SIZE], rdx
    cmp byte ptr [rbx + W_CUR_ZIP64], 0
    jne Lee_comp_ok
    mov rcx, 0FFFFFFFFh
    cmp qword ptr [rbx + W_COMP_SIZE], rcx
    ja Lee_limit
Lee_comp_ok:
    mov rdi, rbx
    lea rsi, [rbx + W_OUTBUF]
    call i_w_write
    test eax, eax
    jnz Lee_ret
Lee_fno_out:
    cmp r15d, 1
    je Lee_after_deflate
    cmp r15d, 2
    je Lee_deferr
    jmp Lee_floop
Lee_deferr:
    mov dword ptr [rbx + W_STATE], -13
    mov eax, -13
    jmp Lee_ret
Lee_after_deflate:
    cmp byte ptr [rbx + W_PATCH], 0
    je Lee_descriptor
    mov rax, qword ptr [rbx + W_OUT_POS]
    mov qword ptr [rsp + 32], rax
        ; patch the local header
    mov rdi, rbx
    mov rsi, qword ptr [rbx + W_LOCAL_OFFSET]
    add rsi, 14
    call i_w_seek
    test eax, eax
    jnz Lee_ret
    mov eax, dword ptr [rbx + W_CRC]
    mov dword ptr [rsp + 40], eax
    cmp byte ptr [rbx + W_CUR_ZIP64], 0
    jne Lee_patch_z64
    mov eax, dword ptr [rbx + W_COMP_SIZE]
    mov dword ptr [rsp + 44], eax
    mov eax, dword ptr [rbx + W_UNCOMP_SIZE]
    mov dword ptr [rsp + 48], eax
    mov edx, 12
    jmp Lee_patch_write
Lee_patch_z64:
    mov dword ptr [rsp + 44], 0FFFFFFFFh
    mov dword ptr [rsp + 48], 0FFFFFFFFh
    mov rdi, rbx
    lea rsi, [rsp + 40]
    mov edx, 12
    call i_w_write
    test eax, eax
    jnz Lee_ret
    mov rdi, rbx
    mov rsi, qword ptr [rbx + W_LOCAL_OFFSET]
    add rsi, 30
    movzx eax, word ptr [rbx + W_NAME_LEN]
    add rsi, rax
    add rsi, 4
    call i_w_seek
    test eax, eax
    jnz Lee_ret
    mov rax, qword ptr [rbx + W_UNCOMP_SIZE]
    mov qword ptr [rsp + 56], rax
    mov rax, qword ptr [rbx + W_COMP_SIZE]
    mov qword ptr [rsp + 64], rax
    mov rdi, rbx
    lea rsi, [rsp + 56]
    mov edx, 16
    call i_w_write
    test eax, eax
    jnz Lee_ret
    jmp Lee_patch_restore
Lee_patch_write:
    mov rdi, rbx
    lea rsi, [rsp + 40]
    call i_w_write
    test eax, eax
    jnz Lee_ret
Lee_patch_restore:
    mov rdi, rbx
    mov rsi, qword ptr [rsp + 32]
    call i_w_seek
    test eax, eax
    jnz Lee_ret
    mov rax, qword ptr [rsp + 32]
    mov qword ptr [rbx + W_OUT_POS], rax
    jmp Lee_trailer_done
Lee_descriptor:
    mov dword ptr [rsp + 40], 08074b50h
    mov eax, dword ptr [rbx + W_CRC]
    mov dword ptr [rsp + 44], eax
    cmp byte ptr [rbx + W_CUR_ZIP64], 0
    jne Lee_desc_z64
    mov eax, dword ptr [rbx + W_COMP_SIZE]
    mov dword ptr [rsp + 48], eax
    mov eax, dword ptr [rbx + W_UNCOMP_SIZE]
    mov dword ptr [rsp + 52], eax
    mov edx, 16
    jmp Lee_desc_write
Lee_desc_z64:
    mov rax, qword ptr [rbx + W_COMP_SIZE]
    mov qword ptr [rsp + 48], rax
    mov rax, qword ptr [rbx + W_UNCOMP_SIZE]
    mov qword ptr [rsp + 56], rax
    mov edx, 24
Lee_desc_write:
    mov rdi, rbx
    lea rsi, [rsp + 40]
    call i_w_write
    test eax, eax
    jnz Lee_ret
Lee_trailer_done:
    mov rbp, qword ptr [rbx + W_ENTRY_COUNT]
    imul rbp, rbp, REC_SIZE
    lea rbp, [rbx + rbp + W_RECS]
    mov rax, qword ptr [rbx + W_COMP_SIZE]
    mov qword ptr [rbp + REC_COMP], rax
    mov rax, qword ptr [rbx + W_UNCOMP_SIZE]
    mov qword ptr [rbp + REC_UNCOMP], rax
    mov eax, dword ptr [rbx + W_CRC]
    mov dword ptr [rbp + REC_CRC], eax
    inc qword ptr [rbx + W_ENTRY_COUNT]
    mov dword ptr [rbx + W_STATE], 0
    xor eax, eax
    jmp Lee_ret
Lee_state:
    mov eax, -12
    jmp Lee_ret
Lee_limit:
    mov dword ptr [rbx + W_STATE], -7
    mov eax, -7
Lee_ret:
    add rsp, 88
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
Lee_arg_nopop:
    mov eax, -1
    ret

        PUBLIC i_asmzip_writer_done
        ; -----| finish the archive and write the central directory
i_asmzip_writer_done:
    test rdi, rdi
    jz Lwd_arg_nopop
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 152
    mov rbx, rdi
    mov eax, dword ptr [rbx + W_STATE]
    test eax, eax
    jz Lwd_ready
    js Lwd_ret
    jmp Lwd_state
Lwd_ready:
        ; NEVER: reject before writing the central directory
    cmp dword ptr [rbx + W_ZIP64_MODE], 2
    jne Lwd_cd_start
    cmp qword ptr [rbx + W_ENTRY_COUNT], 65535
    jae Lwd_limit
    mov rax, qword ptr [rbx + W_OUT_POS]
    mov rcx, 0FFFFFFFFh
    cmp rax, rcx
    ja Lwd_limit
Lwd_cd_start:
    mov rax, qword ptr [rbx + W_OUT_POS]
    mov qword ptr [rbx + W_CD_OFFSET], rax
    xor r12d, r12d
Lwd_cd_loop:
    cmp r12, qword ptr [rbx + W_ENTRY_COUNT]
    jae Lwd_cd_done
    mov r13, r12
    imul r13, r13, REC_SIZE
    lea r13, [rbx + r13 + W_RECS]
    mov eax, dword ptr [r13 + REC_NAME_OFF]
    lea r14, [rbx + rax + W_NAMES]
    movzx r15d, word ptr [r13 + REC_NAME_LEN]
    movzx ebp, word ptr [r13 + REC_ISZIP64]
        ; central directory header
    mov dword ptr [rsp + 0], 02014b50h
    mov eax, 031Eh
    mov ecx, 20
    test ebp, ebp
    jz Lwd_made_ok
    mov eax, 032Dh
    mov ecx, 45
Lwd_made_ok:
    shl ecx, 16
    or eax, ecx
    mov dword ptr [rsp + 4], eax
    movzx eax, word ptr [r13 + REC_METHOD]
    shl eax, 16
    movzx ecx, word ptr [r13 + REC_FLAGS]
    or eax, ecx
    mov dword ptr [rsp + 8], eax
    mov eax, dword ptr [r13 + REC_DATE]
    shl eax, 16
    movzx ecx, word ptr [r13 + REC_TIME]
    or eax, ecx
    mov dword ptr [rsp + 12], eax
    mov eax, dword ptr [r13 + REC_CRC]
    mov dword ptr [rsp + 16], eax
    mov eax, 0FFFFFFFFh
    test ebp, ebp
    jnz Lwd_cd_sizes
    mov rax, qword ptr [r13 + REC_COMP]
    mov dword ptr [rsp + 20], eax
    mov rax, qword ptr [r13 + REC_UNCOMP]
    mov dword ptr [rsp + 24], eax
    mov rax, qword ptr [r13 + REC_LOCAL]
    mov rcx, 0FFFFFFFFh
    cmp rax, rcx
    ja Lwd_cd_offset_bad
    mov dword ptr [rsp + 42], eax
    mov eax, 0
    jmp Lwd_cd_sizes_done
Lwd_cd_sizes:
    mov dword ptr [rsp + 20], eax
    mov dword ptr [rsp + 24], eax
    mov dword ptr [rsp + 42], eax
    mov eax, 28
    jmp Lwd_cd_sizes_done
Lwd_cd_offset_bad:
    mov dword ptr [rbx + W_STATE], -7
    mov eax, -7
    jmp Lwd_ret
Lwd_cd_sizes_done:
    shl eax, 16
    mov ecx, r15d
    and ecx, 0FFFFh
    or eax, ecx
    mov dword ptr [rsp + 28], eax
    mov qword ptr [rsp + 32], 0
    mov eax, dword ptr [r13 + REC_ATTR]
    mov dword ptr [rsp + 38], eax
    mov rdi, rbx
    lea rsi, [rsp + 0]
    mov edx, 46
    call i_w_write
    test eax, eax
    jnz Lwd_ret
    mov rdi, rbx
    mov rsi, r14
    mov rdx, r15
    call i_w_write
    test eax, eax
    jnz Lwd_ret
    test ebp, ebp
    jz Lwd_cd_next
    mov dword ptr [rsp + 64], 00180001h
    mov rax, qword ptr [r13 + REC_UNCOMP]
    mov qword ptr [rsp + 68], rax
    mov rax, qword ptr [r13 + REC_COMP]
    mov qword ptr [rsp + 76], rax
    mov rax, qword ptr [r13 + REC_LOCAL]
    mov qword ptr [rsp + 84], rax
    mov rdi, rbx
    lea rsi, [rsp + 64]
    mov edx, 28
    call i_w_write
    test eax, eax
    jnz Lwd_ret
Lwd_cd_next:
    inc r12
    jmp Lwd_cd_loop
Lwd_cd_done:
        ; decide on ZIP64 end records
    xor ebp, ebp
    cmp dword ptr [rbx + W_ZIP64_MODE], 1
    je Lwd_use_z64
    cmp byte ptr [rbx + W_ZIP64_ANY], 0
    jne Lwd_use_z64
    cmp qword ptr [rbx + W_ENTRY_COUNT], 65535
    jae Lwd_use_z64
    mov rax, qword ptr [rbx + W_CD_OFFSET]
    mov rcx, 0FFFFFFFFh
    cmp rax, rcx
    ja Lwd_use_z64
    mov rax, qword ptr [rbx + W_OUT_POS]
    sub rax, qword ptr [rbx + W_CD_OFFSET]
    cmp rax, rcx
    ja Lwd_use_z64
    jmp Lwd_eocd_classic
Lwd_use_z64:
    cmp dword ptr [rbx + W_ZIP64_MODE], 2
    je Lwd_limit
    mov r12, qword ptr [rbx + W_OUT_POS]
    mov rax, qword ptr [rbx + W_OUT_POS]
    sub rax, qword ptr [rbx + W_CD_OFFSET]
    mov r13, rax
        ; ZIP64 end of central directory record
    mov dword ptr [rsp + 0], 06064b50h
    mov qword ptr [rsp + 4], 44
    mov dword ptr [rsp + 12], 002D032Dh
    mov qword ptr [rsp + 16], 0
    mov rax, qword ptr [rbx + W_ENTRY_COUNT]
    mov qword ptr [rsp + 24], rax
    mov qword ptr [rsp + 32], rax
    mov qword ptr [rsp + 40], r13
    mov rax, qword ptr [rbx + W_CD_OFFSET]
    mov qword ptr [rsp + 48], rax
    mov rdi, rbx
    lea rsi, [rsp + 0]
    mov edx, 56
    call i_w_write
    test eax, eax
    jnz Lwd_ret
        ; ZIP64 end of central directory locator
    mov dword ptr [rsp + 56], 07064b50h
    mov dword ptr [rsp + 60], 0
    mov qword ptr [rsp + 64], r12
    mov dword ptr [rsp + 72], 1
    mov rdi, rbx
    lea rsi, [rsp + 56]
    mov edx, 20
    call i_w_write
    test eax, eax
    jnz Lwd_ret
        ; classic EOCD with ZIP64 markers
    mov dword ptr [rsp + 80], 06054b50h
    mov dword ptr [rsp + 84], 0
    mov dword ptr [rsp + 88], 0FFFFFFFFh
    mov rax, -1
    mov qword ptr [rsp + 92], rax
    mov word ptr [rsp + 100], 0
    mov rdi, rbx
    lea rsi, [rsp + 80]
    mov edx, 22
    call i_w_write
    test eax, eax
    jnz Lwd_ret
    jmp Lwd_finish
Lwd_eocd_classic:
    mov dword ptr [rsp + 80], 06054b50h
    mov dword ptr [rsp + 84], 0
    mov ax, word ptr [rbx + W_ENTRY_COUNT]
    mov word ptr [rsp + 88], ax
    mov word ptr [rsp + 90], ax
    mov rax, qword ptr [rbx + W_OUT_POS]
    sub rax, qword ptr [rbx + W_CD_OFFSET]
    mov dword ptr [rsp + 92], eax
    mov rax, qword ptr [rbx + W_CD_OFFSET]
    mov dword ptr [rsp + 96], eax
    mov word ptr [rsp + 100], 0
    mov rdi, rbx
    lea rsi, [rsp + 80]
    mov edx, 22
    call i_w_write
    test eax, eax
    jnz Lwd_ret
Lwd_finish:
    mov dword ptr [rbx + W_STATE], 2
    xor eax, eax
    jmp Lwd_ret
Lwd_state:
    mov eax, -12
    jmp Lwd_ret
Lwd_limit:
    mov dword ptr [rbx + W_STATE], -7
    mov eax, -7
Lwd_ret:
    add rsp, 152
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
Lwd_arg_nopop:
    mov eax, -1
    ret


        ; -----| Win64 ABI adapters for asmgz calls (internal SysV convention)
win_asmgz_crc32_update:
    mov r8, rdx
    mov rcx, rdi
    mov rdx, rsi
    sub rsp, 40
    call asmgz_crc32_update
    add rsp, 40
    ret

win_asmgz_deflate_init_format:
    mov r8, rdx
    mov rdx, rsi
    mov rcx, rdi
    sub rsp, 40
    call asmgz_deflate_init_format
    add rsp, 40
    ret

win_asmgz_deflate:
    mov r10, rcx
    mov r11, r8
    mov rax, r9
    sub rsp, 8
    push rax
    push r11
    sub rsp, 32
    mov r9, r10
    mov r8, rdx
    mov rdx, rsi
    mov rcx, rdi
    call asmgz_deflate
    add rsp, 56
    ret

        ; -----| Win64 public wrappers





        PUBLIC asmzip_writer_size
asmzip_writer_size:
    push rdi
    push rsi
    sub rsp, 40
    call i_asmzip_writer_size
    add rsp, 40
    pop rsi
    pop rdi
    ret
        PUBLIC asmzip_writer_init
asmzip_writer_init:
    push rdi
    push rsi
    sub rsp, 40
    mov rdi, rcx
    mov rsi, rdx
    mov rdx, r8
    call i_asmzip_writer_init
    add rsp, 40
    pop rsi
    pop rdi
    ret
        PUBLIC asmzip_entry_begin
asmzip_entry_begin:
    push rdi
    push rsi
    sub rsp, 40
    mov rdi, rcx
    mov rsi, rdx
    mov rdx, r8
    mov rcx, r9
    call i_asmzip_entry_begin
    add rsp, 40
    pop rsi
    pop rdi
    ret
        PUBLIC asmzip_entry_write
asmzip_entry_write:
    push rdi
    push rsi
    sub rsp, 40
    mov rdi, rcx
    mov rsi, rdx
    mov rdx, r8
    call i_asmzip_entry_write
    add rsp, 40
    pop rsi
    pop rdi
    ret
        PUBLIC asmzip_entry_end
asmzip_entry_end:
    push rdi
    push rsi
    sub rsp, 40
    mov rdi, rcx
    call i_asmzip_entry_end
    add rsp, 40
    pop rsi
    pop rdi
    ret
        PUBLIC asmzip_writer_fail
asmzip_writer_fail:
    push rdi
    push rsi
    sub rsp, 40
    mov rdi, rcx
    mov rsi, rdx
    call i_asmzip_writer_fail
    add rsp, 40
    pop rsi
    pop rdi
    ret
        PUBLIC asmzip_writer_done
asmzip_writer_done:
    push rdi
    push rsi
    sub rsp, 40
    mov rdi, rcx
    call i_asmzip_writer_done
    add rsp, 40
    pop rsi
    pop rdi
    ret

        END
