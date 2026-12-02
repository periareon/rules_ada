"""Ada rules."""

load("@rules_cc//cc:action_names.bzl", "ACTION_NAMES")
load("@rules_cc//cc/common:cc_common.bzl", "cc_common")
load("@rules_cc//cc/common:cc_info.bzl", "CcInfo")
load(":actions.bzl", "ACTIONS")
load(":common.bzl", "ada_common")
load(":features.bzl", "ada_features")
load(":providers.bzl", "AdaInfo", "merge_ada_infos")
load(":toolchain.bzl", "TOOLCHAIN_TYPE")
load(":unit_naming.bzl", "collect_units")

_SRC_EXTENSIONS = [".ads", ".adb"]

_CC_TOOLCHAIN_TYPE = "@rules_cc//cc:toolchain_type"

def _cc_toolchain(ctx, extra_features = []):
    """The optional CC toolchain with a configured feature set, or None.

    The target's `features` are forwarded like `cc_binary` does, plus any
    `extra_features` (the linking mode for link actions).

    Args:
        ctx: rule context.
        extra_features: list[str] feature names requested in addition to
            `ctx.features`.

    Returns:
        struct(cc_toolchain, feature_configuration) or None when no CC
        toolchain is registered for the current platform.
    """
    cc_toolchain_info = ctx.toolchains[_CC_TOOLCHAIN_TYPE]
    if not cc_toolchain_info or not hasattr(cc_toolchain_info, "cc"):
        return None
    cc_toolchain = cc_toolchain_info.cc
    return struct(
        cc_toolchain = cc_toolchain,
        feature_configuration = cc_common.configure_features(
            ctx = ctx,
            cc_toolchain = cc_toolchain,
            requested_features = list(ctx.features) + extra_features,
            unsupported_features = ctx.disabled_features,
        ),
    )

def _cc_action_env(ctx, cc):
    """Get environment variables for link/archive actions.

    Starts with default_shell_env, then merges CC toolchain feature env
    vars on top (e.g., DEVELOPER_DIR, SDKROOT from apple_support).

    Args:
        ctx: rule context.
        cc: struct from _cc_toolchain, or None.

    Returns:
        dict[str, str]: the action environment.
    """
    env = dict(ctx.configuration.default_shell_env)
    if cc:
        env.update(cc_common.get_environment_variables(
            feature_configuration = cc.feature_configuration,
            action_name = ACTION_NAMES.cpp_link_static_library,
            variables = cc_common.empty_variables(),
        ))
    return env

def _cc_coverage_link_flags(cc):
    """Derive LLVM profile runtime link flags from the CC toolchain.

    On macOS, C dependencies compiled by Apple clang get LLVM profile
    instrumentation during coverage builds. The GNAT gcc linker needs
    the LLVM profile runtime library to resolve those symbols.

    This derives the library path from the CC toolchain's built-in
    include directories (already discovered by rules_cc's cc_configure
    extension) rather than executing any commands.

    Args:
        cc: struct from _cc_toolchain, or None.
    """
    if not cc or cc.cc_toolchain.compiler != "clang":
        return []
    for d in cc.cc_toolchain.built_in_include_directories:
        if "/lib/clang/" in d and d.endswith("/include"):
            return [d.removesuffix("/include") + "/lib/darwin/libclang_rt.profile_osx.a"]
    return []

def _macos_deployment_target(cc):
    """The macOS deployment target of the CC toolchain, if it declares one.

    apple_support's toolchains compile with `-target <arch>-apple-macosx<v>`
    (or an explicit `-mmacosx-version-min=`), while GNAT's driver defaults to
    the release it was built on and ld then warns for every object "built
    for newer macOS version than being linked". The version is exposed to
    the link line as the `macos_deployment_target` variable so the darwin
    arg sets can pass the same minimum; `--macos_minimum_os` lowers both
    together. Nothing is derived without a CC toolchain or when its compile
    line carries no Apple target, so other platforms see `None`.

    Args:
        cc: struct from _cc_toolchain, or None.

    Returns:
        str or None: the version, e.g. `15.0`.
    """
    if not cc:
        return None
    argv = cc_common.get_memory_inefficient_command_line(
        feature_configuration = cc.feature_configuration,
        action_name = ACTION_NAMES.c_compile,
        variables = cc_common.create_compile_variables(
            feature_configuration = cc.feature_configuration,
            cc_toolchain = cc.cc_toolchain,
        ),
    )
    for i, arg in enumerate(argv):
        for prefix in ("-mmacosx-version-min=", "-mmacos-version-min="):
            if arg.startswith(prefix):
                return arg[len(prefix):] or None
        if arg == "-target" and i + 1 < len(argv) and "-apple-macosx" in argv[i + 1]:
            return argv[i + 1].split("-apple-macosx", 1)[1] or None
    return None

