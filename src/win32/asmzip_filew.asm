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
        EXTERN _asmzip_reader_entry:PROC
        EXTERN _asmzip_entry_open:PROC
        EXTERN _asmzip_entry_read:PROC
        EXTERN _asmzip_entry_close:PROC
        EXTERN _asmzip_entry_begin:PROC
        EXTERN _asmzip_entry_write:PROC
        EXTERN _asmzip_entry_end:PROC
        EXTERN _asmzip_writer_fail:PROC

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


GENERIC_READ EQU 80000000h
GENERIC_WRITE EQU 40000000h
FILE_SHARE_ALL EQU 7
OPEN_EXISTING EQU 3
CREATE_ALWAYS EQU 2
FILE_ATTRIBUTE_NORMAL EQU 80h
INVALID_FILE_ATTRIBUTES EQU 0FFFFFFFFh
FILE_ATTRIBUTE_DIRECTORY EQU 10h
FILE_ATTRIBUTE_REPARSE_POINT EQU 400h

CHUNK EQU 16384

        ; -----| FILETIME epoch in 100 ns units
FT_EPOCH_LO EQU 0D53E8000h
FT_EPOCH_HI EQU 019DB1DEh

.code

        ; -----| convert a unix time to MS-DOS time and date
        ; args: seconds (32-bit); returns eax = dos time, edx = dos date (clamped to 1980..2107)
_unix_to_dos:
    push ebp
    mov ebp, esp
    and esp, -16
    sub esp, 32 + 16
    mov dword ptr [ebp - 4], ebx
    mov dword ptr [ebp - 8], esi
    mov dword ptr [ebp - 12], edi
    mov eax, dword ptr [ebp + 8]
    test eax, eax
    jns Lud_pos
    xor eax, eax
Lud_pos:
    mov ecx, 86400
    xor edx, edx
    div ecx
    cmp eax, 3652
    jb Lud_1980
    sub eax, 3652
    mov esi, eax
    mov eax, edx
    xor edx, edx
    mov ecx, 3600
    div ecx
    mov dword ptr [ebp - 16], eax
    mov eax, edx
    xor edx, edx
    mov ecx, 60
    div ecx
    mov dword ptr [ebp - 20], eax
    mov dword ptr [ebp - 24], edx
    mov edi, 1980
Lud_year:
    xor ecx, ecx
    test edi, 3
    jnz Lud_no_leap
    cmp edi, 2100
    je Lud_no_leap
    mov ecx, 1
Lud_no_leap:
    lea eax, [ecx + 365]
    cmp esi, eax
    jb Lud_year_ok
    sub esi, eax
    inc edi
    jmp Lud_year
Lud_year_ok:
    mov ebx, offset Lmonth_len
    xor edx, edx
Lud_month:
    movzx eax, byte ptr [ebx + edx]
    cmp edx, 1
    jne Lud_not_feb
    add eax, ecx
Lud_not_feb:
    cmp esi, eax
    jb Lud_month_ok
    sub esi, eax
    inc edx
    jmp Lud_month
Lud_month_ok:
    inc edx
    mov ebx, edi
    sub ebx, 1980
    shl ebx, 9
    mov eax, edx
    shl eax, 5
    or ebx, eax
    lea eax, [esi + 1]
    or ebx, eax
    mov eax, dword ptr [ebp - 16]
    shl eax, 11
    mov ecx, dword ptr [ebp - 20]
    shl ecx, 5
    or eax, ecx
    mov ecx, dword ptr [ebp - 24]
    shr ecx, 1
    or eax, ecx
    mov edx, ebx
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret
Lud_1980:
    xor eax, eax
    mov edx, 21h
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret

        ; -----| fwrite locals
FW_READ EQU 0
FW_STATUS EQU 4
FW_HANDLE EQU 8
FW_EO EQU 51
FW_FT EQU 59
FW_BUF EQU 16448

        PUBLIC _asmzip_entry_fwrite
        ; -----| add a regular file as an entry with Windows file API
_asmzip_entry_fwrite:
    push ebp
    mov ebp, esp
    and esp, -16
        ; probe stack pages before allocating the large frame (Windows guard pages)
    mov eax, esp
    mov ecx, esp
    sub ecx, 16448 + 16
