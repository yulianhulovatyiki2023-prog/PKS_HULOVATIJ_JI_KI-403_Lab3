-- ============================================================================
-- uart_tx.vhd - передавач UART (8N1: 1 старт-біт, 8 біт даних, без парності, 1 стоп-біт)
-- Біти передаються молодшим розрядом вперед (LSB first).
-- Дільник тактової частоти: кожен біт триває CLKS_PER_BIT тактів clk
-- (CLKS_PER_BIT = CLK_FREQ / BAUD, наприклад 50 МГц / 115200 = 434).
-- ============================================================================
library ieee;
use ieee.std_logic_1164.all;

entity uart_tx is
  generic (
    CLKS_PER_BIT : positive := 434          -- кількість тактів clk на один біт
  );
  port (
    clk      : in  std_logic;               -- системний такт
    rst      : in  std_logic;               -- синхронне скидання (активний '1')
    tx_start : in  std_logic;               -- імпульс: почати передачу tx_data
    tx_data  : in  std_logic_vector(7 downto 0);  -- байт для передачі
    tx       : out std_logic;               -- послідовний вихід (в спокої = '1')
    tx_busy  : out std_logic;               -- '1', поки йде передача кадру
    tx_done  : out std_logic                -- імпульс на 1 такт по завершенні кадру
  );
end entity uart_tx;

architecture rtl of uart_tx is
  type state_t is (IDLE, START_BIT, DATA_BITS, STOP_BIT);  -- стани FSM передавача
  signal state   : state_t := IDLE;
  signal clk_cnt : integer range 0 to CLKS_PER_BIT - 1 := 0;  -- лічильник тривалості біта
  signal bit_idx : integer range 0 to 7 := 0;                 -- індекс біта даних
  signal shreg   : std_logic_vector(7 downto 0) := (others => '0');  -- регістр даних
  signal tx_r    : std_logic := '1';                           -- вихідний регістр лінії
  signal done_r  : std_logic := '0';
begin

  process (clk)
  begin
    if rising_edge(clk) then
      done_r <= '0';
      if rst = '1' then
        state   <= IDLE;
        tx_r    <= '1';
        clk_cnt <= 0;
        bit_idx <= 0;
      else
        case state is

          when IDLE =>                       -- лінія в спокої, чекаємо tx_start
            tx_r    <= '1';
            clk_cnt <= 0;
            bit_idx <= 0;
            if tx_start = '1' then
              shreg <= tx_data;              -- фіксуємо дані
              state <= START_BIT;
            end if;

          when START_BIT =>                  -- старт-біт = '0'
            tx_r <= '0';
            if clk_cnt = CLKS_PER_BIT - 1 then
              clk_cnt <= 0;
              state   <= DATA_BITS;
            else
              clk_cnt <= clk_cnt + 1;
            end if;

          when DATA_BITS =>                  -- 8 біт даних, LSB першим
            tx_r <= shreg(bit_idx);
            if clk_cnt = CLKS_PER_BIT - 1 then
              clk_cnt <= 0;
              if bit_idx = 7 then
                bit_idx <= 0;
                state   <= STOP_BIT;
              else
                bit_idx <= bit_idx + 1;
              end if;
            else
              clk_cnt <= clk_cnt + 1;
            end if;

          when STOP_BIT =>                   -- стоп-біт = '1'
            tx_r <= '1';
            if clk_cnt = CLKS_PER_BIT - 1 then
              clk_cnt <= 0;
              state   <= IDLE;
              done_r  <= '1';                -- кадр передано
            else
              clk_cnt <= clk_cnt + 1;
            end if;

        end case;
      end if;
    end if;
  end process;

  tx      <= tx_r;
  tx_busy <= '0' when state = IDLE else '1';
  tx_done <= done_r;

end architecture rtl;