# `cc_toolchain.compiler` values of toolchains that drive MSVC's link.exe,
# which reads neither GNAT's (MinGW) objects nor its runtime archives.
_MSVC_COMPILERS = ("msvc-cl", "clang-cl")

def _cc_linker(ctx, ada_toolchain, cc, action):
    """The CC toolchain's linker driver for an Ada link, if it is to be used.

    Like rules_rust, the rules prefer to link through the C/C++ toolchain:
    its driver, with the flags it gives every `cc_binary` or
    `cc_shared_library`. An Ada executable is an ordinary link of objects
    and the GNAT runtime archives, and going through the same driver makes
    it agree with the C/C++ and Rust code it links on everything the
    toolchain decides: the linker, the sysroot (so the C library and its
    startup files), the C++ standard library and the hardening flags. The
    Ada compiler's own driver knows none of that and links against the
    build machine instead.

    `ada_toolchain.linker_preference` decides: `gnat` never uses the CC
    toolchain, `cc` requires it, and unset uses it when there is one that
    can link GNAT objects (MSVC cannot).

    Args:
        ctx: rule context with the `cpp` fragment.
        ada_toolchain: AdaToolchainInfo provider.
        cc: struct from _cc_toolchain, or None.
        action: str, `link_executable` or `link_shared_library`.

    Returns:
        struct(tool, flags, files) or None: the driver's path, the link
        flags of the CC toolchain (including `--linkopt`) and the files
        the driver needs. None means: link with the Ada compiler.
    """
    preference = ada_toolchain.linker_preference
    if preference == "gnat":
        return None
    if not cc:
        if preference == "cc":
            fail("{}: `linker_preference = \"cc\"` on {} needs a C/C++ toolchain, and none is configured for this platform".format(
                ctx.label,
                ada_toolchain.label,
            ))
        return None
    if not preference and cc.cc_toolchain.compiler in _MSVC_COMPILERS:
        return None

    shared = action == ACTIONS.link_shared_library
    action_name = ACTION_NAMES.cpp_link_dynamic_library if shared else ACTION_NAMES.cpp_link_executable

    # No output, libraries or rpaths: those stay with the Ada toolchain's
    # args. What is left is what the CC toolchain adds to any link.
    variables = cc_common.create_link_variables(
        feature_configuration = cc.feature_configuration,
        cc_toolchain = cc.cc_toolchain,
        is_linking_dynamic_library = shared,
        user_link_flags = ctx.fragments.cpp.linkopts,
    )
    return struct(
        tool = cc_common.get_tool_for_action(
            feature_configuration = cc.feature_configuration,
            action_name = action_name,
        ),
        flags = cc_common.get_memory_inefficient_command_line(
            feature_configuration = cc.feature_configuration,
            action_name = action_name,
            variables = variables,
        ),
        files = cc.cc_toolchain.all_files,
    )

def _coverage_link_flags(ada_toolchain, cc, coverage_enabled):
    """Coverage runtime flags for a link, empty unless coverage is on."""
    if not coverage_enabled:
        return []
    return ada_common.gcov_link_flags(ada_toolchain) + _cc_coverage_link_flags(cc)

def _cc_toolchain_ar(cc):
    """Get the archiver path and files from the CC toolchain, if available.

    Args:
        cc: struct from _cc_toolchain, or None.

    Returns:
        struct with ar_path (str) and all_files (depset), or None.
    """
    if not cc:
        return None
    ar_path = cc_common.get_tool_for_action(
        feature_configuration = cc.feature_configuration,
        action_name = ACTION_NAMES.cpp_link_static_library,
    )
    return struct(ar_path = ar_path, all_files = cc.cc_toolchain.all_files)

def _shared_library_linker_input(ctx, cc, shared_lib):
    """Describe a freshly linked shared library for CcInfo consumers.

    With a CC toolchain available the library is exposed as a proper
    dynamic `LibraryToLink`, so cc_binary and ada_binary consumers link it
    dynamically and know to set up rpaths and runfiles. Without one,
    cc_common cannot describe a dynamic library and the path is passed
    verbatim as a link flag.

    Args:
        ctx: rule context.
        cc: struct from _cc_toolchain, or None.
        shared_lib: File, the linked shared library.
    """
    if cc:
        return ada_common.create_linker_input(
            owner = ctx.label,
            libraries = depset([cc_common.create_library_to_link(
                actions = ctx.actions,
                feature_configuration = cc.feature_configuration,
                cc_toolchain = cc.cc_toolchain,
                dynamic_library = shared_lib,
            )]),
        )
    return ada_common.create_linker_input(
        owner = ctx.label,
        user_link_flags = depset([shared_lib.path]),
        additional_inputs = depset([shared_lib]),
    )

