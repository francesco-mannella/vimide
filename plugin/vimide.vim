" =================================================================================================
" File:        vimide.vim
" Description: Converts Vim into a lightweight Python IDE
" Author:      Francesco Mannella <francesco.mannella@gmail.com> 
" Licence:     Vim licence
" Website:     https://github.com/francesco-mannella/vimide
" Version:     0.0.1
" Dependencies: tagbar.vim, youcompleteme, ctags
"
" Note: This script sets up Vim as an IDE with four windows, which include a tagbar, an editing window,
"       and a file explorer. It provides functionality for finding occurrences of words, resetting the 
"       IDE layout, opening files under the cursor, and more.
" 
" Interface:
" --------------------------------------------------------------------
" |                |                      |                          |
" |    Tagbar      |      Editor          |           Files          |
" |                |                      |                          |
" --------------------------------------------------------------------
"
" Tagbar:
" - Double-click with mouse: Move to function/class/method definition
" - Keyboard <return>: Move to function/class/method definition
"
" Normal mode shortcuts:
" ,cp -> Open or reset IDE for Python visualization
" ,cf -> Find occurrences of the word under cursor and display list in the editing window (grep-style)
" ,cg -> Move to the file containing the selected occurrence in the find list window
" ,cr -> Replace modified lines in the corresponding file from the find list
" ,cu -> Update the file lists
" 
" -------------------------------------------------------------------------------------------------
scriptencoding utf-8

" Location of tags file
let g:tags=trim(system("mktemp"))

" g:vimide_mode: 'silent' (no output), 'debug' (file only), 'verbose' (file + Vim command line)
let g:vimide_mode = get(g:, 'vimide_mode', 'silent')
let g:vimide_log = '/tmp/vimide_debug.log'
call writefile(['=== vimide session ' . strftime('%Y-%m-%d %H:%M:%S') . ' ==='], g:vimide_log, 'a')

function! s:log(level, msg)
    if g:vimide_mode ==# 'silent'
        return
    endif
    let l:line = strftime('%H:%M:%S') . ' [' . a:level . '] ' . a:msg
    call writefile([l:line], g:vimide_log, 'a')
    if g:vimide_mode ==# 'verbose' && (a:level ==# 'ERROR' || a:level ==# 'WARN')
        echohl WarningMsg | echom l:line | echohl None
    endif
endfunction
" Case-insensitive search
set noci 
" Avoid 'object::object' tokens
set iskeyword-=: 

" Working directory when Vim is opened
let g:cwd = ""
let g:netrw_chgwin=2 

" GetCurrDir: Returns the current working directory
function! GetCurrDir()
    return getcwd()
endfunction

" ResetCtags: Reset the ctags database
" Description: Executes ctags over all subdirectories to rebuild the tag database
function! ResetCtags()
    let l:redir = g:vimide_mode ==# 'silent' ? ' 2>/dev/null' : ' 2>>'.g:vimide_log
    execute "silent !ctags -R --c-types=+l --python-kinds=-i --sort=yes --fields=+imatS --extra=+q --exclude=node_modules --exclude=.git --exclude=docs -f ".g:tags." ." . l:redir
    if v:shell_error
        call s:log('ERROR', 'ctags failed with exit code ' . v:shell_error)
    endif
endfunction

" GotoMainWindow: Go to the source window
" Description: Positions the pointer in the central (editing) window
function! GotoMainWindow()
    wincmd t
    wincmd l
endfunction

" LeftTagbarToggle: Open the tagbar on the left
" Description: Calls TagbarToggle and then rearranges the windows layout
function! LeftTagbarToggle() 
    let w:jumpbacktohere = 1
    :TagbarToggle
    wincmd J
    wincmd k
    wincmd L
    wincmd R

    " Jump back to the original window"
    for window in range(1, winnr('$'))
        execute window . 'wincmd w'
        if exists('w:jumpbacktohere')
            unlet w:jumpbacktohere
            break
        endif
    endfor  
endfunction

" OpenFileUnderCursor: Open the file under cursor
" Description: Changes the directory and opens the file under cursor
function! OpenFileUnderCursor(nr) 
    execute ':cd '.fnameescape(g:cwd) 
    " <cfile> stops at spaces: prefer the whole line when it names a file
    let mycurf=trim(getline('.'))
    if !filereadable(mycurf) && !isdirectory(mycurf)
        let mycurf=expand("<cfile>")
    endif
    for window in range(1, winnr('$'))
        execute window . 'wincmd w'
        if window == a:nr
            break
        endif
    endfor
    execute ':cd '.fnameescape(g:cwd) 
    execute ':e '.fnameescape(mycurf)
endfunction

" =================================================================================================

let g:separator = '°'
let g:replacebuffer = -1

