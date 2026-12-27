; asmzip
; Copyright (c) 2027 Tine Samir
; MIT License

        .686
        .model flat
        OPTION CASEMAP:NONE

        EXTERN _asmgz_crc32_update:PROC
        EXTERN _asmgz_deflate:PROC
        EXTERN _asmgz_deflate_init_format:PROC
        EXTERN _asmgz_inflate:PROC
        EXTERN _asmgz_inflate_init_format:PROC
        EXTERN _CreateFileA@28:PROC
        EXTERN _ReadFile@20:PROC
        EXTERN _WriteFile@20:PROC
        EXTERN _GetFileTime@16:PROC
        EXTERN _GetFileAttributesA@4:PROC
        EXTERN _CloseHandle@4:PROC
        EXTERN _DeleteFileA@4:PROC
        EXTERN _asmzip_utf8_valid:PROC
        EXTERN _asmzip_path_ok:PROC

IO_CTX EQU 0
IO_READ_AT EQU 4
IO_WRITE EQU 8
IO_SEEK_WRITE EQU 12
IO_SIZE EQU 16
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
W_DEF EQU 0
W_IO EQU 207224
W_OUT_POS EQU 207228
W_LOCAL_OFFSET EQU 207236
W_DATA_OFFSET EQU 207244
W_COMP_SIZE EQU 207252
W_UNCOMP_SIZE EQU 207260
W_CD_OFFSET EQU 207268
W_ENTRY_COUNT EQU 207276
W_NAME_USED EQU 207284
W_CRC EQU 207292
W_STATE EQU 207296
W_METHOD EQU 207300
W_DOS_TIME EQU 207304
W_DOS_DATE EQU 207308
W_EXTERNAL_ATTR EQU 207312
W_ZIP64_MODE EQU 207316
W_OUTBUF_LEN EQU 207320
W_ENTRY_FLAGS EQU 207324
W_NAME_LEN EQU 207326
W_LEVEL EQU 207328
W_DEFAULT_METHOD EQU 207329
W_CUR_ZIP64 EQU 207330
W_PATCH EQU 207331
W_DESCRIPTOR EQU 207332
W_IS_DIR EQU 207333
W_DEF_STARTED EQU 207334
W_ZIP64_ANY EQU 207335
W_OUTBUF EQU 207336
W_RECS EQU 211432
W_NAMES EQU 3881392
W_SIZE EQU 4143536
IO_CHUNK EQU 4096
R_IO EQU 0
R_LIMITS EQU 4
L_MAX_ENTRIES EQU 0
L_MAX_NAME EQU 8
L_MAX_ENTRY_SIZE EQU 16
L_MAX_TOTAL EQU 24
L_MAX_RATIO EQU 32
L_MAX_EXTRA EQU 40
R_FILE_SIZE EQU 52
R_CD_OFFSET EQU 60
R_CD_SIZE EQU 68
R_ENTRY_COUNT EQU 76
R_TOTAL_UNCOMP EQU 84
R_SCAN_POS EQU 92
R_SCAN_INDEX EQU 100
R_CUR_INDEX EQU 108
R_CUR_LOCAL_OFFSET EQU 116
R_CUR_DATA_OFFSET EQU 124
R_CUR_COMP_SIZE EQU 132
R_CUR_UNCOMP_SIZE EQU 140
R_CUR_OUT_TOTAL EQU 148
R_CUR_IN_FETCHED EQU 156
R_CUR_CRC EQU 164
R_CUR_METHOD EQU 168
R_CUR_FLAGS EQU 172
R_CUR_ZIP64 EQU 176
R_STATE EQU 180
R_CUR_DOS_TIME EQU 184
R_CUR_DOS_DATE EQU 188
R_CUR_EXTERNAL_ATTR EQU 192
R_CUR_NAME_LEN EQU 196
R_IN_LEN EQU 200
R_IN_POS EQU 204
R_RESERVED EQU 208
R_INF EQU 212
R_INBUF EQU 40248
R_NAMEBUF EQU 106296
R_SIZE EQU 171832
INFO_NAME EQU 0
INFO_NAME_LEN EQU 4
INFO_METHOD EQU 8
INFO_FLAGS EQU 10
INFO_CRC EQU 12
INFO_TIME EQU 16
INFO_DATE EQU 20
INFO_ATTR EQU 24
INFO_COMP EQU 32
INFO_UNCOMP EQU 40
INFO_DATAOFF EQU 48
INFO_ISDIR EQU 56
INFO_ISZIP64 EQU 57
INFO_ISSYM EQU 58
INBUF_SIZE EQU 66048
D_INPTR EQU 72
D_INLEFT EQU 76
D_OUTPTR EQU 80
D_OUTLEFT EQU 84

        ; asmzip
        ; Copyright (c) 2027 Tine Samir
        ; MIT License

.code

        ; -----| write bytes and advance out_pos
        ; args: writer, buf, len; returns 0 or ASMZIP_ERR_IO
_w_write:
    mov eax, dword ptr [esp + 12]
    test eax, eax
    jz Lww_ok_nop
    push ebp
    mov ebp, esp
    and esp, -16
    sub esp, 0 + 16
    mov dword ptr [ebp - 4], ebx
    mov dword ptr [ebp - 8], esi
    mov dword ptr [ebp - 12], edi
    mov ebx, dword ptr [ebp + 8]
    mov esi, dword ptr [ebp + 12]
    mov edi, dword ptr [ebp + 16]
    mov ecx, dword ptr [ebx + W_IO]
    mov eax, dword ptr [ecx + IO_CTX]
    sub esp, 4
    push edi
    push esi
    push eax
    call dword ptr [ecx + IO_WRITE]
    add esp, 16
    test edx, edx
    jnz Lww_fail
    cmp eax, edi
    jne Lww_fail
    mov eax, edi
    add dword ptr [ebx + W_OUT_POS], eax
    adc dword ptr [ebx + W_OUT_POS + 4], 0
    xor eax, eax
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret
Lww_fail:
    mov dword ptr [ebx + W_STATE], -2
    mov eax, -2
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret
Lww_ok_nop:
    xor eax, eax
    ret

        ; -----| move output position (needs io->seek_write)
        ; args: writer, offset lo, offset hi; returns 0 or ASMZIP_ERR_IO
