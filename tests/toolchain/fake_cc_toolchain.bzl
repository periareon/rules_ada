"""A C/C++ toolchain configuration reduced to what an Ada link reads from it.

The analysis tests select it with `--extra_toolchains` to check which driver
links an Ada target and what the C/C++ toolchain contributes. Nothing is ever
run with it, so the tools are paths that need not exist; the linker driver is
`fake/bin/cc`, distinct from the fake Ada compiler `fake/bin/gcc`.
"""

load("@rules_cc//cc:action_names.bzl", "ACTION_NAMES")
load("@rules_cc//cc:cc_toolchain_config_lib.bzl", "feature", "flag_group", "flag_set", "tool_path")
load("@rules_cc//cc/common:cc_common.bzl", "cc_common")

_TOOLS = ["ar", "cpp", "gcc", "ld", "nm", "objdump", "strip"]

def _fake_cc_toolchain_config_impl(ctx):
    features = []
    if ctx.attr.link_flags:
        features.append(feature(
            name = "fake_link_flags",
            enabled = True,
            flag_sets = [flag_set(
                actions = [
                    ACTION_NAMES.cpp_link_executable,
                    ACTION_NAMES.cpp_link_dynamic_library,
                ],
                flag_groups = [flag_group(flags = ctx.attr.link_flags)],
            )],
        ))
    return cc_common.create_cc_toolchain_config_info(
        ctx = ctx,
        features = features,
        toolchain_identifier = ctx.label.name,
        target_system_name = "local",
        target_cpu = "k8",
        target_libc = "local",
        compiler = ctx.attr.compiler,
        builtin_sysroot = ctx.attr.sysroot or None,
        tool_paths = [tool_path(name = name, path = "fake/bin/cc") for name in _TOOLS],
    )

fake_cc_toolchain_config = rule(
    doc = "A C/C++ toolchain configuration with a compiler name and, optionally, a sysroot and link flags.",
    implementation = _fake_cc_toolchain_config_impl,
    attrs = {
        "compiler": attr.string(
            doc = "The value of `cc_toolchain.compiler`.",
            default = "gcc",
        ),
        "link_flags": attr.string_list(
            doc = "Flags the toolchain adds to every link.",
        ),
        "sysroot": attr.string(
            doc = "The sysroot, as a path relative to the execution root.",
        ),
    },
)
