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

        PUBLIC _asmzip_utf8_valid
        ; -----| return 1 for valid UTF-8 and 0 otherwise
_asmzip_utf8_valid:
    push ebx
    push esi
    push edi
    mov esi, dword ptr [esp + 16]
    mov edi, dword ptr [esp + 20]
    xor ecx, ecx
Luv_loop:
    cmp ecx, edi
    jae Luv_ok
    movzx eax, byte ptr [esi + ecx]
    cmp eax, 80h
    jb Luv_ascii
    cmp eax, 0c2h
    jb Luv_bad
    cmp eax, 0dfh
    jbe Luv_two
    cmp eax, 0efh
    jbe Luv_three
    cmp eax, 0f4h
    jbe Luv_four
    jmp Luv_bad
Luv_ascii:
    inc ecx
    jmp Luv_loop
Luv_two:
    lea edx, [ecx + 1]
    cmp edx, edi
    jae Luv_bad
    movzx edx, byte ptr [esi + ecx + 1]
    and edx, 0c0h
    cmp edx, 80h
    jne Luv_bad
    add ecx, 2
    jmp Luv_loop
Luv_three:
    lea edx, [ecx + 2]
    cmp edx, edi
    jae Luv_bad
    movzx edx, byte ptr [esi + ecx + 1]
    movzx ebx, byte ptr [esi + ecx + 2]
    and ebx, 0c0h
    cmp ebx, 80h
    jne Luv_bad
    cmp eax, 0e0h
    je Luv_e0
    cmp eax, 0edh
    je Luv_ed
    mov ebx, edx
    and ebx, 0c0h
    cmp ebx, 80h
    jne Luv_bad
    jmp Luv_three_ok
Luv_e0:
    cmp edx, 0a0h
    jb Luv_bad
    cmp edx, 0bfh
    ja Luv_bad
    jmp Luv_three_ok
Luv_ed:
    cmp edx, 80h
    jb Luv_bad
    cmp edx, 9fh
    ja Luv_bad
Luv_three_ok:
    add ecx, 3
    jmp Luv_loop
Luv_four:
    lea edx, [ecx + 3]
    cmp edx, edi
    jae Luv_bad
    movzx ebx, byte ptr [esi + ecx + 1]
    movzx edx, byte ptr [esi + ecx + 2]
    and edx, 0c0h
    cmp edx, 80h
    jne Luv_bad
    movzx edx, byte ptr [esi + ecx + 3]
    and edx, 0c0h
    cmp edx, 80h
    jne Luv_bad
    cmp eax, 0f0h
    je Luv_f0
    cmp eax, 0f4h
    je Luv_f4
    mov edx, ebx
    and edx, 0c0h
    cmp edx, 80h
    jne Luv_bad
    jmp Luv_four_ok
Luv_f0:
    cmp ebx, 90h
    jb Luv_bad
    cmp ebx, 0bfh
    ja Luv_bad
    jmp Luv_four_ok
Luv_f4:
    cmp ebx, 80h
    jb Luv_bad
    cmp ebx, 8fh
    ja Luv_bad
Luv_four_ok:
    add ecx, 4
    jmp Luv_loop
Luv_ok:
    mov eax, 1
    pop edi
    pop esi
    pop ebx
    ret
Luv_bad:
    xor eax, eax
    pop edi
    pop esi
    pop ebx
    ret

        PUBLIC _asmzip_path_ok
        ; -----| return 1 when the entry name is a safe relative path, 0 otherwise
        ; Rejects: empty, leading '/', backslash, control bytes, colons, Windows
        ; invalid characters, reserved device names, empty parts, "." and ".." parts,
        ; and parts ending in a dot or space. A trailing '/' is allowed.
_asmzip_path_ok:
    push ebx
    push esi
    push edi
    push ebp
    mov ebx, dword ptr [esp + 20]
    mov esi, dword ptr [esp + 24]
    test esi, esi
    jz Lpo_bad
    xor edi, edi
    xor ebp, ebp
Lpo_byte:
    cmp edi, esi
    je Lpo_end_part
    movzx eax, byte ptr [ebx + edi]
    test eax, eax
    jz Lpo_bad
    cmp eax, 20h
    jb Lpo_bad
    cmp eax, 7fh
    je Lpo_bad
    cmp eax, 5ch
    je Lpo_bad
    cmp eax, 3ah
    je Lpo_bad
    cmp eax, 22h
    je Lpo_bad
    cmp eax, 3ch
    je Lpo_bad
    cmp eax, 3eh
    je Lpo_bad
    cmp eax, 7ch
    je Lpo_bad
    cmp eax, 3fh
    je Lpo_bad
    cmp eax, 2ah
    je Lpo_bad
    cmp eax, 2fh
    je Lpo_slash
    inc edi
    jmp Lpo_byte
Lpo_slash:
    mov ecx, edi
    sub ecx, ebp
    jz Lpo_bad
    lea eax, [ebx + ebp]
    push ecx
    push eax
    call po_part_ok
    add esp, 8
    test eax, eax
    jz Lpo_bad
    lea ebp, [edi + 1]
    mov edi, ebp
    cmp edi, esi
    jb Lpo_byte
    jmp Lpo_ok
Lpo_end_part:
    mov ecx, edi
    sub ecx, ebp
    jz Lpo_ok
    lea eax, [ebx + ebp]
    push ecx
    push eax
    call po_part_ok
    add esp, 8
    test eax, eax
    jz Lpo_bad
Lpo_ok:
    mov eax, 1
    pop ebp
    pop edi
    pop esi
    pop ebx
    ret
Lpo_bad:
    xor eax, eax
    pop ebp
    pop edi
    pop esi
    pop ebx
    ret

        ; -----| check one path part for Windows-unsafe names
        ; args: ptr, len; returns 1 ok, 0 bad
