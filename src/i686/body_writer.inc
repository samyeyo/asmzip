# asmzip
# Copyright (c) 2027 Tine Samir
# MIT License

.text

# -----| write bytes and advance out_pos
# args: writer, buf, len; returns 0 or ASMZIP_ERR_IO
DEF w_write
    mov eax, dword ptr [esp + 12]
    test eax, eax
    jz .Lww_ok_nop
    ENTER 0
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
    jnz .Lww_fail
    cmp eax, edi
    jne .Lww_fail
    mov eax, edi
    add dword ptr [ebx + W_OUT_POS], eax
    adc dword ptr [ebx + W_OUT_POS + 4], 0
    xor eax, eax
    LEAVE
.Lww_fail:
    mov dword ptr [ebx + W_STATE], -2
    mov eax, -2
    LEAVE
.Lww_ok_nop:
    xor eax, eax
    ret
FSIZE w_write

# -----| move output position (needs io->seek_write)
# args: writer, offset lo, offset hi; returns 0 or ASMZIP_ERR_IO
DEF w_seek
    ENTER 0
    mov eax, dword ptr [ebp + 8]
    mov ecx, dword ptr [eax + W_IO]
    mov edx, dword ptr [ecx + IO_SEEK_WRITE]
    test edx, edx
    jz .Lws_fail
    mov eax, dword ptr [ecx + IO_CTX]
    sub esp, 4
    push dword ptr [ebp + 16]
    push dword ptr [ebp + 12]
    push eax
    call edx
    add esp, 16
    test eax, eax
    jnz .Lws_fail
    xor eax, eax
    LEAVE
.Lws_fail:
    mov eax, dword ptr [ebp + 8]
    mov dword ptr [eax + W_STATE], -2
    mov eax, -2
    LEAVE
FSIZE w_seek

GLBL asmzip_writer_fail
# -----| mark writer failed; keep the first error
# args: writer, status; returns status or ASMZIP_ERR_ARG
DEF asmzip_writer_fail
    mov eax, dword ptr [esp + 4]
    test eax, eax
    jz .Lwf_arg
    mov ecx, dword ptr [esp + 8]
    test ecx, ecx
    js .Lwf_neg
    mov ecx, -1
.Lwf_neg:
    cmp dword ptr [eax + W_STATE], 0
    jl .Lwf_ret
    mov dword ptr [eax + W_STATE], ecx
.Lwf_ret:
    mov eax, ecx
    ret
.Lwf_arg:
    mov eax, -1
    ret
FSIZE asmzip_writer_fail

GLBL asmzip_writer_size
# -----| get writer state size in bytes
DEF asmzip_writer_size
    mov eax, W_SIZE
    ret
FSIZE asmzip_writer_size

GLBL asmzip_writer_init
# -----| initialise writer state
DEF asmzip_writer_init
    mov eax, dword ptr [esp + 4]
    test eax, eax
    jz .Lwi_arg_nopop
    mov ecx, dword ptr [esp + 8]
    test ecx, ecx
    jz .Lwi_arg_nopop
    cmp dword ptr [ecx + IO_WRITE], 0
    je .Lwi_arg_nopop
    ENTER 32
    mov ebx, dword ptr [ebp + 8]
    mov esi, dword ptr [ebp + 12]
    mov dword ptr [ebp - 16], 9
    mov dword ptr [ebp - 20], 0
    mov dword ptr [ebp - 24], 8
    mov edx, dword ptr [ebp + 16]
    test edx, edx
    jz .Lwi_defaults
    cmp dword ptr [edx + EO_STRUCT], 8
    jne .Lwi_arg
    movzx eax, byte ptr [edx + WO_DEFMETHOD]
    cmp eax, 8
    je .Lwi_m_ok
    test eax, eax
    jnz .Lwi_arg
.Lwi_m_ok:
    mov dword ptr [ebp - 24], eax
    movzx eax, byte ptr [edx + WO_LEVEL]
    test eax, eax
    jz .Lwi_l_ok
    cmp eax, 9
    ja .Lwi_arg
    mov dword ptr [ebp - 16], eax
.Lwi_l_ok:
    movzx eax, byte ptr [edx + WO_ZIP64]
    cmp eax, 2
    ja .Lwi_arg
    mov dword ptr [ebp - 20], eax
.Lwi_defaults:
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
    LEAVE
.Lwi_arg:
    mov eax, -1
    LEAVE
.Lwi_arg_nopop:
    mov eax, -1
    ret
FSIZE asmzip_writer_init