def _dynamic_only_linking_context(linking_contexts):
    """Keep only the shared-library parts of dependency linking contexts.

    Static archives and link flags of an `ada_shared_library`'s deps are
    absorbed into the .so itself; forwarding them would make consumers link
    a second, static copy of that code. Shared libraries the .so links
    against must still reach the consumer so they are present at runtime.
    """
    linker_inputs = []
    for lc in linking_contexts:
        for linker_input in lc.linker_inputs.to_list():
            dynamic_libs = [
                lib
                for lib in linker_input.libraries
                if lib.dynamic_library and not lib.static_library and not lib.pic_static_library
            ]
            if dynamic_libs:
                linker_inputs.append(ada_common.create_linker_input(
                    owner = linker_input.owner,
                    libraries = depset(dynamic_libs),
                ))
            elif not linker_input.libraries and any([
                ada_common.is_dynamic_library(f)
                for f in linker_input.additional_inputs
            ]):
                # The no-CC-toolchain fallback of _shared_library_linker_input.
                linker_inputs.append(linker_input)
    return ada_common.create_linking_context(linker_inputs = depset(linker_inputs))

def _create_instrumented_files_info(ctx, metadata_files = [], source_attributes = ["srcs"]):
    """Create an InstrumentedFilesInfo provider for code coverage support."""
    return coverage_common.instrumented_files_info(
        ctx,
        source_attributes = source_attributes,
        dependency_attributes = ["deps", "data"],
        extensions = [ext.lstrip(".") for ext in _SRC_EXTENSIONS],
        metadata_files = ctx.files.srcs + metadata_files,
    )

_COMMON_ATTRS = {
    "compile_data": attr.label_list(
        doc = "Additional Ada source files needed during compilation but not compiled " +
              "independently (e.g., subunit bodies referenced via 'separate').",
        allow_files = _SRC_EXTENSIONS,
    ),
    "copts": attr.string_list(
        doc = "Additional compiler flags for Ada compilation (e.g., `-gnatwa`, `-O2`).",
    ),
    "data": attr.label_list(
        doc = "Additional files needed at runtime.",
        allow_files = True,
    ),
    "deps": attr.label_list(
        doc = "Dependencies. Can be Ada targets (`AdaInfo`) or C/C++ targets (CcInfo).",
        providers = [
            [CcInfo],
            [AdaInfo],
        ],
    ),
    "linkopts": attr.string_list(
        doc = "Additional linker flags.",
    ),
    "srcs": attr.label_list(
        doc = "Ada source files (.ads specs and .adb bodies).",
        allow_files = _SRC_EXTENSIONS,
    ),
    "subunits": attr.label_list(
        allow_files = [".adb"],
        doc = "Body files that are `separate` subunits, listed explicitly to bypass " +
              "the hyphen-stem heuristic. Files listed here MUST also appear in `srcs`. " +
              "They flow as inputs to their parent unit's compile but get no standalone " +
              "compile action.",
    ),
}

_EXPORTS_BODIES_ATTR = {
    "exports_bodies": attr.bool(
        default = False,
        doc = "If True, this library's body sources flow into downstream compile inputs. " +
              "Set this on libraries whose public API exposes generics, since cross-unit " +
              "generic instantiation requires the generic body at the instantiation site's " +
              "compile time.",
    ),
}

def _split_units(srcs, explicit_subunits):
    """Group sources into compilation units and subunits.

    Args:
        srcs: list[File] of .ads/.adb sources.
        explicit_subunits: list[File] from the `subunits` attribute.

    Returns:
        tuple of (units_by_stem, subunits) as produced by collect_units,
        with the explicit subunits appended.
    """
    explicit_subunit_set = {f.path: True for f in explicit_subunits}
    auto_srcs = [s for s in srcs if s.path not in explicit_subunit_set]
    units_by_stem, heuristic_subunits = collect_units(auto_srcs)
    return units_by_stem, heuristic_subunits + explicit_subunits

def _collect_deps(deps):
    """Extract dependency info from a list of dep targets.

    Returns a struct with dep_view (merged AdaInfo fields) and the
    linking_contexts collected from AdaInfo and CcInfo providers.
    """
    linking_contexts = []
    for dep in deps:
        if AdaInfo in dep:
            linking_contexts.append(dep[AdaInfo].cc_info.linking_context)
        elif CcInfo in dep:
            linking_contexts.append(dep[CcInfo].linking_context)

    return struct(
        dep_view = merge_ada_infos(deps),
        linking_contexts = linking_contexts,
    )