" FindOccurrence: Find occurrences of a pattern
" Description: Searches for occurrences of the specified pattern in source files, displaying results in a temporary buffer
function! FindOccurrence(atom)
    try
        call GotoMainWindow()
        let g:replacebuffer = bufnr(bufname('%'))

        :silent !rm -fr /tmp/replace
        :e! /tmp/replace
        :1,$d

        let findstring = 'silent r! find '.shellescape(g:cwd.'/', 1).' -print0 | grep -z "\.\(cpp\|h\|hpp\|py\|tex\)$"'
        let findstring .= '| xargs -0 grep -HnZ "\<'.a:atom.'\>" | '
        let findstring .= 'sed -e"s/^\(.*\/\([^\/]\+\)\)\x00\([0-9]\+\):\(.*\)/\2'.g:separator.'\3'.g:separator.'\4'.g:separator.'\1/"'

        execute findstring
        if v:shell_error
            call s:log('WARN', 'find/grep for "' . a:atom . '" exited with code ' . v:shell_error)
        endif
    catch
        call s:log('ERROR', v:exception . ' at ' . v:throwpoint)
        echohl ErrorMsg | echom 'vimide: ' . v:exception | echohl None
    endtry
endfunction

" Replace: Replace modified lines in corresponding files
" Description: If a replacement list is displayed, commits changes to corresponding files
function! Replace()
    try
        call GotoMainWindow()
        if expand('%:p') ==# '/tmp/replace'
            wa
            let lines = readfile('/tmp/replace')
            for line in lines
                if match(line,'^\s*$') == -1
                    let replist = split(line,g:separator)
                    let remotelines = readfile(replist[3])
                    let remotelines[replist[1]-1] = replist[2]
                    echo remotelines[replist[1]-1]
                    set autoread
                    call writefile(remotelines, replist[3])
                endif
            endfor
            call input("Press Enter to return to buffer")
            execute ":b".g:replacebuffer
            :e!
            :silent !rm -fr /tmp/replace
        endif
    catch
        call s:log('ERROR', v:exception . ' at ' . v:throwpoint)
        echohl ErrorMsg | echom 'vimide: ' . v:exception | echohl None
    endtry
endfunction

" FindUnderCursor: Find occurrences of the word under cursor
" Description: Finds and lists all occurrences of the word under the cursor in the source files
function! FindUnderCursor()
    let atom = expand('<cword>')
    call FindOccurrence(atom)
endfunction

" GotoUnderCursor: Go to the occurrence under cursor
" Description: Navigates to the file and line number of the occurrence under cursor in the find list
function! GotoUnderCursor()
    let line = getline('.')
    let test_string = g:separator.'\([0-9]\+\)'.g:separator
    echo test_string 

    if line =~ test_string
        let replist = split(line,g:separator)
        let path =  replist[3]
        let num =  replist[1]
        execute ':cd '.fnameescape(g:cwd) 
        execute ':e '.fnameescape(path)
        execute ':'.num
    endif 
endfunction

" =================================================================================================

" FormatIDE: Adjust the width of windows
" Description: Formats the window layout for the Python IDE
function! FormatIDE()
    echo '<format'
    wincmd t
    wincmd l
    vertical resize 200 
endfunction

" CreatePyView: Initialize the file explorer
" Description: Opens the file explorer in the working directory
function! CreatePyView()
    execute ":cd ".fnameescape(g:cwd) 
    echo g:cwd
    silent :Ex .
endfunction

