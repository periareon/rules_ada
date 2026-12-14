--  Runs a suite whose only routine fails an assertion and checks that AUnit
--  records exactly that failure, with its message. Passes when it does.

with Ada.Command_Line;
with Ada_Containers;     use type Ada_Containers.Count_Type;
with Ada.Text_IO;
with AUnit;                use AUnit;
with AUnit.Reporter.Text;
with AUnit.Run;
with AUnit.Test_Results;   use AUnit.Test_Results;
with AUnit.Test_Suites;    use AUnit.Test_Suites;
with Failing_Tests;

procedure Aunit_Failure_Test is
   Expected : constant String := "expected failure: 2 + 2 /= 5";

   function Suite return Access_Test_Suite;

   function Suite return Access_Test_Suite is
      Result : constant Access_Test_Suite := new Test_Suite;
   begin
      Result.Add_Test (new Failing_Tests.Failing_Test);
      return Result;
   end Suite;

   procedure Run is new AUnit.Run.Test_Runner_With_Results (Suite);

   Reporter : AUnit.Reporter.Text.Text_Reporter;
   Results  : AUnit.Test_Results.Result;
   Failed   : Result_Lists.List;

   procedure Fail (Message : String) is
   begin
      Ada.Text_IO.Put_Line ("FAIL: " & Message);
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
   end Fail;
begin
   Run (Reporter, Results);

   if Successful (Results) then
      Fail ("the failing suite was reported as successful");
   elsif Failure_Count (Results) /= 1 or else Error_Count (Results) /= 0
   then
      Fail ("expected exactly one failure and no errors");
   else
      Failures (Results, Failed);
      declare
         Got : constant String :=
           Result_Lists.First_Element (Failed).Failure.Message.all;
      begin
         if Got /= Expected then
            Fail ("failure message is """ & Got & """, expected """
                  & Expected & """");
         else
            Ada.Text_IO.Put_Line
              ("PASS: the failing suite reported its assertion");
         end if;
      end;
   end if;
end Aunit_Failure_Test;
