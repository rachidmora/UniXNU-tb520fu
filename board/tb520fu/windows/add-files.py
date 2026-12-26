#!/usr/bin/env python3
"""Copies one folder from Linux into the installed Windows, as a NEW folder C:\\NAME-HHMMSS. Nothing in Windows is replaced or deleted.

usage: sudo python3 add-files.py FOLDER            (check only)
       sudo python3 add-files.py FOLDER --apply
Refuses when a Windows partition is mounted or when Windows was not shut down properly. The partition table is not touched.
"""
import importlib.util, os, re, shutil, subprocess, sys, tempfile, time
from pathlib import Path

spec = importlib.util.spec_from_file_location('install_windows', Path(__file__).resolve().parent / 'install-windows.py')
base = importlib.util.module_from_spec(spec); spec.loader.exec_module(base)


def main():
    args = [a for a in sys.argv[1:] if a != '--apply']
    if len(args) != 1: sys.exit(__doc__)
    if os.geteuid(): base.stop('run with sudo')
    source = Path(args[0]).resolve()
    if not source.is_dir() or not re.fullmatch(r'[A-Za-z0-9-]{1,32}', source.name): base.stop(f'not a folder with a simple name: {source}')
    for t, package in {'ntfs-3g.probe': 'ntfs-3g', 'ntfscat': 'ntfs-3g', 'wimlib-imagex': 'wimtools'}.items():
        if not shutil.which(t): base.stop(f'missing {t}: sudo apt install {package}')
    files = sorted(p for p in source.rglob('*') if p.is_file())
    if any(p.is_symlink() for p in source.rglob('*')) or not files: base.stop('the folder is empty or contains links')
    before = base.layout()
    win = f'{base.DISK}{base.WIN[0]}'
    code = subprocess.run(['ntfs-3g.probe', '--readwrite', win]).returncode
    if code: base.stop(f'the Windows partition is not in a clean state (code {code}). Start Windows and use Shut down')
    name = f'{source.name}-{time.strftime("%H%M%S")}'
    print(f'{len(files)} files, {sum(p.stat().st_size for p in files) / 2**20:.1f} MiB -> C:\\{name}')
    if '--apply' not in sys.argv: print('All checks passed. Nothing was changed.'); return
    with tempfile.TemporaryDirectory(prefix='tb520add.') as t:
        root = Path(t) / 'root'; root.mkdir()
        shutil.copytree(source, root / name)
        base.run('wimlib-imagex', 'capture', root, Path(t) / 'a.wim', 'tb520', '--compress=none', stdout=subprocess.DEVNULL)
        base.run('wimlib-imagex', 'apply', Path(t) / 'a.wim', 1, win)
        os.sync()
        for p in files:
            back = subprocess.run(['ntfscat', win, f'/{name}/{p.relative_to(source)}'], capture_output=True, check=True).stdout
            if back != p.read_bytes(): sys.exit(f'FAILED: {p.name} reads back differently')
    if base.layout() != before: sys.exit('FAILED: the partition table changed')
    print(f'OK: every file read back equal. In Windows open C:\\{name}')


if __name__ == '__main__': main()
