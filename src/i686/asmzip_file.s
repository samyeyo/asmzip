# asmzip
# Copyright (c) 2027 Tine Samir
# MIT License

.include "src/i686/macros.inc"

.equ AT_FDCWD,       -100
.equ SYS_READ,       3
.equ SYS_WRITE,      4
.equ SYS_CLOSE,      6
.equ SYS_OPENAT,     295
.equ SYS_MKDIRAT,    296
.equ SYS_READLINKAT, 305
.equ SYS_UNLINKAT,   301
.equ SYS_RENAMEAT,   302

# O_RDONLY|O_DIRECTORY|O_NOFOLLOW|O_LARGEFILE|O_CLOEXEC
.equ O_DIR_FLAGS,    0xB8000
# O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW|O_LARGEFILE|O_CLOEXEC
.equ O_TMP_FLAGS,    0xA80C1

.equ CHUNK,          65536

# -----| fread locals
.equ FR_PRODUCED, 0
.equ FR_STATUS,   4
.equ FR_OFF,      8
.equ FR_FD,       12
.equ FR_DIRFD,    16
.equ FR_OWNED,    20
.equ FR_FINAL,    24
.equ FR_READER,   28
.equ FR_TMP_CNT,  32
.equ FR_INFO,     96
.equ FR_TMP,      128
.equ FR_PATH,     4224
.equ FR_BUF,      69760

.text

GLBL asmzip_entry_fread
# -----| extract one entry to a file with Linux i386 syscalls
DEF asmzip_entry_fread
    ENTER 69760
    mov eax, dword ptr [ebp + 8]
    test eax, eax
    jz .Lfr_arg
    cmp dword ptr [ebp + 20], 0
    je .Lfr_arg
    mov ebx, eax
    mov dword ptr [ebp - 16 - FR_READER], eax
    # reject directory entries
    lea eax, [ebp - 16 - FR_INFO]
    push eax
    push dword ptr [ebp + 16]
    push dword ptr [ebp + 12]
    push ebx
    XCALL asmzip_reader_entry
    add esp, 16
    test eax, eax
    jnz .Lfr_ret
    cmp byte ptr [ebp - 16 - FR_INFO + INFO_ISDIR], 0
    jne .Lfr_arg
    # validate the entry before any file-system change
    push dword ptr [ebp + 16]
    push dword ptr [ebp + 12]
    push ebx
    XCALL asmzip_entry_open
    add esp, 12
    test eax, eax
    jnz .Lfr_ret
    # copy fs_path to the stack buffer
    mov esi, dword ptr [ebp + 20]
    lea edi, [ebp - 16 - FR_PATH]
    xor ecx, ecx
.Lfr_copy:
    movzx eax, byte ptr [esi + ecx]
    test eax, eax
    jz .Lfr_copied
    cmp ecx, 4095
    jae .Lfr_path_err
    mov byte ptr [edi + ecx], al
    inc ecx
    jmp .Lfr_copy
.Lfr_copied:
    mov byte ptr [edi + ecx], 0
    # absolute or relative path
    cmp byte ptr [edi], '/'
    jne .Lfr_rel
    cmp ecx, 1
    jbe .Lfr_path_err
    lea eax, [edi + 1]
    lea edx, [ecx - 1]
    push edx
    push eax
    XCALL asmzip_path_ok
    add esp, 8
    test eax, eax
    jz .Lfr_path_err
    lea eax, [ebp - 16 - FR_TMP]
    mov byte ptr [eax], '/'
    mov byte ptr [eax + 1], 0
    mov eax, SYS_OPENAT
    mov ebx, AT_FDCWD
    lea ecx, [ebp - 16 - FR_TMP]
    mov edx, O_DIR_FLAGS
    xor esi, esi
    int 0x80
    mov ebx, dword ptr [ebp - 16 - FR_READER]
    test eax, eax
    js .Lfr_dir_fail_nodir
    mov dword ptr [ebp - 16 - FR_DIRFD], eax
    mov dword ptr [ebp - 16 - FR_OWNED], 1
    lea eax, [ebp - 16 - FR_PATH + 1]
    mov dword ptr [ebp - 16 - FR_TMP_CNT], eax
    jmp .Lfr_split
.Lfr_rel:
    push ecx
    push edi
    XCALL asmzip_path_ok
    add esp, 8
    test eax, eax
    jz .Lfr_path_err
    mov dword ptr [ebp - 16 - FR_DIRFD], AT_FDCWD
    mov dword ptr [ebp - 16 - FR_OWNED], 0
    lea eax, [ebp - 16 - FR_PATH]
    mov dword ptr [ebp - 16 - FR_TMP_CNT], eax
.Lfr_split:
    mov esi, dword ptr [ebp - 16 - FR_TMP_CNT]
