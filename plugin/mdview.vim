if exists('g:loaded_mdview') || &compatible
  finish
endif
let g:loaded_mdview = 1

command! -bar -bang MDPreview call mdview#toggle(<bang>0)
command! -bar MDPreviewClose call mdview#close()
command! -bar MDPreviewRefresh call mdview#refresh()
command! -bar MDPreviewSync call mdview#sync_toggle()