def _build_runfiles(ctx):
    """Merge runfiles from data deps and library deps."""
    runfiles = ctx.runfiles()
    for data_dep in ctx.attr.data:
        runfiles = runfiles.merge(ctx.runfiles(transitive_files = data_dep[DefaultInfo].files))
        runfiles = runfiles.merge(data_dep[DefaultInfo].default_runfiles)
    for dep in ctx.attr.deps:
        if DefaultInfo in dep:
            runfiles = runfiles.merge(dep[DefaultInfo].default_runfiles)
    return runfiles

def _compile_units(ctx, ada_toolchain, dep_view, units_by_stem, subunits, compile_data, coverage_enabled, pic):
    """Compile all units with spec/body split. Returns per-unit results."""
    all_specs = [u.spec for u in units_by_stem.values() if u.spec != None]
    all_bodies = [u.body for u in units_by_stem.values() if u.body != None]

    direct_spec_alis = []
    direct_body_alis = []
    direct_objects = []
    gcno_files = []
    units_out = []

    for stem in sorted(units_by_stem.keys()):
        u = units_by_stem[stem]
        sibling_sources = (
            [s for s in all_specs if s != u.spec] +
            [b for b in all_bodies if b != u.body] +
            subunits + compile_data
        )

        spec_ali = None
        body_ali = None
        obj = None

        if u.spec != None and u.body != None:
            spec_ali = ada_common.compile_interface(
                actions = ctx.actions,
                ada_toolchain = ada_toolchain,
                stem = stem,
                spec = u.spec,
                sibling_sources = sibling_sources,
                dep_view = dep_view,
                compile_flags = ctx.attr.copts,
                name = ctx.label.name,
            )
            direct_spec_alis.append(spec_ali)

        if u.body != None or u.spec != None:
            body_ali, obj, gcno = ada_common.compile_full(
                actions = ctx.actions,
                ada_toolchain = ada_toolchain,
                stem = stem,
                spec = u.spec,
                body = u.body,
                sibling_sources = sibling_sources,
                dep_view = dep_view,
                compile_flags = ctx.attr.copts,
                coverage_enabled = coverage_enabled,
                pic = pic,
                name = ctx.label.name,
            )
            direct_body_alis.append(body_ali)
            direct_objects.append(obj)
            if gcno:
                gcno_files.append(gcno)

        units_out.append(struct(
            stem = stem,
            spec = u.spec,
            body = u.body,
            spec_ali = spec_ali,
            body_ali = body_ali,
            object = obj,
        ))

    return struct(
        all_specs = all_specs,
        all_bodies = all_bodies,
        direct_spec_alis = direct_spec_alis,
        direct_body_alis = direct_body_alis,
        direct_objects = direct_objects,
        gcno_files = gcno_files,
        units_out = units_out,
        subunits = subunits,
    )

def _make_ada_info(result, dep_view, cc_info, exports_bodies = False, propagate_objects = True):
    """Construct the AdaInfo provider from compilation results.

    Args:
        result: struct from _compile_units.
        dep_view: struct from merge_ada_infos.
        cc_info: CcInfo to embed.
        exports_bodies: bool, whether body sources flow to consumers.
        propagate_objects: bool, whether this target's and its deps' objects
            are link inputs for consumers. False for shared libraries, whose
            objects live inside the .so and are reached through CcInfo.

    Returns:
        AdaInfo provider.
    """
    if propagate_objects:
        transitive_objects = depset(result.direct_objects, transitive = [dep_view.transitive_objects])
    else:
        transitive_objects = depset()
    direct_srcdirs = sorted({s.dirname: None for s in result.all_specs}.keys())
    direct_spec_alidirs = sorted({a.dirname: None for a in result.direct_spec_alis}.keys())
    direct_body_alidirs = sorted({a.dirname: None for a in result.direct_body_alis}.keys())

    direct_exported_bodies = (result.all_bodies + result.subunits) if exports_bodies else []

    return AdaInfo(
        cc_info = cc_info,
        direct_spec_alis = depset(result.direct_spec_alis),
        direct_body_alis = depset(result.direct_body_alis),
        direct_objects = depset(result.direct_objects),
        transitive_spec_alis = depset(result.direct_spec_alis, transitive = [dep_view.transitive_spec_alis]),
        transitive_body_alis = depset(result.direct_body_alis, transitive = [dep_view.transitive_body_alis]),
        transitive_objects = transitive_objects,
        transitive_specs = depset(result.all_specs, transitive = [dep_view.transitive_specs]),
        transitive_exported_bodies = depset(direct_exported_bodies, transitive = [dep_view.transitive_exported_bodies]),
        transitive_srcdirs = depset(direct_srcdirs, transitive = [dep_view.transitive_srcdirs]),
        transitive_spec_alidirs = depset(direct_spec_alidirs, transitive = [dep_view.transitive_spec_alidirs]),
        transitive_body_alidirs = depset(direct_body_alidirs, transitive = [dep_view.transitive_body_alidirs]),
        units = result.units_out,
    )

