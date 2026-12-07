-- ============================================================================
-- uart_tb.vhd - тестбенч UART (Tx + Rx)
--  Тест 1: передавач -> незалежний монітор (бітова перевірка кадру 8N1).
--  Тест 2: байти з tb подаються на приймач (імітація зовнішнього пристрою).
--  Тест 1 (додатково): петля Tx -> другий приймач (loopback).
--  Тест 3: помилка кадру (стоп-біт = '0') -> frame_err.
-- ============================================================================
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity uart_tb is
end entity uart_tb;

architecture sim of uart_tb is
  constant CLK_PERIOD   : time    := 20 ns;                -- 50 МГц
  constant CLKS_PER_BIT : integer := 434;                  -- 50 МГц / 115200
  constant BIT_TIME     : time    := CLK_PERIOD * CLKS_PER_BIT;

  signal clk       : std_logic := '0';
  signal rst       : std_logic := '1';
  -- DUT: передавач
  signal tx_start  : std_logic := '0';
  signal tx_data   : std_logic_vector(7 downto 0) := (others => '0');
  signal tx_line   : std_logic;
  signal tx_busy   : std_logic;
  signal tx_done   : std_logic;
  -- DUT: приймач, що отримує дані від tb
  signal rx_line   : std_logic := '1';
  signal rx_data   : std_logic_vector(7 downto 0);
  signal rx_valid  : std_logic;
  signal frame_err : std_logic;
  -- DUT: приймач у петлі Tx -> Rx
  signal lb_data   : std_logic_vector(7 downto 0);
  signal lb_valid  : std_logic;
  signal lb_ferr   : std_logic;

  signal sim_done  : boolean := false;
  signal err_tx    : integer := 0;      -- лічильники помилок окремих перевірок
  signal err_rx    : integer := 0;
  signal err_lb    : integer := 0;

  function ival(v : std_logic_vector) return integer is
  begin
    return to_integer(unsigned(v));
  end function;
