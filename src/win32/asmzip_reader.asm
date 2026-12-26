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
R_OVERLAP_DONE EQU 171832
R_OVERLAP_TABLE EQU 171840
R_OVERLAP_FLAGS EQU 25337664
R_SIZE EQU 26386240
OVERLAP_CAP EQU 1048576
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

        ; -----| read exactly n bytes at an absolute offset
        ; args: reader, offset lo, offset hi, buf, n; returns 0 or ASMZIP_ERR_IO
_r_read_at:
    mov eax, dword ptr [esp + 20]
    test eax, eax
    jz Lra_ok_nop
    push ebp
    mov ebp, esp
    and esp, -16
    sub esp, 0 + 16
    mov dword ptr [ebp - 4], ebx
    mov dword ptr [ebp - 8], esi
    mov dword ptr [ebp - 12], edi
    mov edi, dword ptr [ebp + 24]
    mov eax, dword ptr [ebp + 8]
    mov ecx, dword ptr [eax + R_IO]
    mov edx, dword ptr [ecx + IO_READ_AT]
    mov eax, dword ptr [ecx + IO_CTX]
    sub esp, 12
    push edi
    push dword ptr [ebp + 20]
    push dword ptr [ebp + 16]
    push dword ptr [ebp + 12]
    push eax
    call edx
    add esp, 32
    test edx, edx
    jnz Lra_fail
    cmp eax, edi
    jne Lra_fail
    xor eax, eax
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret
Lra_fail:
    mov eax, -2
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret
Lra_ok_nop:
    xor eax, eax
    ret

        ; -----| r_locate locals
RL_IDXLO EQU 0
RL_IDXHI EQU 4
RL_POSLO EQU 8
RL_POSHI EQU 12
RL_SIDXLO EQU 16
RL_SIDXHI EQU 20

        ; -----| find the central directory record of an entry
        ; args: reader, index lo, index hi; returns position in edx:eax or negative
_r_locate:
    push ebp
    mov ebp, esp
    and esp, -16
    sub esp, 32 + 16
    mov dword ptr [ebp - 4], ebx
    mov dword ptr [ebp - 8], esi
    mov dword ptr [ebp - 12], edi
    mov ebx, dword ptr [ebp + 8]
    mov eax, dword ptr [ebp + 12]
    mov dword ptr [ebp - 16 - RL_IDXLO], eax
    mov eax, dword ptr [ebp + 16]
    mov dword ptr [ebp - 16 - RL_IDXHI], eax
        ; index >= entry_count -> arg
    mov eax, dword ptr [ebp - 16 - RL_IDXHI]
    mov edx, dword ptr [ebx + R_ENTRY_COUNT + 4]
    cmp eax, edx
    ja Llo_arg
    jb Llo_in_range
    mov eax, dword ptr [ebp - 16 - RL_IDXLO]
    cmp eax, dword ptr [ebx + R_ENTRY_COUNT]
    jae Llo_arg
Llo_in_range:
    mov eax, dword ptr [ebx + R_SCAN_POS]
    mov dword ptr [ebp - 16 - RL_POSLO], eax
    mov eax, dword ptr [ebx + R_SCAN_POS + 4]
    mov dword ptr [ebp - 16 - RL_POSHI], eax
    mov eax, dword ptr [ebx + R_SCAN_INDEX]
    mov dword ptr [ebp - 16 - RL_SIDXLO], eax
    mov eax, dword ptr [ebx + R_SCAN_INDEX + 4]
    mov dword ptr [ebp - 16 - RL_SIDXHI], eax
        ; if index < scan_index: reset cache
    mov eax, dword ptr [ebp - 16 - RL_IDXHI]
    mov edx, dword ptr [ebp - 16 - RL_SIDXHI]
    cmp eax, edx
    jb Llo_reset
    ja Llo_go
    mov eax, dword ptr [ebp - 16 - RL_IDXLO]
    cmp eax, dword ptr [ebp - 16 - RL_SIDXLO]
    jae Llo_go
Llo_reset:
    mov eax, dword ptr [ebx + R_CD_OFFSET]
    mov dword ptr [ebp - 16 - RL_POSLO], eax
    mov eax, dword ptr [ebx + R_CD_OFFSET + 4]
    mov dword ptr [ebp - 16 - RL_POSHI], eax
    mov dword ptr [ebp - 16 - RL_SIDXLO], 0
    mov dword ptr [ebp - 16 - RL_SIDXHI], 0
Llo_go:
        ; while scan_index < index
    mov eax, dword ptr [ebp - 16 - RL_SIDXHI]
    mov edx, dword ptr [ebp - 16 - RL_IDXHI]
    cmp eax, edx
    ja Llo_found
    jb Llo_step
    mov eax, dword ptr [ebp - 16 - RL_SIDXLO]
    cmp eax, dword ptr [ebp - 16 - RL_IDXLO]
    jae Llo_found
Llo_step:
    push 46
    lea eax, [ebx + R_INBUF]
    push eax
    push dword ptr [ebp - 16 - RL_POSHI]
    push dword ptr [ebp - 16 - RL_POSLO]
    push ebx
    call _r_read_at
    add esp, 20
    test eax, eax
    jnz Llo_io
    lea ecx, [ebx + R_INBUF]
    cmp dword ptr [ecx], 02014b50h
    jne Llo_fmt
    movzx eax, word ptr [ecx + 28]
    movzx edx, word ptr [ecx + 30]
    add eax, edx
    movzx edx, word ptr [ecx + 32]
    add eax, edx
    add eax, 46
    add dword ptr [ebp - 16 - RL_POSLO], eax
    adc dword ptr [ebp - 16 - RL_POSHI], 0
    jc Llo_fmt
        ; cd_end = cd_offset + cd_size
    mov eax, dword ptr [ebx + R_CD_OFFSET]
    mov edx, dword ptr [ebx + R_CD_OFFSET + 4]
    add eax, dword ptr [ebx + R_CD_SIZE]
    adc edx, dword ptr [ebx + R_CD_SIZE + 4]
    jc Llo_fmt
        ; pos > cd_end -> fmt
    mov ecx, dword ptr [ebp - 16 - RL_POSHI]
    cmp ecx, edx
    ja Llo_fmt
    jb Llo_inc
    mov ecx, dword ptr [ebp - 16 - RL_POSLO]
    cmp ecx, eax
    ja Llo_fmt
Llo_inc:
    add dword ptr [ebp - 16 - RL_SIDXLO], 1
    adc dword ptr [ebp - 16 - RL_SIDXHI], 0
    jmp Llo_go
Llo_found:
    mov eax, dword ptr [ebp - 16 - RL_POSLO]
    mov edx, dword ptr [ebp - 16 - RL_POSHI]
    mov dword ptr [ebx + R_SCAN_POS], eax
    mov dword ptr [ebx + R_SCAN_POS + 4], edx
    mov ecx, dword ptr [ebp - 16 - RL_SIDXLO]
    mov dword ptr [ebx + R_SCAN_INDEX], ecx
    mov ecx, dword ptr [ebp - 16 - RL_SIDXHI]
    mov dword ptr [ebx + R_SCAN_INDEX + 4], ecx
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret
Llo_arg:
    mov eax, -1
    mov edx, -1
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret
Llo_io:
    mov eax, -2
    mov edx, -1
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret
Llo_fmt:
    mov eax, -3
    mov edx, -1
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret

        ; -----| parse the ZIP64 extra field
        ; args: extra ptr, extra len, params block
        ; params block: [0] comp32, [4] uncomp32, [8] off32, [12] disk32,
        ;               [16] comp64 out, [24] uncomp64 out, [32] off64 out, [40] disk32 out
        ; returns 0 ok, -3 format, -4 unsupported disk number
_r_z64_extra:
    push ebp
    mov ebp, esp
    and esp, -16
    sub esp, 0 + 16
    mov dword ptr [ebp - 4], ebx
    mov dword ptr [ebp - 8], esi
    mov dword ptr [ebp - 12], edi
    mov edx, dword ptr [ebp + 16]
    mov eax, dword ptr [edx]
    cmp eax, 0FFFFFFFFh
    je Lzx_need
    mov eax, dword ptr [edx + 4]
    cmp eax, 0FFFFFFFFh
    je Lzx_need
    mov eax, dword ptr [edx + 8]
    cmp eax, 0FFFFFFFFh
    je Lzx_need
    mov eax, dword ptr [edx + 12]
    cmp eax, 0FFFFh
    je Lzx_need
    xor eax, eax
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret
Lzx_need:
    xor ecx, ecx
Lzx_loop:
    lea eax, [ecx + 4]
    cmp eax, dword ptr [ebp + 12]
    ja Lzx_bad
    mov esi, dword ptr [ebp + 8]
    movzx eax, word ptr [esi + ecx]
    movzx edi, word ptr [esi + ecx + 2]
    lea esi, [ecx + 4]
    add esi, edi
    cmp esi, dword ptr [ebp + 12]
    ja Lzx_bad
    cmp eax, 1
    je Lzx_found
    lea ecx, [ecx + edi + 4]
    jmp Lzx_loop
Lzx_found:
    mov esi, dword ptr [ebp + 8]
    lea esi, [esi + ecx + 4]
    mov ecx, edi
        ; uncompressed size
    mov eax, dword ptr [edx + 4]
    cmp eax, 0FFFFFFFFh
    jne Lzx_no_uncomp
    cmp ecx, 8
    jb Lzx_bad
    mov eax, dword ptr [esi]
    mov dword ptr [edx + 24], eax
    mov eax, dword ptr [esi + 4]
    mov dword ptr [edx + 28], eax
    add esi, 8
    sub ecx, 8
Lzx_no_uncomp:
    mov eax, dword ptr [edx]
    cmp eax, 0FFFFFFFFh
    jne Lzx_no_comp
    cmp ecx, 8
    jb Lzx_bad
    mov eax, dword ptr [esi]
    mov dword ptr [edx + 16], eax
    mov eax, dword ptr [esi + 4]
    mov dword ptr [edx + 20], eax
    add esi, 8
    sub ecx, 8
Lzx_no_comp:
    mov eax, dword ptr [edx + 8]
    cmp eax, 0FFFFFFFFh
    jne Lzx_no_off
    cmp ecx, 8
    jb Lzx_bad
    mov eax, dword ptr [esi]
    mov dword ptr [edx + 32], eax
    mov eax, dword ptr [esi + 4]
    mov dword ptr [edx + 36], eax
    add esi, 8
    sub ecx, 8
Lzx_no_off:
    mov eax, dword ptr [edx + 12]
    cmp eax, 0FFFFh
    jne Lzx_ok
    cmp ecx, 4
    jb Lzx_bad
    mov eax, dword ptr [esi]
    test eax, eax
    jnz Lzx_disk
    mov dword ptr [edx + 40], eax
Lzx_ok:
    xor eax, eax
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret
Lzx_bad:
    mov eax, -3
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret
Lzx_disk:
    mov eax, -4
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret

        ; -----| r_parse_cd locals
PC_FLAGS EQU 0
PC_METHOD EQU 4
PC_TIME EQU 8
PC_DATE EQU 12
PC_CRC EQU 16
PC_NAMELEN EQU 20
PC_EXTRALEN EQU 24
PC_COMMLEN EQU 28
PC_EXTATTR EQU 32
PC_ISZ64 EQU 36
PC_CDEND EQU 44
PC_POSLO EQU 48
PC_POSHI EQU 52
PC_TMP0 EQU 56
PC_TMP1 EQU 60
PC_TMP2 EQU 64
PC_TMP3 EQU 68
PC_TMP4 EQU 72
        ; zip64 params block base = ebp - 16 - PC_COMP32