Lfw_probe:
    sub eax, 4096
    mov byte ptr [eax], 0
    cmp eax, ecx
    ja Lfw_probe
    sub esp, 16448 + 16
    mov dword ptr [ebp - 4], ebx
    mov dword ptr [ebp - 8], esi
    mov dword ptr [ebp - 12], edi
    mov esi, dword ptr [ebp + 8]
    test esi, esi
    jz Lfw_arg
    mov edi, dword ptr [ebp + 12]
    test edi, edi
    jz Lfw_arg
    cmp dword ptr [ebp + 16], 0
    je Lfw_arg
    push edi
    call _GetFileAttributesA@4
    cmp eax, INVALID_FILE_ATTRIBUTES
    je Lfw_io_fail_nofd
    test eax, FILE_ATTRIBUTE_DIRECTORY
    jnz Lfw_notreg
    push 0
    push FILE_ATTRIBUTE_NORMAL
    push OPEN_EXISTING
    push 0
    push FILE_SHARE_ALL
    push GENERIC_READ
    push edi
    call _CreateFileA@28
    cmp eax, -1
    je Lfw_io_fail_nofd
    mov dword ptr [ebp - 16 - FW_HANDLE], eax
    lea eax, [ebp - 16 - FW_FT]
    push eax
    push 0
    push 0
    push dword ptr [ebp - 16 - FW_HANDLE]
    call _GetFileTime@16
    test eax, eax
    jz Lfw_io_fail
    mov edx, dword ptr [ebp + 24]
    test edx, edx
    jz Lfw_default_opts
    cmp dword ptr [edx + EO_STRUCT], 24
    jne Lfw_badarg
    mov eax, dword ptr [edx]
    mov dword ptr [ebp - 16 - FW_EO], eax
    mov eax, dword ptr [edx + 4]
    mov dword ptr [ebp - 16 - FW_EO + 4], eax
    mov eax, dword ptr [edx + 8]
    mov dword ptr [ebp - 16 - FW_EO + 8], eax
    mov eax, dword ptr [edx + 12]
    mov dword ptr [ebp - 16 - FW_EO + 12], eax
    mov eax, dword ptr [edx + 16]
    mov dword ptr [ebp - 16 - FW_EO + 16], eax
    mov eax, dword ptr [edx + 20]
    mov dword ptr [ebp - 16 - FW_EO + 20], eax
    jmp Lfw_opts_done
Lfw_default_opts:
    mov dword ptr [ebp - 16 - FW_EO], 24
    mov dword ptr [ebp - 16 - FW_EO + 4], 0
    mov eax, dword ptr [ebp - 16 - FW_FT]
    mov edx, dword ptr [ebp - 16 - FW_FT + 4]
    sub eax, FT_EPOCH_LO
    sbb edx, FT_EPOCH_HI
    jc Lfw_time_zero
    mov ecx, 10000000
    cmp edx, ecx
    jae Lfw_time_max
    div ecx
    jmp Lfw_time_ready
Lfw_time_max:
    mov eax, 0FFFFFFFFh
    jmp Lfw_time_ready
Lfw_time_zero:
    xor eax, eax
Lfw_time_ready:
    push eax
    call _unix_to_dos
    add esp, 4
    mov dword ptr [ebp - 16 - FW_EO + 8], eax
    mov dword ptr [ebp - 16 - FW_EO + 12], edx
    mov dword ptr [ebp - 16 - FW_EO + 16], 81A40000h
    mov dword ptr [ebp - 16 - FW_EO + 20], 0
Lfw_opts_done:
    lea eax, [ebp - 16 - FW_EO]
    push eax
    push dword ptr [ebp + 20]
    push dword ptr [ebp + 16]
    push esi
    call _asmzip_entry_begin
    add esp, 16
    test eax, eax
    jnz Lfw_err
Lfw_loop:
    push 0
    lea eax, [ebp - 16 - FW_READ]
    push eax
    push CHUNK
    lea eax, [ebp - 16 - FW_BUF]
    push eax
    push dword ptr [ebp - 16 - FW_HANDLE]
    call _ReadFile@20
    test eax, eax
    jz Lfw_io_fail_entry
    mov eax, dword ptr [ebp - 16 - FW_READ]
    test eax, eax
    jz Lfw_eof
    push eax
    lea eax, [ebp - 16 - FW_BUF]
    push eax
    push esi
    call _asmzip_entry_write
    add esp, 12
    test eax, eax
    jnz Lfw_err_entry
    jmp Lfw_loop
Lfw_eof:
    push esi
    call _asmzip_entry_end
    add esp, 4
    test eax, eax
    jnz Lfw_err
    push dword ptr [ebp - 16 - FW_HANDLE]
    call _CloseHandle@4
    xor eax, eax
    jmp Lfw_ret
Lfw_io_fail_entry:
    mov dword ptr [ebp - 16 - FW_STATUS], -2
    jmp Lfw_err_entry_saved
Lfw_err_entry:
    mov dword ptr [ebp - 16 - FW_STATUS], eax
Lfw_err_entry_saved:
    push dword ptr [ebp - 16 - FW_STATUS]
    push esi
    call _asmzip_writer_fail
    add esp, 8
    mov eax, dword ptr [ebp - 16 - FW_STATUS]
    jmp Lfw_err
Lfw_notreg:
    mov eax, -1
    jmp Lfw_err
Lfw_badarg:
    mov eax, -1
    jmp Lfw_err
Lfw_io_fail:
    mov eax, -2
Lfw_err:
    mov dword ptr [ebp - 16 - FW_STATUS], eax
    push dword ptr [ebp - 16 - FW_HANDLE]
    call _CloseHandle@4
    mov eax, dword ptr [ebp - 16 - FW_STATUS]
    jmp Lfw_ret
Lfw_io_fail_nofd:
    mov eax, -2
    jmp Lfw_ret
Lfw_arg:
    mov eax, -1
Lfw_ret:
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret

.data
Lmonth_len db 31,28,31,30,31,30,31,31,30,31,30,31


        END
