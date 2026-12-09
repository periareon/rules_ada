with AUnit.Assertions; use AUnit.Assertions;
with Math;

package body Failing_Tests is

   procedure Test_Wrong_Sum (T : in out AUnit.Test_Cases.Test_Case'Class) is
      pragma Unreferenced (T);
   begin
      Assert (Math.Add (2, 2) = 5, "expected failure: 2 + 2 /= 5");
   end Test_Wrong_Sum;

   procedure Register_Tests (T : in out Failing_Test) is
   begin
      AUnit.Test_Cases.Registration.Register_Routine
        (T, Test_Wrong_Sum'Access, "Add is checked against a wrong sum");
   end Register_Tests;

   function Name (T : Failing_Test) return Message_String is
      pragma Unreferenced (T);
   begin
      return Format ("Failing_Tests");
   end Name;

end Failing_Tests;
