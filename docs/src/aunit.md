# AUnit

[AUnit](https://github.com/AdaCore/aunit) is available as an `ada_library` at
`@rules_ada//aunit`. It is built from source with the same toolchain as the
code under test, so no extra `MODULE.bazel` setup is needed. The sources are
only fetched when a target depends on it.

The library selects the sources AUnit's own project file uses for the full
(native) runtime: full exception support, `Ada.Calendar` timing, native memory
management and file IO. It is built with `exports_bodies = True` so its
generics (`AUnit.Run`, `AUnit.Test_Caller`, ...) can be instantiated in your
test code.

## Example

Test cases live in a library; the test's main unit builds a suite and runs it
with a reporter, setting a non-zero exit status if anything failed.

```python
load("@rules_ada//ada:defs.bzl", "ada_library", "ada_test")

ada_library(
    name = "math_tests",
    srcs = [
        "math_tests.adb",
        "math_tests.ads",
    ],
    deps = [
        ":math",
        "@rules_ada//aunit",
    ],
)

ada_test(
    name = "math_aunit_test",
    srcs = ["math_aunit_test.adb"],
    deps = [
        ":math_tests",
        "@rules_ada//aunit",
    ],
)
```

```ada
with Ada.Command_Line;
with AUnit;             use AUnit;
with AUnit.Reporter.Text;
with AUnit.Run;
with AUnit.Test_Suites; use AUnit.Test_Suites;
with Math_Tests;

procedure Math_AUnit_Test is
   function Suite return Access_Test_Suite;

   function Suite return Access_Test_Suite is
      Result : constant Access_Test_Suite := new Test_Suite;
   begin
      Result.Add_Test (new Math_Tests.Add_Test);
      return Result;
   end Suite;

   function Run is new AUnit.Run.Test_Runner_With_Status (Suite);
   Reporter : AUnit.Reporter.Text.Text_Reporter;
begin
   if Run (Reporter) /= AUnit.Success then
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
   end if;
end Math_AUnit_Test;
```

Test types must be declared at library level (in a package, as above), not
inside the main procedure, or the allocators that add them to the suite are
rejected by the accessibility check.

A complete example is in
[`examples/simple`](https://github.com/periareon/rules_ada/tree/main/examples/simple).

## Version

The AUnit release is pinned in
[`ada/private/aunit/aunit.bzl`](https://github.com/periareon/rules_ada/blob/main/ada/private/aunit/aunit.bzl).
