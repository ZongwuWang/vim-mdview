" vim -Nu NONE -i NONE -n -es -V1 -S test/math.vim
set encoding=utf-8
let s:root = expand('<sfile>:p:h:h')
execute 'set runtimepath^=' .. fnameescape(s:root)
runtime plugin/mdview.vim
let s:input = [
      \ '中文 $\theta_i$ 和 $E=mc^2$，行内代码 `$x^2$`。',
      \ '',
      \ '$$\boxed{X_i=\frac{Q_i}{2}}$$',
      \ '',
      \ '$$\theta_i=\begin{cases}N/2,&i\le10\\[2pt]N/4,&i>10\end{cases}$$',
      \ '',
      \ '| 项目 | $\max|x_i|$ |',
      \ '|---|---|',
      \ '| 数值 | $2.9\times10^{-6}$ |',
      \ '',
      \ '$$',
      \ '\sum_{i=0}^{n}x_i',
      \ '$$',
      \ '',
      \ '```math',
      \ 'y=\sqrt{x+1}',
      \ '```',
      \ '',
      \ '```tex',
      \ '$a_0$',
      \ '```',
      \ '',
      \ '$\unknowncommand{q}$ 后文 $\alpha+\beta$']
call setline(1, s:input)
let s:left = win_getid()
MDPreview
let s:right = win_getid(2)
let s:buf = winbufnr(s:right)
function! s:wait(needle) abort
  let start = reltime()
  while reltimefloat(reltime(start)) < 6
    let lines = getbufline(s:buf,1,'$')
    if stridx(join(lines,"\n"),a:needle)>=0 | return lines | endif
    if lines[0] =~# 'Pandoc error' | break | endif
    sleep 20m
  endwhile
  call assert_report('Missing ' .. a:needle .. ' in ' .. string(lines[:4]))
  return lines
endfunction
let s:lines = s:wait('α+β')
let s:full = join(s:lines,"\n")
for s:term in ['θᵢ','E=mc²','$x^2$', '╭─','Qᵢ','╰─','⎧','⎩','i ≤ 10','max∣xᵢ∣','2.9×10⁻⁶','∑','i=0','√(x+1)','$a_0$','\unknowncommand{q}']
  call assert_true(stridx(s:full,s:term)>=0, 'Missing ' .. s:term)
endfor
let s:math = filter(prop_list(1, {'bufnr':s:buf}), 'v:val.type ==# "MDViewMath"')
call assert_equal(2,len(s:math))
call assert_equal('θᵢ',strpart(s:lines[0],s:math[0].col-1,s:math[0].length))
call cursor(3,1)
doautocmd CursorMoved
let s:base = getcurpos(s:right)[1]
call assert_match('Xᵢ.*──',s:lines[s:base-1])
call win_gotoid(s:right)
call cursor(s:base-1,1)
call mdview#jump()
call assert_equal([s:left,3],[win_getid(),line('.')])
call cursor(12,1)
doautocmd CursorMoved
call assert_match('∑',s:lines[getcurpos(s:right)[1]-1])
call assert_equal(s:input,getline(1,'$'))
call setline(3,'$$\frac{1}{2}$$')
call setline(1,'$\pi=3.14$')
MDPreviewRefresh
let s:updated = s:wait('π=3.14')
call assert_equal(-1,stridx(join(s:updated[:5],"\n"),'╭─'))
MDPreviewClose
call assert_equal('',v:errmsg)
if !empty(v:errors)
  for s:error in v:errors | echomsg s:error | endfor
  cquit
endif
qa!