_w_seek:
    push ebp
    mov ebp, esp
    and esp, -16
    sub esp, 0 + 16
    mov dword ptr [ebp - 4], ebx
    mov dword ptr [ebp - 8], esi
    mov dword ptr [ebp - 12], edi
    mov eax, dword ptr [ebp + 8]
    mov ecx, dword ptr [eax + W_IO]
    mov edx, dword ptr [ecx + IO_SEEK_WRITE]
    test edx, edx
    jz Lws_fail
    mov eax, dword ptr [ecx + IO_CTX]
    sub esp, 4
    push dword ptr [ebp + 16]
    push dword ptr [ebp + 12]
    push eax
    call edx
    add esp, 16
    test eax, eax
    jnz Lws_fail
    xor eax, eax
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret
Lws_fail:
    mov eax, dword ptr [ebp + 8]
    mov dword ptr [eax + W_STATE], -2
    mov eax, -2
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret

        PUBLIC _asmzip_writer_fail
        ; -----| mark writer failed; keep the first error
        ; args: writer, status; returns status or ASMZIP_ERR_ARG
_asmzip_writer_fail:
    mov eax, dword ptr [esp + 4]
    test eax, eax
    jz Lwf_arg
    mov ecx, dword ptr [esp + 8]
    test ecx, ecx
    js Lwf_neg
    mov ecx, -1
Lwf_neg:
    cmp dword ptr [eax + W_STATE], 0
    jl Lwf_ret
    mov dword ptr [eax + W_STATE], ecx
Lwf_ret:
    mov eax, ecx
    ret
Lwf_arg:
    mov eax, -1
    ret

        PUBLIC _asmzip_writer_size
        ; -----| get writer state size in bytes
_asmzip_writer_size:
    mov eax, W_SIZE
    ret

        PUBLIC _asmzip_writer_init
        ; -----| initialise writer state
_asmzip_writer_init:
    mov eax, dword ptr [esp + 4]
    test eax, eax
    jz Lwi_arg_nopop
    mov ecx, dword ptr [esp + 8]
    test ecx, ecx
    jz Lwi_arg_nopop
    cmp dword ptr [ecx + IO_WRITE], 0
    je Lwi_arg_nopop
    push ebp
    mov ebp, esp
    and esp, -16
    sub esp, 32 + 16
    mov dword ptr [ebp - 4], ebx
    mov dword ptr [ebp - 8], esi
    mov dword ptr [ebp - 12], edi
    mov ebx, dword ptr [ebp + 8]
    mov esi, dword ptr [ebp + 12]
    mov dword ptr [ebp - 16], 9
    mov dword ptr [ebp - 20], 0
    mov dword ptr [ebp - 24], 8
    mov edx, dword ptr [ebp + 16]
    test edx, edx
    jz Lwi_defaults
    cmp dword ptr [edx + EO_STRUCT], 8
    jne Lwi_arg
    movzx eax, byte ptr [edx + WO_DEFMETHOD]
    cmp eax, 8
    je Lwi_m_ok
    test eax, eax
    jnz Lwi_arg
Lwi_m_ok:
    mov dword ptr [ebp - 24], eax
    movzx eax, byte ptr [edx + WO_LEVEL]
    test eax, eax
    jz Lwi_l_ok
    cmp eax, 9
    ja Lwi_arg
    mov dword ptr [ebp - 16], eax
Lwi_l_ok:
    movzx eax, byte ptr [edx + WO_ZIP64]
    cmp eax, 2
    ja Lwi_arg
    mov dword ptr [ebp - 20], eax
Lwi_defaults:
    mov edi, ebx
    xor eax, eax
    mov ecx, W_SIZE
    rep stosb
    mov dword ptr [ebx + W_IO], esi
    mov eax, dword ptr [ebp - 24]
    mov byte ptr [ebx + W_DEFAULT_METHOD], al
    mov eax, dword ptr [ebp - 16]
    mov byte ptr [ebx + W_LEVEL], al
    mov eax, dword ptr [ebp - 20]
    mov dword ptr [ebx + W_ZIP64_MODE], eax
    xor eax, eax
    cmp dword ptr [esi + IO_SEEK_WRITE], 0
    setne al
    mov byte ptr [ebx + W_PATCH], al
    xor ecx, ecx
    test eax, eax
    setz cl
    mov byte ptr [ebx + W_DESCRIPTOR], cl
    xor ecx, ecx
    cmp dword ptr [ebp - 20], 1
    sete cl
    mov byte ptr [ebx + W_ZIP64_ANY], cl
    xor eax, eax
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret
Lwi_arg:
    mov eax, -1
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret
Lwi_arg_nopop:
    mov eax, -1
    ret

        ; -----| entry_begin locals (offset from ebp-16)
EB_LH EQU 55
EB_METHOD EQU 60
EB_LEVEL EQU 64
EB_TIME EQU 68
EB_DATE EQU 72
EB_ATTR EQU 76
EB_FLAGS EQU 80
EB_OUTLO EQU 84
EB_OUTHI EQU 88
EB_REC EQU 92
EB_ISDIR EQU 96
EB_ZIP64 EQU 100
EB_NEWLO EQU 104
EB_NEWHI EQU 108

        PUBLIC _asmzip_entry_begin
        ; -----| start a new entry
_asmzip_entry_begin:
    push ebp
    mov ebp, esp
    and esp, -16
    sub esp, 128 + 16
    mov dword ptr [ebp - 4], ebx
    mov dword ptr [ebp - 8], esi
    mov dword ptr [ebp - 12], edi
    mov ebx, dword ptr [ebp + 8]
    test ebx, ebx
    jz Leb_arg
    mov esi, dword ptr [ebp + 12]
    mov edi, dword ptr [ebp + 16]
    mov eax, dword ptr [ebx + W_STATE]
    test eax, eax
    jz Leb_ready
    js Leb_ret
    jmp Leb_state
Leb_ready:
    test esi, esi
    jz Leb_arg
    test edi, edi
    jz Leb_arg
    cmp edi, 4096
    ja Leb_arg
    push edi
    push esi
    call _asmzip_utf8_valid
    add esp, 8
    test eax, eax
    jz Leb_path
    push edi
    push esi
    call _asmzip_path_ok
    add esp, 8
    test eax, eax
    jz Leb_path
    cmp dword ptr [ebx + W_ENTRY_COUNT + 4], 0
    jne Leb_limit
    cmp dword ptr [ebx + W_ENTRY_COUNT], 65535
    jae Leb_limit
        ; parsed options
    movzx eax, byte ptr [ebx + W_DEFAULT_METHOD]
    mov dword ptr [ebp - 16 - EB_METHOD], eax
    movzx eax, byte ptr [ebx + W_LEVEL]
    mov dword ptr [ebp - 16 - EB_LEVEL], eax
    mov dword ptr [ebp - 16 - EB_TIME], 0
    mov dword ptr [ebp - 16 - EB_DATE], 21h
    mov dword ptr [ebp - 16 - EB_ATTR], 0
    mov dword ptr [ebp - 16 - EB_FLAGS], 0
    mov edx, dword ptr [ebp + 20]
    test edx, edx
    jz Leb_opts_done
    cmp dword ptr [edx + EO_STRUCT], 24
    jne Leb_arg
    movzx eax, byte ptr [edx + EO_METHOD]
    test eax, eax
    jz Leb_om_ok
    cmp eax, 8
    jne Leb_arg
    mov dword ptr [ebp - 16 - EB_METHOD], eax
