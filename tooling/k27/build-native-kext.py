#!/usr/bin/env python3
"""Compile a driver as a relocatable arm64e kext object against the xnu-12377 build (same flags as the kernel's IOPlatformExpert.cpo).

    build-native-kext.py NAME SOURCE.cpp [SOURCE.cpp ...] [-I DIR ...] [--obj-link ios-obj-e]

Objects go to out/native-kexts/NAME/ (--out). The k27 KC builder (tooling/kc/build-kc-k27.sh) --native links them into the kernel collection (the driver refers to
classes of kexts of the collection, so it cannot be linked into the kernel).
"""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys

# UniXNU-piano: provenance in tooling/k27/UPSTREAM. The k27 tree (PIANO_K27_TREE, tooling/k27/k27_tree.py) is only read (the kernel
# objects' compile recipes); the objects go to this repository's out/native-kexts/NAME (--out), never into that tree.
from k27_tree import k27_tree
PIANO = Path(__file__).resolve().parents[2]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('name')
parser.add_argument('sources', nargs='+')
parser.add_argument('-I', dest='includes', action='append', default=[])
parser.add_argument('-D', dest='defines', action='append', default=[], help='NAME[=VALUE], or U:NAME to undefine')
parser.add_argument('--out', type=Path, help='output directory (default: out/native-kexts/NAME of this repository)')
parser.add_argument('--obj', default='k27-native-obj', help='kernel object tree under out/x12377/build/xnu')
parser.add_argument('--target', help='rewrite the recipe triple: a recipe kept from an older tree can pair --target=arm64e-apple-ios17.0.0 with its own -mios-version-min=27.0, which clang then rejects')
parser.add_argument('--compiler', help="the recipe names its own compiler; a host without that path (or with a clang that lacks Apple's warning spellings) builds with --compiler instead, as the Mac runs of 2026-11-21 did with xcrun -f clang")
parser.add_argument('--recipe-dir', type=Path, default=os.environ.get('K27_RECIPE_DIR') or None,
                    help='directory containing the relocated kernel compile recipes')
parser.add_argument('--c-recipe', default='bsd/DEVELOPMENT/bsd_init.o.json',
                    help="the kernel C file whose flags the C sources take (osfmk/DEVELOPMENT/startup.o.json for osfmk's private headers)")
parser.add_argument('--objects-extra', action='append', default=[], help='prebuilt .o files to add to the kext object list (a generated policy object, a C object built by a second run): the kernel collection links them with the rest')
parser.add_argument('--probe-warnings', action='store_true', help="drop the appended warning switches the compiler does not know (two of them are Apple-fork spellings; an unknown switch is fatal under the kernel's -Werror)")

def accepted(compiler, flag, cwd):
    # One switch at a time: a compiler that lacks an Apple-fork spelling makes it a fatal error under -Werror.
    probe = subprocess.run([compiler, flag, '-Werror', '-x', 'c', '-', '-c', '-o', os.devnull],
                           input='', cwd=cwd, capture_output=True, text=True)
    return probe.returncode == 0

# Two of the switches below are Apple-fork spellings; a plain clang knows the diagnostic under the upstream name.
AppleWarningSpellings = {'-Wno-missing-designated-field-initializers': '-Wno-missing-field-initializers'}


def upstream_accepted(upstream, apple, compiler):
    # Only substitute when the host clang reports the same diagnostic the fork's switch names.
    probe = subprocess.run([compiler, '-Werror=' + apple[len('-Wno-'):], '-x', 'c', '-', '-c', '-o', os.devnull],
                           input='', capture_output=True, text=True)
    if probe.returncode == 0:
        return False
    probe = subprocess.run([compiler, upstream, '-Werror', '-x', 'c', '-', '-c', '-o', os.devnull],
                           input='', capture_output=True, text=True)
    return probe.returncode == 0

