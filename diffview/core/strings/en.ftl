### The diff view's own words. core/strings.ctx is made from this file and its translations, and
### checked in:
###   kotor/tools/ctxc run l10n/tools/strings -- diffview/core/strings diffview/core/strings.ctx diffview::tr

# After a hunk's header: how many lines the diff leaves out there.
# @arg count: i64
diff-hidden = { $count ->
    [one] { $count } hidden line
   *[other] { $count } hidden lines
}
# In place of the count, where it isn't known how many there are.
diff-more = More lines
diff-open-down-tip = Show more lines below
diff-open-up-tip = Show more lines above
diff-open-all-tip = Show all hidden lines
# After the last line of a file that doesn't end with a line feed.
diff-no-newline = No newline at end of file

## The find bar.
find-hint = Find
# @arg now: i64
# @arg count: i64
find-count = { $now } of { $count }
# While some of the files weren't looked in yet.
# @arg now: i64
# @arg count: i64
find-count-so-far = { $now } of { $count }…
find-looking = Finding…
find-none = No results
find-next-tip = Next (Enter)
find-previous-tip = Previous (Shift+Enter)
find-close-tip = Close (Esc)

## The files under each other.
stack-loading = Loading…
stack-no-changes = No changes
stack-fold-tip = Show or hide the changes

## The files' list.
files-more = More files to come
