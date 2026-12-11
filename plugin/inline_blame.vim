" vim-inline-blame - git blame for the current line as virtual text
" Maintainer: vlds1 <https://github.com/vlds1/vim-inline-blame>
" License:    MIT

if exists('g:loaded_inline_blame') || &compatible
  finish
endif
if has('nvim') || v:version < 901
  echohl WarningMsg
  echomsg 'vim-inline-blame: requires Vim 9.1+' . (has('nvim') ? ' (in Neovim, gitsigns.nvim shows inline blame)' : '')
  echohl None
  finish
endif
let g:loaded_inline_blame = 1

command! -bar InlineBlameEnable  call inline_blame#Enable()
command! -bar InlineBlameDisable call inline_blame#Disable()
command! -bar InlineBlameToggle  call inline_blame#Toggle()

highlight default link InlineBlame Comment

augroup inline_blame
  autocmd!
  autocmd CursorMoved,BufEnter,WinEnter,FocusGained * call inline_blame#Schedule()
  autocmd ModeChanged *:n call inline_blame#Schedule()
  autocmd TextChanged,BufWritePost * call inline_blame#Refresh()
  autocmd InsertEnter,BufLeave,WinLeave * call inline_blame#Clear()
  autocmd BufWipeout * call inline_blame#Forget(str2nr(expand('<abuf>')))
  autocmd ColorScheme * highlight default link InlineBlame Comment
augroup END
