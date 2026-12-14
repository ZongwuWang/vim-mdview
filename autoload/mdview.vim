" One session per source buffer. Only a matching generation may paint the view.
let s:writer = expand('<sfile>:p:h:h') .. '/renderer/mdview.lua'
let s:views = {}
let s:seq = 0

function! s:colors() abort
  if empty(prop_type_get('MDViewPad'))
    call prop_type_add('MDViewPad', {})
  endif
  highlight default MDViewPeer    cterm=reverse gui=reverse
  highlight default MDViewTitle   cterm=bold ctermfg=12 gui=bold guifg=#598ee5
  highlight default MDViewHeading cterm=bold ctermfg=6 gui=bold guifg=#229e9a
  highlight default MDViewBold    cterm=bold gui=bold
  highlight default MDViewItalic  cterm=italic gui=italic
  highlight default MDViewStrike  cterm=strikethrough gui=strikethrough
  highlight default MDViewLink    cterm=underline ctermfg=4 gui=underline guifg=#478adb
  highlight default MDViewMath    ctermfg=5 guifg=#ab73dc
  highlight default MDViewCode    ctermfg=3 guifg=#c78537
  highlight default MDViewDone    ctermfg=2 guifg=#46a06f
  highlight default link MDViewMarker MDViewHeading
  highlight default link MDViewMuted Comment
  for name in ['Title','Heading','Bold','Italic','Strike','Link','Code','Math','Done','Marker','Muted']
    let type = 'MDView' .. name
    if empty(prop_type_get(type))
      call prop_type_add(type, {'highlight': type})
    endif
  endfor
endfunction

function! s:pandoc() abort
  return get(g:, 'mdview_pandoc', 'pandoc')
endfunction

function! s:src() abort
  return get(b:, 'mdview_source', bufnr())
endfunction

function! s:valid(view) abort
  return winbufnr(a:view.win) == a:view.buf && bufloaded(a:view.src)
endfunction

function! s:cancel(view) abort
  let s:seq += 1
  let a:view.seq = s:seq
  if a:view.timer != -1
    call timer_stop(a:view.timer)
    let a:view.timer = -1
  endif
  if has_key(a:view, 'job') && job_status(a:view.job) ==# 'run'
    call job_stop(a:view.job)
  endif
endfunction

function! s:detach(src) abort
  if !has_key(s:views, a:src) | return | endif
  let v = remove(s:views, a:src)
  call s:cancel(v)
  call mdview#sync#clear(v)
  execute 'autocmd! MDView' .. a:src
  execute 'augroup! MDView' .. a:src
endfunction

function! s:close(src) abort
  if !has_key(s:views, a:src) | return | endif
  let v = s:views[a:src]
  call s:detach(a:src)
  if getbufvar(v.buf, 'mdview_source', -1) == a:src
    execute 'silent! bwipeout! ' .. v.buf
  endif
endfunction

function! mdview#close() abort
  call s:close(s:src())
endfunction

" BufWinLeave fires before the old window has actually changed buffers.
function! s:check(src, timer) abort
  if !has_key(s:views, a:src) | return | endif
  let v = s:views[a:src]
  if winbufnr(v.owner) != a:src || !s:valid(v)
    call s:close(a:src)
  endif
endfunction

function! mdview#toggle(horizontal) abort
  let src = s:src()
  if has_key(s:views, src)
    call s:close(src)
    return
  endif
  if !has('job') || !has('channel') || !has('timers') || !exists('*prop_add_list')
        \ || !exists('*win_execute') || &encoding !=# 'utf-8'
    echoerr 'MDView requires UTF-8 Vim with jobs, channels, timers and text properties.'
    return
  endif
  if !executable(s:pandoc()) || !filereadable(s:writer)
    echoerr 'MDView requires Pandoc 3 with Lua and renderer/mdview.lua. Check g:mdview_pandoc.'
    return
  endif
  call s:colors()
  let owner = win_getid()
  execute a:horizontal ? 'belowright new' : 'rightbelow vnew'
  setlocal buftype=nofile bufhidden=wipe noswapfile nobuflisted nomodeline
  setlocal nonumber norelativenumber signcolumn=no foldcolumn=0 nofoldenable
  setlocal wrap nolinebreak nobreakindent nolist nospell undolevels=-1
  setlocal noscrollbind nocursorbind
  let &l:statusline = ' Markdown Preview%=%l/%L '
  let b:mdview_source = src
  call setline(1, '  Rendering Markdown…')
  setlocal nomodifiable nomodified
  nnoremap <silent><buffer> q :MDPreviewClose<CR>
  nnoremap <silent><buffer> <CR> :call mdview#jump()<CR>
  let v = {'src': src, 'owner': owner, 'win': win_getid(), 'buf': bufnr(),
        \ 'timer': -1, 'origins': [], 'tick': -1, 'seen': {}, 'anchors': {},
        \ 'sync': get(g:, 'mdview_sync', 1)}
  let s:views[src] = v
  execute 'augroup MDView' .. src
    autocmd!
    execute 'autocmd TextChanged,TextChangedI,TextChangedP <buffer=' .. src .. '> call <SID>changed(' .. src .. ')'
    for buf in [src, v.buf]
      execute 'autocmd CursorMoved,CursorMovedI,WinEnter <buffer=' .. buf .. '> call <SID>sync(' .. src .. ', "move")'
    endfor
    if exists('##WinScrolled')
      execute 'autocmd WinScrolled * call <SID>sync(' .. src .. ', "scroll")'
    endif
    if exists('##WinResized')
      execute 'autocmd WinResized * call <SID>resize(' .. src .. ')'
    endif
    execute 'autocmd BufWinLeave <buffer=' .. src .. '> call timer_start(0, function("<SID>check", [' .. src .. ']))'
    execute 'autocmd BufWipeout <buffer> call <SID>detach(' .. src .. ')'
    autocmd ColorScheme * call <SID>colors()
  augroup END
  call win_gotoid(owner)
  call mdview#refresh()