# --------------------------------------------------------------------------- #
# ada_library
# --------------------------------------------------------------------------- #

def _ada_library_impl(ctx):
    ada_toolchain = ctx.toolchains[TOOLCHAIN_TYPE].ada_toolchain
    cc = _cc_toolchain(ctx)

    dep_info = _collect_deps(ctx.attr.deps)
    dep_view = dep_info.dep_view

    units_by_stem, subunits = _split_units(ctx.files.srcs, ctx.files.subunits)
    result = _compile_units(
        ctx,
        ada_toolchain,
        dep_view,
        units_by_stem,
        subunits,
        ctx.files.compile_data,
        coverage_enabled = ctx.configuration.coverage_enabled,
        pic = False,
    )

    has_objects = len(result.direct_objects) > 0
    if has_objects:
        archive = ada_common.archive(
            actions = ctx.actions,
            ada_toolchain = ada_toolchain,
            objects = result.direct_objects,
            name = ctx.label.name,
            cc_toolchain = _cc_toolchain_ar(cc),
            env = _cc_action_env(ctx, cc),
        )
        lib_to_link = cc_common.create_library_to_link(
            actions = ctx.actions,
            static_library = archive,
            pic_static_library = archive,
        )
        linker_input = ada_common.create_linker_input(
            owner = ctx.label,
            libraries = depset([lib_to_link]),
        )
        own_linking_context = ada_common.create_linking_context(
            linker_inputs = depset([linker_input]),
        )
        merged_linking_context = ada_common.merge_linking_contexts(
            linking_contexts = [own_linking_context] + dep_info.linking_contexts,
        )
        files = [archive]
    else:
        merged_linking_context = ada_common.merge_linking_contexts(
            linking_contexts = dep_info.linking_contexts,
        )
        files = []

    cc_info = CcInfo(
        compilation_context = cc_common.create_compilation_context(),
        linking_context = merged_linking_context,
    )

    ada_info = _make_ada_info(result, dep_view, cc_info, exports_bodies = ctx.attr.exports_bodies)

    return [
        DefaultInfo(
            files = depset(files),
            default_runfiles = _build_runfiles(ctx),
        ),
        cc_info,
        ada_info,
        _create_instrumented_files_info(ctx, metadata_files = result.gcno_files),
    ]

_LIBRARY_ATTRS = _COMMON_ATTRS | _EXPORTS_BODIES_ATTR

ada_library = rule(
    doc = "Compiles Ada source files into a library. " +
          "This is the primary rule for Ada-to-Ada dependencies and cross-language " +
          "interop via CcInfo. Use `ada_static_library` or `ada_shared_library` " +
          "when you need to produce a specific artifact type for external consumption.",
    implementation = _ada_library_impl,
    attrs = _LIBRARY_ATTRS,
    toolchains = [
        TOOLCHAIN_TYPE,
        config_common.toolchain_type(_CC_TOOLCHAIN_TYPE, mandatory = False),
    ],
    fragments = ["cpp"],
    provides = [CcInfo, AdaInfo],
)

# --------------------------------------------------------------------------- #
# ada_static_library
# --------------------------------------------------------------------------- #

_ARTIFACT_LIBRARY_ATTRS = _COMMON_ATTRS | _EXPORTS_BODIES_ATTR | {
    "lib_name": attr.string(
        doc = "Library name for gnatbind -L (unique elaboration namespace). " +
              "Defaults to the target name.",
    ),
}