" FindIDEFile: Locate the file to open in the editor window
" Description: Searches cwd for a file to open, preferring in order .py,
"              .sh, .tex, then any other file whose content looks like code
"              (shebang line or common code keywords). Within the first
"              non-empty tier, prefers a file with 'main' in its name.
function! s:FindIDEFile(cwd)
    let l:exclude = ' -not -path "*/.git/*" -not -path "*/build/*"'
    let l:tiers = []
    for l:ext in ['py', 'sh', 'tex']
        call add(l:tiers, split(system('find '.shellescape(a:cwd.'/').' -type f -iname "*.'.l:ext.'"'.l:exclude), '\n'))
    endfor

    let l:others = split(system('find '.shellescape(a:cwd.'/').' -type f'.l:exclude.
                \ ' -not -iname "*.py" -not -iname "*.sh" -not -iname "*.tex"'), '\n')
    let l:code_pattern = '^#!|\<(def|function|class|import|#include|package|public|private|void|return|module|namespace)\>'
    call add(l:tiers, empty(l:others) ? [] :
                \ split(system('grep -lE '''.l:code_pattern.''' '.join(map(copy(l:others), 'shellescape(v:val)'), ' ').' 2>/dev/null'), '\n'))

    for l:files in l:tiers
        if empty(l:files)
            continue
        endif
        for l:f in l:files
            if l:f =~ 'main'
                return l:f
            endif
        endfor
        return l:files[0]
    endfor
    return ''
endfunction

" RunIDE: Set up IDE for Python development
" Description: Initializes the IDE layout for managing Python projects.
"              Takes an optional path to open in the editor window;
"              if omitted, falls back to the existing main/first-file rules.
function! RunIDE(...)
    let g:IDE = "IDE"

    if g:cwd == ""
        let g:cwd = GetCurrDir()
    else
        bwipeout
        execute ":cd ".fnameescape(g:cwd)
    endif

    wincmd o
    bwipeout
    if a:0 > 0 && !empty(a:1)
        silent execute ":e ".fnameescape(a:1)
    else
        let l:file = s:FindIDEFile(g:cwd)
        if empty(l:file)
            call s:log('WARN', 'RunIDE: no matching files found under ' . g:cwd)
        else
            silent execute ":e ".fnameescape(l:file)
        endif
    endif
    call LeftTagbarToggle()
    wincmd t
    wincmd l
    vsplit
    call CreatePyView()
    wincmd t
    wincmd l
    wincmd l
    call FormatIDE()
    call ResetCtags()
    silent !reset
endfunction

" =================================================================================================

" UpdateView: Update the file explorer
" Description: Updates the file list based on the current IDE type
function! UpdateView()
    if g:IDE == "IDE"
        wincmd l        
        wincmd l        
        call CreatePyView()
    endif
endfunction

" =================================================================================================

" Key mappings for IDE functionality
nmap ,cp :call RunIDE()<CR>
nmap ,cf :call FindUnderCursor()<CR>
nmap ,cg :call GotoUnderCursor()<CR>
nmap ,cr :call Replace()<CR>
nmap ,cu :call UpdateView()<CR>
nmap ,f :call OpenFileUnderCursor(2)<CR>

" Autocmd group for window resizing
augroup vimide
    au!

    au WinLeave *Netrw* :vertical res 2 
    au WinEnter *Netrw* :vertical res 200
    au WinLeave *Tagbar* :vertical res 2 
    au WinEnter *Tagbar* :vertical res 200 

augroup END
au VimResized * call FormatIDE()

" Select a currently available free model from OpenRouter and set it as default
function! SelectOpenRouterFreeModel() abort
    let l:token_file = expand('~/.config/ai/openrouter.token')
    if !filereadable(l:token_file)
        call s:log('ERROR', 'SelectOpenRouterFreeModel: token file not found: ' . l:token_file)
        return
    endif
    let l:token = trim(join(readfile(l:token_file), ''))

    let l:py_file = tempname() . '.py'
    call writefile([
        \ 'import json, sys',
        \ 'd = json.load(sys.stdin)',
        \ 'models = [m["id"] for m in d["data"] if str(m.get("pricing", {}).get("prompt", "1")) == "0"]',
        \ 'for m in sorted(models): print(m)',
    \ ], l:py_file)

    redraw | echo "Fetching free models from OpenRouter..."
    let l:cmd = printf('curl -s -H %s https://openrouter.ai/api/v1/models | python3 %s',
        \ shellescape('Authorization: Bearer ' . l:token),
        \ shellescape(l:py_file))
    let l:output = system(l:cmd)
    call delete(l:py_file)

    if v:shell_error || empty(trim(l:output))
        call s:log('ERROR', 'SelectOpenRouterFreeModel: failed to fetch models (shell_error=' . v:shell_error . ')')
        return
    endif

    let l:models = sort(split(trim(l:output), "\n"))
    let l:prompt = ['Select free model:'] + map(copy(l:models), {i, v -> printf('%d. %s', i+1, v)})
    let l:choice = inputlist(l:prompt)

    if l:choice < 1 || l:choice > len(l:models)
        return
    endif

    let l:selected = l:models[l:choice - 1]
    let l:roles_file = expand('~/.config/ai/roles.ini')
    let l:lines = readfile(l:roles_file)

    let l:in_default = 0
    let l:updated = []
    for l:line in l:lines
        if l:line =~ '^\[default\]'
            let l:in_default = 1
        elseif l:line =~ '^\['
            let l:in_default = 0
        endif
        if l:in_default && l:line =~ '^options\.model\s*='
            let l:line = 'options.model = ' . l:selected
        endif
        call add(l:updated, l:line)
    endfor

    call writefile(l:updated, l:roles_file)
    redraw | echo "Default model set to: " . l:selected
endfunction

nmap ,cm :call SelectOpenRouterFreeModel()<CR>
nnoremap <C-a> <Nop>

" Register vim-ai provider that shells out to the local Claude Code CLI
" (subscription billing) instead of proxying through OpenRouter
let s:plugin_root = expand('<sfile>:p:h:h')

call vim_ai_provider#Register('claudecode', {
\  'script_path': s:plugin_root . '/py/claude_code.py',
\  'class_name': 'ClaudeCodeProvider',
\})

" vimtex: compile only the focused tex file, never its parent
autocmd BufNewFile,BufReadPre *.tex let b:vimtex_main = expand('<afile>:p')
