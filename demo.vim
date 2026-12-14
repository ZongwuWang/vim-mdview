" Run from this directory with vim -Nu NONE -i NONE -n -S demo.vim
let s:root = expand('<sfile>:p:h')
execute 'set runtimepath^=' .. fnameescape(s:root)
runtime plugin/mdview.vim
set laststatus=2
syntax enable
execute 'edit ' .. fnameescape(s:root .. '/examples/demo.md')
setlocal filetype=markdown number
normal! gg
MDPreview