Leb_om_ok:
    movzx eax, byte ptr [edx + EO_LEVEL]
    test eax, eax
    jz Leb_ol_ok
    cmp eax, 9
    ja Leb_arg
    mov dword ptr [ebp - 16 - EB_LEVEL], eax
Leb_ol_ok:
    mov eax, dword ptr [edx + EO_DOS_TIME]
    mov dword ptr [ebp - 16 - EB_TIME], eax
    mov eax, dword ptr [edx + EO_DOS_DATE]
    mov dword ptr [ebp - 16 - EB_DATE], eax
    mov eax, dword ptr [edx + EO_EXTATTR]
    mov dword ptr [ebp - 16 - EB_ATTR], eax
    mov eax, dword ptr [edx + EO_FLAGS]
    mov ecx, eax
    and ecx, 0FFFFFFFCh
    jnz Leb_arg
    mov dword ptr [ebp - 16 - EB_FLAGS], eax
Leb_opts_done:
    cmp dword ptr [ebp - 16 - EB_DATE], 0
    jne Leb_date_ok
    mov dword ptr [ebp - 16 - EB_DATE], 21h
Leb_date_ok:
        ; directory detection
    mov dword ptr [ebp - 16 - EB_ISDIR], 0
    mov eax, dword ptr [ebp + 16]
    dec eax
    movzx eax, byte ptr [esi + eax]
    cmp eax, 2Fh
    jne Leb_not_slash
    mov dword ptr [ebp - 16 - EB_ISDIR], 1
    jmp Leb_dir_done
Leb_not_slash:
    test dword ptr [ebp - 16 - EB_FLAGS], 1
    jnz Leb_arg
Leb_dir_done:
    cmp dword ptr [ebp - 16 - EB_ISDIR], 0
    je Leb_not_dir
    mov dword ptr [ebp - 16 - EB_METHOD], 0
Leb_not_dir:
    test dword ptr [ebp - 16 - EB_FLAGS], 2
    jz Leb_method_done
    mov dword ptr [ebp - 16 - EB_METHOD], 0
Leb_method_done:
        ; external attributes
    mov eax, dword ptr [ebp - 16 - EB_ATTR]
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
    cmp dword ptr [ebp - 16 - EB_ISDIR], 0
    je Leb_attr_set
    mov eax, 41ED0010h
Leb_attr_set:
    mov dword ptr [ebp - 16 - EB_ATTR], eax
Leb_attr_ok:
        ; zip64 decision
    xor eax, eax
    cmp dword ptr [ebx + W_ZIP64_MODE], 1
    sete al
    mov dword ptr [ebp - 16 - EB_ZIP64], eax
    mov eax, dword ptr [ebx + W_OUT_POS]
    mov dword ptr [ebp - 16 - EB_OUTLO], eax
    mov eax, dword ptr [ebx + W_OUT_POS + 4]
    mov dword ptr [ebp - 16 - EB_OUTHI], eax
    cmp dword ptr [ebp - 16 - EB_ZIP64], 0
    jne Leb_local_ok
    cmp dword ptr [ebp - 16 - EB_OUTHI], 0
    jne Leb_limit
Leb_local_ok:
    mov eax, dword ptr [ebx + W_NAME_USED]
    mov edx, dword ptr [ebx + W_NAME_USED + 4]
    mov ecx, dword ptr [ebp + 16]
    add eax, ecx
    adc edx, 0
    jc Leb_limit
    test edx, edx
    jnz Leb_limit
    cmp eax, 262144
    ja Leb_limit
    mov dword ptr [ebp - 16 - EB_NEWLO], eax
    mov dword ptr [ebp - 16 - EB_NEWHI], edx
        ; record pointer
    mov eax, dword ptr [ebx + W_ENTRY_COUNT]
    imul eax, eax, REC_SIZE
    lea eax, [ebx + eax + W_RECS]
    mov dword ptr [ebp - 16 - EB_REC], eax
        ; current entry fields
    mov eax, dword ptr [ebp - 16 - EB_OUTLO]
    mov dword ptr [ebx + W_LOCAL_OFFSET], eax
    mov eax, dword ptr [ebp - 16 - EB_OUTHI]
    mov dword ptr [ebx + W_LOCAL_OFFSET + 4], eax
    mov eax, dword ptr [ebp - 16 - EB_METHOD]
    mov dword ptr [ebx + W_METHOD], eax
    mov eax, dword ptr [ebp + 16]
    mov word ptr [ebx + W_NAME_LEN], ax
    mov dword ptr [ebx + W_COMP_SIZE], 0
    mov dword ptr [ebx + W_COMP_SIZE + 4], 0
    mov dword ptr [ebx + W_UNCOMP_SIZE], 0
    mov dword ptr [ebx + W_UNCOMP_SIZE + 4], 0
    mov dword ptr [ebx + W_CRC], 0
    mov eax, dword ptr [ebp - 16 - EB_ISDIR]
    mov byte ptr [ebx + W_IS_DIR], al
    mov eax, dword ptr [ebp - 16 - EB_ZIP64]
    mov byte ptr [ebx + W_CUR_ZIP64], al
        ; flags
    mov eax, 0800h
    cmp byte ptr [ebx + W_DESCRIPTOR], 0
    je Leb_no_desc
    or eax, 8
