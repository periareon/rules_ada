with AUnit.Assertions; use AUnit.Assertions;
with Math;

package body Math_Tests is

   procedure Test_Add (T : in out AUnit.Test_Cases.Test_Case'Class) is
      pragma Unreferenced (T);
   begin
      Assert (Math.Add (2, 2) = 4, "2 + 2 /= 4");
      Assert (Math.Add (-3, 3) = 0, "-3 + 3 /= 0");
   end Test_Add;

   procedure Register_Tests (T : in out Math_Test) is
   begin
      AUnit.Test_Cases.Registration.Register_Routine
        (T, Test_Add'Access, "Add sums its operands");
   end Register_Tests;

   function Name (T : Math_Test) return Message_String is
      pragma Unreferenced (T);
   begin
      return Format ("Math_Tests");
   end Name;

end Math_Tests;
