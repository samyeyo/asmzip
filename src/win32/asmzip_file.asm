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
        EXTERN _CreateDirectoryA@8:PROC
        EXTERN _ReadFile@20:PROC
        EXTERN _WriteFile@20:PROC
        EXTERN _GetFileTime@16:PROC
        EXTERN _GetFileAttributesA@4:PROC
        EXTERN _CloseHandle@4:PROC
        EXTERN _DeleteFileA@4:PROC
        EXTERN _MoveFileExA@12:PROC
        EXTERN _asmzip_reader_entry:PROC
        EXTERN _asmzip_entry_open:PROC
        EXTERN _asmzip_entry_read:PROC
        EXTERN _asmzip_entry_close:PROC
        EXTERN _asmzip_entry_begin:PROC
        EXTERN _asmzip_entry_write:PROC
        EXTERN _asmzip_entry_end:PROC
        EXTERN _asmzip_path_ok:PROC

INFO_ISDIR EQU 56
EO_STRUCT EQU 0
GENERIC_READ EQU 80000000h
GENERIC_WRITE EQU 40000000h
FILE_SHARE_ALL EQU 7
CREATE_NEW EQU 1
CREATE_ALWAYS EQU 2
OPEN_EXISTING EQU 3
FILE_ATTRIBUTE_NORMAL EQU 80h
INVALID_FILE_ATTRIBUTES EQU 0FFFFFFFFh
FILE_ATTRIBUTE_DIRECTORY EQU 10h
FILE_ATTRIBUTE_REPARSE_POINT EQU 400h
CHUNK EQU 65536

        ; -----| fread locals (address = ebp - 16 - offset)
FR_PRODUCED EQU 0
FR_STATUS EQU 4
FR_OFF EQU 8
FR_HANDLE EQU 12
FR_WRITTEN EQU 16
FR_TMPCNT EQU 20
FR_LASTSEP EQU 24
FR_INFO EQU 128
FR_PATH EQU 4224
FR_TMP EQU 8320
FR_BUF EQU 73856

.code

        PUBLIC _asmzip_entry_fread
        ; -----| extract one entry to a file with Windows file API
_asmzip_entry_fread:
    push ebp
    mov ebp, esp
    and esp, -16
        ; probe stack pages before allocating the large frame (Windows guard pages)
    mov eax, esp
    mov ecx, esp
    sub ecx, 73856 + 16
Lfr_probe:
    sub eax, 4096
    mov byte ptr [eax], 0
    cmp eax, ecx
    ja Lfr_probe
    sub esp, 73856 + 16
    mov dword ptr [ebp - 4], ebx
    mov dword ptr [ebp - 8], esi
    mov dword ptr [ebp - 12], edi
    mov esi, dword ptr [ebp + 8]
    test esi, esi
    jz Lfr_arg
    cmp dword ptr [ebp + 20], 0
    je Lfr_arg
    mov edi, dword ptr [ebp + 20]
        ; reject directory entries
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
        ; validate the entry before any file-system change
    push dword ptr [ebp + 16]
    push dword ptr [ebp + 12]
    push esi
    call _asmzip_entry_open
    add esp, 12
    test eax, eax
    jnz Lfr_ret
        ; copy fs_path to the stack buffer and normalise separators
    xor ecx, ecx
Lfr_copy:
    movzx eax, byte ptr [edi + ecx]
    test eax, eax
    jz Lfr_copied
    cmp ecx, 4095
    jae Lfr_path_err
    cmp eax, 5ch
    jne Lfr_norm
    mov eax, 2fh
Lfr_norm:
    mov byte ptr [ebp - 16 - FR_PATH + ecx], al
    inc ecx
    jmp Lfr_copy
Lfr_copied:
    mov byte ptr [ebp - 16 - FR_PATH + ecx], 0
    test ecx, ecx
    jz Lfr_path_err
    cmp byte ptr [ebp - 16 - FR_PATH + ecx - 1], 2fh
    je Lfr_path_err
    lea eax, [ebp - 16 - FR_PATH]
    push ecx
    push eax
    call _asmzip_path_ok
    add esp, 8
    test eax, eax
    jz Lfr_path_err
        ; walk every parent component: no reparse points, must be a directory
    mov dword ptr [ebp - 16 - FR_LASTSEP], -1
    xor ebx, ebx
Lfr_scan:
    movzx eax, byte ptr [ebp - 16 - FR_PATH + ebx]
    test eax, eax
    jz Lfr_scan_done
    cmp eax, 2fh
    jne Lfr_scan_next
    mov dword ptr [ebp - 16 - FR_LASTSEP], ebx
    test ebx, ebx
    jz Lfr_scan_next
    xor ecx, ecx
Lfr_pcopy_loop:
    cmp ecx, ebx
    jae Lfr_pcopy_done
    mov dl, byte ptr [ebp - 16 - FR_PATH + ecx]
    mov byte ptr [ebp - 16 - FR_TMP + ecx], dl
    inc ecx
    jmp Lfr_pcopy_loop
