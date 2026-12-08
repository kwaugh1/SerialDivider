----------------------------------------------------------------------------------
--
-- Student: Katelyn Waugh
--
-- Module Name:    SerialDivider - Behavioral 
--
-- Description: 
--
-- Dependencies: 
--
-- Revision History: 
--   
--
----------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;


entity SerialDivider is

	port (
		nCalculate   : in   std_logic;
		Divisor      : in   std_logic;
		KeypadRdy    : in   std_logic;
		Keypad       : in   std_logic_vector(3 downto 0);
		HexDigit     : out  std_logic_vector(3 downto 0);
		DecoderEn    : out  std_logic;
		DecoderBits  : out  std_logic_vector(3 downto 0);
		clk          : in   std_logic
		);
		
end SerialDivider;

architecture Behavioral of SerialDivider is

	-- keypad signals
	signal HaveKey : std_logic := '0';
	signal KeypadRdyS : std_logic_vector(2 downto 0)
					   := (others => '0');

	-- calculate button signals
	signal CalculateS : std_logic_vector(2 downto 0)
						:= (others => '1');
	signal Go : std_logic := '0';
	
	-- LED multiplexing signals
	signal MuxCntr : unsigned(9 downto 0)
					 := (others => '0');
	signal CurDigit : std_logic_vector(3 downto 0)
					  := "0011";

	-- main 48-bit circular shift register
	-- when aligned:
	-- Bits 15-0  : Dividend
	-- Bits 31-16 : Divisor
	-- Bits 47-32 : Quotient
	signal DigitBits : std_logic_vector(47 downto 0)
					   := (others => '0');

	-- partial remainder register
	signal RemainderReg : std_logic_vector(16 downto 0)
						  := (others => '0');

	-- divider controller
	type StateType is (
		IDLE, INIT, RUN1, RUN2, RUN3,
		FIXREM, DONE
	);

	signal CurrentState : StateType := IDLE;
	
	-- tests if divisor equals zero as a shared signal
	signal DivisorZero : std_logic;

	-- one-bit adder/subtracter signals
	signal Subtract : std_logic := '1';
	signal CarryFlag : std_logic := '0';
	signal DivisorBit : std_logic;
	signal ModifiedBit : std_logic;
	signal CalcResultBit : std_logic;
	signal CalcCarryOut : std_logic;
	
	-- display and input control
	signal Busy : std_logic;
	signal KeyInEn : std_logic := '0';

	-- extra credit control signals
	signal ResultValid : std_logic := '0';
	signal DivideError : std_logic := '0';
	signal ShowRemainder : std_logic;
	
	-- Register shift control signals
	signal DisplayShift  : std_logic := '0';
	signal DividendShift : std_logic := '0';
	signal DivisorShift  : std_logic := '0';
	signal QuotientShift : std_logic;
	signal HoldDivisor   : std_logic;

