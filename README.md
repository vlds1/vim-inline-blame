# vim-inline-blame

Git blame for the current line, shown as virtual text at the end of the line. Git runs in the background once per version of the file and the result is cached, so moving the cursor never waits for git.

![The commit of the cursor line after it: You, 6 days ago • Task store](assets/inline-blame.png)

## Requirements

- Vim 9.1+. In Neovim, [gitsigns.nvim](https://github.com/lewis6991/gitsigns.nvim) does the same.
- git

## Installation

[vim-plug](https://github.com/junegunn/vim-plug):

```vim
Plug 'vlds1/vim-inline-blame'
```

Native packages:

```sh
git clone https://github.com/vlds1/vim-inline-blame ~/.vim/pack/plugins/start/vim-inline-blame
vim -u NONE -N -c 'packloadall | helptags ALL' -c q
```

## Usage

When the cursor rests on a line, its last commit shows after it: author, date and summary. The text hides in Insert and Visual mode; lines changed since the last commit show `Not committed yet`.

| Command | Action |
|---|---|
| `:InlineBlameToggle` | turn the text off / on |
| `:InlineBlameDisable` / `:InlineBlameEnable` | turn it off / on |

There are no default keys; for example:

```vim
nnoremap <Leader>gb <Cmd>InlineBlameToggle<CR>
```

## Configuration

```vim
" 0 starts with the text off; :InlineBlameEnable turns it on
let g:inline_blame_enabled = 1
" Milliseconds the cursor rests on a line before the text shows
let g:inline_blame_delay = 500
" Fields: <commit-short> <commit-long> <author> <author-mail> <author-time>
"         <committer> <committer-mail> <committer-time> <summary>
let g:inline_blame_format = '<author>, <author-time> • <summary>'
" '' for relative dates (3 days ago), or a strftime() format such as '%Y-%m-%d'
let g:inline_blame_date_format = ''
" Shown instead of your name on your own commits (author email = git config user.email); '' for your name
let g:inline_blame_you = 'You'
" Shown on lines not committed yet; '' for nothing
let g:inline_blame_uncommitted = 'Not committed yet'
" Spaces between the line and the text
let g:inline_blame_padding = 4

" Color; links to Comment by default
highlight InlineBlame guifg=#665c54 ctermfg=241
```

## How it works

- `git blame --porcelain --contents -` runs as a background job for the whole file and gets the buffer's text, so line numbers match unsaved changes.
- The result is kept per buffer until the text changes or HEAD moves (commit, checkout, pull). That is checked through file times in `.git`, without running git.
- Moving the cursor only reads the cache; switching buffers starts nothing.

Full reference: `:help inline-blame`.

## License

[MIT](LICENSE)