# -----| entry_begin locals (offset from ebp-16)
.equ EB_LH,      55
.equ EB_METHOD,  60
.equ EB_LEVEL,   64
.equ EB_TIME,    68
.equ EB_DATE,    72
.equ EB_ATTR,    76
.equ EB_FLAGS,   80
.equ EB_OUTLO,   84
.equ EB_OUTHI,   88
.equ EB_REC,     92
.equ EB_ISDIR,   96
.equ EB_ZIP64,   100
.equ EB_NEWLO,   104
.equ EB_NEWHI,   108

GLBL asmzip_entry_begin
# -----| start a new entry
DEF asmzip_entry_begin
    ENTER 128
    mov ebx, dword ptr [ebp + 8]
    test ebx, ebx
    jz .Leb_arg
    mov esi, dword ptr [ebp + 12]
    mov edi, dword ptr [ebp + 16]
    mov eax, dword ptr [ebx + W_STATE]
    test eax, eax
    jz .Leb_ready
    js .Leb_ret
    jmp .Leb_state
.Leb_ready:
    test esi, esi
    jz .Leb_arg
    test edi, edi
    jz .Leb_arg
    cmp edi, 4096
    ja .Leb_arg
    push edi
    push esi
    XCALL asmzip_utf8_valid
    add esp, 8
    test eax, eax
    jz .Leb_path
    push edi
    push esi
    XCALL asmzip_path_ok
    add esp, 8
    test eax, eax
    jz .Leb_path
    cmp dword ptr [ebx + W_ENTRY_COUNT + 4], 0
    jne .Leb_limit
    cmp dword ptr [ebx + W_ENTRY_COUNT], 65535
    jae .Leb_limit
    # parsed options
    movzx eax, byte ptr [ebx + W_DEFAULT_METHOD]
    mov dword ptr [ebp - 16 - EB_METHOD], eax
    movzx eax, byte ptr [ebx + W_LEVEL]
    mov dword ptr [ebp - 16 - EB_LEVEL], eax
    mov dword ptr [ebp - 16 - EB_TIME], 0
    mov dword ptr [ebp - 16 - EB_DATE], 0x21
    mov dword ptr [ebp - 16 - EB_ATTR], 0
    mov dword ptr [ebp - 16 - EB_FLAGS], 0
    mov edx, dword ptr [ebp + 20]
    test edx, edx
    jz .Leb_opts_done
    cmp dword ptr [edx + EO_STRUCT], 24
    jne .Leb_arg
    movzx eax, byte ptr [edx + EO_METHOD]
    test eax, eax
    jz .Leb_om_ok
    cmp eax, 8
    jne .Leb_arg
    mov dword ptr [ebp - 16 - EB_METHOD], eax
.Leb_om_ok:
    movzx eax, byte ptr [edx + EO_LEVEL]
    test eax, eax
    jz .Leb_ol_ok
    cmp eax, 9
    ja .Leb_arg
    mov dword ptr [ebp - 16 - EB_LEVEL], eax
.Leb_ol_ok:
    mov eax, dword ptr [edx + EO_DOS_TIME]
    mov dword ptr [ebp - 16 - EB_TIME], eax
    mov eax, dword ptr [edx + EO_DOS_DATE]
    mov dword ptr [ebp - 16 - EB_DATE], eax
    mov eax, dword ptr [edx + EO_EXTATTR]
    mov dword ptr [ebp - 16 - EB_ATTR], eax
    mov eax, dword ptr [edx + EO_FLAGS]
    mov ecx, eax
    and ecx, 0xFFFFFFFC
    jnz .Leb_arg
    mov dword ptr [ebp - 16 - EB_FLAGS], eax
.Leb_opts_done:
    cmp dword ptr [ebp - 16 - EB_DATE], 0
    jne .Leb_date_ok
    mov dword ptr [ebp - 16 - EB_DATE], 0x21
.Leb_date_ok:
    # directory detection
    mov dword ptr [ebp - 16 - EB_ISDIR], 0
    mov eax, dword ptr [ebp + 16]
    dec eax
    movzx eax, byte ptr [esi + eax]
    cmp eax, '/'
    jne .Leb_not_slash
    mov dword ptr [ebp - 16 - EB_ISDIR], 1
    jmp .Leb_dir_done
.Leb_not_slash:
    test dword ptr [ebp - 16 - EB_FLAGS], 1
    jnz .Leb_arg