PC_COMP32 EQU 116
PC_UNCOMP32 EQU 112
PC_OFF32 EQU 108
PC_DISK32 EQU 104
PC_COMP64 EQU 100
PC_UNCOMP64 EQU 92
PC_OFF64 EQU 84
PC_DISKOUT EQU 76
        ; ratio multiply temps
PC_P00L EQU 120
PC_P00H EQU 124
PC_P01L EQU 128
PC_P01H EQU 132
PC_P10L EQU 136
PC_P10H EQU 140
PC_P11L EQU 144
PC_P11H EQU 148
PC_L64H EQU 152

        ; -----| parse one central directory record, check fields and limits
        ; args: reader, CD record pos lo, hi; returns record length in eax or error
_r_parse_cd:
    push ebp
    mov ebp, esp
    and esp, -16
    sub esp, 176 + 16
    mov dword ptr [ebp - 4], ebx
    mov dword ptr [ebp - 8], esi
    mov dword ptr [ebp - 12], edi
    mov ebx, dword ptr [ebp + 8]
    test ebx, ebx
    jz Lpc_arg
    mov eax, dword ptr [ebp + 12]
    mov dword ptr [ebp - 16 - PC_POSLO], eax
    mov eax, dword ptr [ebp + 16]
    mov dword ptr [ebp - 16 - PC_POSHI], eax
        ; cd_end
    mov eax, dword ptr [ebx + R_CD_OFFSET]
    mov edx, dword ptr [ebx + R_CD_OFFSET + 4]
    add eax, dword ptr [ebx + R_CD_SIZE]
    adc edx, dword ptr [ebx + R_CD_SIZE + 4]
    jc Lpc_fmt
    mov dword ptr [ebp - 16 - PC_CDEND], eax
    mov dword ptr [ebp - 16 - PC_CDEND + 4], edx
        ; diff = pos - cd_offset
    mov eax, dword ptr [ebp - 16 - PC_POSLO]
    mov edx, dword ptr [ebp - 16 - PC_POSHI]
    sub eax, dword ptr [ebx + R_CD_OFFSET]
    sbb edx, dword ptr [ebx + R_CD_OFFSET + 4]
    jc Lpc_fmt
        ; diff <= cd_size
    cmp edx, dword ptr [ebx + R_CD_SIZE + 4]
    ja Lpc_fmt
    jb Lpc_diff_ok
    cmp eax, dword ptr [ebx + R_CD_SIZE]
    ja Lpc_fmt
Lpc_diff_ok:
        ; remaining = cd_size - diff >= 46
    mov ecx, dword ptr [ebx + R_CD_SIZE]
    mov esi, dword ptr [ebx + R_CD_SIZE + 4]
    sub ecx, eax
    sbb esi, edx
    jc Lpc_fmt
    test esi, esi
    jnz Lpc_hdr_read
    cmp ecx, 46
    jb Lpc_fmt
Lpc_hdr_read:
    push 46
    lea eax, [ebx + R_INBUF]
    push eax
    push dword ptr [ebp - 16 - PC_POSHI]
    push dword ptr [ebp - 16 - PC_POSLO]
    push ebx
    call _r_read_at
    add esp, 20
    test eax, eax
    jnz Lpc_ret
    lea esi, [ebx + R_INBUF]
    cmp dword ptr [esi], 02014b50h
    jne Lpc_fmt
    movzx eax, word ptr [esi + 8]
    mov dword ptr [ebp - 16 - PC_FLAGS], eax
    movzx eax, word ptr [esi + 10]
    mov dword ptr [ebp - 16 - PC_METHOD], eax
    movzx eax, word ptr [esi + 12]
    mov dword ptr [ebp - 16 - PC_TIME], eax
    movzx eax, word ptr [esi + 14]
    mov dword ptr [ebp - 16 - PC_DATE], eax
    mov eax, dword ptr [esi + 16]
    mov dword ptr [ebp - 16 - PC_CRC], eax
    mov eax, dword ptr [esi + 20]
    mov dword ptr [ebp - 16 - PC_COMP32], eax
    mov eax, dword ptr [esi + 24]
    mov dword ptr [ebp - 16 - PC_UNCOMP32], eax
    movzx eax, word ptr [esi + 28]
    mov dword ptr [ebp - 16 - PC_NAMELEN], eax
    movzx eax, word ptr [esi + 30]
    mov dword ptr [ebp - 16 - PC_EXTRALEN], eax
    movzx eax, word ptr [esi + 32]
    mov dword ptr [ebp - 16 - PC_COMMLEN], eax
    movzx eax, word ptr [esi + 34]
    mov dword ptr [ebp - 16 - PC_DISK32], eax
    mov eax, dword ptr [esi + 38]
    mov dword ptr [ebp - 16 - PC_EXTATTR], eax
    mov eax, dword ptr [esi + 42]
    mov dword ptr [ebp - 16 - PC_OFF32], eax
        ; name and extra lengths
    cmp dword ptr [ebp - 16 - PC_NAMELEN], 0
    je Lpc_fmt
    mov eax, dword ptr [ebp - 16 - PC_NAMELEN]
    cmp eax, dword ptr [ebx + R_LIMITS + L_MAX_NAME]
    ja Lpc_limit
    mov eax, dword ptr [ebp - 16 - PC_EXTRALEN]
    cmp eax, dword ptr [ebx + R_LIMITS + L_MAX_EXTRA]
    ja Lpc_limit
        ; record bounds
    mov eax, 46
    add eax, dword ptr [ebp - 16 - PC_NAMELEN]
    jc Lpc_fmt
    add eax, dword ptr [ebp - 16 - PC_EXTRALEN]
    jc Lpc_fmt
    add eax, dword ptr [ebp - 16 - PC_COMMLEN]
    jc Lpc_fmt
    mov edx, 0
    add eax, dword ptr [ebp - 16 - PC_POSLO]
    adc edx, dword ptr [ebp - 16 - PC_POSHI]
    jc Lpc_fmt
    cmp edx, dword ptr [ebp - 16 - PC_CDEND + 4]
    ja Lpc_fmt
    jb Lpc_bounds_ok
    cmp eax, dword ptr [ebp - 16 - PC_CDEND]
    ja Lpc_fmt
Lpc_bounds_ok:
        ; flags and method
    test dword ptr [ebp - 16 - PC_FLAGS], 2061h
    jnz Lpc_unsup
    cmp dword ptr [ebp - 16 - PC_METHOD], 0
    je Lpc_method_ok
    cmp dword ptr [ebp - 16 - PC_METHOD], 8
    jne Lpc_unsup
Lpc_method_ok:
    mov eax, dword ptr [ebp - 16 - PC_DISK32]
    test eax, eax
    jz Lpc_disk_ok
    cmp eax, 0FFFFh
    jne Lpc_unsup
Lpc_disk_ok:
        ; read the name
    push dword ptr [ebp - 16 - PC_NAMELEN]
    lea eax, [ebx + R_NAMEBUF]
    push eax
    mov eax, dword ptr [ebp - 16 - PC_POSLO]
    mov edx, dword ptr [ebp - 16 - PC_POSHI]
    add eax, 46
    adc edx, 0
    jc Lpc_fmt
    push edx
    push eax
    push ebx
    call _r_read_at
    add esp, 20
    test eax, eax
    jnz Lpc_ret
        ; default 64-bit values from the 32-bit fields
    mov eax, dword ptr [ebp - 16 - PC_COMP32]
    mov dword ptr [ebp - 16 - PC_COMP64], eax
    mov dword ptr [ebp - 16 - PC_COMP64 + 4], 0
    mov eax, dword ptr [ebp - 16 - PC_UNCOMP32]
    mov dword ptr [ebp - 16 - PC_UNCOMP64], eax
    mov dword ptr [ebp - 16 - PC_UNCOMP64 + 4], 0
    mov eax, dword ptr [ebp - 16 - PC_OFF32]
    mov dword ptr [ebp - 16 - PC_OFF64], eax
    mov dword ptr [ebp - 16 - PC_OFF64 + 4], 0
    mov eax, dword ptr [ebp - 16 - PC_DISK32]
    mov dword ptr [ebp - 16 - PC_DISKOUT], eax
    mov dword ptr [ebp - 16 - PC_ISZ64], 0
        ; ZIP64 markers
    cmp dword ptr [ebp - 16 - PC_COMP32], 0FFFFFFFFh
    je Lpc_need_extra
    cmp dword ptr [ebp - 16 - PC_UNCOMP32], 0FFFFFFFFh
    je Lpc_need_extra
    cmp dword ptr [ebp - 16 - PC_OFF32], 0FFFFFFFFh
    je Lpc_need_extra
    cmp dword ptr [ebp - 16 - PC_DISK32], 0FFFFh
    je Lpc_need_extra
    jmp Lpc_after_extra
Lpc_need_extra:
    mov dword ptr [ebp - 16 - PC_ISZ64], 1
    cmp dword ptr [ebp - 16 - PC_EXTRALEN], 0
    je Lpc_fmt
    push dword ptr [ebp - 16 - PC_EXTRALEN]
    lea eax, [ebx + R_INBUF]
    push eax
    mov eax, dword ptr [ebp - 16 - PC_POSLO]
    mov edx, dword ptr [ebp - 16 - PC_POSHI]
    add eax, 46
    adc edx, 0
    jc Lpc_fmt
    add eax, dword ptr [ebp - 16 - PC_NAMELEN]
    adc edx, 0
    jc Lpc_fmt
    push edx
    push eax
    push ebx
    call _r_read_at
    add esp, 20
    test eax, eax
    jnz Lpc_ret
    lea eax, [ebp - 16 - PC_COMP32]
    push eax
    push dword ptr [ebp - 16 - PC_EXTRALEN]
    lea eax, [ebx + R_INBUF]
    push eax
    call _r_z64_extra
    add esp, 12
    test eax, eax
    jz Lpc_after_extra
    cmp eax, -4
    je Lpc_unsup
    jmp Lpc_fmt
Lpc_after_extra:
        ; stored entries need equal sizes
    cmp dword ptr [ebp - 16 - PC_METHOD], 0
    jne Lpc_not_store
    mov eax, dword ptr [ebp - 16 - PC_COMP64]
    cmp eax, dword ptr [ebp - 16 - PC_UNCOMP64]
    jne Lpc_size
    mov eax, dword ptr [ebp - 16 - PC_COMP64 + 4]
    cmp eax, dword ptr [ebp - 16 - PC_UNCOMP64 + 4]
    jne Lpc_size
Lpc_not_store:
        ; uncompressed size limit
    mov eax, dword ptr [ebp - 16 - PC_UNCOMP64]
    mov edx, dword ptr [ebp - 16 - PC_UNCOMP64 + 4]
    cmp edx, dword ptr [ebx + R_LIMITS + L_MAX_ENTRY_SIZE + 4]
    ja Lpc_limit
    jb Lpc_size_limit_ok
    cmp eax, dword ptr [ebx + R_LIMITS + L_MAX_ENTRY_SIZE]
    ja Lpc_limit
Lpc_size_limit_ok:
        ; ratio check when uncompressed > 1 MiB
    cmp edx, 0
    jne Lpc_do_ratio
    cmp eax, 1048576
    jbe Lpc_ratio_ok
