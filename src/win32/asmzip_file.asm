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
INFO_COMP EQU 28
INFO_UNCOMP EQU 36
INFO_DATAOFF EQU 44
INFO_ISDIR EQU 52
INFO_ISZIP64 EQU 53
INFO_ISSYM EQU 54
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

CHUNK EQU 65536

        ; -----| FILETIME epoch in 100 ns units
FT_EPOCH_LO EQU 0D53E8000h
FT_EPOCH_HI EQU 019DB1DEh

.code

        ; -----| fread locals
FR_PRODUCED EQU 0
FR_STATUS EQU 4
FR_OFF EQU 8
FR_FD EQU 12
FR_WRITTEN EQU 16
FR_INFO EQU 95
FR_BUF EQU 65632

        PUBLIC _asmzip_entry_fread
        ; -----| extract one entry to a file with Windows file API
_asmzip_entry_fread:
    push ebp
    mov ebp, esp
    and esp, -16
    sub esp, 65632 + 16
    mov dword ptr [ebp - 4], ebx
    mov dword ptr [ebp - 8], esi
    mov dword ptr [ebp - 12], edi
    mov esi, dword ptr [ebp + 8]
    test esi, esi
    jz Lfr_arg
    mov edi, dword ptr [ebp + 20]
    test edi, edi
    jz Lfr_arg
    lea eax, [ebp - 16 - FR_INFO]
    push eax
    push dword ptr [ebp + 16]
    push dword ptr [ebp + 12]
    push esi
    call _asmzip_reader_entry
    add esp, 16
    test eax, eax
    jnz Lfr_ret
    cmp byte ptr [ebp - 16 - FR_INFO + INFO_ISDIR], 0
    jne Lfr_arg
        ; reject existing symlink/reparse point and directory
    push edi
    call _GetFileAttributesA@4
    cmp eax, INVALID_FILE_ATTRIBUTES
    je Lfr_attrs_ok
    test eax, FILE_ATTRIBUTE_REPARSE_POINT
    jnz Lfr_symlink
    test eax, FILE_ATTRIBUTE_DIRECTORY
    jnz Lfr_io_fail_nofd
Lfr_attrs_ok:
    push 0
    push FILE_ATTRIBUTE_NORMAL
    push CREATE_ALWAYS
    push 0
    push 0
    push GENERIC_WRITE
    push edi
    call _CreateFileA@28
    cmp eax, -1
    je Lfr_io_fail_nofd
    mov dword ptr [ebp - 16 - FR_FD], eax
    push dword ptr [ebp + 16]
    push dword ptr [ebp + 12]
    push esi
    call _asmzip_entry_open
    add esp, 12
    test eax, eax
    jnz Lfr_cleanup
Lfr_loop:
    lea eax, [ebp - 16 - FR_PRODUCED]
    push eax
    push CHUNK
    lea eax, [ebp - 16 - FR_BUF]
    push eax
    push esi
    call _asmzip_entry_read
    add esp, 16
    mov dword ptr [ebp - 16 - FR_STATUS], eax
    cmp dword ptr [ebp - 16 - FR_PRODUCED], 0
    je Lfr_no_write
    mov dword ptr [ebp - 16 - FR_OFF], 0
Lfr_write_loop:
    push 0
    lea eax, [ebp - 16 - FR_WRITTEN]
    push eax
    mov edx, dword ptr [ebp - 16 - FR_PRODUCED]
    sub edx, dword ptr [ebp - 16 - FR_OFF]
    push edx
    lea eax, [ebp - 16 - FR_BUF]
    add eax, dword ptr [ebp - 16 - FR_OFF]
    push eax
    push dword ptr [ebp - 16 - FR_FD]
    call _WriteFile@20
    test eax, eax
    jz Lfr_io_fail
    mov eax, dword ptr [ebp - 16 - FR_WRITTEN]
    test eax, eax
    jz Lfr_io_fail
    add dword ptr [ebp - 16 - FR_OFF], eax
    mov eax, dword ptr [ebp - 16 - FR_OFF]
    cmp eax, dword ptr [ebp - 16 - FR_PRODUCED]
    jb Lfr_write_loop
Lfr_no_write:
    mov eax, dword ptr [ebp - 16 - FR_STATUS]
    test eax, eax
    js Lfr_err
    cmp eax, 1
    je Lfr_done
    cmp dword ptr [ebp - 16 - FR_PRODUCED], 0
    je Lfr_io_fail
    jmp Lfr_loop
Lfr_done:
    push dword ptr [ebp - 16 - FR_FD]
    call _CloseHandle@4
    push esi
    call _asmzip_entry_close
    add esp, 4
    test eax, eax
    jnz Lfr_ret
    xor eax, eax
    jmp Lfr_ret
Lfr_io_fail:
    mov dword ptr [ebp - 16 - FR_STATUS], -2
Lfr_err:
    push dword ptr [ebp - 16 - FR_FD]
    call _CloseHandle@4
    push edi
    call _DeleteFileA@4
    push esi
    call _asmzip_entry_close
    add esp, 4
    mov eax, dword ptr [ebp - 16 - FR_STATUS]
    jmp Lfr_ret
Lfr_cleanup:
    mov dword ptr [ebp - 16 - FR_STATUS], eax
    push dword ptr [ebp - 16 - FR_FD]
    call _CloseHandle@4
    push edi
    call _DeleteFileA@4
    mov eax, dword ptr [ebp - 16 - FR_STATUS]
    jmp Lfr_ret
Lfr_io_fail_nofd:
    mov eax, -2
    jmp Lfr_ret
Lfr_symlink:
    mov eax, -9
    jmp Lfr_ret
Lfr_arg:
    mov eax, -1
Lfr_ret:
    mov ebx, dword ptr [ebp - 4]
    mov esi, dword ptr [ebp - 8]
    mov edi, dword ptr [ebp - 12]
    mov esp, ebp
    pop ebp
    ret



        END