.Leb_dir_done:
    cmp dword ptr [ebp - 16 - EB_ISDIR], 0
    je .Leb_not_dir
    mov dword ptr [ebp - 16 - EB_METHOD], 0
.Leb_not_dir:
    test dword ptr [ebp - 16 - EB_FLAGS], 2
    jz .Leb_method_done
    mov dword ptr [ebp - 16 - EB_METHOD], 0
.Leb_method_done:
    # external attributes
    mov eax, dword ptr [ebp - 16 - EB_ATTR]
    test eax, eax
    jz .Leb_attr_default
    mov ecx, eax
    shr ecx, 16
    and ecx, 0xF000
    cmp ecx, 0xA000
    je .Leb_symlink
    jmp .Leb_attr_ok
.Leb_attr_default:
    mov eax, 0x81A40000
    cmp dword ptr [ebp - 16 - EB_ISDIR], 0
    je .Leb_attr_set
    mov eax, 0x41ED0010
.Leb_attr_set:
    mov dword ptr [ebp - 16 - EB_ATTR], eax
.Leb_attr_ok:
    # zip64 decision
    xor eax, eax
    cmp dword ptr [ebx + W_ZIP64_MODE], 1
    sete al
    mov dword ptr [ebp - 16 - EB_ZIP64], eax
    mov eax, dword ptr [ebx + W_OUT_POS]
    mov dword ptr [ebp - 16 - EB_OUTLO], eax
    mov eax, dword ptr [ebx + W_OUT_POS + 4]
    mov dword ptr [ebp - 16 - EB_OUTHI], eax
    cmp dword ptr [ebp - 16 - EB_ZIP64], 0
    jne .Leb_local_ok
    cmp dword ptr [ebp - 16 - EB_OUTHI], 0
    jne .Leb_limit
.Leb_local_ok:
    mov eax, dword ptr [ebx + W_NAME_USED]
    mov edx, dword ptr [ebx + W_NAME_USED + 4]
    mov ecx, dword ptr [ebp + 16]
    add eax, ecx
    adc edx, 0
    jc .Leb_limit
    test edx, edx
    jnz .Leb_limit
    cmp eax, 262144
    ja .Leb_limit
    mov dword ptr [ebp - 16 - EB_NEWLO], eax
    mov dword ptr [ebp - 16 - EB_NEWHI], edx
    # record pointer
    mov eax, dword ptr [ebx + W_ENTRY_COUNT]
    imul eax, eax, REC_SIZE
    lea eax, [ebx + eax + W_RECS]
    mov dword ptr [ebp - 16 - EB_REC], eax
    # current entry fields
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
    # flags
    mov eax, 0x0800
    cmp byte ptr [ebx + W_DESCRIPTOR], 0
    je .Leb_no_desc
    or eax, 8
.Leb_no_desc:
    mov word ptr [ebx + W_ENTRY_FLAGS], ax
    # fill record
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
    # copy name into the arena
    mov eax, dword ptr [ebx + W_NAME_USED]
    lea edi, [ebx + eax + W_NAMES]
    mov esi, dword ptr [ebp + 12]
    mov ecx, dword ptr [ebp + 16]
    rep movsb
    mov eax, dword ptr [ebp - 16 - EB_NEWLO]
    mov dword ptr [ebx + W_NAME_USED], eax
    mov eax, dword ptr [ebp - 16 - EB_NEWHI]
    mov dword ptr [ebx + W_NAME_USED + 4], eax
    # local file header
    lea edi, [ebp - 16 - EB_LH]
    mov dword ptr [edi], 0x04034b50
    mov eax, 20
    cmp dword ptr [ebp - 16 - EB_ZIP64], 0
    je .Leb_ver_done
    mov eax, 45
.Leb_ver_done:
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
    je .Leb_sz32
    mov eax, 0xFFFFFFFF
.Leb_sz32:
    mov dword ptr [edi + 18], eax
    mov dword ptr [edi + 22], eax
    xor ecx, ecx
    cmp dword ptr [ebp - 16 - EB_ZIP64], 0
    je .Leb_ex_done
    mov ecx, 20
.Leb_ex_done:
    shl ecx, 16
    mov eax, dword ptr [ebp + 16]
    and eax, 0xFFFF
    or ecx, eax
    mov dword ptr [edi + 26], ecx
    cmp dword ptr [ebp - 16 - EB_ZIP64], 0
    je .Leb_no_extra
    mov dword ptr [edi + 30], 0x00100001
    mov dword ptr [edi + 34], 0
    mov dword ptr [edi + 38], 0
    mov dword ptr [edi + 42], 0
    mov dword ptr [edi + 46], 0