Leb_no_desc:
    mov word ptr [ebx + W_ENTRY_FLAGS], ax
        ; fill record
    mov edi, dword ptr [ebp - 16 - EB_REC]
    mov eax, dword ptr [ebp - 16 - EB_OUTLO]
    mov dword ptr [edi + REC_LOCAL], eax
    mov eax, dword ptr [ebp - 16 - EB_OUTHI]
    mov dword ptr [edi + REC_LOCAL + 4], eax
    mov dword ptr [edi + REC_CRC], 0
    mov eax, dword ptr [ebp - 16 - EB_TIME]
    mov dword ptr [edi + REC_TIME], eax
    mov eax, dword ptr [ebp - 16 - EB_DATE]
    mov dword ptr [edi + REC_DATE], eax
    mov eax, dword ptr [ebp - 16 - EB_ATTR]
    mov dword ptr [edi + REC_ATTR], eax
    mov eax, dword ptr [ebx + W_NAME_USED]
    mov dword ptr [edi + REC_NAME_OFF], eax
    mov eax, dword ptr [ebp + 16]
    mov word ptr [edi + REC_NAME_LEN], ax
    mov eax, dword ptr [ebp - 16 - EB_METHOD]
    mov word ptr [edi + REC_METHOD], ax
    mov ax, word ptr [ebx + W_ENTRY_FLAGS]
    mov word ptr [edi + REC_FLAGS], ax
    mov eax, dword ptr [ebp - 16 - EB_ZIP64]
    mov word ptr [edi + REC_ISZIP64], ax
        ; copy name into the arena
    mov eax, dword ptr [ebx + W_NAME_USED]
    lea edi, [ebx + eax + W_NAMES]
    mov esi, dword ptr [ebp + 12]
    mov ecx, dword ptr [ebp + 16]
    rep movsb
    mov eax, dword ptr [ebp - 16 - EB_NEWLO]
    mov dword ptr [ebx + W_NAME_USED], eax
    mov eax, dword ptr [ebp - 16 - EB_NEWHI]
    mov dword ptr [ebx + W_NAME_USED + 4], eax
        ; local file header
    lea edi, [ebp - 16 - EB_LH]
    mov dword ptr [edi], 04034b50h
    mov eax, 20
    cmp dword ptr [ebp - 16 - EB_ZIP64], 0
    je Leb_ver_done
    mov eax, 45
Leb_ver_done:
    movzx ecx, word ptr [ebx + W_ENTRY_FLAGS]
    shl ecx, 16
    or eax, ecx
    mov dword ptr [edi + 4], eax
    movzx ecx, word ptr [ebp - 16 - EB_TIME]
    shl ecx, 16
    mov eax, dword ptr [ebp - 16 - EB_METHOD]
    or ecx, eax
    mov dword ptr [edi + 8], ecx
    mov eax, dword ptr [ebp - 16 - EB_DATE]
    mov word ptr [edi + 12], ax
    mov dword ptr [edi + 14], 0
    xor eax, eax
    cmp dword ptr [ebp - 16 - EB_ZIP64], 0
    je Leb_sz32
    mov eax, 0FFFFFFFFh
Leb_sz32:
    mov dword ptr [edi + 18], eax
    mov dword ptr [edi + 22], eax
    xor ecx, ecx
    cmp dword ptr [ebp - 16 - EB_ZIP64], 0
    je Leb_ex_done
    mov ecx, 20
Leb_ex_done:
    shl ecx, 16
    mov eax, dword ptr [ebp + 16]
    and eax, 0FFFFh
    or ecx, eax
    mov dword ptr [edi + 26], ecx
    cmp dword ptr [ebp - 16 - EB_ZIP64], 0
    je Leb_no_extra
    mov dword ptr [edi + 30], 00100001h
    mov dword ptr [edi + 34], 0
    mov dword ptr [edi + 38], 0
    mov dword ptr [edi + 42], 0
    mov dword ptr [edi + 46], 0
Leb_no_extra:
    push 30
    lea eax, [ebp - 16 - EB_LH]
    push eax
    push ebx
    call _w_write
    add esp, 12
    test eax, eax
    jnz Leb_ret
    push dword ptr [ebp + 16]
    push dword ptr [ebp + 12]
    push ebx
    call _w_write
    add esp, 12
    test eax, eax
    jnz Leb_ret
    cmp dword ptr [ebp - 16 - EB_ZIP64], 0
    je Leb_no_extra_write
    push 20
    lea eax, [ebp - 16 - EB_LH + 30]
    push eax
    push ebx
    call _w_write
    add esp, 12
    test eax, eax
    jnz Leb_ret
Leb_no_extra_write:
    cmp dword ptr [ebp - 16 - EB_METHOD], 8
    jne Leb_no_deflate
    push 2
    push dword ptr [ebp - 16 - EB_LEVEL]
    push ebx
    call _asmgz_deflate_init_format
    add esp, 12
    test eax, eax
    jnz Leb_def_err
Leb_no_deflate:
    mov dword ptr [ebx + W_STATE], 1
    xor eax, eax
    jmp Leb_ret
Leb_def_err:
    mov dword ptr [ebx + W_STATE], -13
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
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret

        ; -----| entry_write locals
EW_NEXTIN EQU 0
EW_AVAILIN EQU 4
EW_NEXTOUT EQU 8
EW_AVAILOUT EQU 12
EW_DATA EQU 16
EW_LEN EQU 20
EW_RET EQU 24

        PUBLIC _asmzip_entry_write
        ; -----| write data to the current entry
_asmzip_entry_write:
    push ebp
    mov ebp, esp
    and esp, -16
    sub esp, 32 + 16
    mov dword ptr [ebp - 4], ebx
    mov dword ptr [ebp - 8], esi
    mov dword ptr [ebp - 12], edi
    mov ebx, dword ptr [ebp + 8]
    test ebx, ebx
    jz Lew_arg
    mov eax, dword ptr [ebx + W_STATE]
    cmp eax, 1
    je Lew_ready
    test eax, eax
    js Lew_ret
    jmp Lew_state
Lew_ready:
    mov eax, dword ptr [ebp + 16]
    test eax, eax
    jz Lew_ok
    mov eax, dword ptr [ebp + 12]
    test eax, eax
    jz Lew_arg
    cmp byte ptr [ebx + W_IS_DIR], 0
    jne Lew_arg
    mov eax, dword ptr [ebp + 12]
    mov dword ptr [ebp - 16 - EW_DATA], eax
    mov eax, dword ptr [ebp + 16]
    mov dword ptr [ebp - 16 - EW_LEN], eax
    cmp dword ptr [ebx + W_METHOD], 0
    jne Lew_deflate
        ; stored
    mov eax, dword ptr [ebx + W_UNCOMP_SIZE]
    mov edx, dword ptr [ebx + W_UNCOMP_SIZE + 4]
    mov ecx, dword ptr [ebp - 16 - EW_LEN]
    add eax, ecx
    adc edx, 0
    jc Lew_limit
    cmp byte ptr [ebx + W_CUR_ZIP64], 0
    jne Lew_store_sz_ok
    test edx, edx
    jnz Lew_limit
