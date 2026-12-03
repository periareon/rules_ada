"""A toolchain around the GNAT installed on the host.

Unlike the hermetic toolchains, the compiler here runs from the host's
installation: the repository symlinks the tools and runtime files so actions
declare them as inputs, and the compiler driver finds its own backends
(gnat1, cc1, as, ld) where the host installed them.
"""

_ADA_GCC_ENV = "ADA_GCC"

_EXEC_OS = {
    "linux": "@platforms//os:linux",
}

_EXEC_CPU = {
    "aarch64": "@platforms//cpu:aarch64",
    "amd64": "@platforms//cpu:x86_64",
    "arm64": "@platforms//cpu:aarch64",
    "x86_64": "@platforms//cpu:x86_64",
}

_LOCAL_TOOLCHAIN_BUILD_TEMPLATE = """\
load("@rules_ada//ada:ada_toolchain.bzl", "ada_toolchain")

# Generated from the host GNAT: {compiler_path} ({version}).

filegroup(
    name = "ada_std",
    srcs = glob([
        "adalib/**",
        "adainclude/**",
    ]),
)

filegroup(
    name = "compiler_lib",
    srcs = glob(["gcc_lib/**"]),
)

ada_toolchain(
    name = "ada_toolchain",
    compiler = "bin/gcc",
    binder = "bin/gnatbind",
    ar = {ar},
    gcov = {gcov},
    ada_std = ":ada_std",
    compiler_lib = ":compiler_lib",
    static_runtime_lib = [{static_runtime_lib}],
    args = [
        "@rules_ada//ada/toolchains/args/elf:link_line",
        "@rules_ada//ada/toolchains/args/elf:linux_system_libs",
    ],
    known_features = ["@rules_ada//ada/toolchains/features:static_libgcc"],
    enabled_features = ["@rules_ada//ada/toolchains/features:static_libgcc"],
    target_triple = "{target_triple}",
)

toolchain(
    name = "local_gnat",
    exec_compatible_with = {exec_compatible_with},
    toolchain = ":ada_toolchain",
    toolchain_type = "@rules_ada//ada:toolchain_type",
    visibility = ["//visibility:public"],
)
"""

def _query(repository_ctx, tool, *args):
    """Run `tool args` and return its stripped stdout, or None on failure."""
    res = repository_ctx.execute([tool] + list(args))
    if res.return_code != 0:
        return None
    return res.stdout.strip()

def _existing_path(repository_ctx, value):
    """`value` as a path when it is absolute and exists, else None."""
    if not value or not value.startswith("/"):
        return None
    path = repository_ctx.path(value)
    return path if path.exists else None

def _has_ada_front_end(repository_ctx, gcc):
    return _existing_path(repository_ctx, _query(repository_ctx, gcc, "-print-prog-name=gnat1")) != None

def _versioned_suffix(path):
    """The `-<N>` suffix of a versioned tool name (`gnatbind-14` -> `-14`), or ""."""
    base = path.basename
    if "-" in base and base.rsplit("-", 1)[1].isdigit():
        return "-" + base.rsplit("-", 1)[1]
    return ""

def _sibling(gcc, tool):
    """The `tool` installed beside `gcc` under the same name pattern.

    `/usr/bin/x86_64-linux-gnu-gcc-14` gives
    `/usr/bin/x86_64-linux-gnu-<tool>-14`, falling back to `<tool>-14`, and
    `/usr/bin/gcc` gives `/usr/bin/<tool>`.
    """
    candidates = [
        gcc.basename.replace("gcc", tool, 1),
        tool + _versioned_suffix(gcc),
    ]
    for name in candidates:
        path = gcc.dirname.get_child(name)
        if path.exists:
            return path
    return None

def _find_gcc(repository_ctx):
    """The gcc driver with an Ada front end to use.

    `ADA_GCC` (a path or a name on `PATH`) wins. Otherwise the gcc matching
    the `gnatbind` on `PATH` is preferred, since distributions version GNAT
    separately from the default compiler: on Ubuntu 26.04 `gnat` is GNAT 14
    while `gcc` is GCC 15, which has no gnat1.
    """
    explicit = repository_ctx.getenv(_ADA_GCC_ENV)
    if explicit:
        gcc = _existing_path(repository_ctx, explicit) if "/" in explicit else repository_ctx.which(explicit)
        if not gcc:
            fail("rules_ada: {}={} does not exist".format(_ADA_GCC_ENV, explicit))
        if not _has_ada_front_end(repository_ctx, gcc):
            fail("rules_ada: {}={} has no Ada front end (gnat1); point it at the gcc that ships with GNAT".format(
                _ADA_GCC_ENV,
                explicit,
            ))
        return gcc

    candidates = []
    gnatbind = repository_ctx.which("gnatbind")
    if gnatbind:
        real = gnatbind.realpath
        suffix = _versioned_suffix(real)
        prefix = real.basename.removesuffix("gnatbind" + suffix)
        for name in [prefix + "gcc" + suffix, "gcc" + suffix]:
            path = repository_ctx.which(name)
            if path:
                candidates.append(path)
    for name in ["gcc", "gnatgcc"]:
        path = repository_ctx.which(name)
        if path:
            candidates.append(path)

    for gcc in candidates:
        if _has_ada_front_end(repository_ctx, gcc):
            return gcc
    fail(("rules_ada: no gcc with an Ada front end (gnat1) found; tried {}. Install GNAT, " +
          "or set {} to the gcc that ships with it.").format(
        ", ".join([str(c) for c in candidates]) or "nothing on PATH",
        _ADA_GCC_ENV,
    ))