.Leb_no_extra:
    push 30
    lea eax, [ebp - 16 - EB_LH]
    push eax
    push ebx
    XCALL w_write
    add esp, 12
    test eax, eax
    jnz .Leb_ret
    push dword ptr [ebp + 16]
    push dword ptr [ebp + 12]
    push ebx
    XCALL w_write
    add esp, 12
    test eax, eax
    jnz .Leb_ret
    cmp dword ptr [ebp - 16 - EB_ZIP64], 0
    je .Leb_no_extra_write
    push 20
    lea eax, [ebp - 16 - EB_LH + 30]
    push eax
    push ebx
    XCALL w_write
    add esp, 12
    test eax, eax
    jnz .Leb_ret
.Leb_no_extra_write:
    cmp dword ptr [ebp - 16 - EB_METHOD], 8
    jne .Leb_no_deflate
    push 2
    push dword ptr [ebp - 16 - EB_LEVEL]
    push ebx
    XCALL asmgz_deflate_init_format
    add esp, 12
    test eax, eax
    jnz .Leb_def_err
.Leb_no_deflate:
    mov dword ptr [ebx + W_STATE], 1
    xor eax, eax
    jmp .Leb_ret
.Leb_def_err:
    mov dword ptr [ebx + W_STATE], -13
    mov eax, -13
    jmp .Leb_ret
.Leb_state:
    mov eax, -12
    jmp .Leb_ret
.Leb_arg:
    mov eax, -1
    jmp .Leb_ret
.Leb_path:
    mov eax, -8
    jmp .Leb_ret
.Leb_symlink:
    mov eax, -9
    jmp .Leb_ret
.Leb_limit:
    mov eax, -7
.Leb_ret:
    LEAVE
FSIZE asmzip_entry_begin

# -----| entry_write locals
.equ EW_NEXTIN,   0
.equ EW_AVAILIN,  4
.equ EW_NEXTOUT,  8
.equ EW_AVAILOUT, 12
.equ EW_DATA,     16
.equ EW_LEN,      20
.equ EW_RET,      24

GLBL asmzip_entry_write
# -----| write data to the current entry
DEF asmzip_entry_write
    ENTER 32
    mov ebx, dword ptr [ebp + 8]
    test ebx, ebx
    jz .Lew_arg
    mov eax, dword ptr [ebx + W_STATE]
    cmp eax, 1
    je .Lew_ready
    test eax, eax
    js .Lew_ret
    jmp .Lew_state
.Lew_ready:
    mov eax, dword ptr [ebp + 16]
    test eax, eax
    jz .Lew_ok
    mov eax, dword ptr [ebp + 12]
    test eax, eax
    jz .Lew_arg
    cmp byte ptr [ebx + W_IS_DIR], 0
    jne .Lew_arg
    mov eax, dword ptr [ebp + 12]
    mov dword ptr [ebp - 16 - EW_DATA], eax
    mov eax, dword ptr [ebp + 16]
    mov dword ptr [ebp - 16 - EW_LEN], eax
    cmp dword ptr [ebx + W_METHOD], 0
    jne .Lew_deflate
    # stored
    mov eax, dword ptr [ebx + W_UNCOMP_SIZE]
    mov edx, dword ptr [ebx + W_UNCOMP_SIZE + 4]
    mov ecx, dword ptr [ebp - 16 - EW_LEN]
    add eax, ecx
    adc edx, 0
    jc .Lew_limit
    cmp byte ptr [ebx + W_CUR_ZIP64], 0
    jne .Lew_store_sz_ok
    test edx, edx
    jnz .Lew_limit
.Lew_store_sz_ok:
    push dword ptr [ebp - 16 - EW_LEN]
    push dword ptr [ebp - 16 - EW_DATA]
    push ebx
    XCALL w_write
    add esp, 12
    test eax, eax
    jnz .Lew_ret
    mov eax, dword ptr [ebx + W_CRC]
    push dword ptr [ebp - 16 - EW_LEN]
    push dword ptr [ebp - 16 - EW_DATA]
    push eax
    XCALL asmgz_crc32_update
    add esp, 12
    mov dword ptr [ebx + W_CRC], eax
    mov eax, dword ptr [ebp - 16 - EW_LEN]
    add dword ptr [ebx + W_COMP_SIZE], eax
    adc dword ptr [ebx + W_COMP_SIZE + 4], 0
    add dword ptr [ebx + W_UNCOMP_SIZE], eax
    adc dword ptr [ebx + W_UNCOMP_SIZE + 4], 0
    jmp .Lew_ok