Lpc_do_ratio:
    mov eax, dword ptr [ebp - 16 - PC_COMP64]
    or eax, dword ptr [ebp - 16 - PC_COMP64 + 4]
    jz Lpc_limit
    mov eax, dword ptr [ebp - 16 - PC_COMP64]
    mul dword ptr [ebx + R_LIMITS + L_MAX_RATIO]
    mov dword ptr [ebp - 16 - PC_P00L], eax
    mov dword ptr [ebp - 16 - PC_P00H], edx
    mov eax, dword ptr [ebp - 16 - PC_COMP64]
    mul dword ptr [ebx + R_LIMITS + L_MAX_RATIO + 4]
    mov dword ptr [ebp - 16 - PC_P01L], eax
    mov dword ptr [ebp - 16 - PC_P01H], edx
    mov eax, dword ptr [ebp - 16 - PC_COMP64 + 4]
    mul dword ptr [ebx + R_LIMITS + L_MAX_RATIO]
    mov dword ptr [ebp - 16 - PC_P10L], eax
    mov dword ptr [ebp - 16 - PC_P10H], edx
    mov eax, dword ptr [ebp - 16 - PC_COMP64 + 4]
    mul dword ptr [ebx + R_LIMITS + L_MAX_RATIO + 4]
    mov dword ptr [ebp - 16 - PC_P11L], eax
    mov dword ptr [ebp - 16 - PC_P11H], edx
    xor ecx, ecx
    mov eax, dword ptr [ebp - 16 - PC_P00H]
    add eax, dword ptr [ebp - 16 - PC_P01L]
    adc ecx, 0
    add eax, dword ptr [ebp - 16 - PC_P10L]
    adc ecx, 0
    mov dword ptr [ebp - 16 - PC_L64H], eax
    xor esi, esi
    mov edi, dword ptr [ebp - 16 - PC_P11L]
    add edi, dword ptr [ebp - 16 - PC_P01H]
    adc esi, 0
    add edi, dword ptr [ebp - 16 - PC_P10H]
    adc esi, 0
    add edi, ecx
    adc esi, 0
    mov ecx, dword ptr [ebp - 16 - PC_P11H]
    add ecx, esi
    test edi, edi
    jnz Lpc_ratio_ok
    test ecx, ecx
    jnz Lpc_ratio_ok
    mov eax, dword ptr [ebp - 16 - PC_UNCOMP64 + 4]
    cmp eax, dword ptr [ebp - 16 - PC_L64H]
    ja Lpc_limit
    jb Lpc_ratio_ok
    mov eax, dword ptr [ebp - 16 - PC_UNCOMP64]
    cmp eax, dword ptr [ebp - 16 - PC_P00L]
    ja Lpc_limit
Lpc_ratio_ok:
        ; local header offset must leave room for the 30-byte header
    mov eax, dword ptr [ebp - 16 - PC_OFF64 + 4]
    cmp eax, dword ptr [ebx + R_CD_OFFSET + 4]
    ja Lpc_offset
    jb Lpc_off_lt
    mov eax, dword ptr [ebp - 16 - PC_OFF64]
    cmp eax, dword ptr [ebx + R_CD_OFFSET]
    jae Lpc_offset
Lpc_off_lt:
    mov eax, dword ptr [ebx + R_CD_OFFSET]
    mov edx, dword ptr [ebx + R_CD_OFFSET + 4]
    sub eax, dword ptr [ebp - 16 - PC_OFF64]
    sbb edx, dword ptr [ebp - 16 - PC_OFF64 + 4]
    test edx, edx
    jnz Lpc_off_ok
    cmp eax, 30
    jb Lpc_offset
Lpc_off_ok:
        ; store the entry fields
    mov eax, dword ptr [ebp - 16 - PC_OFF64]
    mov dword ptr [ebx + R_CUR_LOCAL_OFFSET], eax
    mov eax, dword ptr [ebp - 16 - PC_OFF64 + 4]
    mov dword ptr [ebx + R_CUR_LOCAL_OFFSET + 4], eax
    mov eax, dword ptr [ebp - 16 - PC_COMP64]
    mov dword ptr [ebx + R_CUR_COMP_SIZE], eax
    mov eax, dword ptr [ebp - 16 - PC_COMP64 + 4]
    mov dword ptr [ebx + R_CUR_COMP_SIZE + 4], eax
    mov eax, dword ptr [ebp - 16 - PC_UNCOMP64]
    mov dword ptr [ebx + R_CUR_UNCOMP_SIZE], eax
    mov eax, dword ptr [ebp - 16 - PC_UNCOMP64 + 4]
    mov dword ptr [ebx + R_CUR_UNCOMP_SIZE + 4], eax
    mov eax, dword ptr [ebp - 16 - PC_CRC]
    mov dword ptr [ebx + R_CUR_CRC], eax
    mov eax, dword ptr [ebp - 16 - PC_METHOD]
    mov dword ptr [ebx + R_CUR_METHOD], eax
    mov eax, dword ptr [ebp - 16 - PC_FLAGS]
    mov dword ptr [ebx + R_CUR_FLAGS], eax
    mov eax, dword ptr [ebp - 16 - PC_ISZ64]
    mov dword ptr [ebx + R_CUR_ZIP64], eax
    mov eax, dword ptr [ebp - 16 - PC_TIME]
    mov dword ptr [ebx + R_CUR_DOS_TIME], eax
    mov eax, dword ptr [ebp - 16 - PC_DATE]
    mov dword ptr [ebx + R_CUR_DOS_DATE], eax
    mov eax, dword ptr [ebp - 16 - PC_EXTATTR]
    mov dword ptr [ebx + R_CUR_EXTERNAL_ATTR], eax
    mov eax, dword ptr [ebp - 16 - PC_NAMELEN]
    mov dword ptr [ebx + R_CUR_NAME_LEN], eax
        ; return the CD record length
    mov eax, dword ptr [ebp - 16 - PC_NAMELEN]
    add eax, 46
    add eax, dword ptr [ebp - 16 - PC_EXTRALEN]
    add eax, dword ptr [ebp - 16 - PC_COMMLEN]
    xor edx, edx
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret
Lpc_arg:
    mov eax, -1
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret
Lpc_fmt:
    mov eax, -3
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret
Lpc_unsup:
    mov eax, -4
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret
Lpc_size:
    mov eax, -6
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret
Lpc_limit:
    mov eax, -7
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret
Lpc_offset:
    mov eax, -11
Lpc_ret:
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret

        ; -----| r_parse locals
RP_DATAOFF EQU 8
RP_INFO EQU 0

        ; -----| parse one central directory record and validate its local header
        ; args: reader, CD pos lo, CD pos hi, info or NULL; returns 0 or error
_r_parse:
    push ebp
    mov ebp, esp
    and esp, -16
    sub esp, 32 + 16
    mov dword ptr [ebp - 4], ebx
    mov dword ptr [ebp - 8], esi
    mov dword ptr [ebp - 12], edi
    mov ebx, dword ptr [ebp + 8]
    test ebx, ebx
    jz Lrp_arg
    mov eax, dword ptr [ebp + 20]
    mov dword ptr [ebp - 16 - RP_INFO], eax
    push dword ptr [ebp + 16]
    push dword ptr [ebp + 12]
    push ebx
    call _r_parse_cd
    add esp, 12
    test eax, eax
    js Lrp_ret
        ; read 30-byte local header
    push 30
    lea eax, [ebx + R_INBUF]
    push eax
    push dword ptr [ebx + R_CUR_LOCAL_OFFSET + 4]
    push dword ptr [ebx + R_CUR_LOCAL_OFFSET]
    push ebx
    call _r_read_at
    add esp, 20
    test eax, eax
    jnz Lrp_ret
    lea edi, [ebx + R_INBUF]
    cmp dword ptr [edi], 04034b50h
    jne Lrp_fmt
    movzx eax, word ptr [edi + 8]
    cmp eax, dword ptr [ebx + R_CUR_METHOD]
    jne Lrp_fmt
    movzx eax, word ptr [edi + 26]
    cmp eax, dword ptr [ebx + R_CUR_NAME_LEN]
    jne Lrp_fmt
        ; data offset and bounds
    movzx esi, word ptr [edi + 28]
    mov eax, dword ptr [ebx + R_CUR_LOCAL_OFFSET]
    mov edx, dword ptr [ebx + R_CUR_LOCAL_OFFSET + 4]
    add eax, 30
    adc edx, 0
    add eax, dword ptr [ebx + R_CUR_NAME_LEN]
    adc edx, 0
    jc Lrp_offset
    add eax, esi
    adc edx, 0
    jc Lrp_offset
        ; dataoff <= cd_offset
    cmp edx, dword ptr [ebx + R_CD_OFFSET + 4]
    ja Lrp_offset
    jb Lrp_doff_ok
    cmp eax, dword ptr [ebx + R_CD_OFFSET]
    ja Lrp_offset
Lrp_doff_ok:
        ; comp_size <= cd_offset - dataoff
    mov ecx, dword ptr [ebx + R_CD_OFFSET]
    mov esi, dword ptr [ebx + R_CD_OFFSET + 4]
    sub ecx, eax
    sbb esi, edx
    mov edi, dword ptr [ebx + R_CUR_COMP_SIZE + 4]
    cmp edi, esi
    ja Lrp_offset
    jb Lrp_diff_ok
    mov edi, dword ptr [ebx + R_CUR_COMP_SIZE]
    cmp edi, ecx
    ja Lrp_offset