Lew_store_sz_ok:
    push dword ptr [ebp - 16 - EW_LEN]
    push dword ptr [ebp - 16 - EW_DATA]
    push ebx
    call _w_write
    add esp, 12
    test eax, eax
    jnz Lew_ret
    mov eax, dword ptr [ebx + W_CRC]
    push dword ptr [ebp - 16 - EW_LEN]
    push dword ptr [ebp - 16 - EW_DATA]
    push eax
    call _asmgz_crc32_update
    add esp, 12
    mov dword ptr [ebx + W_CRC], eax
    mov eax, dword ptr [ebp - 16 - EW_LEN]
    add dword ptr [ebx + W_COMP_SIZE], eax
    adc dword ptr [ebx + W_COMP_SIZE + 4], 0
    add dword ptr [ebx + W_UNCOMP_SIZE], eax
    adc dword ptr [ebx + W_UNCOMP_SIZE + 4], 0
    jmp Lew_ok
Lew_deflate:
    mov eax, dword ptr [ebp - 16 - EW_DATA]
    mov dword ptr [ebp - 16 - EW_NEXTIN], eax
    mov eax, dword ptr [ebp - 16 - EW_LEN]
    mov dword ptr [ebp - 16 - EW_AVAILIN], eax
    mov dword ptr [ebp - 16 - EW_RET], 3
Lew_dloop:
    cmp dword ptr [ebp - 16 - EW_RET], 3
    je Lew_dcall
    cmp dword ptr [ebp - 16 - EW_AVAILIN], 0
    je Lew_dloop_done
Lew_dcall:
    lea eax, [ebx + W_OUTBUF]
    mov dword ptr [ebp - 16 - EW_NEXTOUT], eax
    mov dword ptr [ebp - 16 - EW_AVAILOUT], IO_CHUNK
    push 0
    lea eax, [ebp - 16 - EW_AVAILOUT]
    push eax
    lea eax, [ebp - 16 - EW_NEXTOUT]
    push eax
    lea eax, [ebp - 16 - EW_AVAILIN]
    push eax
    lea eax, [ebp - 16 - EW_NEXTIN]
    push eax
    push ebx
    call _asmgz_deflate
    add esp, 24
    mov dword ptr [ebp - 16 - EW_RET], eax
    test eax, eax
    js Lew_def_err
    mov edx, IO_CHUNK
    sub edx, dword ptr [ebp - 16 - EW_AVAILOUT]
    jz Lew_dloop
    add dword ptr [ebx + W_COMP_SIZE], edx
    adc dword ptr [ebx + W_COMP_SIZE + 4], 0
    cmp byte ptr [ebx + W_CUR_ZIP64], 0
    jne Lew_comp_ok
    cmp dword ptr [ebx + W_COMP_SIZE + 4], 0
    jne Lew_limit
Lew_comp_ok:
    push edx
    lea eax, [ebx + W_OUTBUF]
    push eax
    push ebx
    call _w_write
    add esp, 12
    test eax, eax
    jnz Lew_ret
    jmp Lew_dloop
Lew_def_err:
    mov dword ptr [ebx + W_STATE], -13
    mov eax, -13
    jmp Lew_ret
Lew_dloop_done:
    mov eax, dword ptr [ebx + W_CRC]
    push dword ptr [ebp - 16 - EW_LEN]
    push dword ptr [ebp - 16 - EW_DATA]
    push eax
    call _asmgz_crc32_update
    add esp, 12
    mov dword ptr [ebx + W_CRC], eax
    mov eax, dword ptr [ebp - 16 - EW_LEN]
    add dword ptr [ebx + W_UNCOMP_SIZE], eax
    adc dword ptr [ebx + W_UNCOMP_SIZE + 4], 0
    jc Lew_limit
    cmp byte ptr [ebx + W_CUR_ZIP64], 0
    jne Lew_ok
    cmp dword ptr [ebx + W_UNCOMP_SIZE + 4], 0
    jne Lew_limit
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
    mov dword ptr [ebx + W_STATE], -7
    mov eax, -7
Lew_ret:
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret

        ; -----| entry_end locals
EE_NEXTIN EQU 0
EE_AVAILIN EQU 4
EE_NEXTOUT EQU 8
EE_AVAILOUT EQU 12
EE_SAVEPOS EQU 20
EE_STATUS EQU 28
EE_DBUF EQU 55
EE_PBUF EQU 71

        PUBLIC _asmzip_entry_end
        ; -----| end the current entry
_asmzip_entry_end:
    push ebp
    mov ebp, esp
    and esp, -16
    sub esp, 96 + 16
    mov dword ptr [ebp - 4], ebx
    mov dword ptr [ebp - 8], esi
    mov dword ptr [ebp - 12], edi
    mov ebx, dword ptr [ebp + 8]
    test ebx, ebx
    jz Lee_arg
    mov eax, dword ptr [ebx + W_STATE]
    cmp eax, 1
    je Lee_ready
    test eax, eax
    js Lee_ret
    jmp Lee_state
Lee_ready:
    cmp dword ptr [ebx + W_METHOD], 8
    jne Lee_after_deflate
    mov dword ptr [ebp - 16 - EE_NEXTIN], 0
    mov dword ptr [ebp - 16 - EE_AVAILIN], 0
Lee_floop:
    lea eax, [ebx + W_OUTBUF]
    mov dword ptr [ebp - 16 - EE_NEXTOUT], eax
    mov dword ptr [ebp - 16 - EE_AVAILOUT], IO_CHUNK
    push 1
    lea eax, [ebp - 16 - EE_AVAILOUT]
    push eax
    lea eax, [ebp - 16 - EE_NEXTOUT]
    push eax
    lea eax, [ebp - 16 - EE_AVAILIN]
    push eax
    lea eax, [ebp - 16 - EE_NEXTIN]
    push eax
    push ebx
    call _asmgz_deflate
    add esp, 24
    mov dword ptr [ebp - 16 - EE_STATUS], eax
    test eax, eax
    js Lee_deferr
    mov edx, IO_CHUNK
    sub edx, dword ptr [ebp - 16 - EE_AVAILOUT]
    jz Lee_fno_out
    add dword ptr [ebx + W_COMP_SIZE], edx
    adc dword ptr [ebx + W_COMP_SIZE + 4], 0
    cmp byte ptr [ebx + W_CUR_ZIP64], 0
    jne Lee_comp_ok
    cmp dword ptr [ebx + W_COMP_SIZE + 4], 0
    jne Lee_limit
Lee_comp_ok:
    push edx
    lea eax, [ebx + W_OUTBUF]
    push eax
    push ebx
    call _w_write
    add esp, 12
    test eax, eax
    jnz Lee_ret
Lee_fno_out:
    cmp dword ptr [ebp - 16 - EE_STATUS], 1
    je Lee_after_deflate
    cmp dword ptr [ebp - 16 - EE_STATUS], 2
    je Lee_deferr
    jmp Lee_floop
