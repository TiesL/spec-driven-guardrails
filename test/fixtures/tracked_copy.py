#!/usr/bin/env python3
"""Copy the tracked files of a git work tree (A76, #687).

The one helper for every test that copies the repository root. It copies
exactly what `git ls-files --cached` lists, so untracked local state (an
untracked `.guardrails/source` symlink back to the root, `.codex/`, build
output) can never reach a copy or change a test result.

- Content comes from the working tree, so uncommitted edits to tracked files
  are kept; a tracked file deleted in the working tree is skipped.
- Intent-to-add files (`git add -N`) are listed by git and so are copied;
  plain untracked files are not, by design.
- Tracked symlinks are copied as links; gitlinks (submodules) are skipped.
- `.git` is copied only with `with_git=True` / `--with-git`.
- Inherited GIT_* variables (GIT_DIR, GIT_WORK_TREE, GIT_INDEX_FILE, ...) are
  dropped, so the list always describes SRC.
- A source that is not the top of a git work tree is an error; there is no
  fallback to a full copy.
- A directory already in DST at a tracked file's path is an error; the file is
  never written inside it.

CLI:    tracked_copy.py SRC DST [--exclude NAME]... [--with-git]
Python: copy_tracked(src, dst, *, exclude=(), with_git=False)

`exclude` names are matched (fnmatch) against every path component, like
shutil.ignore_patterns. DST may exist; files already in it are overwritten (directories are not).
"""

import argparse
import fnmatch
import os
from pathlib import Path
import shutil
import subprocess
import sys

GITLINK_MODE = '160000'


class TrackedCopyError(Exception):
    """SRC is not a git work tree, or git could not list it."""


def _git(src, *args):
    env = {k: v for k, v in os.environ.items() if not k.startswith('GIT_')}
    return subprocess.run(['git', '-C', str(src), *args], env=env,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)


def _tracked_paths(src):
    top = _git(src, 'rev-parse', '--show-toplevel')
    if top.returncode != 0:
        raise TrackedCopyError('not a git work tree: ' + str(src) + ': '
                               + top.stderr.decode(errors='replace').strip())
    if Path(top.stdout.decode().strip()).resolve() != Path(src).resolve():
        raise TrackedCopyError('not the top of a git work tree: ' + str(src))
    listed = _git(src, 'ls-files', '-z', '--cached', '--stage')
    if listed.returncode != 0:
        raise TrackedCopyError('git ls-files failed in ' + str(src) + ': '
                               + listed.stderr.decode(errors='replace').strip())
    paths = []
    seen = set()
    for entry in listed.stdout.split(b'\0'):
        if not entry:
            continue
        meta, _, path = entry.partition(b'\t')
        mode = meta.split(b' ', 1)[0].decode()
        if mode == GITLINK_MODE or path in seen:
            continue
        seen.add(path)
        paths.append(os.fsdecode(path))
    return paths


def _excluded(rel, exclude):
    return any(fnmatch.fnmatch(part, pattern)
               for part in rel.split('/') for pattern in exclude)


def copy_tracked(src, dst, *, exclude=(), with_git=False):
    """Copy the tracked files of work tree SRC into DST; returns DST as a Path."""
    src, dst = Path(src), Path(dst)
    paths = _tracked_paths(src)
    dst.mkdir(parents=True, exist_ok=True)
    for rel in paths:
        if _excluded(rel, exclude):
            continue
        source = src / rel
        if not os.path.lexists(source):
            continue  # deleted in the working tree
        target = dst / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        if os.path.lexists(target):
            if target.is_dir() and not target.is_symlink():
                raise TrackedCopyError('a directory is in the way of tracked file '
                                       + rel + ' in ' + str(dst))
            target.unlink()
        if source.is_symlink():
            os.symlink(os.readlink(source), target)
        else:
            shutil.copy2(source, target)
    if with_git:
        git_path = src / '.git'
        if git_path.is_dir() and not git_path.is_symlink():
            shutil.copytree(git_path, dst / '.git', symlinks=True, dirs_exist_ok=True)
        else:
            shutil.copy2(git_path, dst / '.git', follow_symlinks=False)
    return dst


def main(argv=None):
    parser = argparse.ArgumentParser(description='Copy the tracked files of a git work tree.')
    parser.add_argument('src')
    parser.add_argument('dst')
    parser.add_argument('--exclude', action='append', default=[], metavar='NAME')
    parser.add_argument('--with-git', action='store_true')
    args = parser.parse_args(argv)
    try:
        copy_tracked(args.src, args.dst, exclude=args.exclude, with_git=args.with_git)
    except (TrackedCopyError, OSError) as exc:
        print('tracked_copy: ' + str(exc), file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