def _ada_static_library_impl(ctx):
    ada_toolchain = ctx.toolchains[TOOLCHAIN_TYPE].ada_toolchain
    cc = _cc_toolchain(ctx)

    dep_info = _collect_deps(ctx.attr.deps)
    dep_view = dep_info.dep_view

    units_by_stem, subunits = _split_units(ctx.files.srcs, ctx.files.subunits)

    coverage_enabled = ctx.configuration.coverage_enabled
    result = _compile_units(
        ctx,
        ada_toolchain,
        dep_view,
        units_by_stem,
        subunits,
        ctx.files.compile_data,
        coverage_enabled = coverage_enabled,
        pic = True,
    )

    lib_name = ctx.attr.lib_name if ctx.attr.lib_name else ctx.label.name

    has_objects = len(result.direct_objects) > 0

    if has_objects:
        binder_obj = ada_common.bind_library(
            actions = ctx.actions,
            ada_toolchain = ada_toolchain,
            unit_ali_files = result.direct_body_alis,
            dep_view = dep_view,
            lib_name = lib_name,
            name = ctx.label.name,
            label_package = ctx.label.package,
        )

        all_objects = result.direct_objects + [binder_obj]

        archive = ada_common.archive(
            actions = ctx.actions,
            ada_toolchain = ada_toolchain,
            objects = all_objects,
            name = ctx.label.name,
            cc_toolchain = _cc_toolchain_ar(cc),
            env = _cc_action_env(ctx, cc),
        )

        lib_to_link = cc_common.create_library_to_link(
            actions = ctx.actions,
            static_library = archive,
            pic_static_library = archive,
        )
        linker_input = ada_common.create_linker_input(
            owner = ctx.label,
            libraries = depset([lib_to_link]),
        )
        own_linking_context = ada_common.create_linking_context(
            linker_inputs = depset([linker_input]),
        )

        merged_linking_context = ada_common.merge_linking_contexts(
            linking_contexts = [own_linking_context] + dep_info.linking_contexts,
        )
        files = [archive]
    else:
        merged_linking_context = ada_common.merge_linking_contexts(
            linking_contexts = dep_info.linking_contexts,
        )
        files = []

    cc_info = CcInfo(
        compilation_context = cc_common.create_compilation_context(),
        linking_context = merged_linking_context,
    )

    ada_info = _make_ada_info(result, dep_view, cc_info, exports_bodies = ctx.attr.exports_bodies)

    return [
        DefaultInfo(
            files = depset(files),
            default_runfiles = _build_runfiles(ctx),
        ),
        cc_info,
        ada_info,
        _create_instrumented_files_info(ctx, metadata_files = result.gcno_files),
    ]

ada_static_library = rule(
    doc = "Compiles Ada source files into a static archive (.a) for external consumption.",
    implementation = _ada_static_library_impl,
    attrs = _ARTIFACT_LIBRARY_ATTRS,
    toolchains = [
        TOOLCHAIN_TYPE,
        config_common.toolchain_type(_CC_TOOLCHAIN_TYPE, mandatory = False),
    ],
    fragments = ["cpp"],
    provides = [CcInfo, AdaInfo],
)

# --------------------------------------------------------------------------- #
# ada_shared_library
# --------------------------------------------------------------------------- #

def _ada_shared_library_impl(ctx):
    ada_toolchain = ctx.toolchains[TOOLCHAIN_TYPE].ada_toolchain

    # A shared library is always "linkstatic", as cc_binary(linkshared = True).
    linking_mode = ada_features.linking_mode(ctx, True)
    features = ada_features.link_features(ctx, ada_toolchain, linking_mode)
    cc = _cc_toolchain(ctx, [linking_mode])

    dep_info = _collect_deps(ctx.attr.deps)
    dep_view = dep_info.dep_view

    units_by_stem, subunits = _split_units(ctx.files.srcs, ctx.files.subunits)

    coverage_enabled = ctx.configuration.coverage_enabled
    result = _compile_units(
        ctx,
        ada_toolchain,
        dep_view,
        units_by_stem,
        subunits,
        ctx.files.compile_data,
        coverage_enabled = coverage_enabled,
        pic = True,
    )

    lib_name = ctx.attr.lib_name if ctx.attr.lib_name else ctx.label.name

    has_objects = len(result.direct_objects) > 0

    if has_objects:
        binder_obj = ada_common.bind_library(
            actions = ctx.actions,
            ada_toolchain = ada_toolchain,
            unit_ali_files = result.direct_body_alis,
            dep_view = dep_view,
            lib_name = lib_name,
            name = ctx.label.name,
            label_package = ctx.label.package,
        )

        all_objects = result.direct_objects + [binder_obj]

        output_name = ada_common.artifact_name(ada_toolchain, "shared_library", ctx.label.name)

        # Toolchain runtime libraries staged next to the library; they ship
        # as default outputs and runfiles so a host that dlopens the library
        # from either location finds them.
        dynamic_runtime_libs = ada_common.stage_dynamic_runtime_libs(
            actions = ctx.actions,
            ada_toolchain = ada_toolchain,
            features = features,
            output_name = output_name,
        )

        shared_lib = ada_common.link(
            actions = ctx.actions,
            ada_toolchain = ada_toolchain,
            action = ACTIONS.link_shared_library,
            objects = all_objects,
            output_name = output_name,
            dep_linking_contexts = dep_info.linking_contexts,
            user_link_flags = ctx.attr.linkopts,
            coverage_link_flags = _coverage_link_flags(ada_toolchain, cc, coverage_enabled),
            macos_deployment_target = _macos_deployment_target(cc),
            cc_linker = _cc_linker(ctx, ada_toolchain, cc, ACTIONS.link_shared_library),
            features = features,
            dynamic_runtime_libs = dynamic_runtime_libs,
            env = _cc_action_env(ctx, cc),
            name = ctx.label.name,
        )

        own_linking_context = ada_common.create_linking_context(
            linker_inputs = depset([_shared_library_linker_input(ctx, cc, shared_lib)]),
        )

        merged_linking_context = ada_common.merge_linking_contexts(
            linking_contexts = [
                own_linking_context,
                _dynamic_only_linking_context(dep_info.linking_contexts),
            ],
        )
        files = [shared_lib] + dynamic_runtime_libs
    else:
        merged_linking_context = ada_common.merge_linking_contexts(
            linking_contexts = dep_info.linking_contexts,
        )
        files = []

    cc_info = CcInfo(
        compilation_context = cc_common.create_compilation_context(),
        linking_context = merged_linking_context,
    )

    # The objects (ours and our deps') are inside the .so; consumers must
    # reach that code through the shared library, not by relinking it.
    ada_info = _make_ada_info(
        result,
        dep_view,
        cc_info,
        exports_bodies = ctx.attr.exports_bodies,
        propagate_objects = not has_objects,
    )

    runfiles = _build_runfiles(ctx).merge(ctx.runfiles(files = files))

    return [
        DefaultInfo(
            files = depset(files),
            default_runfiles = runfiles,
        ),
        cc_info,
        ada_info,
        _create_instrumented_files_info(ctx, metadata_files = result.gcno_files),
    ]