.Lew_deflate:
    mov eax, dword ptr [ebp - 16 - EW_DATA]
    mov dword ptr [ebp - 16 - EW_NEXTIN], eax
    mov eax, dword ptr [ebp - 16 - EW_LEN]
    mov dword ptr [ebp - 16 - EW_AVAILIN], eax
    mov dword ptr [ebp - 16 - EW_RET], 3
.Lew_dloop:
    cmp dword ptr [ebp - 16 - EW_RET], 3
    je .Lew_dcall
    cmp dword ptr [ebp - 16 - EW_AVAILIN], 0
    je .Lew_dloop_done
.Lew_dcall:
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
    XCALL asmgz_deflate
    add esp, 24
    mov dword ptr [ebp - 16 - EW_RET], eax
    test eax, eax
    js .Lew_def_err
    mov edx, IO_CHUNK
    sub edx, dword ptr [ebp - 16 - EW_AVAILOUT]
    jz .Lew_dloop
    add dword ptr [ebx + W_COMP_SIZE], edx
    adc dword ptr [ebx + W_COMP_SIZE + 4], 0
    cmp byte ptr [ebx + W_CUR_ZIP64], 0
    jne .Lew_comp_ok
    cmp dword ptr [ebx + W_COMP_SIZE + 4], 0
    jne .Lew_limit
.Lew_comp_ok:
    push edx
    lea eax, [ebx + W_OUTBUF]
    push eax
    push ebx
    XCALL w_write
    add esp, 12
    test eax, eax
    jnz .Lew_ret
    jmp .Lew_dloop
.Lew_def_err:
    mov dword ptr [ebx + W_STATE], -13
    mov eax, -13
    jmp .Lew_ret
.Lew_dloop_done:
    mov eax, dword ptr [ebx + W_CRC]
    push dword ptr [ebp - 16 - EW_LEN]
    push dword ptr [ebp - 16 - EW_DATA]
    push eax
    XCALL asmgz_crc32_update
    add esp, 12
    mov dword ptr [ebx + W_CRC], eax
    mov eax, dword ptr [ebp - 16 - EW_LEN]
    add dword ptr [ebx + W_UNCOMP_SIZE], eax
    adc dword ptr [ebx + W_UNCOMP_SIZE + 4], 0
    jc .Lew_limit
    cmp byte ptr [ebx + W_CUR_ZIP64], 0
    jne .Lew_ok
    cmp dword ptr [ebx + W_UNCOMP_SIZE + 4], 0
    jne .Lew_limit
.Lew_ok:
    xor eax, eax
    jmp .Lew_ret
.Lew_state:
    mov eax, -12
    jmp .Lew_ret
.Lew_arg:
    mov eax, -1
    jmp .Lew_ret
.Lew_limit:
    mov dword ptr [ebx + W_STATE], -7
    mov eax, -7
.Lew_ret:
    LEAVE
FSIZE asmzip_entry_write

# -----| entry_end locals
.equ EE_NEXTIN,   0
.equ EE_AVAILIN,  4
.equ EE_NEXTOUT,  8
.equ EE_AVAILOUT, 12
.equ EE_SAVEPOS,  20
.equ EE_STATUS,   28
.equ EE_DBUF,     55
.equ EE_PBUF,     71

GLBL asmzip_entry_end
# -----| end the current entry
DEF asmzip_entry_end
    ENTER 96
    mov ebx, dword ptr [ebp + 8]
    test ebx, ebx
    jz .Lee_arg
    mov eax, dword ptr [ebx + W_STATE]
    cmp eax, 1
    je .Lee_ready
    test eax, eax
    js .Lee_ret
    jmp .Lee_state
.Lee_ready:
    cmp dword ptr [ebx + W_METHOD], 8
    jne .Lee_after_deflate
    mov dword ptr [ebp - 16 - EE_NEXTIN], 0
    mov dword ptr [ebp - 16 - EE_AVAILIN], 0
.Lee_floop:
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
    XCALL asmgz_deflate
    add esp, 24
    mov dword ptr [ebp - 16 - EE_STATUS], eax
    test eax, eax
    js .Lee_deferr
    mov edx, IO_CHUNK
    sub edx, dword ptr [ebp - 16 - EE_AVAILOUT]
    jz .Lee_fno_out
    add dword ptr [ebx + W_COMP_SIZE], edx
    adc dword ptr [ebx + W_COMP_SIZE + 4], 0
    cmp byte ptr [ebx + W_CUR_ZIP64], 0
    jne .Lee_comp_ok
    cmp dword ptr [ebx + W_COMP_SIZE + 4], 0
    jne .Lee_limit