Lrp_diff_ok:
    mov dword ptr [ebp - 16 - RP_DATAOFF], eax
    mov dword ptr [ebp - 16 - RP_DATAOFF + 4], edx
        ; local name must match the central directory name
    mov eax, dword ptr [ebx + R_CUR_LOCAL_OFFSET]
    mov edx, dword ptr [ebx + R_CUR_LOCAL_OFFSET + 4]
    add eax, 30
    adc edx, 0
    push dword ptr [ebx + R_CUR_NAME_LEN]
    lea ecx, [ebx + R_INBUF]
    push ecx
    push edx
    push eax
    push ebx
    call _r_read_at
    add esp, 20
    test eax, eax
    jnz Lrp_ret
    lea esi, [ebx + R_NAMEBUF]
    lea edi, [ebx + R_INBUF]
    mov ecx, dword ptr [ebx + R_CUR_NAME_LEN]
    repe cmpsb
    jne Lrp_fmt
    mov eax, dword ptr [ebp - 16 - RP_DATAOFF]
    mov dword ptr [ebx + R_CUR_DATA_OFFSET], eax
    mov eax, dword ptr [ebp - 16 - RP_DATAOFF + 4]
    mov dword ptr [ebx + R_CUR_DATA_OFFSET + 4], eax
        ; optional info block
    mov edi, dword ptr [ebp - 16 - RP_INFO]
    test edi, edi
    jz Lrp_ok
    lea eax, [ebx + R_NAMEBUF]
    mov dword ptr [edi + INFO_NAME], eax
    mov eax, dword ptr [ebx + R_CUR_NAME_LEN]
    mov dword ptr [edi + INFO_NAME_LEN], eax
    mov eax, dword ptr [ebx + R_CUR_METHOD]
    mov word ptr [edi + INFO_METHOD], ax
    mov eax, dword ptr [ebx + R_CUR_FLAGS]
    mov word ptr [edi + INFO_FLAGS], ax
    mov eax, dword ptr [ebx + R_CUR_CRC]
    mov dword ptr [edi + INFO_CRC], eax
    mov eax, dword ptr [ebx + R_CUR_DOS_TIME]
    mov dword ptr [edi + INFO_TIME], eax
    mov eax, dword ptr [ebx + R_CUR_DOS_DATE]
    mov dword ptr [edi + INFO_DATE], eax
    mov eax, dword ptr [ebx + R_CUR_EXTERNAL_ATTR]
    mov dword ptr [edi + INFO_ATTR], eax
    mov eax, dword ptr [ebx + R_CUR_COMP_SIZE]
    mov dword ptr [edi + INFO_COMP], eax
    mov eax, dword ptr [ebx + R_CUR_COMP_SIZE + 4]
    mov dword ptr [edi + INFO_COMP + 4], eax
    mov eax, dword ptr [ebx + R_CUR_UNCOMP_SIZE]
    mov dword ptr [edi + INFO_UNCOMP], eax
    mov eax, dword ptr [ebx + R_CUR_UNCOMP_SIZE + 4]
    mov dword ptr [edi + INFO_UNCOMP + 4], eax
    mov eax, dword ptr [ebx + R_CUR_DATA_OFFSET]
    mov dword ptr [edi + INFO_DATAOFF], eax
    mov eax, dword ptr [ebx + R_CUR_DATA_OFFSET + 4]
    mov dword ptr [edi + INFO_DATAOFF + 4], eax
    mov eax, dword ptr [ebx + R_CUR_ZIP64]
    mov byte ptr [edi + INFO_ISZIP64], al
        ; directory flag
    xor eax, eax
    mov ecx, dword ptr [ebx + R_CUR_NAME_LEN]
    cmp byte ptr [ebx + ecx + R_NAMEBUF - 1], 2Fh
    je Lrp_dir_set
    test dword ptr [ebx + R_CUR_EXTERNAL_ATTR], 10h
    jz Lrp_dir_store
Lrp_dir_set:
    mov eax, 1
Lrp_dir_store:
    mov byte ptr [edi + INFO_ISDIR], al
        ; symlink flag
    mov eax, dword ptr [ebx + R_CUR_EXTERNAL_ATTR]
    shr eax, 16
    and eax, 0F000h
    cmp eax, 0A000h
    sete al
    movzx eax, al
    mov byte ptr [edi + INFO_ISSYM], al
    mov byte ptr [edi + INFO_ISSYM + 1], 0
Lrp_ok:
    xor eax, eax
    jmp Lrp_ret
Lrp_arg:
    mov eax, -1
    jmp Lrp_ret
Lrp_fmt:
    mov eax, -3
    jmp Lrp_ret
Lrp_offset:
    mov eax, -11
Lrp_ret:
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret

        PUBLIC _asmzip_reader_size
        ; -----| get reader state size in bytes
_asmzip_reader_size:
    mov eax, R_SIZE
    ret

        ; -----| r_init locals
RI_EOCDPOS EQU 8
RI_CDEND EQU 16
RI_ENTRIES EQU 24
RI_CDOFF EQU 32
RI_CDSIZE EQU 40
RI_SCANPOS EQU 48
RI_REMAIN EQU 56
RI_TOTAL EQU 64
RI_TAILOFF EQU 72
RI_LOCPOS EQU 80
RI_Z64OFF EQU 88
RI_TAILSIZE EQU 96

        PUBLIC _asmzip_reader_init
        ; -----| initialise reader state and read the central directory
_asmzip_reader_init:
    push ebp
    mov ebp, esp
    and esp, -16
    sub esp, 112 + 16
    mov dword ptr [ebp - 4], ebx
    mov dword ptr [ebp - 8], esi
    mov dword ptr [ebp - 12], edi
    mov ebx, dword ptr [ebp + 8]
    test ebx, ebx
    jz Lri_arg
    mov esi, dword ptr [ebp + 12]
    test esi, esi
    jz Lri_arg
    cmp dword ptr [esi + IO_READ_AT], 0
    je Lri_arg
    cmp dword ptr [esi + IO_SIZE], 0
    je Lri_arg
    mov edi, ebx
    xor eax, eax
    mov ecx, R_OVERLAP_TABLE
    rep stosb
    mov dword ptr [ebx + R_IO], esi
    mov dword ptr [ebx + R_LIMITS + L_MAX_ENTRIES], 1000000
    mov dword ptr [ebx + R_LIMITS + L_MAX_ENTRIES + 4], 0
    mov dword ptr [ebx + R_LIMITS + L_MAX_NAME], 4096
    mov dword ptr [ebx + R_LIMITS + L_MAX_NAME + 4], 0
    mov dword ptr [ebx + R_LIMITS + L_MAX_ENTRY_SIZE], 1073741824
    mov dword ptr [ebx + R_LIMITS + L_MAX_ENTRY_SIZE + 4], 0
    mov dword ptr [ebx + R_LIMITS + L_MAX_TOTAL], 0
    mov dword ptr [ebx + R_LIMITS + L_MAX_TOTAL + 4], 1
    mov dword ptr [ebx + R_LIMITS + L_MAX_RATIO], 1000
    mov dword ptr [ebx + R_LIMITS + L_MAX_RATIO + 4], 0
    mov dword ptr [ebx + R_LIMITS + L_MAX_EXTRA], 65535
    mov dword ptr [ebx + R_LIMITS + L_MAX_EXTRA + 4], 0
    mov edx, dword ptr [ebp + 16]
    test edx, edx
    jz Lri_limits_done
    mov eax, dword ptr [edx + L_MAX_ENTRIES]
    mov ecx, dword ptr [edx + L_MAX_ENTRIES + 4]
    test eax, eax
    jnz Lri_set_ent
    test ecx, ecx
    jz Lri_lim1
Lri_set_ent:
    mov dword ptr [ebx + R_LIMITS + L_MAX_ENTRIES], eax
    mov dword ptr [ebx + R_LIMITS + L_MAX_ENTRIES + 4], ecx
Lri_lim1:
    mov eax, dword ptr [edx + L_MAX_NAME]
    mov ecx, dword ptr [edx + L_MAX_NAME + 4]
    test eax, eax
    jnz Lri_set_name
    test ecx, ecx
    jz Lri_lim2
Lri_set_name:
    mov dword ptr [ebx + R_LIMITS + L_MAX_NAME], eax
    mov dword ptr [ebx + R_LIMITS + L_MAX_NAME + 4], ecx
Lri_lim2:
    mov eax, dword ptr [edx + L_MAX_ENTRY_SIZE]
    mov ecx, dword ptr [edx + L_MAX_ENTRY_SIZE + 4]
    test eax, eax
    jnz Lri_set_size
    test ecx, ecx
    jz Lri_lim3
Lri_set_size:
    mov dword ptr [ebx + R_LIMITS + L_MAX_ENTRY_SIZE], eax
    mov dword ptr [ebx + R_LIMITS + L_MAX_ENTRY_SIZE + 4], ecx
Lri_lim3:
    mov eax, dword ptr [edx + L_MAX_TOTAL]
    mov ecx, dword ptr [edx + L_MAX_TOTAL + 4]
    test eax, eax
    jnz Lri_set_total
    test ecx, ecx
    jz Lri_lim4
Lri_set_total:
    mov dword ptr [ebx + R_LIMITS + L_MAX_TOTAL], eax
    mov dword ptr [ebx + R_LIMITS + L_MAX_TOTAL + 4], ecx
Lri_lim4:
    mov eax, dword ptr [edx + L_MAX_RATIO]
    mov ecx, dword ptr [edx + L_MAX_RATIO + 4]
    test eax, eax
    jnz Lri_set_ratio
    test ecx, ecx
    jz Lri_lim5
Lri_set_ratio:
    mov dword ptr [ebx + R_LIMITS + L_MAX_RATIO], eax
    mov dword ptr [ebx + R_LIMITS + L_MAX_RATIO + 4], ecx
Lri_lim5:
    mov eax, dword ptr [edx + L_MAX_EXTRA]
    mov ecx, dword ptr [edx + L_MAX_EXTRA + 4]
    test eax, eax
    jnz Lri_set_extra
    test ecx, ecx
    jz Lri_limits_done
Lri_set_extra:
    mov dword ptr [ebx + R_LIMITS + L_MAX_EXTRA], eax
    mov dword ptr [ebx + R_LIMITS + L_MAX_EXTRA + 4], ecx
Lri_limits_done:
    cmp dword ptr [ebx + R_LIMITS + L_MAX_NAME + 4], 0
    jne Lri_clamp_name
    cmp dword ptr [ebx + R_LIMITS + L_MAX_NAME], 65535
    jbe Lri_name_ok
Lri_clamp_name:
    mov dword ptr [ebx + R_LIMITS + L_MAX_NAME], 65535
    mov dword ptr [ebx + R_LIMITS + L_MAX_NAME + 4], 0
Lri_name_ok:
    cmp dword ptr [ebx + R_LIMITS + L_MAX_EXTRA + 4], 0
    jne Lri_clamp_extra
    cmp dword ptr [ebx + R_LIMITS + L_MAX_EXTRA], 65535
    jbe Lri_extra_ok
Lri_clamp_extra:
    mov dword ptr [ebx + R_LIMITS + L_MAX_EXTRA], 65535
    mov dword ptr [ebx + R_LIMITS + L_MAX_EXTRA + 4], 0
Lri_extra_ok:
        ; input size
    mov ecx, dword ptr [esi + IO_SIZE]
    mov eax, dword ptr [esi + IO_CTX]
    sub esp, 12
    push eax
    call ecx
    add esp, 16
    cmp edx, 0
    jne Lri_size_ok
    cmp eax, 22
    jb Lri_fmt
Lri_size_ok:
    mov dword ptr [ebx + R_FILE_SIZE], eax
    mov dword ptr [ebx + R_FILE_SIZE + 4], edx
        ; read the tail for the end of central directory record
    mov ecx, 65557
    test edx, edx
    jnz Lri_tail_size
    cmp eax, 65557
    jae Lri_tail_size
    mov ecx, eax
Lri_tail_size:
    mov dword ptr [ebp - 16 - RI_TAILSIZE], ecx
    mov eax, dword ptr [ebx + R_FILE_SIZE]
    mov edx, dword ptr [ebx + R_FILE_SIZE + 4]
    sub eax, ecx
    sbb edx, 0
    mov dword ptr [ebp - 16 - RI_TAILOFF], eax
    mov dword ptr [ebp - 16 - RI_TAILOFF + 4], edx
    push ecx
    lea ecx, [ebx + R_INBUF]
    push ecx
    push edx
    push eax
    push ebx
    call _r_read_at
    add esp, 20
    test eax, eax
    jnz Lri_ret
    mov esi, dword ptr [ebp - 16 - RI_TAILSIZE]
    sub esi, 22
Lri_scan_loop:
    lea eax, [ebx + R_INBUF]
    cmp dword ptr [eax + esi], 06054b50h
    jne Lri_scan_next
    movzx ecx, word ptr [eax + esi + 20]
    lea edx, [esi + 22]
    add edx, ecx
    cmp edx, dword ptr [ebp - 16 - RI_TAILSIZE]
    je Lri_scan_found
Lri_scan_next:
    test esi, esi
    jz Lri_fmt
    dec esi
    jmp Lri_scan_loop