Lee_deferr:
    mov dword ptr [ebx + W_STATE], -13
    mov eax, -13
    jmp Lee_ret
Lee_after_deflate:
    cmp byte ptr [ebx + W_PATCH], 0
    je Lee_descriptor
    mov eax, dword ptr [ebx + W_OUT_POS]
    mov dword ptr [ebp - 16 - EE_SAVEPOS], eax
    mov eax, dword ptr [ebx + W_OUT_POS + 4]
    mov dword ptr [ebp - 16 - EE_SAVEPOS + 4], eax
        ; seek local header crc offset
    mov eax, dword ptr [ebx + W_LOCAL_OFFSET]
    mov edx, dword ptr [ebx + W_LOCAL_OFFSET + 4]
    add eax, 14
    adc edx, 0
    push edx
    push eax
    push ebx
    call _w_seek
    add esp, 12
    test eax, eax
    jnz Lee_ret
    mov eax, dword ptr [ebx + W_CRC]
    mov dword ptr [ebp - 16 - EE_PBUF], eax
    cmp byte ptr [ebx + W_CUR_ZIP64], 0
    jne Lee_patch_z64
    mov eax, dword ptr [ebx + W_COMP_SIZE]
    mov dword ptr [ebp - 16 - EE_PBUF + 4], eax
    mov eax, dword ptr [ebx + W_UNCOMP_SIZE]
    mov dword ptr [ebp - 16 - EE_PBUF + 8], eax
    mov edx, 12
    jmp Lee_patch_write
Lee_patch_z64:
    mov dword ptr [ebp - 16 - EE_PBUF + 4], 0FFFFFFFFh
    mov dword ptr [ebp - 16 - EE_PBUF + 8], 0FFFFFFFFh
    push 12
    lea eax, [ebp - 16 - EE_PBUF]
    push eax
    push ebx
    call _w_write
    add esp, 12
    test eax, eax
    jnz Lee_ret
    mov eax, dword ptr [ebx + W_LOCAL_OFFSET]
    mov edx, dword ptr [ebx + W_LOCAL_OFFSET + 4]
    movzx ecx, word ptr [ebx + W_NAME_LEN]
    add eax, ecx
    adc edx, 0
    add eax, 34
    adc edx, 0
    push edx
    push eax
    push ebx
    call _w_seek
    add esp, 12
    test eax, eax
    jnz Lee_ret
    mov eax, dword ptr [ebx + W_UNCOMP_SIZE]
    mov dword ptr [ebp - 16 - EE_PBUF], eax
    mov eax, dword ptr [ebx + W_UNCOMP_SIZE + 4]
    mov dword ptr [ebp - 16 - EE_PBUF + 4], eax
    mov eax, dword ptr [ebx + W_COMP_SIZE]
    mov dword ptr [ebp - 16 - EE_PBUF + 8], eax
    mov eax, dword ptr [ebx + W_COMP_SIZE + 4]
    mov dword ptr [ebp - 16 - EE_PBUF + 12], eax
    push 16
    lea eax, [ebp - 16 - EE_PBUF]
    push eax
    push ebx
    call _w_write
    add esp, 12
    test eax, eax
    jnz Lee_ret
    jmp Lee_patch_restore
Lee_patch_write:
    push edx
    lea eax, [ebp - 16 - EE_PBUF]
    push eax
    push ebx
    call _w_write
    add esp, 12
    test eax, eax
    jnz Lee_ret
Lee_patch_restore:
    push dword ptr [ebp - 16 - EE_SAVEPOS + 4]
    push dword ptr [ebp - 16 - EE_SAVEPOS]
    push ebx
    call _w_seek
    add esp, 12
    test eax, eax
    jnz Lee_ret
    mov eax, dword ptr [ebp - 16 - EE_SAVEPOS]
    mov dword ptr [ebx + W_OUT_POS], eax
    mov eax, dword ptr [ebp - 16 - EE_SAVEPOS + 4]
    mov dword ptr [ebx + W_OUT_POS + 4], eax
    jmp Lee_trailer_done
Lee_descriptor:
    mov dword ptr [ebp - 16 - EE_DBUF], 08074b50h
    mov eax, dword ptr [ebx + W_CRC]
    mov dword ptr [ebp - 16 - EE_DBUF + 4], eax
    cmp byte ptr [ebx + W_CUR_ZIP64], 0
    jne Lee_desc_z64
    mov eax, dword ptr [ebx + W_COMP_SIZE]
    mov dword ptr [ebp - 16 - EE_DBUF + 8], eax
    mov eax, dword ptr [ebx + W_UNCOMP_SIZE]
    mov dword ptr [ebp - 16 - EE_DBUF + 12], eax
    mov edx, 16
    jmp Lee_desc_write
Lee_desc_z64:
    mov eax, dword ptr [ebx + W_COMP_SIZE]
    mov dword ptr [ebp - 16 - EE_DBUF + 8], eax
    mov eax, dword ptr [ebx + W_COMP_SIZE + 4]
    mov dword ptr [ebp - 16 - EE_DBUF + 12], eax
    mov eax, dword ptr [ebx + W_UNCOMP_SIZE]
    mov dword ptr [ebp - 16 - EE_DBUF + 16], eax
    mov eax, dword ptr [ebx + W_UNCOMP_SIZE + 4]
    mov dword ptr [ebp - 16 - EE_DBUF + 20], eax
    mov edx, 24
Lee_desc_write:
    push edx
    lea eax, [ebp - 16 - EE_DBUF]
    push eax
    push ebx
    call _w_write
    add esp, 12
    test eax, eax
    jnz Lee_ret
Lee_trailer_done:
    mov eax, dword ptr [ebx + W_ENTRY_COUNT]
    imul eax, eax, REC_SIZE
    lea edi, [ebx + eax + W_RECS]
    mov eax, dword ptr [ebx + W_COMP_SIZE]
    mov dword ptr [edi + REC_COMP], eax
    mov eax, dword ptr [ebx + W_COMP_SIZE + 4]
    mov dword ptr [edi + REC_COMP + 4], eax
    mov eax, dword ptr [ebx + W_UNCOMP_SIZE]
    mov dword ptr [edi + REC_UNCOMP], eax
    mov eax, dword ptr [ebx + W_UNCOMP_SIZE + 4]
    mov dword ptr [edi + REC_UNCOMP + 4], eax
    mov eax, dword ptr [ebx + W_CRC]
    mov dword ptr [edi + REC_CRC], eax
    add dword ptr [ebx + W_ENTRY_COUNT], 1
    adc dword ptr [ebx + W_ENTRY_COUNT + 4], 0
    mov dword ptr [ebx + W_STATE], 0
    xor eax, eax
    jmp Lee_ret