endfunction

function! s:sync(src, event) abort
  if has_key(s:views, a:src)
    call mdview#sync#run(s:views[a:src], a:event)
  endif
endfunction

function! mdview#sync_toggle() abort
  let v = get(s:views, s:src(), {})
  if empty(v) | return | endif
  let v.sync = !v.sync
  let v.seen = {}
  if v.sync
    call mdview#sync#run(v, 'enable')
  else
    call mdview#sync#clear(v)
    call mdview#sync#unpad(v)
  endif
  echo 'MDView sync ' .. (v.sync ? 'on' : 'off')
endfunction

function! mdview#jump() abort
  let v = get(s:views, s:src(), {})
  if empty(v) || empty(v.origins) || winbufnr(v.owner) != v.src | return | endif
  call mdview#sync#run(v, 'jump')
  if win_gotoid(v.owner)
    normal! zv
  endif
endfunction

" Display math is laid out for a particular number of terminal cells.
function! s:resize(src) abort
  let v = get(s:views, a:src, {})
  if !empty(v) && !empty(get(v, 'baselines', {})) && s:valid(v)
        \ && win_id2win(v.win) && get(v, 'width', 0) != winwidth(v.win)
    call s:schedule(a:src, 120)
  endif
endfunction

function! s:changed(src) abort
  if has_key(s:views, a:src) && s:views[a:src].tick != getbufvar(a:src, 'changedtick')
    call s:schedule(a:src, max([0, get(g:, 'mdview_delay', 160)]))
  endif
endfunction

function! mdview#refresh() abort
  call s:schedule(s:src(), 0)
endfunction

function! s:schedule(src, delay) abort
  if !has_key(s:views, a:src) | return | endif
  let v = s:views[a:src]
  call s:cancel(v)
  let v.tick = getbufvar(a:src, 'changedtick')
  let v.timer = timer_start(a:delay, function('s:render', [a:src, v.seq]))
endfunction

function! s:current(src, seq) abort
  let v = get(s:views, a:src, {})
  return !empty(v) && v.seq == a:seq && s:valid(v)
endfunction

function! s:render(src, seq, timer) abort
  if !s:current(a:src, a:seq) | return | endif
  let v = s:views[a:src]
  let v.timer = -1
  let v.out = []
  let v.err = []
  let v.width = winwidth(v.win)
  let args = [s:pandoc(), '--sandbox', '-f', 'gfm+sourcepos',
        \ '--columns=' .. max([12, v.width-2]), '-t', s:writer]
  let id = [a:src, a:seq]
  try
    let v.job = job_start(args, {'in_io': 'buffer', 'in_buf': a:src,
          \ 'out_mode': 'raw', 'out_cb': function('s:receive', id + ['out']),
          \ 'err_mode': 'raw', 'err_cb': function('s:receive', id + ['err']),
          \ 'close_cb': function('s:finish', id)})
    if job_status(v.job) ==# 'fail'
      call s:error(v, 'Could not start Pandoc')
    endif
  catch
    call s:error(v, v:exception)
  endtry
endfunction

function! s:receive(src, seq, stream, channel, data) abort
  if s:current(a:src, a:seq)
    call add(s:views[a:src][a:stream], a:data)
  endif
endfunction

function! s:finish(src, seq, channel) abort
  if !s:current(a:src, a:seq) | return | endif
  let v = s:views[a:src]
  if v.tick != getbufvar(a:src, 'changedtick')
    call s:changed(a:src)
    return
  endif
  if empty(v.out)
    call s:error(v, empty(v.err) ? 'No output from Pandoc' : join(v.err, ''))
    return
  endif
  try
    let result = json_decode(join(v.out, ''))
    let v.out = []
    let last = getbufinfo(v.src)[0].linecount
    if last > result.origins[-1]
      call extend(result.lines, repeat([''], last-result.origins[-1]))
      call extend(result.origins, range(result.origins[-1]+1, last))
    endif
    let v.render_tick = v.tick
    let v.padding = {}
    let v.baselines = get(result, 'baselines', {})
    let v.anchors = result.anchors
    let v.seen = {}
    call s:paint(v, result.lines, result.styles, result.origins)
    call s:sync(a:src, 'paint')
  catch
    call s:error(v, v:exception)
  endtry
endfunction

function! s:error(view, msg) abort
  call mdview#sync#clear(a:view)
  call s:paint(a:view, ['MDView · Pandoc error'] + split(a:msg, "\n"), {}, [])
endfunction

function! s:paint(view, lines, styles, origins) abort
  let buf = a:view.buf
  call setbufvar(buf, '&modifiable', 1)
  try
    call prop_clear(1, getbufinfo(buf)[0].linecount, {'bufnr': buf})
    call setbufline(buf, 1, a:lines)
    if getbufinfo(buf)[0].linecount > len(a:lines)
      call deletebufline(buf, len(a:lines)+1, '$')
    endif
    for [style, spans] in items(a:styles)
      call prop_add_list({'bufnr': buf, 'type': 'MDView' .. style}, spans)
    endfor
    let a:view.origins = a:origins
  finally
    call setbufvar(buf, '&modified', 0)
    call setbufvar(buf, '&modifiable', 0)
  endtry
endfunction