ada_shared_library = rule(
    doc = "Compiles Ada source files into a shared (dynamic) library.",
    implementation = _ada_shared_library_impl,
    attrs = _ARTIFACT_LIBRARY_ATTRS,
    toolchains = [
        TOOLCHAIN_TYPE,
        config_common.toolchain_type(_CC_TOOLCHAIN_TYPE, mandatory = False),
    ],
    fragments = ["cpp"],
    provides = [CcInfo, AdaInfo],
)

# --------------------------------------------------------------------------- #
# ada_binary / ada_test (shared implementation)
# --------------------------------------------------------------------------- #

_EXECUTABLE_ATTRS = _COMMON_ATTRS | {
    "linkstatic": attr.bool(
        default = True,
        doc = "Prefer static linking for dependencies. Like `cc_binary`, this also selects the " +
              "`static_linking_mode` feature; `False` (or `--dynamic_mode=fully`) selects " +
              "`dynamic_linking_mode` instead.",
    ),
    "main": attr.label(
        doc = "Main Ada source file containing the entry point procedure. " +
              "It is compiled even if it is not listed in `srcs`. " +
              "If not set, the first .adb file in srcs is used.",
        allow_single_file = [".adb"],
    ),
}

def _executable_srcs(ctx):
    """Sources to compile for an executable: `srcs` plus `main` if absent from it."""
    srcs = list(ctx.files.srcs)
    if ctx.file.main and ctx.file.main not in srcs:
        srcs.append(ctx.file.main)
    return srcs

def _main_source(ctx, subunits):
    """The main program's source file: `main`, else the first body in `srcs`."""
    if ctx.file.main:
        return ctx.file.main
    for src in ctx.files.srcs:
        if src.extension == "adb" and src not in subunits:
            return src
    fail("No main unit found for %s. Set `main` or list a .adb source file." % ctx.label)

def _find_main_ali(ctx, main, direct_body_alis):
    """The ALI file produced for the main program's source."""
    main_stem = main.basename.rsplit(".", 1)[0]
    for ali in direct_body_alis:
        if ali.basename == main_stem + ".ali":
            return ali
    fail("rules_ada: main %s of %s did not produce a compilation unit. " % (main.path, ctx.label) +
         "Is it a `separate` subunit? Only standalone .adb bodies can be the main program.")