args = parser.parse_args()
tree = args.recipe_dir or k27_tree() / 'out/x12377/build/xnu' / args.obj / 'DEVELOPMENT_ARM64_BCM2837'
recipes = {suffix: json.JSONDecoder().raw_decode((tree / name).read_text())[0]   # C sources build like the kernel's C files
           for suffix, name in (('.cpp', 'iokit/DEVELOPMENT/IOPlatformExpert.cpo.json'), ('.c', args.c_recipe))}
# Objects land in this repository; the compile runs in the recipe's own directory, so the output path is absolute.
out = (args.out or PIANO / 'out/native-kexts' / args.name).resolve()
out.mkdir(parents=True, exist_ok=True)
objects = []
for source in args.sources:
    source = Path(source).resolve()
    destination = out / (source.stem + '.o')
    record = recipes['.c' if source.suffix == '.c' else '.cpp']
    command, arguments, index = [], record['arguments'], 0
    while index < len(arguments):
        value = arguments[index]
        if value == record['file']:
            command.append(str(source))
        elif value == '-o':
            command += ['-o', str(destination)]
            index += 1
        elif value in ('-MF', '-MJ', '-MT', '-MQ'):
            index += 1
        elif value == '-Xclang' and arguments[index + 1].startswith('-W'):
            index += 1
        elif value not in ('-MD', '-MMD', '-MP', '-g') and not value.startswith('-W'):
            command.append(value)
        index += 1
    for include in args.includes:
        command += ['-I', str(Path(include).resolve())]
    # The headers several drivers share (PianoPowerContract.h: the power contract, docs/power.md §4), after the driver's own.
    command += ['-I', str(PIANO / 'package/include')]
    # The kext's name, for the shared protocols that tag their holder with it (PianoSpmi.h: the SPMI lock's owner word).
    command += [f'-DPIANO_KEXT_NAME="{args.name}"']
    for define in args.defines:
        command += ['-U', define[2:]] if define.startswith('U:') else ['-D', define]
    command += ['-Wall', '-Wextra', '-Werror', '-Wformat', '-Werror=format',
                '-Wno-unused-parameter', '-Wno-c99-designator', '-Wno-reorder-init-list',
                '-Wno-deprecated-enum-enum-conversion', '-Wno-unnecessary-virtual-specifier', '-Wno-missing-designated-field-initializers']
    if args.target: command = [('--target=' + args.target if a.startswith('--target=') else a) for a in command]
    if args.compiler: command[0] = args.compiler
    if args.probe_warnings:
        tail = command[command.index('-Wall'):]
        keep = [flag for flag in tail if accepted(command[0], flag, record['directory'])]
        for apple, upstream in AppleWarningSpellings.items():
            if apple not in keep and upstream not in keep and upstream_accepted(upstream, apple, command[0]):
                keep.append(upstream)   # the same diagnostic under a non-fork clang, and it fires in XNU's own headers
        command = command[:command.index('-Wall')] + keep
    override = '+-Wno-error=missing-designated-field-initializers'
    if args.probe_warnings and not accepted(command[0], '-Werror=missing-designated-field-initializers', record['directory']):
        override = '+-Wno-error=missing-field-initializers'   # the same diagnostic, upstream spelling
        if not accepted(command[0], '-Werror=missing-field-initializers', record['directory']):
            override = ''
    env = dict(os.environ, CCC_OVERRIDE_OPTIONS=override)
    # The kernel's recipe names its compiler and target (arm64e-apple-ios) but no sysroot: an SDKROOT from the caller's
    # environment (a macOS SDK) would become the sysroot and fail -Wincompatible-sysroot (host checklist run of 2026-11-13).
    env.pop('SDKROOT', None)
    result = subprocess.run(command, cwd=record['directory'], capture_output=True, text=True, env=env)
    if result.returncode:
        sys.exit(result.stdout + result.stderr)
    objects.append(str(destination))
objects += [str(Path(o).resolve()) for o in args.objects_extra]
(out / 'objects.json').write_text(json.dumps(objects, indent=1) + '\n')
print(f'{args.name}: {len(objects)} object(s) in {out}')