begin

	-- divider status
	Busy <= '0' when CurrentState = IDLE or
					 CurrentState = DONE
			else '1';

	QuotientShift <= '1' when CurrentState = RUN3
		else '0';
		
	HoldDivisor <= not (DisplayShift or DivisorShift);
		
	-- keypad synchronization and edge detection
	process(clk)
	begin
		if rising_edge(clk) then
			KeypadRdyS <= KeypadRdyS(1 downto 0)
						  & KeypadRdy;

			if CurrentState /= IDLE then
				HaveKey <= '0';

			elsif KeyInEn = '1' then
				HaveKey <= '0';

			elsif KeypadRdyS(2 downto 1) = "01" then
				HaveKey <= '1';
			end if;

		end if;
	end process;

	-- calculate button synchronization
	-- store a calculation request until the display
	-- register is aligned

	process(clk)
	begin
		if rising_edge(clk) then
			CalculateS <= CalculateS(1 downto 0)
						  & nCalculate;

			if CurrentState /= IDLE then
				Go <= '0';

			elsif Go = '1' and CurDigit = "0011"
				  and MuxCntr = 0 then
				Go <= '0';

			elsif CalculateS(2 downto 1) = "10" then
				Go <= '1';
			end if;
		end if;
	end process;

	-- one-bit adder/subtracter
	-- zero-extend the unsigned divisor to 17 bits
	DivisorBit <= '0' when MuxCntr(4) = '1'
		else DigitBits(16);

	ModifiedBit <= DivisorBit xor Subtract;

	CalcResultBit <= RemainderReg(0) xor
					 ModifiedBit xor CarryFlag;
	CalcCarryOut <=
		(RemainderReg(0) and CarryFlag) or
		(RemainderReg(0) and ModifiedBit) or
		(ModifiedBit and CarryFlag);
		
	-- divisor is zero (valid when the register is aligned)
	DivisorZero <= '1' when DigitBits(31 downto 16) = x"0000"
		else '0';

	-- current display digit
	-- same sequence as the provided sample:
	-- 3,2,1,0,7,6,5,4,11,10,9,8
	
	process(clk)
	begin
		if rising_edge(clk) then

			if DisplayShift = '1' then

				CurDigit(0) <= not CurDigit(0);

				CurDigit(1) <= CurDigit(1)
							   xor not CurDigit(0);

				if std_match(CurDigit, "0-00") then
					CurDigit(2) <= not CurDigit(2);
				end if;
				
				if std_match(CurDigit, "-100") or
				   std_match(CurDigit, "1-00") then

					CurDigit(3) <= not CurDigit(3);

				end if;

			end if;

		end if;
	end process;
	
	-- registered shift control signals
	process(CLK)
	begin
		if rising_edge(CLK) then
		
			-- prepare keypad entry one clock early
			if CurrentState = IDLE and
				CalculateS(2) = '1' and
				HaveKey = '1' and
				MuxCntr = 1013 and
				((CurDigit = "0011" and Divisor = '0') or
				(CurDigit = "0111" and Divisor = '1')) then

				KeyInEn <= '1';
			else
				KeyInEn <= '0';

			end if;

			-- prepare display shift one clock early
			if Busy = '0' and MuxCntr = 1022 then
				DisplayShift <= '1';
			else
				DisplayShift <= '0';
			end if;

			-- prepare dividend rotation one clock early
			if CurrentState = INIT and
				DivisorZero = '0' then
				DividendShift <= '1';

			elsif CurrentState = RUN3 and
				MuxCntr(8 downto 5) /= 15 then
				DividendShift <= '1';
			else
				DividendShift <= '0';
			end if;
			
			-- prepare divisor rotation one clock early
			if CurrentState = RUN1 then
				DivisorShift <= '1';

			elsif CurrentState = RUN3 and
				MuxCntr(8 downto 5) = 15 and
				RemainderReg(16) = '1' then
				DivisorShift <= '1';

			elsif DivisorShift = '1' and
				MuxCntr(3 downto 0) /= "1111" then
				DivisorShift <= '1';

			else
				DivisorShift <= '0';

			end if;
		end if;
	end process;
	
	-- circular display register and arithmetic shifts
	process(CLK)
	begin
		if rising_edge(CLK) then

			-- dividend register
			if DisplayShift = '1' then

				DigitBits(15 downto 0) <=
					DigitBits(19 downto 4);

			elsif KeyInEn = '1' then

			DigitBits(15 downto 0) <=
					DigitBits(11 downto 0) & Keypad;

			elsif DividendShift = '1' then

				DigitBits(15 downto 0) <=
					DigitBits(14 downto 0) & DigitBits(15);

			end if;

			-- divisor register
			for i in 16 to 30 loop
				DigitBits(i) <=
					(DigitBits(i + 4) and DisplayShift)
					or
					(DigitBits(i + 1) and DivisorShift)
					or
					(DigitBits(i) and HoldDivisor);

			end loop;
			
			-- for bit 31, need to wrap around to bit 16 to preserve divisor
			DigitBits(31) <=
				(DigitBits(35) and DisplayShift)
				or
				(DigitBits(16) and DivisorShift)
				or
				(DigitBits(31) and HoldDivisor);

			-- quotient register
			if DisplayShift = '1' then

				DigitBits(47 downto 32) <=
					DigitBits(3 downto 0) & DigitBits(47 downto 36);

			elsif QuotientShift = '1' then
				DigitBits(47 downto 32) <=
					DigitBits(46 downto 32) & not RemainderReg(16);
			end if;
		end if;
	end process;		
	
	-- divider FSM and shift register operations

	process(clk)
	begin
		if rising_edge(clk) then
		
			-- increment counter for display multiplexing
			-- when division is not in progress
			if Busy = '0' then
				MuxCntr <= MuxCntr + 1;
			end if;

			case CurrentState is
			
				-- IDLE: keypad input and display shifting

				when IDLE =>

					if Go = '1' and CurDigit = "0011" 
					   and MuxCntr = 0 then
						CurrentState <= INIT;

					elsif KeyInEn = '1' then

						ResultValid <= '0';
						DivideError <= '0';

					end if;
				
				-- INIT: initialize division

				when INIT =>
					RemainderReg <= (others => '0');
					MuxCntr <= (others => '0');

					Subtract  <= '1';
					CarryFlag <= '1';

					ResultValid <= '0';

					-- detect division by zero
					if DivisorZero = '1' then
						DivideError <= '1';
						ResultValid <= '1';
						CurrentState <= DONE;

					else
						DivideError <= '0';
						CurrentState <= RUN1;

					end if;
				
				-- RUN1: shift next dividend bit into R

				when RUN1 =>
					
					-- shift remainder and bring in dividend bit
					RemainderReg <=
						RemainderReg(15 downto 0)& DigitBits(15);
						
					-- reset bit counter
					MuxCntr(4 downto 0) <= (others => '0');

					-- initialize carry for add/subtract
					CarryFlag <= Subtract;
					CurrentState <= RUN2;

				-- RUN2: serial addition or subtraction

				when RUN2 =>

					RemainderReg <= CalcResultBit
									& RemainderReg(16 downto 1);

					CarryFlag <= CalcCarryOut;
					
					-- complete the 17 bit arithmetic
					if MuxCntr(4) = '1' then
						CurrentState <= RUN3;

					else
						MuxCntr(4 downto 0) <= MuxCntr(4 downto 0) + 1;

					end if;

				-- RUN3: generate quotient bit
				
				when RUN3 =>

					-- determine next arithmetic operation
					Subtract <= not RemainderReg(16);

					if MuxCntr(8 downto 5) = 15 then

						-- correct negative final remainder
						if RemainderReg(16) = '1' then
						
							Subtract <= '0';
							CarryFlag <= '0';
							MuxCntr(4 downto 0) <= (others => '0');
							CurrentState <= FIXREM;

						else
							ResultValid <= '1';
							
							-- restart display multiplexing
							MuxCntr <= (others => '0');
							
							CurrentState <= DONE;

						end if;

					else
						-- increment iteration counter
						MuxCntr(8 downto 5) <= MuxCntr(8 downto 5) + 1;
						CurrentState <= RUN1;

					end if;
				
				-- FIXREM: add divisor to negative remainder

				when FIXREM =>

					RemainderReg <= CalcResultBit & RemainderReg(16 downto 1);
					CarryFlag <= CalcCarryOut;
					
					-- complete final remainder correction
					if MuxCntr(4) = '1' then

						ResultValid <= '1';
						
						-- restart display multiplexing
						MuxCntr <= (others => '0');
						
						CurrentState <= DONE;

					else
						MuxCntr(4 downto 0) <= MuxCntr(4 downto 0) + 1;

					end if;

				-- DONE: resume display multiplexing
				-- even if calculate is still pressed
				
				when DONE =>

					-- wait for calculate button release
					if CalculateS(2) = '1' then
						CurrentState <= IDLE;

					end if;
			end case;

		end if;
	end process;


	-- remainder display selection
	-- after calculation:
	-- Divisor = 0 : display quotient
	-- Divisor = 1 : display remainder
	
	ShowRemainder <= '1' when ResultValid = '1' and
							  DivideError = '0' and
							  Divisor = '1'
					 else '0';

	-- hexadecimal digit output
	-- normally output the low nibble of DigitBits,
	-- as in the provided sample

	process(DigitBits, RemainderReg, CurDigit,
			ShowRemainder, DivideError)
	begin

		HexDigit <= DigitBits(3 downto 0);
		
		if DivideError = '1' and CurDigit(3) = '1' then
			HexDigit <= x"E";

		elsif ShowRemainder = '1' then

			case CurDigit is

				when "1011" =>
					HexDigit <= RemainderReg(3 downto 0);

				when "1010" =>
					HexDigit <= RemainderReg(7 downto 4);

				when "1001" =>
					HexDigit <= RemainderReg(11 downto 8);
					
				when "1000" =>
					HexDigit <= RemainderReg(15 downto 12);

				when others =>
					null;
			end case;
		end if;
	end process;
	

	-- external display decoder outputs
	-- blank only during actual arithmetic

	DecoderBits <= CurDigit;

	DecoderEn <= not Busy;
	
end Behavioral;