Lfr_pcopy_done:
    mov byte ptr [ebp - 16 - FR_TMP + ecx], 0
    lea eax, [ebp - 16 - FR_TMP]
    push eax
    call _GetFileAttributesA@4
    cmp eax, INVALID_FILE_ATTRIBUTES
    jne Lfr_parent_ok
    push 0
    lea eax, [ebp - 16 - FR_TMP]
    push eax
    call _CreateDirectoryA@8
    lea eax, [ebp - 16 - FR_TMP]
    push eax
    call _GetFileAttributesA@4
    cmp eax, INVALID_FILE_ATTRIBUTES
    je Lfr_io_err_nofd
Lfr_parent_ok:
    test eax, FILE_ATTRIBUTE_REPARSE_POINT
    jnz Lfr_symlink
    test eax, FILE_ATTRIBUTE_DIRECTORY
    jz Lfr_io_err_nofd
Lfr_scan_next:
    inc ebx
    jmp Lfr_scan
Lfr_scan_done:
    lea eax, [ebp - 16 - FR_PATH]
    push eax
    call _GetFileAttributesA@4
    cmp eax, INVALID_FILE_ATTRIBUTES
    je Lfr_final_ok
    test eax, FILE_ATTRIBUTE_REPARSE_POINT
    jnz Lfr_symlink
    test eax, FILE_ATTRIBUTE_DIRECTORY
    jnz Lfr_io_err_nofd
Lfr_final_ok:
        ; build a temporary file name in the same directory
    mov ebx, dword ptr [ebp - 16 - FR_LASTSEP]
    inc ebx
    xor ecx, ecx
Lfr_tcopy:
    cmp ecx, ebx
    jae Lfr_tcopy_done
    mov dl, byte ptr [ebp - 16 - FR_PATH + ecx]
    mov byte ptr [ebp - 16 - FR_TMP + ecx], dl
    inc ecx
    jmp Lfr_tcopy
Lfr_tcopy_done:
    lea eax, [ebp - 16 - FR_TMP]
    add eax, ebx
    mov dword ptr [eax], 6d73612eh
    mov dword ptr [eax + 4], 5f70697ah
    mov dword ptr [eax + 8], 5f706d74h
    mov dword ptr [ebp - 16 - FR_TMPCNT], 30h
Lfr_tmp_try:
    lea eax, [ebp - 16 - FR_TMP]
    add eax, ebx
    mov edx, dword ptr [ebp - 16 - FR_TMPCNT]
    mov byte ptr [eax + 12], dl
    mov byte ptr [eax + 13], 0
    push 0
    push FILE_ATTRIBUTE_NORMAL
    push CREATE_NEW
    push 0
    push 0
    push GENERIC_WRITE
    lea eax, [ebp - 16 - FR_TMP]
    push eax
    call _CreateFileA@28
    cmp eax, -1
    jne Lfr_tmp_ok
    inc dword ptr [ebp - 16 - FR_TMPCNT]
    cmp dword ptr [ebp - 16 - FR_TMPCNT], 39h
    jbe Lfr_tmp_try
    mov dword ptr [ebp - 16 - FR_STATUS], -2
    jmp Lfr_close_no_tmp
Lfr_tmp_ok:
    mov dword ptr [ebp - 16 - FR_HANDLE], eax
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
    push dword ptr [ebp - 16 - FR_HANDLE]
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
    push dword ptr [ebp - 16 - FR_HANDLE]
    call _CloseHandle@4
    push esi
    call _asmzip_entry_close
    add esp, 4
    test eax, eax
    jnz Lfr_close_fail
    push 9
    lea eax, [ebp - 16 - FR_PATH]
    push eax
    lea eax, [ebp - 16 - FR_TMP]
    push eax
    call _MoveFileExA@12
    test eax, eax
    jz Lfr_move_fail
    xor eax, eax
    jmp Lfr_ret
Lfr_close_fail:
    mov ebx, eax
    lea eax, [ebp - 16 - FR_TMP]
    push eax
    call _DeleteFileA@4
    mov eax, ebx
    jmp Lfr_ret
Lfr_move_fail:
    lea eax, [ebp - 16 - FR_TMP]
    push eax
    call _DeleteFileA@4
    mov eax, -2
    jmp Lfr_ret
Lfr_io_fail:
    mov dword ptr [ebp - 16 - FR_STATUS], -2
Lfr_err:
    push dword ptr [ebp - 16 - FR_HANDLE]
    call _CloseHandle@4
    lea eax, [ebp - 16 - FR_TMP]
    push eax
    call _DeleteFileA@4
    push esi
    call _asmzip_entry_close
    add esp, 4
    mov eax, dword ptr [ebp - 16 - FR_STATUS]
    jmp Lfr_ret
Lfr_path_err:
    mov dword ptr [ebp - 16 - FR_STATUS], -8
    jmp Lfr_close_no_tmp
Lfr_symlink:
    mov dword ptr [ebp - 16 - FR_STATUS], -9
    jmp Lfr_close_no_tmp
Lfr_io_err_nofd:
    mov dword ptr [ebp - 16 - FR_STATUS], -2
Lfr_close_no_tmp:
    push esi
    call _asmzip_entry_close
    add esp, 4
    mov eax, dword ptr [ebp - 16 - FR_STATUS]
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
