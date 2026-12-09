# examples/simple

A standalone consumer of `rules_ada` showing the typical Bazel module setup with an
`ada_library`, an `ada_binary` that depends on it, and two `ada_test`s that exercise it: one
plain, one written with [AUnit](https://github.com/AdaCore/aunit) via `@rules_ada//aunit`.

The `MODULE.bazel` uses `local_path_override` so this directory builds against the
parent checkout of `rules_ada`. A downstream consumer would simply drop the
`local_path_override` and use a published version.

## Build and test

```bash
cd examples/simple
bazel build //:main
bazel test //:math_test //:math_aunit_test
```