.Lfr_find:
    movzx eax, byte ptr [esi]
    test eax, eax
    jz .Lfr_last
    cmp eax, '/'
    je .Lfr_sep
    inc esi
    jmp .Lfr_find
.Lfr_sep:
    mov edi, dword ptr [ebp - 16 - FR_TMP_CNT]
    lea eax, [esi + 1]
    mov dword ptr [ebp - 16 - FR_TMP_CNT], eax
    mov byte ptr [esi], 0
    mov eax, SYS_OPENAT
    mov ebx, dword ptr [ebp - 16 - FR_DIRFD]
    mov ecx, edi
    mov edx, O_DIR_FLAGS
    xor esi, esi
    int 0x80
    mov ebx, dword ptr [ebp - 16 - FR_READER]
    test eax, eax
    jns .Lfr_dir_ok
    mov eax, SYS_MKDIRAT
    mov ebx, dword ptr [ebp - 16 - FR_DIRFD]
    mov ecx, edi
    mov edx, 0x1ED
    int 0x80
    mov eax, SYS_OPENAT
    mov ebx, dword ptr [ebp - 16 - FR_DIRFD]
    mov ecx, edi
    mov edx, O_DIR_FLAGS
    xor esi, esi
    int 0x80
    mov ebx, dword ptr [ebp - 16 - FR_READER]
    test eax, eax
    js .Lfr_dir_fail
.Lfr_dir_ok:
    mov edi, eax
    cmp dword ptr [ebp - 16 - FR_OWNED], 0
    je .Lfr_no_old_dir
    mov eax, SYS_CLOSE
    mov ebx, dword ptr [ebp - 16 - FR_DIRFD]
    int 0x80
    mov ebx, dword ptr [ebp - 16 - FR_READER]
.Lfr_no_old_dir:
    mov dword ptr [ebp - 16 - FR_DIRFD], edi
    mov dword ptr [ebp - 16 - FR_OWNED], 1
    jmp .Lfr_split
.Lfr_last:
    mov eax, dword ptr [ebp - 16 - FR_TMP_CNT]
    mov dword ptr [ebp - 16 - FR_FINAL], eax
    # reject a symlink at the final name
    mov eax, SYS_READLINKAT
    mov ebx, dword ptr [ebp - 16 - FR_DIRFD]
    mov ecx, dword ptr [ebp - 16 - FR_FINAL]
    lea edx, [ebp - 16 - FR_TMP]
    mov esi, 1
    int 0x80
    mov ebx, dword ptr [ebp - 16 - FR_READER]
    test eax, eax
    jns .Lfr_final_symlink
    # build the temporary file name
    lea edi, [ebp - 16 - FR_TMP]
    mov dword ptr [edi], 0x6d73612e
    mov dword ptr [edi + 4], 0x5f70697a
    mov dword ptr [edi + 8], 0x5f706d74
    mov dword ptr [ebp - 16 - FR_TMP_CNT], 0x30
.Lfr_tmp_try:
    mov eax, dword ptr [ebp - 16 - FR_TMP_CNT]
    mov byte ptr [edi + 12], al
    mov byte ptr [edi + 13], 0
    mov eax, SYS_OPENAT
    mov ebx, dword ptr [ebp - 16 - FR_DIRFD]
    mov ecx, edi
    mov edx, O_TMP_FLAGS
    mov esi, 0x1A4
    int 0x80
    mov ebx, dword ptr [ebp - 16 - FR_READER]
    test eax, eax
    jns .Lfr_tmp_ok
    cmp eax, -17
    jne .Lfr_tmp_fail
    inc dword ptr [ebp - 16 - FR_TMP_CNT]
    cmp dword ptr [ebp - 16 - FR_TMP_CNT], 0x3A
    jb .Lfr_tmp_try
    jmp .Lfr_tmp_fail
.Lfr_tmp_ok:
    mov dword ptr [ebp - 16 - FR_FD], eax
.Lfr_loop:
    lea eax, [ebp - 16 - FR_PRODUCED]
    push eax
    push CHUNK
    lea eax, [ebp - 16 - FR_BUF]
    push eax
    push ebx
    XCALL asmzip_entry_read
    add esp, 16
    mov dword ptr [ebp - 16 - FR_STATUS], eax
    mov ecx, dword ptr [ebp - 16 - FR_PRODUCED]
    test ecx, ecx
    jz .Lfr_no_write
    mov dword ptr [ebp - 16 - FR_OFF], 0