.Lee_comp_ok:
    push edx
    lea eax, [ebx + W_OUTBUF]
    push eax
    push ebx
    XCALL w_write
    add esp, 12
    test eax, eax
    jnz .Lee_ret
.Lee_fno_out:
    cmp dword ptr [ebp - 16 - EE_STATUS], 1
    je .Lee_after_deflate
    cmp dword ptr [ebp - 16 - EE_STATUS], 2
    je .Lee_deferr
    jmp .Lee_floop
.Lee_deferr:
    mov dword ptr [ebx + W_STATE], -13
    mov eax, -13
    jmp .Lee_ret
.Lee_after_deflate:
    cmp byte ptr [ebx + W_PATCH], 0
    je .Lee_descriptor
    mov eax, dword ptr [ebx + W_OUT_POS]
    mov dword ptr [ebp - 16 - EE_SAVEPOS], eax
    mov eax, dword ptr [ebx + W_OUT_POS + 4]
    mov dword ptr [ebp - 16 - EE_SAVEPOS + 4], eax
    # seek local header crc offset
    mov eax, dword ptr [ebx + W_LOCAL_OFFSET]
    mov edx, dword ptr [ebx + W_LOCAL_OFFSET + 4]
    add eax, 14
    adc edx, 0
    push edx
    push eax
    push ebx
    XCALL w_seek
    add esp, 12
    test eax, eax
    jnz .Lee_ret
    mov eax, dword ptr [ebx + W_CRC]
    mov dword ptr [ebp - 16 - EE_PBUF], eax
    cmp byte ptr [ebx + W_CUR_ZIP64], 0
    jne .Lee_patch_z64
    mov eax, dword ptr [ebx + W_COMP_SIZE]
    mov dword ptr [ebp - 16 - EE_PBUF + 4], eax
    mov eax, dword ptr [ebx + W_UNCOMP_SIZE]
    mov dword ptr [ebp - 16 - EE_PBUF + 8], eax
    mov edx, 12
    jmp .Lee_patch_write
.Lee_patch_z64:
    mov dword ptr [ebp - 16 - EE_PBUF + 4], 0xFFFFFFFF
    mov dword ptr [ebp - 16 - EE_PBUF + 8], 0xFFFFFFFF
    push 12
    lea eax, [ebp - 16 - EE_PBUF]
    push eax
    push ebx
    XCALL w_write
    add esp, 12
    test eax, eax
    jnz .Lee_ret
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
    XCALL w_seek
    add esp, 12
    test eax, eax
    jnz .Lee_ret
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
    XCALL w_write
    add esp, 12
    test eax, eax
    jnz .Lee_ret
    jmp .Lee_patch_restore
.Lee_patch_write:
    push edx
    lea eax, [ebp - 16 - EE_PBUF]
    push eax
    push ebx
    XCALL w_write
    add esp, 12
    test eax, eax
    jnz .Lee_ret
.Lee_patch_restore:
    push dword ptr [ebp - 16 - EE_SAVEPOS + 4]
    push dword ptr [ebp - 16 - EE_SAVEPOS]
    push ebx
    XCALL w_seek
    add esp, 12
    test eax, eax
    jnz .Lee_ret
    mov eax, dword ptr [ebp - 16 - EE_SAVEPOS]
    mov dword ptr [ebx + W_OUT_POS], eax
    mov eax, dword ptr [ebp - 16 - EE_SAVEPOS + 4]
    mov dword ptr [ebx + W_OUT_POS + 4], eax
    jmp .Lee_trailer_done
.Lee_descriptor:
    mov dword ptr [ebp - 16 - EE_DBUF], 0x08074b50
    mov eax, dword ptr [ebx + W_CRC]
    mov dword ptr [ebp - 16 - EE_DBUF + 4], eax
    cmp byte ptr [ebx + W_CUR_ZIP64], 0
    jne .Lee_desc_z64
    mov eax, dword ptr [ebx + W_COMP_SIZE]
    mov dword ptr [ebp - 16 - EE_DBUF + 8], eax
    mov eax, dword ptr [ebx + W_UNCOMP_SIZE]
    mov dword ptr [ebp - 16 - EE_DBUF + 12], eax
    mov edx, 16
    jmp .Lee_desc_write