Lri_scan_found:
    mov eax, dword ptr [ebp - 16 - RI_TAILOFF]
    mov edx, dword ptr [ebp - 16 - RI_TAILOFF + 4]
    add eax, esi
    adc edx, 0
    jc Lri_fmt
    mov dword ptr [ebp - 16 - RI_EOCDPOS], eax
    mov dword ptr [ebp - 16 - RI_EOCDPOS + 4], edx
    lea edi, [ebx + R_INBUF]
    add edi, esi
    movzx eax, word ptr [edi + 4]
    test eax, eax
    jnz Lri_unsup
    movzx eax, word ptr [edi + 6]
    test eax, eax
    jnz Lri_unsup
    movzx eax, word ptr [edi + 8]
    movzx ecx, word ptr [edi + 10]
    cmp eax, ecx
    jne Lri_unsup
    mov dword ptr [ebp - 16 - RI_ENTRIES], ecx
    mov dword ptr [ebp - 16 - RI_ENTRIES + 4], 0
    mov eax, dword ptr [edi + 12]
    mov dword ptr [ebp - 16 - RI_CDSIZE], eax
    mov dword ptr [ebp - 16 - RI_CDSIZE + 4], 0
    mov eax, dword ptr [edi + 16]
    mov dword ptr [ebp - 16 - RI_CDOFF], eax
    mov dword ptr [ebp - 16 - RI_CDOFF + 4], 0
    cmp ecx, 0FFFFh
    je Lri_eocd_z64
    cmp dword ptr [ebp - 16 - RI_CDSIZE], -1
    je Lri_eocd_z64
    cmp dword ptr [ebp - 16 - RI_CDOFF], -1
    je Lri_eocd_z64
    jmp Lri_after_eocd
Lri_eocd_z64:
    cmp dword ptr [ebp - 16 - RI_EOCDPOS + 4], 0
    jne Lri_pos_ge20
    cmp dword ptr [ebp - 16 - RI_EOCDPOS], 20
    jb Lri_fmt
Lri_pos_ge20:
    mov eax, dword ptr [ebp - 16 - RI_EOCDPOS]
    mov edx, dword ptr [ebp - 16 - RI_EOCDPOS + 4]
    sub eax, 20
    sbb edx, 0
    mov dword ptr [ebp - 16 - RI_LOCPOS], eax
    mov dword ptr [ebp - 16 - RI_LOCPOS + 4], edx
    push 20
    lea ecx, [ebx + R_INBUF]
    push ecx
    push edx
    push eax
    push ebx
    call _r_read_at
    add esp, 20
    test eax, eax
    jnz Lri_ret
    lea edi, [ebx + R_INBUF]
    cmp dword ptr [edi], 07064b50h
    jne Lri_fmt
    cmp dword ptr [edi + 4], 0
    jne Lri_unsup
    mov eax, dword ptr [edi + 8]
    mov dword ptr [ebp - 16 - RI_Z64OFF], eax
    mov eax, dword ptr [edi + 12]
    mov dword ptr [ebp - 16 - RI_Z64OFF + 4], eax
    cmp dword ptr [edi + 16], 1
    jne Lri_unsup
        ; z64off < locpos and locpos - z64off >= 56
    mov eax, dword ptr [ebp - 16 - RI_Z64OFF + 4]
    cmp eax, dword ptr [ebp - 16 - RI_LOCPOS + 4]
    ja Lri_offset
    jb Lri_zlt_ok
    mov eax, dword ptr [ebp - 16 - RI_Z64OFF]
    cmp eax, dword ptr [ebp - 16 - RI_LOCPOS]
    jae Lri_offset
Lri_zlt_ok:
    mov eax, dword ptr [ebp - 16 - RI_LOCPOS]
    mov edx, dword ptr [ebp - 16 - RI_LOCPOS + 4]
    sub eax, dword ptr [ebp - 16 - RI_Z64OFF]
    sbb edx, dword ptr [ebp - 16 - RI_Z64OFF + 4]
    test edx, edx
    jnz Lri_zrem_ok
    cmp eax, 56
    jb Lri_offset
Lri_zrem_ok:
    push 56
    lea ecx, [ebx + R_INBUF]
    push ecx
    push dword ptr [ebp - 16 - RI_Z64OFF + 4]
    push dword ptr [ebp - 16 - RI_Z64OFF]
    push ebx
    call _r_read_at
    add esp, 20
    test eax, eax
    jnz Lri_ret
    lea edi, [ebx + R_INBUF]
    cmp dword ptr [edi], 06064b50h
    jne Lri_fmt
    mov eax, dword ptr [edi + 4]
    mov edx, dword ptr [edi + 8]
    test edx, edx
    jnz Lri_size44_ok
    cmp eax, 44
    jb Lri_fmt
Lri_size44_ok:
    mov ecx, dword ptr [ebp - 16 - RI_LOCPOS]
    mov esi, dword ptr [ebp - 16 - RI_LOCPOS + 4]
    sub ecx, dword ptr [ebp - 16 - RI_Z64OFF]
    sbb esi, dword ptr [ebp - 16 - RI_Z64OFF + 4]
    sub ecx, 12
    sbb esi, 0
    jc Lri_fmt
    cmp edx, esi
    ja Lri_fmt
    jb Lri_z64_ok
    cmp eax, ecx
    ja Lri_fmt
Lri_z64_ok:
    cmp dword ptr [edi + 16], 0
    jne Lri_unsup
    cmp dword ptr [edi + 20], 0
    jne Lri_unsup
    mov eax, dword ptr [edi + 24]
    mov edx, dword ptr [edi + 28]
    cmp eax, dword ptr [edi + 32]
    jne Lri_unsup
    cmp edx, dword ptr [edi + 36]
    jne Lri_unsup
    mov dword ptr [ebp - 16 - RI_ENTRIES], eax
    mov dword ptr [ebp - 16 - RI_ENTRIES + 4], edx
    mov eax, dword ptr [edi + 40]
    mov edx, dword ptr [edi + 44]
    mov dword ptr [ebp - 16 - RI_CDSIZE], eax
    mov dword ptr [ebp - 16 - RI_CDSIZE + 4], edx
    mov eax, dword ptr [edi + 48]
    mov edx, dword ptr [edi + 52]
    mov dword ptr [ebp - 16 - RI_CDOFF], eax
    mov dword ptr [ebp - 16 - RI_CDOFF + 4], edx
Lri_after_eocd:
        ; entries > max_entries -> limit
    mov eax, dword ptr [ebp - 16 - RI_ENTRIES]
    mov edx, dword ptr [ebp - 16 - RI_ENTRIES + 4]
    cmp edx, dword ptr [ebx + R_LIMITS + L_MAX_ENTRIES + 4]
    ja Lri_limit
    jb Lri_ent_ok
    cmp eax, dword ptr [ebx + R_LIMITS + L_MAX_ENTRIES]
    ja Lri_limit
Lri_ent_ok:
        ; cd offset within file
    mov eax, dword ptr [ebp - 16 - RI_CDOFF]
    mov edx, dword ptr [ebp - 16 - RI_CDOFF + 4]
    cmp edx, dword ptr [ebx + R_FILE_SIZE + 4]
    ja Lri_offset
    jb Lri_cdo_le
    cmp eax, dword ptr [ebx + R_FILE_SIZE]
    ja Lri_offset
Lri_cdo_le:
    mov ecx, dword ptr [ebx + R_FILE_SIZE]
    mov esi, dword ptr [ebx + R_FILE_SIZE + 4]
    sub ecx, eax
    sbb esi, edx
        ; cd size <= file_size - cd_offset
    mov eax, dword ptr [ebp - 16 - RI_CDSIZE]
    mov edx, dword ptr [ebp - 16 - RI_CDSIZE + 4]
    cmp edx, esi
    ja Lri_offset
    jb Lri_cds_ok
    cmp eax, ecx
    ja Lri_offset
Lri_cds_ok:
    mov eax, dword ptr [ebp - 16 - RI_CDOFF]
    mov edx, dword ptr [ebp - 16 - RI_CDOFF + 4]
    add eax, dword ptr [ebp - 16 - RI_CDSIZE]
    adc edx, dword ptr [ebp - 16 - RI_CDSIZE + 4]
    jc Lri_offset
    cmp edx, dword ptr [ebp - 16 - RI_EOCDPOS + 4]
    ja Lri_offset
    jb Lri_cdend_ok
    cmp eax, dword ptr [ebp - 16 - RI_EOCDPOS]
    ja Lri_offset
Lri_cdend_ok:
    mov dword ptr [ebp - 16 - RI_CDEND], eax
    mov dword ptr [ebp - 16 - RI_CDEND + 4], edx
        ; scan pos = cd_offset
    mov eax, dword ptr [ebp - 16 - RI_CDOFF]
    mov dword ptr [ebp - 16 - RI_SCANPOS], eax
    mov eax, dword ptr [ebp - 16 - RI_CDOFF + 4]
    mov dword ptr [ebp - 16 - RI_SCANPOS + 4], eax
    mov eax, dword ptr [ebp - 16 - RI_ENTRIES]
    mov dword ptr [ebp - 16 - RI_REMAIN], eax
    mov eax, dword ptr [ebp - 16 - RI_ENTRIES + 4]
    mov dword ptr [ebp - 16 - RI_REMAIN + 4], eax
    mov dword ptr [ebp - 16 - RI_TOTAL], 0
    mov dword ptr [ebp - 16 - RI_TOTAL + 4], 0
    mov eax, dword ptr [ebp - 16 - RI_CDOFF]
    mov dword ptr [ebx + R_CD_OFFSET], eax
    mov eax, dword ptr [ebp - 16 - RI_CDOFF + 4]
    mov dword ptr [ebx + R_CD_OFFSET + 4], eax
    mov eax, dword ptr [ebp - 16 - RI_CDSIZE]
    mov dword ptr [ebx + R_CD_SIZE], eax
    mov eax, dword ptr [ebp - 16 - RI_CDSIZE + 4]
    mov dword ptr [ebx + R_CD_SIZE + 4], eax
Lri_cd_loop:
    mov eax, dword ptr [ebp - 16 - RI_REMAIN]
    or eax, dword ptr [ebp - 16 - RI_REMAIN + 4]
    jz Lri_cd_done
    push dword ptr [ebp - 16 - RI_SCANPOS + 4]
    push dword ptr [ebp - 16 - RI_SCANPOS]
    push ebx
    call _r_parse_cd
    add esp, 12
    test eax, eax
    js Lri_ret
    add dword ptr [ebp - 16 - RI_SCANPOS], eax
    adc dword ptr [ebp - 16 - RI_SCANPOS + 4], 0
    mov eax, dword ptr [ebp - 16 - RI_TOTAL]
    mov edx, dword ptr [ebp - 16 - RI_TOTAL + 4]
    add eax, dword ptr [ebx + R_CUR_UNCOMP_SIZE]
    adc edx, dword ptr [ebx + R_CUR_UNCOMP_SIZE + 4]
    jc Lri_limit
    cmp edx, dword ptr [ebx + R_LIMITS + L_MAX_TOTAL + 4]
    ja Lri_limit
    jb Lri_tot_ok
    cmp eax, dword ptr [ebx + R_LIMITS + L_MAX_TOTAL]
    ja Lri_limit