.Lfr_write_loop:
    mov eax, SYS_WRITE
    mov ebx, dword ptr [ebp - 16 - FR_FD]
    lea ecx, [ebp - 16 - FR_BUF]
    add ecx, dword ptr [ebp - 16 - FR_OFF]
    mov edx, dword ptr [ebp - 16 - FR_PRODUCED]
    sub edx, dword ptr [ebp - 16 - FR_OFF]
    int 0x80
    mov ebx, dword ptr [ebp - 16 - FR_READER]
    test eax, eax
    js .Lfr_io_fail
    add dword ptr [ebp - 16 - FR_OFF], eax
    mov ecx, dword ptr [ebp - 16 - FR_OFF]
    cmp ecx, dword ptr [ebp - 16 - FR_PRODUCED]
    jb .Lfr_write_loop
.Lfr_no_write:
    mov eax, dword ptr [ebp - 16 - FR_STATUS]
    test eax, eax
    js .Lfr_read_err
    cmp eax, 1
    je .Lfr_done
    cmp dword ptr [ebp - 16 - FR_PRODUCED], 0
    je .Lfr_io_fail
    jmp .Lfr_loop
.Lfr_done:
    mov eax, SYS_CLOSE
    mov ebx, dword ptr [ebp - 16 - FR_FD]
    int 0x80
    # renameat(dirfd, tmp, dirfd, final)
    mov eax, SYS_RENAMEAT
    mov ebx, dword ptr [ebp - 16 - FR_DIRFD]
    lea ecx, [ebp - 16 - FR_TMP]
    mov edx, dword ptr [ebp - 16 - FR_DIRFD]
    mov esi, dword ptr [ebp - 16 - FR_FINAL]
    int 0x80
    mov ebx, dword ptr [ebp - 16 - FR_READER]
    test eax, eax
    js .Lfr_rename_fail
    mov dword ptr [ebp - 16 - FR_STATUS], 0
    jmp .Lfr_close_dir_entry
.Lfr_rename_fail:
    mov eax, SYS_UNLINKAT
    mov ebx, dword ptr [ebp - 16 - FR_DIRFD]
    lea ecx, [ebp - 16 - FR_TMP]
    xor edx, edx
    int 0x80
    mov ebx, dword ptr [ebp - 16 - FR_READER]
    mov dword ptr [ebp - 16 - FR_STATUS], -2
    jmp .Lfr_close_dir_entry
.Lfr_io_fail:
    mov dword ptr [ebp - 16 - FR_STATUS], -2
.Lfr_read_err:
    mov eax, SYS_CLOSE
    mov ebx, dword ptr [ebp - 16 - FR_FD]
    int 0x80
    mov eax, SYS_UNLINKAT
    mov ebx, dword ptr [ebp - 16 - FR_DIRFD]
    lea ecx, [ebp - 16 - FR_TMP]
    xor edx, edx
    int 0x80
    mov ebx, dword ptr [ebp - 16 - FR_READER]
    jmp .Lfr_close_dir_entry
.Lfr_tmp_fail:
    mov dword ptr [ebp - 16 - FR_STATUS], -2
    jmp .Lfr_close_dir_entry
.Lfr_final_symlink:
    mov dword ptr [ebp - 16 - FR_STATUS], -9
    jmp .Lfr_close_dir_entry
.Lfr_dir_fail_nodir:
    mov dword ptr [ebp - 16 - FR_STATUS], -2
    jmp .Lfr_close_entry
.Lfr_dir_fail:
    # the open failed: check whether the failed component is a symlink
    mov eax, SYS_READLINKAT
    mov ebx, dword ptr [ebp - 16 - FR_DIRFD]
    lea edx, [ebp - 16 - FR_TMP]
    mov esi, 1
    int 0x80
    mov ebx, dword ptr [ebp - 16 - FR_READER]
    test eax, eax
    jns .Lfr_dir_sym
    mov dword ptr [ebp - 16 - FR_STATUS], -2
    jmp .Lfr_close_dir_entry
.Lfr_dir_sym:
    mov dword ptr [ebp - 16 - FR_STATUS], -9
    jmp .Lfr_close_dir_entry
.Lfr_path_err:
    mov dword ptr [ebp - 16 - FR_STATUS], -8
    jmp .Lfr_close_entry
.Lfr_close_dir_entry:
    cmp dword ptr [ebp - 16 - FR_OWNED], 0
    je .Lfr_close_entry
    mov eax, SYS_CLOSE
    mov ebx, dword ptr [ebp - 16 - FR_DIRFD]
    int 0x80
    mov ebx, dword ptr [ebp - 16 - FR_READER]
.Lfr_close_entry:
    push ebx
    XCALL asmzip_entry_close
    add esp, 4
    mov eax, dword ptr [ebp - 16 - FR_STATUS]
    jmp .Lfr_ret
.Lfr_arg:
    mov eax, -1
.Lfr_ret:
    LEAVE
FSIZE asmzip_entry_fread

GNU_STACK