po_part_ok:
    push esi
    push edi
    mov esi, dword ptr [esp + 12]
    mov edi, dword ptr [esp + 16]
    test edi, edi
    jz Lpp_bad
    cmp edi, 1
    jne Lpp_dot2
    cmp byte ptr [esi], '.'
    je Lpp_bad
    jmp Lpp_last
Lpp_dot2:
    cmp edi, 2
    jne Lpp_last
    cmp byte ptr [esi], '.'
    jne Lpp_last
    cmp byte ptr [esi + 1], '.'
    je Lpp_bad
Lpp_last:
    movzx eax, byte ptr [esi + edi - 1]
    cmp al, '.'
    je Lpp_bad
    cmp al, ' '
    je Lpp_bad
    xor ecx, ecx
Lpp_find_dot:
    cmp ecx, edi
    jae Lpp_base_done
    cmp byte ptr [esi + ecx], '.'
    je Lpp_base_done
    inc ecx
    jmp Lpp_find_dot
Lpp_base_done:
Lpp_trim:
    test ecx, ecx
    jz Lpp_good
    cmp byte ptr [esi + ecx - 1], ' '
    jne Lpp_base_check
    dec ecx
    jmp Lpp_trim
Lpp_base_check:
    cmp ecx, 3
    jne Lpp_chk4
    movzx eax, byte ptr [esi]
    or eax, 20h
    movzx edx, byte ptr [esi + 1]
    or edx, 20h
    movzx ecx, byte ptr [esi + 2]
    or ecx, 20h
    cmp eax, 'c'
    jne Lpp_try_prn
    cmp edx, 'o'
    jne Lpp_try_prn
    cmp ecx, 'n'
    je Lpp_bad
Lpp_try_prn:
    cmp eax, 'p'
    jne Lpp_try_aux
    cmp edx, 'r'
    jne Lpp_try_aux
    cmp ecx, 'n'
    je Lpp_bad
Lpp_try_aux:
    cmp eax, 'a'
    jne Lpp_try_nul
    cmp edx, 'u'
    jne Lpp_try_nul
    cmp ecx, 'x'
    je Lpp_bad
Lpp_try_nul:
    cmp eax, 'n'
    jne Lpp_good
    cmp edx, 'u'
    jne Lpp_good
    cmp ecx, 'l'
    je Lpp_bad
    jmp Lpp_good
Lpp_chk4:
    cmp ecx, 4
    jne Lpp_chk6
    movzx eax, byte ptr [esi + 3]
    cmp al, '1'
    jb Lpp_good
    cmp al, '9'
    ja Lpp_good
    movzx eax, byte ptr [esi]
    or eax, 20h
    movzx edx, byte ptr [esi + 1]
    or edx, 20h
    movzx ecx, byte ptr [esi + 2]
    or ecx, 20h
    cmp eax, 'c'
    jne Lpp_try_lpt
    cmp edx, 'o'
    jne Lpp_try_lpt
    cmp ecx, 'm'
    je Lpp_bad
Lpp_try_lpt:
    cmp eax, 'l'
    jne Lpp_good
    cmp edx, 'p'
    jne Lpp_good
    cmp ecx, 't'
    je Lpp_bad
    jmp Lpp_good
Lpp_chk6:
    cmp ecx, 6
    jne Lpp_chk7
    movzx eax, byte ptr [esi]
    or eax, 20h
    cmp al, 'c'
    jne Lpp_good
    movzx eax, byte ptr [esi + 1]
    or eax, 20h
    cmp al, 'l'
    je Lpp_clock
    cmp al, 'o'
    jne Lpp_good
    movzx eax, byte ptr [esi + 2]
    or eax, 20h
    cmp al, 'n'
    jne Lpp_good
    movzx eax, byte ptr [esi + 3]
    or eax, 20h
    cmp al, 'i'
    jne Lpp_good
    movzx eax, byte ptr [esi + 4]
    or eax, 20h
    cmp al, 'n'
    jne Lpp_good
    cmp byte ptr [esi + 5], '$'
    je Lpp_bad
    jmp Lpp_good
Lpp_clock:
    movzx eax, byte ptr [esi + 2]
    or eax, 20h
    cmp al, 'o'
    jne Lpp_good
    movzx eax, byte ptr [esi + 3]
    or eax, 20h
    cmp al, 'c'
    jne Lpp_good
    movzx eax, byte ptr [esi + 4]
    or eax, 20h
    cmp al, 'k'
    jne Lpp_good
    cmp byte ptr [esi + 5], '$'
    je Lpp_bad
    jmp Lpp_good
Lpp_chk7:
    cmp ecx, 7
    jne Lpp_good
    movzx eax, byte ptr [esi]
    or eax, 20h
    cmp al, 'c'
    jne Lpp_good
    movzx eax, byte ptr [esi + 1]
    or eax, 20h
    cmp al, 'o'
    jne Lpp_good
    movzx eax, byte ptr [esi + 2]
    or eax, 20h
    cmp al, 'n'
    jne Lpp_good
    movzx eax, byte ptr [esi + 3]
    or eax, 20h
    cmp al, 'o'
    jne Lpp_good
    movzx eax, byte ptr [esi + 4]
    or eax, 20h
    cmp al, 'u'
    jne Lpp_good
    movzx eax, byte ptr [esi + 5]
    or eax, 20h
    cmp al, 't'
    jne Lpp_good
    cmp byte ptr [esi + 6], '$'
    je Lpp_bad
Lpp_good:
    mov eax, 1
    pop edi
    pop esi
    ret
Lpp_bad:
    xor eax, eax
    pop edi
    pop esi
    ret

        END
