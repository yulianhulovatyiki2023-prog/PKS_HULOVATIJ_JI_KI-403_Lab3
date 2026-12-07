-- ============================================================================
-- uart_top.vhd - верхній модуль UART (Tx + Rx), використовується для синтезу.
-- CLKS_PER_BIT обчислюється з частоти тактування та швидкості (бод).
-- ============================================================================
library ieee;
use ieee.std_logic_1164.all;

entity uart_top is
  generic (
    CLK_FREQ : positive := 50_000_000;      -- частота clk, Гц
    BAUD     : positive := 115_200          -- швидкість UART, бод
  );
  port (
    clk       : in  std_logic;
    rst       : in  std_logic;
    -- передавач
    tx_start  : in  std_logic;
    tx_data   : in  std_logic_vector(7 downto 0);
    tx        : out std_logic;
    tx_busy   : out std_logic;
    tx_done   : out std_logic;
    -- приймач
    rx        : in  std_logic;
    rx_data   : out std_logic_vector(7 downto 0);
    rx_valid  : out std_logic;
    frame_err : out std_logic
  );
end entity uart_top;

architecture rtl of uart_top is
  constant CLKS_PER_BIT : positive := CLK_FREQ / BAUD;
begin

  u_tx : entity work.uart_tx
    generic map (CLKS_PER_BIT => CLKS_PER_BIT)
    port map (clk => clk, rst => rst, tx_start => tx_start, tx_data => tx_data,
              tx => tx, tx_busy => tx_busy, tx_done => tx_done);

  u_rx : entity work.uart_rx
    generic map (CLKS_PER_BIT => CLKS_PER_BIT)
    port map (clk => clk, rst => rst, rx => rx, rx_data => rx_data,
              rx_valid => rx_valid, frame_err => frame_err);

end architecture rtl;
