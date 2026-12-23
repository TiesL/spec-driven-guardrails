#!/usr/bin/env bash
# #1065 / A108 addendum 9: the fake of `/usr/bin/trash -s -v <path>`, the native-command seam of the cleanup Adapter (rr_cleaner). Production runs the
# fixed absolute command; the Adapter runs this script in its place, on a fixture-owned directory, into a fixture-owned Trash directory. It is never
# the real tool and it never touches anything outside RR_TRASH_DIR and the argument. Every call is logged to $RR726_FIXTURE/trash-calls.txt: the arguments,
# one line a call (a call that is refused for its arguments is logged too, so that an attempt count is the number of lines).
#   Arguments: exactly `-s -v <path>`; any other form prints a usage line on standard error and ends with status 64, and moves nothing.
#   RR_TRASH_DIR: the Trash directory of the fixture's volume. RR_TRASH_MODE says what the call does with the one directory it is given:
#     ok         moves it into RR_TRASH_DIR by a rename (same device, same inode), under its own name or, when that name is taken, under `<name> <n>`
#                (the way macOS renames a collision), prints `# Moved "<path>" to "<destination>"` and ends with status 0
#     fail       moves nothing, prints a message on standard error and ends with status 1 (a known no-move failure)
#     failafter  moves it as `ok` does and prints nothing on standard output, then ends with status 1 (a failure after the move)
#     nomove     moves nothing, prints the `# Moved` line for the destination that it would have used, and ends with status 0 (the claim of a move that never happened)
#     copy       copies it into RR_TRASH_DIR, removes the original, reports the copy and ends with status 0 (the destination is another object: another inode)
#     copykeep   copies it into RR_TRASH_DIR, keeps the original, reports the copy and ends with status 0 (both survive)
#     other      moves it as `ok` does and reports another destination than the one that holds it
#     srcother   moves it as `ok` does and names another source than its argument in the `# Moved` line
#     garbled    moves it as `ok` does and prints a line that is not the `# Moved` line, then ends with status 0
#     two        moves it as `ok` does and prints the `# Moved` line twice, the second time with another destination (no one unambiguous location)
#     symlink    moves it to RR_TRASH_DIR/.real/<name> and makes RR_TRASH_DIR/<name> a link to it, reports the link (a destination that is no real directory)
#     outside    moves it to $RR_W/not-the-trash/<name> and reports that (a destination outside the Trash directory)
#     lookuperr  moves it as `ok` does, prints the `# Moved` line and ends with status 0, but first takes the search permission away from the directory that held it
#                (chmod 000 of the source's parent): after a real, valid, same-identity move the entry's state at the source can no longer be read, so a test such as
#                `[ ! -e "$source" ]` is true for a reason that proves nothing (the lookup fails, the entry is not shown absent). A case that uses this mode restores the mode itself.
printf '%s\n' "$*" >> "$RR726_FIXTURE/trash-calls.txt"
if [ "$#" != 3 ] || [ "$1" != -s ] || [ "$2" != -v ]; then echo "usage: trash -s -v <path>" >&2; exit 64; fi
src="$3"
[ -e "$src" ] || [ -L "$src" ] || { echo "trash: $src: no such file or directory" >&2; exit 1; }
[ -d "${RR_TRASH_DIR:-}" ] || { echo "trash: no Trash directory" >&2; exit 1; }
name="$(basename "$src")"
dest="$RR_TRASH_DIR/$name"; n=1
while [ -e "$dest" ] || [ -L "$dest" ]; do n=$((n + 1)); dest="$RR_TRASH_DIR/$name $n"; done
moved() { printf '# Moved "%s" to "%s"\n' "$1" "$2"; }
case "${RR_TRASH_MODE:-ok}" in
  ok) mv "$src" "$dest" || exit 1; moved "$src" "$dest" ;;
  fail) echo "trash: $src: fixture failure" >&2; exit 1 ;;
  failafter) mv "$src" "$dest"; echo "trash: $src: fixture failure after the move" >&2; exit 1 ;;
  nomove) moved "$src" "$dest" ;;
  copy) cp -R "$src" "$dest" && rm -r "$src" || exit 1; moved "$src" "$dest" ;;
  copykeep) cp -R "$src" "$dest" || exit 1; moved "$src" "$dest" ;;
  other) mv "$src" "$dest" || exit 1; moved "$src" "$dest-elsewhere" ;;
  srcother) mv "$src" "$dest" || exit 1; moved "$src-other" "$dest" ;;
  garbled) mv "$src" "$dest" || exit 1; echo "the item went away" ;;
  two) mv "$src" "$dest" || exit 1; moved "$src" "$dest"; moved "$src" "$dest-second" ;;
  symlink) mkdir -p "$RR_TRASH_DIR/.real" && mv "$src" "$RR_TRASH_DIR/.real/$name" && ln -s ".real/$name" "$dest" || exit 1; moved "$src" "$dest" ;;
  outside) mkdir -p "$RR_W/not-the-trash" && mv "$src" "$RR_W/not-the-trash/$name" || exit 1; moved "$src" "$RR_W/not-the-trash/$name" ;;
  lookuperr) mv "$src" "$dest" || exit 1; chmod 000 "$(dirname "$src")" || exit 1; moved "$src" "$dest" ;;
  *) echo "trash: unknown fixture mode ${RR_TRASH_MODE:-}" >&2; exit 1 ;;
esac
exit 0