Lri_tot_ok:
    mov dword ptr [ebp - 16 - RI_TOTAL], eax
    mov dword ptr [ebp - 16 - RI_TOTAL + 4], edx
    sub dword ptr [ebp - 16 - RI_REMAIN], 1
    sbb dword ptr [ebp - 16 - RI_REMAIN + 4], 0
    jmp Lri_cd_loop
Lri_cd_done:
    mov eax, dword ptr [ebp - 16 - RI_CDOFF]
    mov dword ptr [ebx + R_SCAN_POS], eax
    mov eax, dword ptr [ebp - 16 - RI_CDOFF + 4]
    mov dword ptr [ebx + R_SCAN_POS + 4], eax
    mov eax, dword ptr [ebp - 16 - RI_ENTRIES]
    mov dword ptr [ebx + R_ENTRY_COUNT], eax
    mov eax, dword ptr [ebp - 16 - RI_ENTRIES + 4]
    mov dword ptr [ebx + R_ENTRY_COUNT + 4], eax
    mov eax, dword ptr [ebp - 16 - RI_TOTAL]
    mov dword ptr [ebx + R_TOTAL_UNCOMP], eax
    mov eax, dword ptr [ebp - 16 - RI_TOTAL + 4]
    mov dword ptr [ebx + R_TOTAL_UNCOMP + 4], eax
    mov dword ptr [ebx + R_SCAN_INDEX], 0
    mov dword ptr [ebx + R_SCAN_INDEX + 4], 0
    mov dword ptr [ebx + R_STATE], 0
    xor eax, eax
    jmp Lri_ret
Lri_arg:
    mov eax, -1
    jmp Lri_ret
Lri_fmt:
    mov eax, -3
    jmp Lri_ret
Lri_unsup:
    mov eax, -4
    jmp Lri_ret
Lri_limit:
    mov eax, -7
    jmp Lri_ret
Lri_offset:
    mov eax, -11
Lri_ret:
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret

        PUBLIC _asmzip_reader_count
        ; -----| get the archive entry count
_asmzip_reader_count:
    mov ecx, dword ptr [esp + 4]
    test ecx, ecx
    jz Lrc_zero
    mov eax, dword ptr [ecx + R_ENTRY_COUNT]
    mov edx, dword ptr [ecx + R_ENTRY_COUNT + 4]
    ret
Lrc_zero:
    xor eax, eax
    xor edx, edx
    ret

        PUBLIC _asmzip_reader_entry
        ; -----| get info for one entry
_asmzip_reader_entry:
    push ebp
    mov ebp, esp
    and esp, -16
    sub esp, 16 + 16
    mov dword ptr [ebp - 4], ebx
    mov dword ptr [ebp - 8], esi
    mov dword ptr [ebp - 12], edi
    mov ebx, dword ptr [ebp + 8]
    test ebx, ebx
    jz Lre_arg
    cmp dword ptr [ebp + 20], 0
    je Lre_arg
    cmp dword ptr [ebx + R_STATE], 0
    jne Lre_state
    push dword ptr [ebp + 16]
    push dword ptr [ebp + 12]
    push ebx
    call _r_locate
    add esp, 12
    test edx, edx
    js Lre_ret
    push dword ptr [ebp + 20]
    push edx
    push eax
    push ebx
    call _r_parse
    add esp, 16
    jmp Lre_ret
Lre_arg:
    mov eax, -1
    jmp Lre_ret
Lre_state:
    mov eax, -12
Lre_ret:
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret

        ; -----| r_check_overlap locals
CO_IDX EQU 0
CO_START EQU 8
CO_END EQU 16
CO_CUR EQU 24

        ; -----| sift down one entry in the overlap max-heap
        ; args: base, root, count
_r_ov_sift_down:
    push ebp
    mov ebp, esp
    and esp, -16
    sub esp, 16 + 16
    mov dword ptr [ebp - 4], ebx
    mov dword ptr [ebp - 8], esi
    mov dword ptr [ebp - 12], edi
    mov ebx, dword ptr [ebp + 8]
    mov esi, dword ptr [ebp + 12]
    mov edi, dword ptr [ebp + 16]
Lsd_loop:
    lea eax, [esi + esi + 1]
    cmp eax, edi
    jae Lsd_done
    mov dword ptr [ebp - 16], eax
    lea ecx, [eax + 1]
    cmp ecx, edi
    jae Lsd_have
    mov edx, eax
    lea edx, [edx + edx*2]
    shl edx, 3
    add edx, ebx
    mov eax, dword ptr [edx + 4]
    cmp eax, dword ptr [edx + 28]
    ja Lsd_have
    jb Lsd_next
    mov eax, dword ptr [edx]
    cmp eax, dword ptr [edx + 24]
    jae Lsd_have
Lsd_next:
    mov dword ptr [ebp - 16], ecx
Lsd_have:
    mov eax, dword ptr [ebp - 16]
    mov edx, eax
    lea edx, [edx + edx*2]
    shl edx, 3
    add edx, ebx
    mov eax, esi
    lea eax, [eax + eax*2]
    shl eax, 3
    add eax, ebx
    mov ecx, dword ptr [eax + 4]
    cmp ecx, dword ptr [edx + 4]
    ja Lsd_done
    jb Lsd_swap
    mov ecx, dword ptr [eax]
    cmp ecx, dword ptr [edx]
    jae Lsd_done
Lsd_swap:
    mov ecx, dword ptr [eax]
    xchg ecx, dword ptr [edx]
    mov dword ptr [eax], ecx
    mov ecx, dword ptr [eax + 4]
    xchg ecx, dword ptr [edx + 4]
    mov dword ptr [eax + 4], ecx
    mov ecx, dword ptr [eax + 8]
    xchg ecx, dword ptr [edx + 8]
    mov dword ptr [eax + 8], ecx
    mov ecx, dword ptr [eax + 12]
    xchg ecx, dword ptr [edx + 12]
    mov dword ptr [eax + 12], ecx
    mov ecx, dword ptr [eax + 16]
    xchg ecx, dword ptr [edx + 16]
    mov dword ptr [eax + 16], ecx
    mov ecx, dword ptr [eax + 20]
    xchg ecx, dword ptr [edx + 20]
    mov dword ptr [eax + 20], ecx
    mov esi, dword ptr [ebp - 16]
    jmp Lsd_loop
Lsd_done:
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret

        ; -----| overlap build locals
OB_I EQU 0
OB_MAXEND_LO EQU 4
OB_MAXEND_HI EQU 8
OB_MAXIDX EQU 12
OB_START_LO EQU 16
OB_START_HI EQU 20
OB_END_LO EQU 24
OB_END_HI EQU 28
OB_IDX EQU 32

        ; -----| build sorted entry footprints and flag overlapping entries once
        ; args: reader; returns 0 or negative status
_r_overlap_build:
    push ebp
    mov ebp, esp
    and esp, -16
    sub esp, 48 + 16
    mov dword ptr [ebp - 4], ebx
    mov dword ptr [ebp - 8], esi
    mov dword ptr [ebp - 12], edi
    mov ebx, dword ptr [ebp + 8]
    mov esi, dword ptr [ebx + R_ENTRY_COUNT]
    mov eax, dword ptr [ebx + R_ENTRY_COUNT + 4]
    test eax, eax
    jnz Lob_limit
    cmp esi, OVERLAP_CAP
    ja Lob_limit
    lea edi, [ebx + R_OVERLAP_TABLE]
    mov dword ptr [ebp - 16 - OB_I], 0
Lob_fill:
    mov eax, dword ptr [ebp - 16 - OB_I]
    cmp eax, esi
    jae Lob_filled
    push 0
    push eax
    push ebx
    call _r_locate
    add esp, 12
    test edx, edx
    js Lob_fail
    push 0
    push edx
    push eax
    push ebx
    call _r_parse
    add esp, 16
    test eax, eax
    jnz Lob_fail
    mov eax, dword ptr [ebp - 16 - OB_I]
    lea eax, [eax + eax*2]
    shl eax, 3
    add eax, edi
    mov ecx, dword ptr [ebx + R_CUR_LOCAL_OFFSET]
    mov dword ptr [eax], ecx
    mov ecx, dword ptr [ebx + R_CUR_LOCAL_OFFSET + 4]
    mov dword ptr [eax + 4], ecx
    mov ecx, dword ptr [ebx + R_CUR_DATA_OFFSET]
    mov edx, dword ptr [ebx + R_CUR_DATA_OFFSET + 4]
    add ecx, dword ptr [ebx + R_CUR_COMP_SIZE]
    adc edx, dword ptr [ebx + R_CUR_COMP_SIZE + 4]
    mov dword ptr [eax + 8], ecx
    mov dword ptr [eax + 12], edx
    mov ecx, dword ptr [ebp - 16 - OB_I]
    mov dword ptr [eax + 16], ecx
    mov dword ptr [eax + 20], 0
    inc dword ptr [ebp - 16 - OB_I]
    jmp Lob_fill
Lob_filled:
    mov dword ptr [ebp - 16 - OB_I], esi
    shr dword ptr [ebp - 16 - OB_I], 1
Lob_heap:
    mov eax, dword ptr [ebp - 16 - OB_I]
    test eax, eax
    jz Lob_heap_done
    dec eax
    mov dword ptr [ebp - 16 - OB_I], eax
    push esi
    push eax
    push edi
    call _r_ov_sift_down
    add esp, 12
    jmp Lob_heap
Lob_heap_done:
    mov dword ptr [ebp - 16 - OB_I], esi
Lob_sort:
    mov eax, dword ptr [ebp - 16 - OB_I]
    cmp eax, 1
    jbe Lob_sorted
    dec eax
    mov dword ptr [ebp - 16 - OB_I], eax
    lea edx, [eax + eax*2]
    shl edx, 3
    add edx, edi
    mov ecx, dword ptr [edi]
    xchg ecx, dword ptr [edx]
    mov dword ptr [edi], ecx
    mov ecx, dword ptr [edi + 4]
    xchg ecx, dword ptr [edx + 4]
    mov dword ptr [edi + 4], ecx
    mov ecx, dword ptr [edi + 8]
    xchg ecx, dword ptr [edx + 8]
    mov dword ptr [edi + 8], ecx
    mov ecx, dword ptr [edi + 12]
    xchg ecx, dword ptr [edx + 12]
    mov dword ptr [edi + 12], ecx
    mov ecx, dword ptr [edi + 16]
    xchg ecx, dword ptr [edx + 16]
    mov dword ptr [edi + 16], ecx
    mov ecx, dword ptr [edi + 20]
    xchg ecx, dword ptr [edx + 20]
    mov dword ptr [edi + 20], ecx
    push eax
    push 0
    push edi
    call _r_ov_sift_down
    add esp, 12
    jmp Lob_sort
Lob_sorted:
    lea edx, [ebx + R_OVERLAP_FLAGS]
    xor ecx, ecx
Lob_zero:
    cmp ecx, esi
    jae Lob_sweep
    mov byte ptr [edx + ecx], 0
    inc ecx
    jmp Lob_zero
Lob_sweep:
    test esi, esi
    jz Lob_mark_done
    mov eax, dword ptr [edi + 8]
    mov dword ptr [ebp - 16 - OB_MAXEND_LO], eax
    mov eax, dword ptr [edi + 12]
    mov dword ptr [ebp - 16 - OB_MAXEND_HI], eax
    mov eax, dword ptr [edi + 16]
    mov dword ptr [ebp - 16 - OB_MAXIDX], eax
    mov dword ptr [ebp - 16 - OB_I], 1
