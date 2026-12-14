" Run in a terminal, not -es (Ex mode has no normal screen layout).
" vim -Nu NONE -n -i NONE -S test/sync.vim
set encoding=utf-8 laststatus=2 nomore number scrolloff=0
set columns=112 lines=25
let s:root = expand('<sfile>:p:h:h')
execute 'set runtimepath^=' .. fnameescape(s:root)
runtime plugin/mdview.vim
call setline(1, map(range(1,150), 'printf("%03d 一段 **中文粗体** 后文 [链接](path)", v:val)'))
call setline(60, '60 LONG ' .. repeat('abcd ',19) .. '[点我](https://example.org/this-is-a-very-long-url)')
call setline(61, '61 ' .. repeat('中文',21))
call setline(62, '62 [看](https://example.org/' .. repeat('long',26) .. ')')
call setline(90, 'abc<br>第二行')
call setline(110, ['','','','下一段'])
let s:before = getline(1,'$')
let s:left = win_getid()
MDPreview
let s:right = win_getid(2)
let s:start = reltime()
while getbufinfo(winbufnr(s:right))[0].linecount < 150 && reltimefloat(reltime(s:start)) < 5
  sleep 20m
endwhile
function! s:state(win) abort
  return json_decode(win_execute(a:win, 'echo json_encode([line("."),winline(),line("w0"),line("w$"),matchstr(strpart(getline("."),col(".")-1),"^.")])'))
endfunction
function! s:compare(name) abort
  redraw!
  call assert_equal(s:state(s:left), s:state(s:right), a:name)
endfunction
normal! 40Gzzf文
doautocmd CursorMoved
call s:compare('source to preview')
call assert_equal('文', s:state(s:right)[4])
let s:top = line('w0')
execute "normal! 3\<C-E>"
doautocmd WinScrolled
call assert_equal(s:top+3, line('w0'))
call s:compare('viewport only')
call win_gotoid(s:right)
normal! 3jf链
doautocmd CursorMoved
call s:compare('preview to source')
call assert_equal('链', s:state(s:left)[4])
execute "normal! 2\<C-Y>"
doautocmd WinScrolled
call s:compare('scroll back')
call win_gotoid(s:left)
normal! 65Gzz
doautocmd CursorMoved
call s:compare('wrapped URLs')
vertical resize 38
doautocmd WinScrolled
call s:compare('unequal split widths')
vertical resize 55
normal! 90Gf第
doautocmd CursorMoved
call assert_equal([91,'第'], [s:state(s:right)[0], s:state(s:right)[4]])
normal! 113G
doautocmd CursorMoved
call assert_equal(114, getcurpos(s:right)[1])
MDPreviewSync
normal! 30G
doautocmd CursorMoved
call assert_equal(114, getcurpos(s:right)[1])
call assert_equal([], getmatches(s:right))
MDPreviewSync
call s:compare('resume')
call win_gotoid(s:right)
MDPreviewClose
call assert_equal([], getmatches(s:left))
call assert_equal(s:before, getline(1,'$'))
call assert_equal('', v:errmsg)
if !empty(v:errors)
  for s:error in v:errors | echomsg s:error | endfor
  cquit
endif
qa!