def _find_gnatbind(repository_ctx, gcc, version):
    """The gnatbind that belongs to `gcc`, checked by major version."""
    gnatbind = _sibling(gcc, "gnatbind") or repository_ctx.which("gnatbind")
    if not gnatbind:
        fail("rules_ada: no gnatbind found beside {} or on PATH".format(gcc))

    # "GNATBIND 14.2.0", "GNATBIND 16.2.1 20261029 (Red Hat 16.2.1-3)"
    words = [w for w in (_query(repository_ctx, gnatbind, "--version") or "").split(" ") if w]
    bind_version = words[1] if len(words) > 1 else "unknown"
    if bind_version.split(".")[0] != version.split(".")[0]:
        fail("rules_ada: {} is GNAT {} but {} is GCC {}; install the matching pair or set {}".format(
            gnatbind,
            bind_version,
            gcc,
            version,
            _ADA_GCC_ENV,
        ))
    return gnatbind

def _gcc_file(repository_ctx, gcc, name):
    """`gcc -print-file-name=<name>` as a path, or None when gcc lacks it."""
    return _existing_path(repository_ctx, _query(repository_ctx, gcc, "-print-file-name=" + name))

def _local_ada_toolchains_impl(repository_ctx):
    os_constraint = None
    for name, constraint in _EXEC_OS.items():
        if repository_ctx.os.name.lower().startswith(name):
            os_constraint = constraint
    cpu_constraint = _EXEC_CPU.get(repository_ctx.os.arch)
    if not os_constraint or not cpu_constraint:
        fail("rules_ada: a host GNAT toolchain is not supported on {} {} yet".format(
            repository_ctx.os.name,
            repository_ctx.os.arch,
        ))

    # Re-run when the search inputs change.
    repository_ctx.getenv("PATH")

    gcc = _find_gcc(repository_ctx)
    version = _query(repository_ctx, gcc, "-dumpfullversion") or _query(repository_ctx, gcc, "-dumpversion")
    gnatbind = _find_gnatbind(repository_ctx, gcc, version)
    gcov = _sibling(gcc, "gcov")
    ar = repository_ctx.which("ar")

    adalib = _gcc_file(repository_ctx, gcc, "adalib")
    adainclude = _gcc_file(repository_ctx, gcc, "adainclude")
    libgcc = _existing_path(repository_ctx, _query(repository_ctx, gcc, "-print-libgcc-file-name"))
    if not adalib or not adainclude or not libgcc:
        fail("rules_ada: {} does not report its adalib, adainclude and libgcc.a".format(gcc))

    repository_ctx.symlink(gcc, "bin/gcc")
    repository_ctx.symlink(gnatbind, "bin/gnatbind")
    if ar:
        repository_ctx.symlink(ar, "bin/ar")
    if gcov:
        repository_ctx.symlink(gcov, "bin/gcov")
    repository_ctx.symlink(adalib, "adalib")
    repository_ctx.symlink(adainclude, "adainclude")

    # libgcov.a must sit beside libgcc.a: coverage links derive its path
    # from the libgcc.a entry of static_runtime_lib.
    repository_ctx.symlink(libgcc, "gcc_lib/libgcc.a")
    libgcov = _gcc_file(repository_ctx, gcc, "libgcov.a")
    if libgcov:
        repository_ctx.symlink(libgcov, "gcc_lib/libgcov.a")

    # Tasking runtime first, as in the hermetic toolchains. Some distributions
    # (Fedora) ship only the position-independent archives; either is exposed
    # as runtime/<lib>.a so link lines look the same on every host.
    static_runtime_lib = []
    for lib in ["libgnarl", "libgnat"]:
        found = [a for a in [lib + ".a", lib + "_pic.a"] if adalib.get_child(a).exists]
        if found:
            repository_ctx.symlink(adalib.get_child(found[0]), "runtime/{}.a".format(lib))
            static_runtime_lib.append("runtime/{}.a".format(lib))
        else:
            fail("rules_ada: {} has neither {}.a nor {}_pic.a; install the static GNAT runtime".format(
                adalib,
                lib,
                lib,
            ))
    static_runtime_lib.append("gcc_lib/libgcc.a")

    if cpu_constraint.endswith("aarch64"):
        libatomic = _gcc_file(repository_ctx, gcc, "libatomic.a")
        if libatomic:
            repository_ctx.symlink(libatomic, "gcc_lib/libatomic.a")
            static_runtime_lib.append("gcc_lib/libatomic.a")

    repository_ctx.file("BUILD.bazel", _LOCAL_TOOLCHAIN_BUILD_TEMPLATE.format(
        compiler_path = gcc,
        version = version,
        ar = "\"bin/ar\"" if ar else "None",
        gcov = "\"bin/gcov\"" if gcov else "None",
        static_runtime_lib = ", ".join(['"%s"' % f for f in static_runtime_lib]),
        target_triple = _query(repository_ctx, gcc, "-dumpmachine") or "",
        exec_compatible_with = repr([os_constraint, cpu_constraint]),
    ))

local_ada_toolchains = repository_rule(
    doc = "Creates an Ada toolchain around the GNAT installed on the host. " +
          "Set `ADA_GCC` to choose the gcc driver; otherwise the one matching " +
          "the `gnatbind` on `PATH` is used.",
    implementation = _local_ada_toolchains_impl,
    configure = True,
    local = True,
)