Lee_arg:
    mov eax, -1
    jmp Lee_ret
Lee_state:
    mov eax, -12
    jmp Lee_ret
Lee_limit:
    mov dword ptr [ebx + W_STATE], -7
    mov eax, -7
Lee_ret:
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret

        ; -----| writer_done locals
WD_CDH EQU 61
WD_Z64X EQU 103
WD_EOCD64 EQU 167
WD_LOC EQU 195
WD_EOCD EQU 225
WD_REC EQU 240
WD_NAME EQU 244
WD_NAMELEN EQU 248
WD_ISZ64 EQU 252
WD_CDSZLO EQU 256
WD_CDSZHI EQU 260
WD_POSLO EQU 264
WD_POSHI EQU 268

        PUBLIC _asmzip_writer_done
        ; -----| finish the archive and write the central directory
_asmzip_writer_done:
    push ebp
    mov ebp, esp
    and esp, -16
    sub esp, 288 + 16
    mov dword ptr [ebp - 4], ebx
    mov dword ptr [ebp - 8], esi
    mov dword ptr [ebp - 12], edi
    mov ebx, dword ptr [ebp + 8]
    test ebx, ebx
    jz Lwd_arg
    mov eax, dword ptr [ebx + W_STATE]
    test eax, eax
    jz Lwd_ready
    js Lwd_ret
    jmp Lwd_state
Lwd_ready:
        ; NEVER: reject before writing the central directory
    cmp dword ptr [ebx + W_ZIP64_MODE], 2
    jne Lwd_cd_start
    cmp dword ptr [ebx + W_ENTRY_COUNT + 4], 0
    jne Lwd_limit
    cmp dword ptr [ebx + W_ENTRY_COUNT], 65535
    jae Lwd_limit
    cmp dword ptr [ebx + W_OUT_POS + 4], 0
    jne Lwd_limit
Lwd_cd_start:
    mov eax, dword ptr [ebx + W_OUT_POS]
    mov dword ptr [ebx + W_CD_OFFSET], eax
    mov eax, dword ptr [ebx + W_OUT_POS + 4]
    mov dword ptr [ebx + W_CD_OFFSET + 4], eax
    xor esi, esi
Lwd_cd_loop:
    cmp esi, dword ptr [ebx + W_ENTRY_COUNT]
    jae Lwd_cd_done
    mov eax, esi
    imul eax, eax, REC_SIZE
    lea eax, [ebx + eax + W_RECS]
    mov dword ptr [ebp - 16 - WD_REC], eax
    mov edx, eax
    mov eax, dword ptr [edx + REC_NAME_OFF]
    lea eax, [ebx + eax + W_NAMES]
    mov dword ptr [ebp - 16 - WD_NAME], eax
    movzx eax, word ptr [edx + REC_NAME_LEN]
    mov dword ptr [ebp - 16 - WD_NAMELEN], eax
    movzx eax, word ptr [edx + REC_ISZIP64]
    mov dword ptr [ebp - 16 - WD_ISZ64], eax
        ; central directory header
    lea edi, [ebp - 16 - WD_CDH]
    mov dword ptr [edi], 02014b50h
    mov eax, 031Eh
    mov ecx, 20
    cmp dword ptr [ebp - 16 - WD_ISZ64], 0
    je Lwd_made_ok
    mov eax, 032Dh
    mov ecx, 45
Lwd_made_ok:
    shl ecx, 16
    or eax, ecx
    mov dword ptr [edi + 4], eax
    mov edx, dword ptr [ebp - 16 - WD_REC]
    movzx eax, word ptr [edx + REC_METHOD]
    shl eax, 16
    movzx ecx, word ptr [edx + REC_FLAGS]
    or eax, ecx
    mov dword ptr [edi + 8], eax
    mov eax, dword ptr [edx + REC_DATE]
    shl eax, 16
    movzx ecx, word ptr [edx + REC_TIME]
    or eax, ecx
    mov dword ptr [edi + 12], eax
    mov eax, dword ptr [edx + REC_CRC]
    mov dword ptr [edi + 16], eax
    cmp dword ptr [ebp - 16 - WD_ISZ64], 0
    jne Lwd_cd_z64
    mov eax, dword ptr [edx + REC_COMP]
    mov dword ptr [edi + 20], eax
    mov eax, dword ptr [edx + REC_UNCOMP]
    mov dword ptr [edi + 24], eax
    cmp dword ptr [edx + REC_LOCAL + 4], 0
    jne Lwd_cd_offset_bad
    mov eax, dword ptr [edx + REC_LOCAL]
    mov dword ptr [edi + 42], eax
    xor eax, eax
    jmp Lwd_cd_sizes_done
Lwd_cd_z64:
    mov dword ptr [edi + 20], 0FFFFFFFFh
    mov dword ptr [edi + 24], 0FFFFFFFFh
    mov dword ptr [edi + 42], 0FFFFFFFFh
    mov eax, 28
    jmp Lwd_cd_sizes_done
Lwd_cd_offset_bad:
    mov dword ptr [ebx + W_STATE], -7
    mov eax, -7
    jmp Lwd_ret
Lwd_cd_sizes_done:
    shl eax, 16
    mov ecx, dword ptr [ebp - 16 - WD_NAMELEN]
    and ecx, 0FFFFh
    or eax, ecx
    mov dword ptr [edi + 28], eax
    mov word ptr [edi + 32], 0
    mov word ptr [edi + 34], 0
    mov word ptr [edi + 36], 0
    mov eax, dword ptr [edx + REC_ATTR]
    mov dword ptr [edi + 38], eax
    push 46
    push edi
    push ebx
    call _w_write
    add esp, 12
    test eax, eax
    jnz Lwd_ret
    push dword ptr [ebp - 16 - WD_NAMELEN]
    push dword ptr [ebp - 16 - WD_NAME]
    push ebx
    call _w_write
    add esp, 12
    test eax, eax
    jnz Lwd_ret
    cmp dword ptr [ebp - 16 - WD_ISZ64], 0
    je Lwd_cd_next
    lea edi, [ebp - 16 - WD_Z64X]
    mov dword ptr [edi], 00180001h
    mov edx, dword ptr [ebp - 16 - WD_REC]
    mov eax, dword ptr [edx + REC_UNCOMP]
    mov dword ptr [edi + 4], eax
    mov eax, dword ptr [edx + REC_UNCOMP + 4]
    mov dword ptr [edi + 8], eax
    mov eax, dword ptr [edx + REC_COMP]
    mov dword ptr [edi + 12], eax
    mov eax, dword ptr [edx + REC_COMP + 4]
    mov dword ptr [edi + 16], eax
    mov eax, dword ptr [edx + REC_LOCAL]
    mov dword ptr [edi + 20], eax
    mov eax, dword ptr [edx + REC_LOCAL + 4]
    mov dword ptr [edi + 24], eax
    push 28
    push edi
    push ebx
    call _w_write
    add esp, 12
    test eax, eax
    jnz Lwd_ret
