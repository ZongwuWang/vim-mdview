" Snapshot both the buffer position and the actual screen row, including wraps.
function! s:state(win) abort
  return json_decode(win_execute(a:win,
        \ 'echo json_encode([line("."), col("."), winline(), line("w0"), winheight(0), winwidth(0), winsaveview().skipcol])'))
endfunction

" First preview row with the requested source line. <br> can create several.
function! s:row(v, lnum, col) abort
  if a:col > 0 && has_key(a:v.baselines, a:lnum)
    return a:v.baselines[a:lnum]
  endif
  let lo = 0
  let hi = len(a:v.origins)
  while lo < hi
    let mid = (lo + hi) / 2
    if a:v.origins[mid] < a:lnum
      let lo = mid + 1
    else
      let hi = mid
    endif
  endwhile
  let row = min([lo+1, len(a:v.origins)])
  while get(a:v.origins, row, 0) == a:lnum
    let next = get(a:v.anchors, row+1, [])
    if empty(next) || next[0][0] > a:col | break | endif
    let row += 1
  endwhile
  return row
endfunction

" Each run holds [source character, preview character, character count].
" On hidden markup pick the nearer visible character, preserving UTF-8.
function! s:column(runs, col, reverse) abort
  let i = a:reverse ? 1 : 0
  let last = []
  for run in a:runs
    if a:col < run[i]
      if !empty(last) && a:col-last[i] < run[i]-a:col
        return last[1-i]
      endif
      return run[1-i]
    endif
    if a:col < run[i]+run[2]
      return run[1-i] + a:col - run[i]
    endif
    let last = [run[0]+run[2]-1, run[1]+run[2]-1]
  endfor
  return empty(last) ? a:col : last[1-i]
endfunction

function! s:map(v, state, reverse) abort
  let [lnum, col, screen, top] = a:state[:3]
  let from = a:reverse ? a:v.buf : a:v.src
  let to = a:reverse ? a:v.src : a:v.buf
  let text = get(getbufline(from, lnum), 0, '')
  let char = col > strlen(text) ? strchars(text)+1 : charidx(text, col-1, 1)+1
  if a:reverse
    let row = lnum
    let dest = get(a:v.origins, row-1, 1)
    let first = get(a:v.origins, top-1, 1)
  else
    let row = s:row(a:v, lnum, char)
    let dest = row
    let first = s:row(a:v, top, 0)
  endif
  let dest = min([dest, getbufinfo(to)[0].linecount])
  let mapped = s:column(get(a:v.anchors, row, []), char, a:reverse)
  let line = get(getbufline(to, dest), 0, '')
  let byte = byteidxcomp(line, min([mapped-1, max([0, strchars(line)-1])]))
  return [dest, max([0, byte])+1, min([dest, first]), screen]
endfunction

" Start at the mapped top line. If wraps differ, choose the nearest attainable
" screen row. Each probe uses Vim's own layout, including folds and linebreak.
function! mdview#sync#place(lnum, col, first, screen) abort
  let want = min([a:screen, winheight(0)])
  let top = a:first
  let best = top
  let error = v:maxcol
  let low = 1
  let high = a:lnum
  call cursor(a:lnum, a:col)
  for probe in range(8)
    call winrestview({'topline': top, 'skipcol': 0})
    let delta = winline()-want
    if abs(delta) < error
      let error = abs(delta)
      let best = line('w0')
    endif
    if !delta | return | endif
    if delta > 0
      let low = top+1
    else
      let high = top-1
    endif
    if low > high | break | endif
    let next = top+delta
    let top = next < low || next > high ? (low+high)/2 : next
  endfor
  if line('w0') != best
    call winrestview({'topline': best, 'skipcol': 0})
  endif
endfunction

function! mdview#sync#clear(v) abort
  let mark = get(a:v, 'mark', [])
  if !empty(mark) && winbufnr(mark[0]) != -1
        \ && !empty(filter(getmatches(mark[0]), 'v:val.id == mark[1] && v:val.group ==# "MDViewPeer"'))
    call matchdelete(mark[1], mark[0])
  endif
  let a:v.mark = []
endfunction

" The terminal only has one real cursor. Draw the second one window-locally.
function! s:mark(v) abort
  let win = win_getid() == a:v.win ? a:v.owner : a:v.win
  let pos = getcurpos(win)[1:2]
  let previous = get(a:v, 'mark', [])
  if !empty(previous) && previous[0] == win && previous[2] == pos | return | endif
  call mdview#sync#clear(a:v)
  let id = matchaddpos('MDViewPeer', [[pos[0], pos[1], 1]], 110, -1, {'window':win})
  let a:v.mark = [win, id, pos]
