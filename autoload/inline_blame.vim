vim9script
# vim-inline-blame: git blame runs in the background once per file version and is cached;
# moving the cursor only reads the cache.

const PROP = 'inline_blame'
const ZERO = '^0\+$'

var timer = -1
var shown = {bufnr: -1, lnum: -1}
# bufnr -> {key, lines: list of commit ids by line, commits: id -> porcelain fields, root}
var cache: dict<dict<any>> = {}
# bufnr -> {job, key}
var running: dict<dict<any>> = {}
# work tree root -> user.email, '' until known
var emails: dict<string> = {}

if empty(prop_type_get(PROP))
  prop_type_add(PROP, {highlight: 'InlineBlame'})
endif

def Opt(name: string, default: any): any
  return get(g:, 'inline_blame_' .. name, default)
enddef

export def Enable()
  g:inline_blame_enabled = 1
  Schedule()
enddef

export def Disable()
  g:inline_blame_enabled = 0
  Clear()
enddef

export def Toggle()
  if Opt('enabled', 1)
    Disable()
  else
    Enable()
  endif
enddef

export def Clear()
  timer_stop(timer)
  timer = -1
  if shown.bufnr > 0 && bufexists(shown.bufnr)
    prop_remove({type: PROP, bufnr: shown.bufnr, all: true})
  endif
  shown = {bufnr: -1, lnum: -1}
enddef

# Called on cursor moves: the text stays while the cursor is on its line
export def Schedule()
  if bufnr() == shown.bufnr && line('.') == shown.lnum
    return
  endif
  Clear()
  # the mode is checked when the timer fires: during InsertLeave it is still Insert
  if !Opt('enabled', 1) || &buftype != '' || expand('%') == ''
    return
  endif
  timer = timer_start(Opt('delay', 500), (_) => Show())
enddef

export def Refresh()
  Clear()
  Schedule()
enddef

export def Forget(buf: number)
  if has_key(running, buf)
    job_stop(running[buf].job)
    remove(running, buf)
  endif
  if has_key(cache, buf)
    remove(cache, buf)
  endif
enddef

# {root, gitdir} of the work tree holding the file, {} outside git
def Repo(file: string): dict<string>
  var dir = fnamemodify(file, ':h')
  var path = escape(dir, ' ,\\') .. ';'
  var gitdir = finddir('.git', path)
  var gitfile = findfile('.git', path)
  var root = ''
  if gitdir != ''
    gitdir = fnamemodify(gitdir, ':p:h')
    root = fnamemodify(gitdir, ':h')
  endif
  # a .git file (worktree or submodule) nearer than a .git directory wins
  if gitfile != '' && len(fnamemodify(gitfile, ':p:h')) > len(root)
    root = fnamemodify(gitfile, ':p:h')
    var target = matchstr(get(readfile(fnamemodify(gitfile, ':p'), '', 1), 0, ''), '^gitdir: \zs.*')
    if target == ''
      return {}
    endif
    gitdir = target =~ '^/' ? target : root .. '/' .. target
  endif
  return root == '' ? {} : {root: root, gitdir: gitdir}
enddef

# Changes when the text or the history changes: edits, writes, commits, checkouts
def Key(buf: number, repo: dict<string>): string
  var log = repo.gitdir .. '/logs/HEAD'
  return join([getbufvar(buf, 'changedtick'), getftime(log), getfsize(log), getftime(repo.gitdir .. '/HEAD')], ':')
enddef

def Show()
  timer = -1
  if !Opt('enabled', 1) || mode() != 'n' || &buftype != '' || expand('%') == ''
    return
  endif
  var buf = bufnr()
  var file = resolve(expand('%:p'))
  var repo = Repo(file)
  if empty(repo)
    return
  endif
  var key = Key(buf, repo)
  if get(get(cache, buf, {}), 'key', '') == key
    Display(buf)
  else
    Blame(buf, file, repo, key)
  endif
enddef

