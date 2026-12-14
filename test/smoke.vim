" Run with vim -Nu NONE -n -i NONE -es -S test/smoke.vim
set encoding=utf-8 hidden
let s:root = expand('<sfile>:p:h:h')
execute 'set runtimepath^=' .. fnameescape(s:root)
runtime plugin/mdview.vim
let g:mdview_delay = 25
function! s:wait(buf, line, pattern) abort
  let start = reltime()
  while reltimefloat(reltime(start)) < 5
    let text = get(getbufline(a:buf, a:line), 0, '')
    if text =~# a:pattern | return | endif
    if getbufline(a:buf, 1) ==# ['MDView · Pandoc error'] | break | endif
    sleep 20m
  endwhile
  call assert_report('Expected ' .. a:pattern .. ' in ' .. string(getbufline(a:buf,1,4)))
endfunction
let s:demo = s:root .. '/examples/demo.md'
execute 'edit ' .. fnameescape(s:demo)
let s:original = readfile(s:demo)
let s:src = bufnr()
let s:owner = win_getid()
normal! gg
MDPreview
let s:win = win_getid(2)
let s:buf = winbufnr(s:win)
call s:wait(s:buf, 1, '▌ 读书笔记')
call assert_equal(s:owner, win_getid())
call assert_false(&modified)
call assert_equal('nofile', getbufvar(s:buf, '&buftype'))
call assert_false(getbufvar(s:buf, '&modifiable'))
call assert_match('☑ 查好路线', getbufline(s:buf,10)[0])
call assert_match('☐ 整理行李', getbufline(s:buf,11)[0])
call assert_match('• 相机', getbufline(s:buf,12)[0])
let s:widths = map(getbufline(s:buf, 15,18), 'strdisplaywidth(v:val)')
call assert_equal(1, len(uniq(s:widths)))
call assert_match('│ for city', getbufline(s:buf,23)[0])
let s:bold = filter(prop_list(3, {'bufnr':s:buf}), 'v:val.type ==# "MDViewBold"')[0]
call assert_equal('中文粗体', strpart(getbufline(s:buf,3)[0], s:bold.col-1, s:bold.length))
call cursor(29,1)
doautocmd CursorMoved
call assert_equal(29, getcurpos(s:win)[1])
call win_gotoid(s:win)
call cursor(23,1)
call mdview#jump()
call assert_equal([s:src,23], [bufnr(),line('.')])
for s:i in range(10)
  call setline(1, '# v' .. s:i)
  doautocmd TextChangedI
endfor
call s:wait(s:buf, 1, '▌ v9$')
call assert_true(&modified)
call assert_equal(s:original, readfile(s:demo))
silent %delete _
" 0xA0 occurs inside UTF-8 for 你, 加, and a non-breaking space.
call setline(1, ['| 加速 | 说明 |', '|---|---|', "| 你好 | A\u00a0B |", '| GPU | 加速器 |'])
MDPreviewRefresh
call s:wait(s:buf, 3, '你好')
call assert_match('加速', getbufline(s:buf,1)[0])
call assert_match("A\u00a0B", getbufline(s:buf,3)[0])
call assert_equal(1, len(uniq(map(getbufline(s:buf,1,4), 'strdisplaywidth(v:val)'))))
call cursor(4, match(getline(4),'速')+1)
doautocmd CursorMoved
let s:pos = getcurpos(s:win)
call assert_equal('速', strpart(getbufline(s:buf,4)[0],s:pos[2]-1,strlen('速')))
silent %delete _
call setline(1, '~~done~~ [Docs](https://example.org) ![图](none.png)')
doautocmd TextChanged
call s:wait(s:buf, 1, 'done Docs ▧ 图')
call assert_equal(1, len(getbufline(s:buf,1,'$')))
call setline(1, '')
MDPreviewRefresh
call s:wait(s:buf, 1, '^$')
call setline(1, '# after')
MDPreviewRefresh
sleep 10m
call setline(1, '# latest')
MDPreviewRefresh
call s:wait(s:buf, 1, '▌ latest')
sleep 100m
call assert_match('latest', getbufline(s:buf,1)[0])
MDPreview
call assert_equal(1,winnr('$'))
call assert_false(bufexists(s:buf))
MDPreview!
call assert_equal(2,winnr('$'))
wincmd j
quit
call assert_equal(1,winnr('$'))
MDPreview
enew
sleep 100m
call assert_equal(1,winnr('$'))
call assert_equal('',v:errmsg)
if !empty(v:errors)
  for s:error in v:errors | echomsg s:error | endfor
  cquit
endif
qa!