Lob_sweep_loop:
    mov ecx, dword ptr [ebp - 16 - OB_I]
    cmp ecx, esi
    jae Lob_mark_done
    lea eax, [ecx + ecx*2]
    shl eax, 3
    add eax, edi
    mov ecx, dword ptr [eax]
    mov dword ptr [ebp - 16 - OB_START_LO], ecx
    mov ecx, dword ptr [eax + 4]
    mov dword ptr [ebp - 16 - OB_START_HI], ecx
    mov ecx, dword ptr [eax + 8]
    mov dword ptr [ebp - 16 - OB_END_LO], ecx
    mov ecx, dword ptr [eax + 12]
    mov dword ptr [ebp - 16 - OB_END_HI], ecx
    mov ecx, dword ptr [eax + 16]
    mov dword ptr [ebp - 16 - OB_IDX], ecx
    mov eax, dword ptr [ebp - 16 - OB_START_HI]
    cmp eax, dword ptr [ebp - 16 - OB_MAXEND_HI]
    jb Lob_mark
    ja Lob_no_mark
    mov eax, dword ptr [ebp - 16 - OB_START_LO]
    cmp eax, dword ptr [ebp - 16 - OB_MAXEND_LO]
    jb Lob_mark
    jmp Lob_no_mark
Lob_mark:
    mov eax, dword ptr [ebp - 16 - OB_IDX]
    mov byte ptr [edx + eax], 1
    mov eax, dword ptr [ebp - 16 - OB_MAXIDX]
    mov byte ptr [edx + eax], 1
Lob_no_mark:
    mov eax, dword ptr [ebp - 16 - OB_END_HI]
    cmp eax, dword ptr [ebp - 16 - OB_MAXEND_HI]
    jb Lob_next
    ja Lob_update
    mov eax, dword ptr [ebp - 16 - OB_END_LO]
    cmp eax, dword ptr [ebp - 16 - OB_MAXEND_LO]
    jbe Lob_next
Lob_update:
    mov eax, dword ptr [ebp - 16 - OB_END_LO]
    mov dword ptr [ebp - 16 - OB_MAXEND_LO], eax
    mov eax, dword ptr [ebp - 16 - OB_END_HI]
    mov dword ptr [ebp - 16 - OB_MAXEND_HI], eax
    mov eax, dword ptr [ebp - 16 - OB_IDX]
    mov dword ptr [ebp - 16 - OB_MAXIDX], eax
Lob_next:
    inc dword ptr [ebp - 16 - OB_I]
    jmp Lob_sweep_loop
Lob_mark_done:
    mov dword ptr [ebx + R_OVERLAP_DONE], 1
    mov dword ptr [ebx + R_OVERLAP_DONE + 4], 0
    xor eax, eax
    jmp Lob_ret
Lob_limit:
    mov eax, -7
Lob_fail:
    mov dword ptr [ebx + R_OVERLAP_DONE], eax
    mov dword ptr [ebx + R_OVERLAP_DONE + 4], 0
Lob_ret:
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret

        ; -----| entry_open locals
EO_IDX EQU 4

        PUBLIC _asmzip_entry_open
        ; -----| open one entry for extraction
_asmzip_entry_open:
    push ebp
    mov ebp, esp
    and esp, -16
    sub esp, 32 + 16
    mov dword ptr [ebp - 4], ebx
    mov dword ptr [ebp - 8], esi
    mov dword ptr [ebp - 12], edi
    mov ebx, dword ptr [ebp + 8]
    test ebx, ebx
    jz Leo_arg
    mov eax, dword ptr [ebp + 12]
    mov dword ptr [ebp - 16 - EO_IDX], eax
    mov eax, dword ptr [ebp + 16]
    mov dword ptr [ebp - 16 - EO_IDX + 4], eax
    cmp dword ptr [ebx + R_STATE], 0
    jne Leo_state
    push dword ptr [ebp - 16 - EO_IDX + 4]
    push dword ptr [ebp - 16 - EO_IDX]
    push ebx
    call _r_locate
    add esp, 12
    test edx, edx
    js Leo_ret
    push 0
    push edx
    push eax
    push ebx
    call _r_parse
    add esp, 16
    test eax, eax
    jnz Leo_ret
        ; path safety
    push dword ptr [ebx + R_CUR_NAME_LEN]
    lea eax, [ebx + R_NAMEBUF]
    push eax
    call _asmzip_path_ok
    add esp, 8
    test eax, eax
    jz Leo_path
    test dword ptr [ebx + R_CUR_FLAGS], 0800h
    jz Leo_utf8_ok
    push dword ptr [ebx + R_CUR_NAME_LEN]
    lea eax, [ebx + R_NAMEBUF]
    push eax
    call _asmzip_utf8_valid
    add esp, 8
    test eax, eax
    jz Leo_path
Leo_utf8_ok:
        ; symlink check
    mov eax, dword ptr [ebx + R_CUR_EXTERNAL_ATTR]
    shr eax, 16
    and eax, 0F000h
    cmp eax, 0A000h
    je Leo_symlink
        ; overlap check: built once per archive
    mov ecx, dword ptr [ebx + R_OVERLAP_DONE]
    mov edx, dword ptr [ebx + R_OVERLAP_DONE + 4]
    or edx, ecx
    jz Leo_ov_build
    cmp ecx, 1
    je Leo_ov_ready
    mov eax, ecx
    jmp Leo_ret
Leo_ov_build:
    push ebx
    call _r_overlap_build
    add esp, 4
    test eax, eax
    jnz Leo_ret
Leo_ov_ready:
    mov eax, dword ptr [ebp - 16 - EO_IDX]
    lea ecx, [ebx + R_OVERLAP_FLAGS]
    cmp byte ptr [ecx + eax], 0
    jne Leo_overlap
        ; reload the chosen entry after the scan
    push dword ptr [ebp - 16 - EO_IDX + 4]
    push dword ptr [ebp - 16 - EO_IDX]
    push ebx
    call _r_locate
    add esp, 12
    test edx, edx
    js Leo_ret
    push 0
    push edx
    push eax
    push ebx
    call _r_parse
    add esp, 16
    test eax, eax
    jnz Leo_ret
    cmp dword ptr [ebx + R_CUR_METHOD], 8
    jne Leo_no_inflate
    push 2
    lea eax, [ebx + R_INF]
    push eax
    call _asmgz_inflate_init_format
    add esp, 8
    test eax, eax
    jnz Leo_deflate
Leo_no_inflate:
    mov dword ptr [ebx + R_CUR_OUT_TOTAL], 0
    mov dword ptr [ebx + R_CUR_OUT_TOTAL + 4], 0
    mov dword ptr [ebx + R_CUR_IN_FETCHED], 0
    mov dword ptr [ebx + R_CUR_IN_FETCHED + 4], 0
    mov dword ptr [ebx + R_IN_LEN], 0
    mov dword ptr [ebx + R_IN_POS], 0
    mov dword ptr [ebx + R_RESERVED], 0
    mov dword ptr [ebx + R_STATE], 1
    xor eax, eax
    jmp Leo_ret
Leo_path:
    mov eax, -8
    jmp Leo_ret
Leo_overlap:
    mov eax, -10
    jmp Leo_ret
Leo_symlink:
    mov eax, -9
    jmp Leo_ret
Leo_state:
    mov eax, -12
    jmp Leo_ret
Leo_deflate:
    mov eax, -13
    jmp Leo_ret
Leo_arg:
    mov eax, -1
Leo_ret:
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret

        ; -----| entry_read locals
ER_BUF EQU 0
ER_CAP EQU 4
ER_PRODUCED EQU 8
ER_COUNT EQU 12
ER_AVAILIN EQU 16
ER_AVAILOUT EQU 20
ER_NEXTIN EQU 24
ER_NEXTOUT EQU 28
ER_STATUS EQU 32
ER_NEW EQU 36

        PUBLIC _asmzip_entry_read
        ; -----| read uncompressed data from the open entry
_asmzip_entry_read:
    push ebp
    mov ebp, esp
    and esp, -16
    sub esp, 48 + 16
    mov dword ptr [ebp - 4], ebx
    mov dword ptr [ebp - 8], esi
    mov dword ptr [ebp - 12], edi
    mov ebx, dword ptr [ebp + 8]
    test ebx, ebx
    jz Ler_arg
    cmp dword ptr [ebp + 20], 0
    je Ler_arg
    mov eax, dword ptr [ebp + 12]
    mov dword ptr [ebp - 16 - ER_BUF], eax
    mov eax, dword ptr [ebp + 16]
    mov dword ptr [ebp - 16 - ER_CAP], eax
    mov eax, dword ptr [ebp + 20]
    mov dword ptr [ebp - 16 - ER_PRODUCED], eax
    mov dword ptr [eax], 0
    mov eax, dword ptr [ebx + R_STATE]
    cmp eax, 2
    je Ler_done_zero
    cmp eax, 1
    jne Ler_state
    cmp dword ptr [ebp - 16 - ER_CAP], 0
    je Ler_arg
    cmp dword ptr [ebp - 16 - ER_BUF], 0
    je Ler_arg
    cmp dword ptr [ebx + R_CUR_METHOD], 0
    jne Ler_deflate
        ; stored entry
    mov eax, dword ptr [ebx + R_CUR_COMP_SIZE]
    mov edx, dword ptr [ebx + R_CUR_COMP_SIZE + 4]
    sub eax, dword ptr [ebx + R_CUR_OUT_TOTAL]
    sbb edx, dword ptr [ebx + R_CUR_OUT_TOTAL + 4]
    or eax, edx
    jnz Ler_store_copy
    mov eax, dword ptr [ebx + R_RESERVED]
    cmp eax, dword ptr [ebx + R_CUR_CRC]
    jne Ler_crc
    mov eax, dword ptr [ebx + R_CUR_OUT_TOTAL]
    mov edx, dword ptr [ebx + R_CUR_OUT_TOTAL + 4]
    cmp eax, dword ptr [ebx + R_CUR_UNCOMP_SIZE]
    jne Ler_size
    cmp edx, dword ptr [ebx + R_CUR_UNCOMP_SIZE + 4]
    jne Ler_size
    mov dword ptr [ebx + R_STATE], 2
    jmp Ler_done_zero
Ler_store_copy:
        ; count = min(cap, remaining)
    mov ecx, dword ptr [ebp - 16 - ER_CAP]
    test edx, edx
    jnz Ler_store_n_ok
    cmp eax, ecx
    jae Ler_store_n_ok
    mov ecx, eax