.Lee_desc_z64:
    mov eax, dword ptr [ebx + W_COMP_SIZE]
    mov dword ptr [ebp - 16 - EE_DBUF + 8], eax
    mov eax, dword ptr [ebx + W_COMP_SIZE + 4]
    mov dword ptr [ebp - 16 - EE_DBUF + 12], eax
    mov eax, dword ptr [ebx + W_UNCOMP_SIZE]
    mov dword ptr [ebp - 16 - EE_DBUF + 16], eax
    mov eax, dword ptr [ebx + W_UNCOMP_SIZE + 4]
    mov dword ptr [ebp - 16 - EE_DBUF + 20], eax
    mov edx, 24
.Lee_desc_write:
    push edx
    lea eax, [ebp - 16 - EE_DBUF]
    push eax
    push ebx
    XCALL w_write
    add esp, 12
    test eax, eax
    jnz .Lee_ret
.Lee_trailer_done:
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
    jmp .Lee_ret
.Lee_arg:
    mov eax, -1
    jmp .Lee_ret
.Lee_state:
    mov eax, -12
    jmp .Lee_ret
.Lee_limit:
    mov dword ptr [ebx + W_STATE], -7
    mov eax, -7
.Lee_ret:
    LEAVE
FSIZE asmzip_entry_end

# -----| writer_done locals
.equ WD_CDH,     61
.equ WD_Z64X,    103
.equ WD_EOCD64,  167
.equ WD_LOC,     195
.equ WD_EOCD,    225
.equ WD_REC,     240
.equ WD_NAME,    244
.equ WD_NAMELEN, 248
.equ WD_ISZ64,   252
.equ WD_CDSZLO,  256
.equ WD_CDSZHI,  260
.equ WD_POSLO,   264
.equ WD_POSHI,   268

GLBL asmzip_writer_done
# -----| finish the archive and write the central directory
DEF asmzip_writer_done
    ENTER 288
    mov ebx, dword ptr [ebp + 8]
    test ebx, ebx
    jz .Lwd_arg
    mov eax, dword ptr [ebx + W_STATE]
    test eax, eax
    jz .Lwd_ready
    js .Lwd_ret
    jmp .Lwd_state
.Lwd_ready:
    # NEVER: reject before writing the central directory
    cmp dword ptr [ebx + W_ZIP64_MODE], 2
    jne .Lwd_cd_start
    cmp dword ptr [ebx + W_ENTRY_COUNT + 4], 0
    jne .Lwd_limit
    cmp dword ptr [ebx + W_ENTRY_COUNT], 65535
    jae .Lwd_limit
    cmp dword ptr [ebx + W_OUT_POS + 4], 0
    jne .Lwd_limit
.Lwd_cd_start:
    mov eax, dword ptr [ebx + W_OUT_POS]
    mov dword ptr [ebx + W_CD_OFFSET], eax
    mov eax, dword ptr [ebx + W_OUT_POS + 4]
    mov dword ptr [ebx + W_CD_OFFSET + 4], eax
    xor esi, esi
.Lwd_cd_loop:
    cmp esi, dword ptr [ebx + W_ENTRY_COUNT]
    jae .Lwd_cd_done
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
    # central directory header
    lea edi, [ebp - 16 - WD_CDH]
    mov dword ptr [edi], 0x02014b50
    mov eax, 0x031E
    mov ecx, 20
    cmp dword ptr [ebp - 16 - WD_ISZ64], 0
    je .Lwd_made_ok
    mov eax, 0x032D
    mov ecx, 45
.Lwd_made_ok:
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
    jne .Lwd_cd_z64
    mov eax, dword ptr [edx + REC_COMP]
    mov dword ptr [edi + 20], eax
    mov eax, dword ptr [edx + REC_UNCOMP]
    mov dword ptr [edi + 24], eax
    cmp dword ptr [edx + REC_LOCAL + 4], 0
    jne .Lwd_cd_offset_bad
    mov eax, dword ptr [edx + REC_LOCAL]
    mov dword ptr [edi + 42], eax
    xor eax, eax
    jmp .Lwd_cd_sizes_done
.Lwd_cd_z64:
    mov dword ptr [edi + 20], 0xFFFFFFFF
    mov dword ptr [edi + 24], 0xFFFFFFFF
    mov dword ptr [edi + 42], 0xFFFFFFFF
    mov eax, 28
    jmp .Lwd_cd_sizes_done
.Lwd_cd_offset_bad:
    mov dword ptr [ebx + W_STATE], -7
    mov eax, -7
    jmp .Lwd_ret
