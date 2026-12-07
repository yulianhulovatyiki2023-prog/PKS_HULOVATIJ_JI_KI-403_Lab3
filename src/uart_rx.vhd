-- ============================================================================
-- uart_rx.vhd - приймач UART (8N1, LSB first)
-- Вхід rx спочатку синхронізується двома тригерами (захист від метастабільності).
-- Після падаючого фронту (старт-біт) приймач чекає половину біта, перевіряє
-- старт-біт, а далі семплує кожен біт у його середині.
-- ============================================================================
library ieee;
use ieee.std_logic_1164.all;

entity uart_rx is
  generic (
    CLKS_PER_BIT : positive := 434          -- кількість тактів clk на один біт
  );
  port (
    clk       : in  std_logic;              -- системний такт
    rst       : in  std_logic;              -- синхронне скидання (активний '1')
    rx        : in  std_logic;              -- послідовний вхід (в спокої = '1')
    rx_data   : out std_logic_vector(7 downto 0);  -- прийнятий байт
    rx_valid  : out std_logic;              -- імпульс (1 такт): rx_data дійсний
    frame_err : out std_logic               -- імпульс (1 такт): стоп-біт не '1'
  );
end entity uart_rx;

architecture rtl of uart_rx is
  type state_t is (IDLE, START_BIT, DATA_BITS, STOP_BIT);  -- стани FSM приймача
  signal state     : state_t := IDLE;
  signal rx_s1     : std_logic := '1';      -- перший тригер синхронізатора
  signal rx_s2     : std_logic := '1';      -- другий тригер синхронізатора
  signal clk_cnt   : integer range 0 to CLKS_PER_BIT - 1 := 0;
  signal bit_idx   : integer range 0 to 7 := 0;
  signal shreg     : std_logic_vector(7 downto 0) := (others => '0');
  signal data_r    : std_logic_vector(7 downto 0) := (others => '0');
  signal valid_r   : std_logic := '0';
  signal ferr_r    : std_logic := '0';
begin

  process (clk)
  begin
    if rising_edge(clk) then
      rx_s1   <= rx;                        -- двоступенева синхронізація входу
      rx_s2   <= rx_s1;
      valid_r <= '0';
      ferr_r  <= '0';
      if rst = '1' then
        state   <= IDLE;
        clk_cnt <= 0;
        bit_idx <= 0;
      else
        case state is

          when IDLE =>                       -- чекаємо падаючий фронт (старт-біт)
            clk_cnt <= 0;
            bit_idx <= 0;
            if rx_s2 = '0' then
              state <= START_BIT;
            end if;

          when START_BIT =>                  -- йдемо до середини старт-біта
            if clk_cnt = (CLKS_PER_BIT - 1) / 2 then
              if rx_s2 = '0' then            -- старт-біт підтверджено
                clk_cnt <= 0;
                state   <= DATA_BITS;
              else                           -- хибний імпульс (глітч)
                state <= IDLE;
              end if;
            else
              clk_cnt <= clk_cnt + 1;
            end if;

          when DATA_BITS =>                  -- семплуємо біти в їх середині
            if clk_cnt = CLKS_PER_BIT - 1 then
              clk_cnt        <= 0;
              shreg(bit_idx) <= rx_s2;
              if bit_idx = 7 then
                bit_idx <= 0;
                state   <= STOP_BIT;
              else
                bit_idx <= bit_idx + 1;
              end if;
            else
              clk_cnt <= clk_cnt + 1;
            end if;

          when STOP_BIT =>                   -- середина стоп-біта: перевірка кадру
            if clk_cnt = CLKS_PER_BIT - 1 then
              clk_cnt <= 0;
              state   <= IDLE;
              if rx_s2 = '1' then
                data_r  <= shreg;
                valid_r <= '1';              -- байт прийнято коректно
              else
                ferr_r  <= '1';              -- помилка кадру
              end if;
            else
              clk_cnt <= clk_cnt + 1;
            end if;

        end case;
      end if;
    end if;
  end process;

  rx_data   <= data_r;
  rx_valid  <= valid_r;
  frame_err <= ferr_r;

end architecture rtl;
