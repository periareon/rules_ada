with AUnit;            use AUnit;
with AUnit.Test_Cases; use AUnit.Test_Cases;

package Math_Tests is
   type Math_Test is new Test_Case with null record;
   procedure Register_Tests (T : in out Math_Test);
   function Name (T : Math_Test) return Message_String;
end Math_Tests;