begin

  clk <= not clk after CLK_PERIOD / 2 when not sim_done;   -- генерація такту

  dut_tx : entity work.uart_tx
    generic map (CLKS_PER_BIT => CLKS_PER_BIT)
    port map (clk => clk, rst => rst, tx_start => tx_start, tx_data => tx_data,
              tx => tx_line, tx_busy => tx_busy, tx_done => tx_done);

  dut_rx : entity work.uart_rx
    generic map (CLKS_PER_BIT => CLKS_PER_BIT)
    port map (clk => clk, rst => rst, rx => rx_line, rx_data => rx_data,
              rx_valid => rx_valid, frame_err => frame_err);

  dut_loop : entity work.uart_rx
    generic map (CLKS_PER_BIT => CLKS_PER_BIT)
    port map (clk => clk, rst => rst, rx => tx_line, rx_data => lb_data,
              rx_valid => lb_valid, frame_err => lb_ferr);

  ---------------------------------------------------------------------------
  -- Основний сценарій
  ---------------------------------------------------------------------------
  stim : process
    type byte_arr is array (natural range <>) of std_logic_vector(7 downto 0);
    constant TEST_BYTES : byte_arr := (x"55", x"A3", x"FF", x"00", x"3C");

    -- імітація зовнішнього передавача: start + 8 біт (LSB) + stop
    procedure send_to_rx(b : std_logic_vector(7 downto 0); stop : std_logic := '1') is
    begin
      rx_line <= '0'; wait for BIT_TIME;                    -- старт-біт
      for i in 0 to 7 loop
        rx_line <= b(i); wait for BIT_TIME;
      end loop;
      rx_line <= stop; wait for BIT_TIME;                   -- стоп-біт
      rx_line <= '1'; wait for BIT_TIME;                    -- пауза між кадрами
    end procedure;
  begin
    rst <= '1';
    wait for 10 * CLK_PERIOD;
    rst <= '0';
    wait for 10 * CLK_PERIOD;

    report "=== Test 1: Tx -> monitor, Tx -> loopback Rx ===";
    for k in TEST_BYTES'range loop
      wait until rising_edge(clk);
      tx_data  <= TEST_BYTES(k);
      tx_start <= '1';
      wait until rising_edge(clk);
      tx_start <= '0';
      wait until tx_done = '1';                              -- чекаємо кінець кадру
      wait for 2 * CLK_PERIOD;
    end loop;

    report "=== Test 2: external device -> Rx ===";
    for k in TEST_BYTES'range loop
      send_to_rx(TEST_BYTES(k));
    end loop;

    report "=== Test 3: framing error ===";
    send_to_rx(x"81", stop => '0');
    rx_line <= '1';
    wait for 4 * BIT_TIME;

    wait for 5 * BIT_TIME;
    if err_tx + err_rx + err_lb = 0 then
      report "TEST PASSED: all checks OK" severity note;
    else
      report "TEST FAILED: errors = " & integer'image(err_tx + err_rx + err_lb) severity failure;
    end if;
    sim_done <= true;
    wait;
  end process stim;

  ---------------------------------------------------------------------------
  -- Монітор лінії TX: незалежно від DUT збирає кадр і перевіряє його вміст
  ---------------------------------------------------------------------------
  tx_monitor : process
    type byte_arr is array (natural range <>) of std_logic_vector(7 downto 0);
    constant EXPECT : byte_arr := (x"55", x"A3", x"FF", x"00", x"3C");
    variable got : std_logic_vector(7 downto 0);
  begin
    for k in EXPECT'range loop
      wait until falling_edge(tx_line);                      -- початок старт-біта
      wait for BIT_TIME / 2;                                 -- середина старт-біта
      assert tx_line = '0' report "TX: start bit is not 0" severity error;
      if tx_line /= '0' then err_tx <= err_tx + 1; end if;
      for i in 0 to 7 loop
        wait for BIT_TIME;
        got(i) := tx_line;
      end loop;
      wait for BIT_TIME;                                     -- середина стоп-біта
      if tx_line /= '1' or got /= EXPECT(k) then
        report "TX monitor: mismatch, expected " & integer'image(ival(EXPECT(k))) &
               " got " & integer'image(ival(got)) severity error;
        err_tx <= err_tx + 1;
      else
        report "TX monitor: byte " & integer'image(ival(got)) & " OK";
      end if;
    end loop;
    wait;
  end process tx_monitor;

  ---------------------------------------------------------------------------
  -- Перевірка приймача, що отримує байти від tb
  ---------------------------------------------------------------------------
  rx_check : process
    type byte_arr is array (natural range <>) of std_logic_vector(7 downto 0);
    constant EXPECT : byte_arr := (x"55", x"A3", x"FF", x"00", x"3C");
  begin
    for k in EXPECT'range loop
      wait until rx_valid = '1';
      if rx_data /= EXPECT(k) then
        report "RX: mismatch, expected " & integer'image(ival(EXPECT(k))) &
               " got " & integer'image(ival(rx_data)) severity error;
        err_rx <= err_rx + 1;
      else
        report "RX: byte " & integer'image(ival(rx_data)) & " OK";
      end if;
      wait until rx_valid = '0';
    end loop;
    wait until frame_err = '1';
    report "RX: framing error detected (expected)";
    wait;
  end process rx_check;

  ---------------------------------------------------------------------------
  -- Перевірка loopback-приймача (Tx -> Rx)
  ---------------------------------------------------------------------------
  lb_check : process
    type byte_arr is array (natural range <>) of std_logic_vector(7 downto 0);
    constant EXPECT : byte_arr := (x"55", x"A3", x"FF", x"00", x"3C");
  begin
    for k in EXPECT'range loop
      wait until lb_valid = '1';
      if lb_data /= EXPECT(k) then
        report "LOOPBACK: mismatch, expected " & integer'image(ival(EXPECT(k))) &
               " got " & integer'image(ival(lb_data)) severity error;
        err_lb <= err_lb + 1;
      else
        report "LOOPBACK: byte " & integer'image(ival(lb_data)) & " OK";
      end if;
      wait until lb_valid = '0';
    end loop;
    wait;
  end process lb_check;

end architecture sim;