def _build_executable(ctx, is_test):
    """Shared implementation for ada_binary and ada_test."""
    ada_toolchain = ctx.toolchains[TOOLCHAIN_TYPE].ada_toolchain

    linking_mode = ada_features.linking_mode(ctx, ctx.attr.linkstatic)
    features = ada_features.link_features(ctx, ada_toolchain, linking_mode)
    cc = _cc_toolchain(ctx, [linking_mode])

    dep_info = _collect_deps(ctx.attr.deps)
    dep_view = dep_info.dep_view

    coverage_enabled = ctx.configuration.coverage_enabled

    units_by_stem, subunits = _split_units(_executable_srcs(ctx), ctx.files.subunits)
    main = _main_source(ctx, subunits)

    result = _compile_units(
        ctx,
        ada_toolchain,
        dep_view,
        units_by_stem,
        subunits,
        ctx.files.compile_data,
        coverage_enabled = coverage_enabled,
        pic = False,
    )

    main_ali = _find_main_ali(ctx, main, result.direct_body_alis)

    all_ali = depset(
        direct = result.direct_body_alis,
        transitive = [dep_view.transitive_body_alis],
    )

    all_sources = depset(
        direct = result.all_specs,
        transitive = [dep_view.transitive_specs],
    )

    binder_obj = ada_common.bind(
        actions = ctx.actions,
        ada_toolchain = ada_toolchain,
        main_ali = main_ali,
        all_ali_files = all_ali.to_list(),
        transitive_sources = all_sources.to_list(),
        name = ctx.label.name,
        label_package = ctx.label.package,
    )

    all_objects = result.direct_objects + [binder_obj]

    dep_objects = dep_view.transitive_objects.to_list()

    output_name = ada_common.artifact_name(ada_toolchain, "executable", ctx.label.name)

    # Toolchain runtime libraries staged next to the executable and carried
    # in its runfiles.
    dynamic_runtime_libs = ada_common.stage_dynamic_runtime_libs(
        actions = ctx.actions,
        ada_toolchain = ada_toolchain,
        features = features,
        output_name = output_name,
    )

    executable = ada_common.link(
        actions = ctx.actions,
        ada_toolchain = ada_toolchain,
        action = ACTIONS.link_executable,
        objects = all_objects + dep_objects,
        output_name = output_name,
        dep_linking_contexts = dep_info.linking_contexts,
        user_link_flags = ctx.attr.linkopts,
        link_deps_statically = ctx.attr.linkstatic,
        coverage_link_flags = _coverage_link_flags(ada_toolchain, cc, coverage_enabled),
        macos_deployment_target = _macos_deployment_target(cc),
        cc_linker = _cc_linker(ctx, ada_toolchain, cc, ACTIONS.link_executable),
        features = features,
        dynamic_runtime_libs = dynamic_runtime_libs,
        env = _cc_action_env(ctx, cc),
        name = ctx.label.name,
    )
    runfiles = _build_runfiles(ctx).merge(ctx.runfiles(files = dynamic_runtime_libs))

    providers = []
    if is_test:
        env = dict(ctx.attr.env)
        if coverage_enabled:
            gcov_file = ada_toolchain.gcov
            coverage_executable = ctx.executable._collect_cc_coverage
            env.setdefault("GCOV_PREFIX_STRIP", "0")
            env["GENERATE_LLVM_LCOV"] = "1"
            env["CC_CODE_COVERAGE_SCRIPT"] = coverage_executable.path
            coverage_runfiles = [coverage_executable]
            if gcov_file:
                env["ADA_GCOV_PATH"] = gcov_file.short_path
                env["COVERAGE_GCOV_PATH"] = gcov_file.short_path
                coverage_runfiles.append(gcov_file)
            runfiles = runfiles.merge(ctx.runfiles(files = coverage_runfiles))
        providers.append(RunEnvironmentInfo(
            environment = env,
            inherited_environment = ctx.attr.env_inherit,
        ))

    return providers + [
        DefaultInfo(
            files = depset([executable]),
            runfiles = runfiles,
            executable = executable,
        ),
        _create_instrumented_files_info(
            ctx,
            metadata_files = result.gcno_files,
            source_attributes = ["srcs", "main"],
        ),
    ]

def _ada_binary_impl(ctx):
    return _build_executable(ctx, is_test = False)

ada_binary = rule(
    doc = "Compiles Ada source files, binds them, and links into an executable.",
    implementation = _ada_binary_impl,
    attrs = _EXECUTABLE_ATTRS,
    toolchains = [
        TOOLCHAIN_TYPE,
        config_common.toolchain_type(_CC_TOOLCHAIN_TYPE, mandatory = False),
    ],
    fragments = ["cpp"],
    executable = True,
)

def _ada_test_impl(ctx):
    return _build_executable(ctx, is_test = True)

ada_test = rule(
    doc = "Compiles Ada source files, binds them, and links into a test executable. Run with `bazel test`.",
    implementation = _ada_test_impl,
    attrs = _EXECUTABLE_ATTRS | {
        "env": attr.string_dict(
            doc = "Environment variables to set when running the test.",
        ),
        "env_inherit": attr.string_list(
            doc = "Environment variables to inherit from the host environment.",
        ),
        "_collect_cc_coverage": attr.label(
            default = Label("//ada/private/coverage:collect_ada_coverage"),
            executable = True,
            cfg = "exec",
        ),
        "_lcov_merger": attr.label(
            cfg = "exec",
            default = configuration_field(fragment = "coverage", name = "output_generator"),
        ),
    },
    toolchains = [
        TOOLCHAIN_TYPE,
        config_common.toolchain_type(_CC_TOOLCHAIN_TYPE, mandatory = False),
    ],
    fragments = ["coverage", "cpp"],
    test = True,
)