def Blame(buf: number, file: string, repo: dict<string>, key: string)
  if has_key(running, buf)
    if running[buf].key == key
      return
    endif
    job_stop(running[buf].job)
  endif
  if !has_key(emails, repo.root)
    UserEmail(repo.root)
  endif
  var lines = getbufline(buf, 1, '$')
  var out: list<string> = []
  var job = job_start(['git', '--no-pager', 'blame', '--porcelain', '--contents', '-', '--', file], {
    cwd: repo.root,
    in_io: 'pipe',
    out_mode: 'nl',
    err_io: 'null',
    out_cb: (_, msg) => add(out, msg),
    close_cb: (_) => Done(buf, key, repo.root, out, len(lines)),
  })
  if job_status(job) == 'fail'
    cache[buf] = {key: key, lines: [], commits: {}, root: repo.root}
    return
  endif
  running[buf] = {job: job, key: key}
  var eol = getbufvar(buf, '&fileformat') == 'dos' ? "\r\n" : "\n"
  ch_sendraw(job, join(lines, eol) .. eol)
  ch_close_in(job)
enddef

def Done(buf: number, key: string, root: string, out: list<string>, count: number)
  # a job stopped for a newer one closes too: ignore it
  if get(get(running, buf, {}), 'key', '') != key
    return
  endif
  remove(running, buf)
  if !bufexists(buf)
    return
  endif
  var lines = repeat([''], count)
  var commits: dict<dict<string>> = {}
  var id = ''
  for l in out
    if l[0] == "\t"
      continue
    endif
    var m = matchlist(l, '^\(\x\{40,64}\) \d\+ \(\d\+\)')
    if !empty(m)
      id = m[1]
      var n = str2nr(m[2])
      if n >= 1 && n <= count
        lines[n - 1] = id
      endif
      if !has_key(commits, id)
        commits[id] = {}
      endif
    elseif id != ''
      var sep = stridx(l, ' ')
      if sep > 0
        commits[id][strpart(l, 0, sep)] = strpart(l, sep + 1)
      endif
    endif
  endfor
  cache[buf] = {key: key, lines: lines, commits: commits, root: root}
  if bufnr() == buf && timer == -1 && shown.bufnr == -1 && Opt('enabled', 1) && mode() == 'n'
    Show()
  endif
enddef

def UserEmail(root: string)
  emails[root] = ''
  var out: list<string> = []
  job_start(['git', 'config', 'user.email'], {
    cwd: root,
    err_io: 'null',
    out_cb: (_, msg) => add(out, msg),
    close_cb: (_) => {
      emails[root] = tolower(get(out, 0, ''))
    },
  })
enddef

def Display(buf: number)
  var c = cache[buf]
  var lnum = line('.')
  var id = get(c.lines, lnum - 1, '')
  if id == ''
    return
  endif
  var text = id =~ ZERO ? Opt('uncommitted', 'Not committed yet') : Format(id, get(c.commits, id, {}), c.root)
  if text == ''
    return
  endif
  prop_add(lnum, 0, {
    type: PROP,
    bufnr: buf,
    text: text,
    text_align: 'after',
    text_padding_left: Opt('padding', 4),
    text_wrap: 'truncate',
  })
  shown = {bufnr: buf, lnum: lnum}
enddef

def Format(id: string, commit: dict<string>, root: string): string
  var author = get(commit, 'author', '')
  var you = Opt('you', 'You')
  var email = get(emails, root, '')
  if you != '' && email != '' && tolower(get(commit, 'author-mail', '')) == '<' .. email .. '>'
    author = you
  endif
  var values = {
    'commit-short': strpart(id, 0, 7),
    'commit-long': id,
    'author': author,
    'author-mail': trim(get(commit, 'author-mail', ''), '<>'),
    'author-time': Time(str2nr(get(commit, 'author-time', '0'))),
    'committer': get(commit, 'committer', ''),
    'committer-mail': trim(get(commit, 'committer-mail', ''), '<>'),
    'committer-time': Time(str2nr(get(commit, 'committer-time', '0'))),
    'summary': get(commit, 'summary', ''),
  }
  return substitute(Opt('format', '<author>, <author-time> • <summary>'), '<\([a-z-]\+\)>',
    (m) => get(values, m[1], m[0]), 'g')
enddef

def Time(t: number): string
  var format = Opt('date_format', '')
  if format != ''
    return strftime(format, t)
  endif
  var d = localtime() - t
  if d < 60
    return 'just now'
  endif
  for [size, unit] in [[31536000, 'year'], [2592000, 'month'], [86400, 'day'], [3600, 'hour'], [60, 'minute']]
    if d >= size
      var n = d / size
      return printf('%d %s%s ago', n, unit, n == 1 ? '' : 's')
    endif
  endfor
  return 'just now'
enddef