Lwd_cd_next:
    inc esi
    jmp Lwd_cd_loop
Lwd_cd_done:
        ; decide on ZIP64 end records
    cmp dword ptr [ebx + W_ZIP64_MODE], 1
    je Lwd_use_z64
    cmp byte ptr [ebx + W_ZIP64_ANY], 0
    jne Lwd_use_z64
    cmp dword ptr [ebx + W_ENTRY_COUNT + 4], 0
    jne Lwd_use_z64
    cmp dword ptr [ebx + W_ENTRY_COUNT], 65535
    jae Lwd_use_z64
    cmp dword ptr [ebx + W_CD_OFFSET + 4], 0
    jne Lwd_use_z64
    mov eax, dword ptr [ebx + W_OUT_POS]
    mov edx, dword ptr [ebx + W_OUT_POS + 4]
    sub eax, dword ptr [ebx + W_CD_OFFSET]
    sbb edx, dword ptr [ebx + W_CD_OFFSET + 4]
    test edx, edx
    jnz Lwd_use_z64
    jmp Lwd_eocd_classic
Lwd_use_z64:
    cmp dword ptr [ebx + W_ZIP64_MODE], 2
    je Lwd_limit
    mov eax, dword ptr [ebx + W_OUT_POS]
    mov dword ptr [ebp - 16 - WD_POSLO], eax
    mov eax, dword ptr [ebx + W_OUT_POS + 4]
    mov dword ptr [ebp - 16 - WD_POSHI], eax
    mov eax, dword ptr [ebp - 16 - WD_POSLO]
    mov edx, dword ptr [ebp - 16 - WD_POSHI]
    sub eax, dword ptr [ebx + W_CD_OFFSET]
    sbb edx, dword ptr [ebx + W_CD_OFFSET + 4]
    mov dword ptr [ebp - 16 - WD_CDSZLO], eax
    mov dword ptr [ebp - 16 - WD_CDSZHI], edx
        ; ZIP64 end of central directory record
    lea edi, [ebp - 16 - WD_EOCD64]
    mov dword ptr [edi], 06064b50h
    mov dword ptr [edi + 4], 44
    mov dword ptr [edi + 8], 0
    mov dword ptr [edi + 12], 002D032Dh
    mov dword ptr [edi + 16], 0
    mov dword ptr [edi + 20], 0
    mov eax, dword ptr [ebx + W_ENTRY_COUNT]
    mov dword ptr [edi + 24], eax
    mov eax, dword ptr [ebx + W_ENTRY_COUNT + 4]
    mov dword ptr [edi + 28], eax
    mov eax, dword ptr [ebx + W_ENTRY_COUNT]
    mov dword ptr [edi + 32], eax
    mov eax, dword ptr [ebx + W_ENTRY_COUNT + 4]
    mov dword ptr [edi + 36], eax
    mov eax, dword ptr [ebp - 16 - WD_CDSZLO]
    mov dword ptr [edi + 40], eax
    mov eax, dword ptr [ebp - 16 - WD_CDSZHI]
    mov dword ptr [edi + 44], eax
    mov eax, dword ptr [ebx + W_CD_OFFSET]
    mov dword ptr [edi + 48], eax
    mov eax, dword ptr [ebx + W_CD_OFFSET + 4]
    mov dword ptr [edi + 52], eax
    push 56
    push edi
    push ebx
    call _w_write
    add esp, 12
    test eax, eax
    jnz Lwd_ret
        ; ZIP64 end of central directory locator
    lea edi, [ebp - 16 - WD_LOC]
    mov dword ptr [edi], 07064b50h
    mov dword ptr [edi + 4], 0
    mov eax, dword ptr [ebp - 16 - WD_POSLO]
    mov dword ptr [edi + 8], eax
    mov eax, dword ptr [ebp - 16 - WD_POSHI]
    mov dword ptr [edi + 12], eax
    mov dword ptr [edi + 16], 1
    push 20
    push edi
    push ebx
    call _w_write
    add esp, 12
    test eax, eax
    jnz Lwd_ret
        ; classic EOCD with ZIP64 markers
    lea edi, [ebp - 16 - WD_EOCD]
    mov dword ptr [edi], 06054b50h
    mov dword ptr [edi + 4], 0
    mov dword ptr [edi + 8], 0FFFFFFFFh
    mov dword ptr [edi + 12], 0FFFFFFFFh
    mov dword ptr [edi + 16], 0FFFFFFFFh
    mov word ptr [edi + 20], 0
    push 22
    push edi
    push ebx
    call _w_write
    add esp, 12
    test eax, eax
    jnz Lwd_ret
    jmp Lwd_finish
Lwd_eocd_classic:
    lea edi, [ebp - 16 - WD_EOCD]
    mov dword ptr [edi], 06054b50h
    mov dword ptr [edi + 4], 0
    mov ax, word ptr [ebx + W_ENTRY_COUNT]
    mov word ptr [edi + 8], ax
    mov word ptr [edi + 10], ax
    mov eax, dword ptr [ebx + W_OUT_POS]
    mov edx, dword ptr [ebx + W_OUT_POS + 4]
    sub eax, dword ptr [ebx + W_CD_OFFSET]
    sbb edx, dword ptr [ebx + W_CD_OFFSET + 4]
    mov dword ptr [edi + 12], eax
    mov eax, dword ptr [ebx + W_CD_OFFSET]
    mov dword ptr [edi + 16], eax
    mov word ptr [edi + 20], 0
    push 22
    push edi
    push ebx
    call _w_write
    add esp, 12
    test eax, eax
    jnz Lwd_ret
Lwd_finish:
    mov dword ptr [ebx + W_STATE], 2
    xor eax, eax
    jmp Lwd_ret
Lwd_arg:
    mov eax, -1
    jmp Lwd_ret
Lwd_state:
    mov eax, -12
    jmp Lwd_ret
Lwd_limit:
    mov dword ptr [ebx + W_STATE], -7
    mov eax, -7
Lwd_ret:
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret

        END
