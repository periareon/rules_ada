with AUnit;                   use AUnit;
with AUnit.Simple_Test_Cases; use AUnit.Simple_Test_Cases;

package Math_Tests is

   type Add_Test is new Test_Case with null record;
   overriding function Name (T : Add_Test) return Message_String;
   overriding procedure Run_Test (T : in out Add_Test);

   type Sub_Test is new Test_Case with null record;
   overriding function Name (T : Sub_Test) return Message_String;
   overriding procedure Run_Test (T : in out Sub_Test);

end Math_Tests;
