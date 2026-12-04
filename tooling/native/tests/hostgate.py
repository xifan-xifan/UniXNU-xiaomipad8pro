"""Host capability gates shared by the tooling/native tests.

This suite is the gate for driver and policy changes, and it runs on two hosts: the
build Mac and the Windows agent host. Legs that shell out to /bin/sh, /bin/bash, xcrun
or a POSIX-only module cannot run on Windows, and they used to report ERROR there, so
the whole suite read FAILED every time and a real failure could not be told apart from
the platform noise. They now report as skipped with the missing capability named.

Skips are deliberate and named: on the Mac the same command must still run every one of
these legs, so a gate that goes red there is a broken test, not a platform fact.
"""

import importlib.util
import os
import shutil
import unittest


def has_posix_shell():
    return os.path.exists("/bin/sh")


def has_bash():
    return os.path.exists("/bin/bash") and shutil.which("bash") is not None


def has_xcrun():
    return shutil.which("xcrun") is not None


def has_cxx():
    return shutil.which("c++") is not None


def has_fcntl():
    return importlib.util.find_spec("fcntl") is not None


def skip_unless(condition, what):
    return unittest.skipUnless(condition, "needs %s, which this host does not have" % what)


def skip_class_unless(condition, what):
    """For use at the top of setUpClass, where a decorator cannot see the failure."""
    if not condition:
        raise unittest.SkipTest("needs %s, which this host does not have" % what)


POSIX_ONLY = skip_unless(os.name == "posix", "a POSIX host (epoch and time conversions)")
POSIX_SHELL = skip_unless(has_posix_shell(), "/bin/sh")
BASH = skip_unless(has_bash(), "/bin/bash")
FCNTL = skip_unless(has_fcntl(), "fcntl")
MACOS_ONLY = skip_unless(os.name == "posix" and has_xcrun() and has_cxx(),
                         "the macOS host toolchain (xcrun clang and c++)")
