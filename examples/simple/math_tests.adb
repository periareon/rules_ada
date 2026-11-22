with AUnit.Assertions; use AUnit.Assertions;
with Math;

package body Math_Tests is

   overriding function Name (T : Add_Test) return Message_String is
      pragma Unreferenced (T);
   begin
      return Format ("Math.Add");
   end Name;

   overriding procedure Run_Test (T : in out Add_Test) is
      pragma Unreferenced (T);
   begin
      Assert (Math.Add (2, 3) = 5, "Math.Add (2, 3) /= 5");
   end Run_Test;

   overriding function Name (T : Sub_Test) return Message_String is
      pragma Unreferenced (T);
   begin
      return Format ("Math.Sub");
   end Name;

   overriding procedure Run_Test (T : in out Sub_Test) is
      pragma Unreferenced (T);
   begin
      Assert (Math.Sub (5, 2) = 3, "Math.Sub (5, 2) /= 3");
   end Run_Test;

end Math_Tests;