endfunction

" Compensate for source wraps hidden by link labels and formatting. Virtual
" lines live in the disposable preview only. Measure just the visible region.
function! mdview#sync#unpad(v) abort
  if !empty(get(a:v, 'padding', {})) && bufloaded(a:v.buf)
    call prop_remove({'type':'MDViewPad', 'bufnr':a:v.buf, 'all':1})
  endif
  let a:v.padding = {}
endfunction

function! s:pad(v, first) abort
  let v = a:v
  if !has('patch-9.1.0') || !get(g:, 'mdview_pad', 1) | return | endif
  let src = getwininfo(v.owner)[0]
  let dst = getwininfo(v.win)[0]
  let widths = [max([1, src.width-src.textoff]), max([1, dst.width-dst.textoff])]
  let size = [widths, src.height, dst.height, getwinvar(v.owner, '&wrap')]
  if get(v, 'size', []) != size
    call mdview#sync#unpad(v)
    let v.size = size
  endif
  if !size[-1] || v.render_tick != getbufvar(v.src, 'changedtick') | return | endif
  let first = max([1, a:first-1])
  let last = min([len(v.origins), a:first+max([src.height,dst.height])])
  if first >= get(v.padding,'first',v:maxcol) && last <= get(v.padding,'last',0)
    return
  endif
  let first = max([1, first-8])
  let last = min([len(v.origins), last+8])
  let v.padding.first = first
  let v.padding.last = last
  for row in range(first, last)
    let n = v.origins[row-1]
    if has_key(v.padding, row) || (row > 1 && v.origins[row-2] == n)
          \ || get(v.origins, row, 0) == n
      continue
    endif
    let above = (virtcol([n,'$'],0,v.owner)-2) / widths[0]
    if above < 1 | continue | endif
    let below = (virtcol([row,'$'],0,v.win)-2) / widths[1]
    let extra = min([above-below, dst.height-1])
    if extra <= 0 | continue | endif
    for i in range(extra)
      call prop_add(row, 0, {'type':'MDViewPad', 'bufnr':v.buf,
            \ 'text':' ', 'text_align':'below'})
    endfor
    let v.padding[row] = extra
  endfor
endfunction

function! mdview#sync#run(v, event) abort
  let v = a:v
  if empty(v.origins) || get(v, 'busy', 0) || winbufnr(v.owner) != v.src
        \ || winbufnr(v.win) != v.buf || win_id2win(v.win) == 0
    return
  endif
  let active = win_getid()
  if active != v.owner && active != v.win | return | endif
  if !v.sync && a:event !=# 'jump' | return | endif
  let v.busy = 1
  try
    let driver = a:event ==# 'paint' ? v.owner : active
    if a:event ==# 'scroll' && !empty(v:event)
      let other = active == v.owner ? v.win : v.owner
      let change = get(v:event, other, {})
      if !has_key(v:event, active) && empty(change) | return | endif
      " Wheel over the inactive split. Never feed our own scroll back.
      if !has_key(v:event, active) && !change.width && !change.height
        let driver = other
      endif
    endif
    if driver == v.win && active == v.owner && mode(1) =~# '^[iR]'
      let driver = v.owner
    endif
    let state = s:state(driver)
    if a:event !=# 'paint' && a:event !=# 'jump' && a:event !=# 'enable'
          \ && get(v.seen, driver, []) == state
      call s:mark(v)
      return
    endif
    let reverse = driver == v.win
    let peer = reverse ? v.owner : v.win
    if v.sync
      call s:pad(v, reverse ? state[3] : s:row(v, state[3], 0))
      if reverse | let state = s:state(driver) | endif
    endif
    let args = s:map(v, state, reverse)
    " Scrolling alone must not move a cursor within hidden markup.
    let old = get(v.seen, driver, [])
    if a:event ==# 'scroll' && old[:1] == state[:1] && has_key(v.seen, peer)
      let args[0:1] = v.seen[peer][:1]
    endif
    call win_execute(peer, 'call call("mdview#sync#place", ' .. string(args) .. ')')
    let v.seen[driver] = state
    let v.seen[peer] = s:state(peer)
    if v.sync | call s:mark(v) | endif
  finally
    let v.busy = 0
  endtry
endfunction
