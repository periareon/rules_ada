with AUnit;            use AUnit;
with AUnit.Test_Cases; use AUnit.Test_Cases;

package Failing_Tests is
   type Failing_Test is new Test_Case with null record;
   procedure Register_Tests (T : in out Failing_Test);
   function Name (T : Failing_Test) return Message_String;
end Failing_Tests;