.Lwd_cd_sizes_done:
    shl eax, 16
    mov ecx, dword ptr [ebp - 16 - WD_NAMELEN]
    and ecx, 0xFFFF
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
    XCALL w_write
    add esp, 12
    test eax, eax
    jnz .Lwd_ret
    push dword ptr [ebp - 16 - WD_NAMELEN]
    push dword ptr [ebp - 16 - WD_NAME]
    push ebx
    XCALL w_write
    add esp, 12
    test eax, eax
    jnz .Lwd_ret
    cmp dword ptr [ebp - 16 - WD_ISZ64], 0
    je .Lwd_cd_next
    lea edi, [ebp - 16 - WD_Z64X]
    mov dword ptr [edi], 0x00180001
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
    XCALL w_write
    add esp, 12
    test eax, eax
    jnz .Lwd_ret
.Lwd_cd_next:
    inc esi
    jmp .Lwd_cd_loop
.Lwd_cd_done:
    # decide on ZIP64 end records
    cmp dword ptr [ebx + W_ZIP64_MODE], 1
    je .Lwd_use_z64
    cmp byte ptr [ebx + W_ZIP64_ANY], 0
    jne .Lwd_use_z64
    cmp dword ptr [ebx + W_ENTRY_COUNT + 4], 0
    jne .Lwd_use_z64
    cmp dword ptr [ebx + W_ENTRY_COUNT], 65535
    jae .Lwd_use_z64
    cmp dword ptr [ebx + W_CD_OFFSET + 4], 0
    jne .Lwd_use_z64
    mov eax, dword ptr [ebx + W_OUT_POS]
    mov edx, dword ptr [ebx + W_OUT_POS + 4]
    sub eax, dword ptr [ebx + W_CD_OFFSET]
    sbb edx, dword ptr [ebx + W_CD_OFFSET + 4]
    test edx, edx
    jnz .Lwd_use_z64
    jmp .Lwd_eocd_classic
.Lwd_use_z64:
    cmp dword ptr [ebx + W_ZIP64_MODE], 2
    je .Lwd_limit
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
    # ZIP64 end of central directory record
    lea edi, [ebp - 16 - WD_EOCD64]
    mov dword ptr [edi], 0x06064b50
    mov dword ptr [edi + 4], 44
    mov dword ptr [edi + 8], 0
    mov dword ptr [edi + 12], 0x002D032D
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
    XCALL w_write
    add esp, 12
    test eax, eax
    jnz .Lwd_ret
    # ZIP64 end of central directory locator
    lea edi, [ebp - 16 - WD_LOC]
    mov dword ptr [edi], 0x07064b50
    mov dword ptr [edi + 4], 0
    mov eax, dword ptr [ebp - 16 - WD_POSLO]
    mov dword ptr [edi + 8], eax
    mov eax, dword ptr [ebp - 16 - WD_POSHI]
    mov dword ptr [edi + 12], eax
    mov dword ptr [edi + 16], 1
    push 20
    push edi
    push ebx
    XCALL w_write
    add esp, 12
    test eax, eax
    jnz .Lwd_ret
    # classic EOCD with ZIP64 markers
    lea edi, [ebp - 16 - WD_EOCD]
    mov dword ptr [edi], 0x06054b50
    mov dword ptr [edi + 4], 0
    mov dword ptr [edi + 8], 0xFFFFFFFF
    mov dword ptr [edi + 12], 0xFFFFFFFF
    mov dword ptr [edi + 16], 0xFFFFFFFF
    mov word ptr [edi + 20], 0
    push 22
    push edi
    push ebx
    XCALL w_write
    add esp, 12
    test eax, eax
    jnz .Lwd_ret
    jmp .Lwd_finish
.Lwd_eocd_classic:
    lea edi, [ebp - 16 - WD_EOCD]
    mov dword ptr [edi], 0x06054b50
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
    XCALL w_write
    add esp, 12
    test eax, eax
    jnz .Lwd_ret
.Lwd_finish:
    mov dword ptr [ebx + W_STATE], 2
    xor eax, eax
    jmp .Lwd_ret
.Lwd_arg:
    mov eax, -1
    jmp .Lwd_ret
.Lwd_state:
    mov eax, -12
    jmp .Lwd_ret
.Lwd_limit:
    mov dword ptr [ebx + W_STATE], -7
    mov eax, -7
.Lwd_ret:
    LEAVE
FSIZE asmzip_writer_done