Ler_store_n_ok:
    mov dword ptr [ebp - 16 - ER_COUNT], ecx
        ; read_at(reader, data_offset + out_total, buf, count)
    mov eax, dword ptr [ebx + R_CUR_DATA_OFFSET]
    mov edx, dword ptr [ebx + R_CUR_DATA_OFFSET + 4]
    add eax, dword ptr [ebx + R_CUR_OUT_TOTAL]
    adc edx, dword ptr [ebx + R_CUR_OUT_TOTAL + 4]
    push ecx
    push dword ptr [ebp - 16 - ER_BUF]
    push edx
    push eax
    push ebx
    call _r_read_at
    add esp, 20
    test eax, eax
    jnz Ler_ret
    mov eax, dword ptr [ebx + R_RESERVED]
    push dword ptr [ebp - 16 - ER_COUNT]
    push dword ptr [ebp - 16 - ER_BUF]
    push eax
    call _asmgz_crc32_update
    add esp, 12
    mov dword ptr [ebx + R_RESERVED], eax
    mov eax, dword ptr [ebp - 16 - ER_COUNT]
    add dword ptr [ebx + R_CUR_OUT_TOTAL], eax
    adc dword ptr [ebx + R_CUR_OUT_TOTAL + 4], 0
    mov ecx, dword ptr [ebp - 16 - ER_PRODUCED]
    mov eax, dword ptr [ebp - 16 - ER_COUNT]
    mov dword ptr [ecx], eax
        ; if out_total != comp_size -> ok
    mov eax, dword ptr [ebx + R_CUR_OUT_TOTAL]
    mov edx, dword ptr [ebx + R_CUR_OUT_TOTAL + 4]
    cmp eax, dword ptr [ebx + R_CUR_COMP_SIZE]
    jne Ler_ok
    cmp edx, dword ptr [ebx + R_CUR_COMP_SIZE + 4]
    jne Ler_ok
    mov eax, dword ptr [ebx + R_RESERVED]
    cmp eax, dword ptr [ebx + R_CUR_CRC]
    jne Ler_crc
    mov eax, dword ptr [ebx + R_CUR_OUT_TOTAL]
    mov edx, dword ptr [ebx + R_CUR_OUT_TOTAL + 4]
    cmp eax, dword ptr [ebx + R_CUR_UNCOMP_SIZE]
    jne Ler_size
    cmp edx, dword ptr [ebx + R_CUR_UNCOMP_SIZE + 4]
    jne Ler_size
    mov dword ptr [ebx + R_STATE], 2
    mov eax, 1
    jmp Ler_ret
Ler_deflate:
    mov dword ptr [ebp - 16 - ER_COUNT], 0
Ler_df_loop:
    mov eax, dword ptr [ebp - 16 - ER_CAP]
    sub eax, dword ptr [ebp - 16 - ER_COUNT]
    jz Ler_df_ok
    mov dword ptr [ebp - 16 - ER_AVAILOUT], eax
    mov eax, dword ptr [ebp - 16 - ER_BUF]
    add eax, dword ptr [ebp - 16 - ER_COUNT]
    mov dword ptr [ebp - 16 - ER_NEXTOUT], eax
        ; input buffer
    mov eax, dword ptr [ebx + R_IN_POS]
    mov ecx, dword ptr [ebx + R_IN_LEN]
    sub ecx, eax
    jnz Ler_df_have_in
    mov eax, dword ptr [ebx + R_CUR_COMP_SIZE]
    mov edx, dword ptr [ebx + R_CUR_COMP_SIZE + 4]
    sub eax, dword ptr [ebx + R_CUR_IN_FETCHED]
    sbb edx, dword ptr [ebx + R_CUR_IN_FETCHED + 4]
    or eax, edx
    jz Ler_df_have_in
    mov ecx, INBUF_SIZE
    test edx, edx
    jnz Ler_df_fetch_n
    cmp ecx, eax
    jbe Ler_df_fetch_n
    mov ecx, eax
Ler_df_fetch_n:
    mov dword ptr [ebp - 16 - ER_AVAILIN], ecx
    push ecx
    lea eax, [ebx + R_INBUF]
    push eax
    mov eax, dword ptr [ebx + R_CUR_DATA_OFFSET]
    mov edx, dword ptr [ebx + R_CUR_DATA_OFFSET + 4]
    add eax, dword ptr [ebx + R_CUR_IN_FETCHED]
    adc edx, dword ptr [ebx + R_CUR_IN_FETCHED + 4]
    push edx
    push eax
    push ebx
    call _r_read_at
    add esp, 20
    test eax, eax
    jnz Ler_df_err_done
    mov ecx, dword ptr [ebp - 16 - ER_AVAILIN]
    add dword ptr [ebx + R_CUR_IN_FETCHED], ecx
    adc dword ptr [ebx + R_CUR_IN_FETCHED + 4], 0
    mov dword ptr [ebx + R_IN_LEN], ecx
    mov dword ptr [ebx + R_IN_POS], 0
    xor eax, eax
    jmp Ler_df_have_in
Ler_df_have_in:
    mov dword ptr [ebp - 16 - ER_AVAILIN], ecx
    mov eax, dword ptr [ebx + R_IN_POS]
    lea eax, [ebx + eax + R_INBUF]
    mov dword ptr [ebp - 16 - ER_NEXTIN], eax
    lea eax, [ebp - 16 - ER_AVAILOUT]
    push eax
    lea eax, [ebp - 16 - ER_NEXTOUT]
    push eax
    lea eax, [ebp - 16 - ER_AVAILIN]
    push eax
    lea eax, [ebp - 16 - ER_NEXTIN]
    push eax
    lea eax, [ebx + R_INF]
    push eax
    call _asmgz_inflate
    add esp, 20
    mov dword ptr [ebp - 16 - ER_STATUS], eax
    mov ecx, dword ptr [ebx + R_IN_LEN]
    sub ecx, dword ptr [ebp - 16 - ER_AVAILIN]
    mov dword ptr [ebx + R_IN_POS], ecx
        ; produced this call = cap - count - avail_out
    mov eax, dword ptr [ebp - 16 - ER_CAP]
    sub eax, dword ptr [ebp - 16 - ER_COUNT]
    sub eax, dword ptr [ebp - 16 - ER_AVAILOUT]
    mov dword ptr [ebp - 16 - ER_NEW], eax
    test eax, eax
    jz Ler_df_no_out
    mov eax, dword ptr [ebx + R_RESERVED]
    push dword ptr [ebp - 16 - ER_NEW]
    mov ecx, dword ptr [ebp - 16 - ER_BUF]
    add ecx, dword ptr [ebp - 16 - ER_COUNT]
    push ecx
    push eax
    call _asmgz_crc32_update
    add esp, 12
    mov dword ptr [ebx + R_RESERVED], eax
    mov eax, dword ptr [ebp - 16 - ER_NEW]
    add dword ptr [ebp - 16 - ER_COUNT], eax
    add dword ptr [ebx + R_CUR_OUT_TOTAL], eax
    adc dword ptr [ebx + R_CUR_OUT_TOTAL + 4], 0
        ; out_total > uncomp_size -> size error
    mov eax, dword ptr [ebx + R_CUR_OUT_TOTAL]
    mov edx, dword ptr [ebx + R_CUR_OUT_TOTAL + 4]
    cmp edx, dword ptr [ebx + R_CUR_UNCOMP_SIZE + 4]
    ja Ler_df_size
    jb Ler_df_chk_lim
    cmp eax, dword ptr [ebx + R_CUR_UNCOMP_SIZE]
    ja Ler_df_size
Ler_df_chk_lim:
    mov eax, dword ptr [ebx + R_CUR_OUT_TOTAL]
    mov edx, dword ptr [ebx + R_CUR_OUT_TOTAL + 4]
    cmp edx, dword ptr [ebx + R_LIMITS + L_MAX_ENTRY_SIZE + 4]
    ja Ler_df_limit
    jb Ler_df_no_out
    cmp eax, dword ptr [ebx + R_LIMITS + L_MAX_ENTRY_SIZE]
    ja Ler_df_limit
Ler_df_no_out:
    mov eax, dword ptr [ebp - 16 - ER_STATUS]
    test eax, eax
    js Ler_df_deflate_err
    cmp eax, 1
    je Ler_df_done
    cmp dword ptr [ebp - 16 - ER_COUNT], 0
    jne Ler_df_ok
    cmp eax, 2
    je Ler_df_need_input
    cmp eax, 3
    je Ler_df_need_input
    jmp Ler_df_loop
Ler_df_need_input:
    mov eax, dword ptr [ebx + R_CUR_IN_FETCHED]
    mov edx, dword ptr [ebx + R_CUR_IN_FETCHED + 4]
    cmp edx, dword ptr [ebx + R_CUR_COMP_SIZE + 4]
    jb Ler_df_loop
    ja Ler_df_format
    cmp eax, dword ptr [ebx + R_CUR_COMP_SIZE]
    jb Ler_df_loop
    jmp Ler_df_format
Ler_df_done:
        ; consumed compressed input = in_fetched - (in_len - in_pos)
    mov ecx, dword ptr [ebx + R_IN_LEN]
    sub ecx, dword ptr [ebx + R_IN_POS]
    mov eax, dword ptr [ebx + R_CUR_IN_FETCHED]
    mov edx, dword ptr [ebx + R_CUR_IN_FETCHED + 4]
    sub eax, ecx
    sbb edx, 0
    jc Ler_df_size
    cmp edx, dword ptr [ebx + R_CUR_COMP_SIZE + 4]
    jne Ler_df_size
    cmp eax, dword ptr [ebx + R_CUR_COMP_SIZE]
    jne Ler_df_size
    mov eax, dword ptr [ebx + R_CUR_OUT_TOTAL]
    mov edx, dword ptr [ebx + R_CUR_OUT_TOTAL + 4]
    cmp eax, dword ptr [ebx + R_CUR_UNCOMP_SIZE]
    jne Ler_df_size
    cmp edx, dword ptr [ebx + R_CUR_UNCOMP_SIZE + 4]
    jne Ler_df_size
    mov eax, dword ptr [ebx + R_RESERVED]
    cmp eax, dword ptr [ebx + R_CUR_CRC]
    jne Ler_df_crc
    mov dword ptr [ebx + R_STATE], 2
    mov ecx, dword ptr [ebp - 16 - ER_PRODUCED]
    mov eax, dword ptr [ebp - 16 - ER_COUNT]
    mov dword ptr [ecx], eax
    mov eax, 1
    jmp Ler_ret
Ler_df_ok:
    mov ecx, dword ptr [ebp - 16 - ER_PRODUCED]
    mov eax, dword ptr [ebp - 16 - ER_COUNT]
    mov dword ptr [ecx], eax
    xor eax, eax
    jmp Ler_ret
Ler_df_deflate_err:
    mov eax, -13
    jmp Ler_df_err_done
Ler_df_format:
    mov eax, -3
    jmp Ler_df_err_done
Ler_df_size:
    mov eax, -6
    jmp Ler_df_err_done
Ler_df_crc:
    mov eax, -5
    jmp Ler_df_err_done
Ler_df_limit:
    mov eax, -7
Ler_df_err_done:
    mov ecx, dword ptr [ebp - 16 - ER_PRODUCED]
    mov edx, dword ptr [ebp - 16 - ER_COUNT]
    mov dword ptr [ecx], edx
    jmp Ler_ret
Ler_done_zero:
    mov eax, 1
    jmp Ler_ret
Ler_ok:
    xor eax, eax
    jmp Ler_ret
Ler_state:
    mov eax, -12
    jmp Ler_ret
Ler_arg:
    mov eax, -1
    jmp Ler_ret
Ler_crc:
    mov eax, -5
    jmp Ler_ret
Ler_size:
    mov eax, -6
Ler_ret:
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret

        PUBLIC _asmzip_entry_close
        ; -----| close the open entry
_asmzip_entry_close:
    mov ecx, dword ptr [esp + 4]
    test ecx, ecx
    jz Lec_arg
    mov eax, dword ptr [ecx + R_STATE]
    cmp eax, 1
    je Lec_ok
    cmp eax, 2
    je Lec_ok
    mov eax, -12
    ret
Lec_ok:
    mov dword ptr [ecx + R_STATE], 0
    xor eax, eax
    ret
Lec_arg:
    mov eax, -1
    ret

        END
