----------------------------------------------------------------------------------
-- Progetto Finale - Reti Logiche
-- Politecnico di Milano
-- Testbench Post-Synthesis / Timing Simulation Sicuro (COMPLETO)
----------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity test_reset_comprehensive is
end test_reset_comprehensive;

architecture test_reset_comprehensive_arch of test_reset_comprehensive is

    constant CLOCK_PERIOD : time := 20 ns;
    constant RST_HOLD     : time := CLOCK_PERIOD * 3;

    signal tb_clk           : std_logic := '0';
    signal tb_rst           : std_logic := '0';
    signal tb_start         : std_logic := '0';
    signal tb_i_task_id     : std_logic_vector(5 downto 0) := (others => '0');
    signal tb_task_priority : std_logic_vector(1 downto 0) := (others => '0');
    signal tb_op            : std_logic_vector(1 downto 0) := (others => '0');
    signal tb_done          : std_logic;
    signal tb_o_task_id     : std_logic_vector(5 downto 0);

    signal tb_o_mem_addr    : std_logic_vector(15 downto 0);
    signal tb_o_mem_data    : std_logic_vector(7 downto 0);
    signal tb_i_mem_data    : std_logic_vector(7 downto 0);
    signal tb_o_mem_we      : std_logic;
    signal tb_o_mem_en      : std_logic;

    signal exc_o_mem_addr   : std_logic_vector(15 downto 0);
    signal exc_o_mem_data   : std_logic_vector(7 downto 0);
    signal exc_o_mem_we     : std_logic;
    signal exc_o_mem_en     : std_logic;

    signal init_o_mem_addr  : std_logic_vector(15 downto 0) := (others => '0');
    signal init_o_mem_data  : std_logic_vector(7 downto 0)  := (others => '0');
    signal init_o_mem_we    : std_logic := '0';
    signal init_o_mem_en    : std_logic := '0';

    signal memory_control   : std_logic := '0';
    signal tc_num           : integer := 0;

    type ram_type is array (65535 downto 0) of std_logic_vector(7 downto 0);
    signal RAM : ram_type := (others => "00000000");

    component project_reti_logiche is
        port (
            i_clk           : in  std_logic;
            i_rst           : in  std_logic;
            i_start         : in  std_logic;
            i_task_id       : in  std_logic_vector(5 downto 0);
            i_task_priority : in  std_logic_vector(1 downto 0);
            i_op            : in  std_logic_vector(1 downto 0);
            o_done          : out std_logic;
            o_task_id       : out std_logic_vector(5 downto 0);
            o_mem_addr      : out std_logic_vector(15 downto 0);
            i_mem_data      : in  std_logic_vector(7 downto 0);
            o_mem_data      : out std_logic_vector(7 downto 0);
            o_mem_we        : out std_logic;
            o_mem_en        : out std_logic
        );
    end component;

begin

    UUT : project_reti_logiche
        port map (
            i_clk           => tb_clk,
            i_rst           => tb_rst,
            i_start         => tb_start,
            i_task_id       => tb_i_task_id,
            i_task_priority => tb_task_priority,
            i_op            => tb_op,
            o_done          => tb_done,
            o_task_id       => tb_o_task_id,
            o_mem_addr      => exc_o_mem_addr,
            i_mem_data      => tb_i_mem_data,
            o_mem_data      => exc_o_mem_data,
            o_mem_we        => exc_o_mem_we,
            o_mem_en        => exc_o_mem_en
        );

    tb_clk <= not tb_clk after CLOCK_PERIOD / 2;

    MEM : process (tb_clk)
    begin
        if rising_edge(tb_clk) then
            if tb_o_mem_en = '1' then
                if tb_o_mem_we = '1' then
                    RAM(to_integer(unsigned(tb_o_mem_addr))) <= tb_o_mem_data after 1 ns;
                    tb_i_mem_data <= tb_o_mem_data after 1 ns;
                else
                    tb_i_mem_data <= RAM(to_integer(unsigned(tb_o_mem_addr))) after 1 ns;
                end if;
            end if;
        end if;
    end process;

    memory_signal_swapper : process (memory_control, init_o_mem_addr, init_o_mem_data, init_o_mem_en, init_o_mem_we, exc_o_mem_addr, exc_o_mem_data, exc_o_mem_en, exc_o_mem_we)
    begin
        if memory_control = '1' then
            tb_o_mem_addr <= exc_o_mem_addr;
            tb_o_mem_data <= exc_o_mem_data;
            tb_o_mem_en   <= exc_o_mem_en;
            tb_o_mem_we   <= exc_o_mem_we;
        else
            tb_o_mem_addr <= init_o_mem_addr;
            tb_o_mem_data <= init_o_mem_data;
            tb_o_mem_en   <= init_o_mem_en;
            tb_o_mem_we   <= init_o_mem_we;
        end if;
    end process;

    test_process : process

        procedure wait_cycles (n : in integer) is
        begin
            for i in 1 to n loop
                wait until rising_edge(tb_clk);
            end loop;
        end procedure;

        procedure write_ram (addr : in integer; data : in std_logic_vector(7 downto 0)) is
        begin
            wait until falling_edge(tb_clk);
            init_o_mem_addr <= std_logic_vector(to_unsigned(addr, 16));
            init_o_mem_data <= data;
            init_o_mem_en   <= '1';
            init_o_mem_we   <= '1';
            wait until rising_edge(tb_clk);
            wait for 2 ns;
            init_o_mem_en <= '0';
            init_o_mem_we <= '0';
        end procedure;

        procedure apply_reset (tc : in integer) is
        begin
            wait until falling_edge(tb_clk);
            tb_rst   <= '1';
            tb_start <= '0';
            wait for RST_HOLD;

            wait for 5 ns; 
            assert exc_o_mem_we = '0' report "[TC" & integer'image(tc) & "] FAIL: WE attivo in RESET" severity failure;
            assert exc_o_mem_en = '0' report "[TC" & integer'image(tc) & "] FAIL: EN attivo in RESET" severity failure;

            wait until falling_edge(tb_clk);
            tb_rst <= '0';
        end procedure;

        procedure check_post_init (tc : in integer) is
        begin
            wait until tb_done = '1'; 
            wait for 5 ns; 

            assert exc_o_mem_we = '1' report "[TC" & integer'image(tc) & "] FAIL: WE non attivo in INIT" severity failure;
            assert exc_o_mem_addr = x"0000" report "[TC" & integer'image(tc) & "] FAIL: ADDR non 0 in INIT" severity failure;

            wait until tb_done = '0';
            wait until falling_edge(tb_clk); 
            
            assert RAM(0) = "00000000" report "[TC" & integer'image(tc) & "] FAIL: RAM(0)/=0 dopo INIT" severity failure;
            report "[TC" & integer'image(tc) & "] PASS" severity note;
        end procedure;

        procedure load_scenario_3tasks is
        begin
            memory_control <= '0';
            write_ram(0, "00000011");
            write_ram(1, "00001111");
            write_ram(2, "00001010");
            write_ram(3, "00000101");
            memory_control <= '1';
        end procedure;

        procedure load_scenario_empty is
        begin
            memory_control <= '0';
            write_ram(0, "00000000");
            memory_control <= '1';
        end procedure;

        procedure start_op_partial (op : in std_logic_vector(1 downto 0); tid: in std_logic_vector(5 downto 0); pri: in std_logic_vector(1 downto 0); n  : in integer) is
        begin
            wait until falling_edge(tb_clk); 
            tb_op           <= op;
            tb_i_task_id    <= tid;
            tb_task_priority<= pri;
            tb_start        <= '1';
            wait_cycles(n);
        end procedure;

    begin
        tb_start        <= '0';
        tb_rst          <= '0';
        tb_op           <= "00";
        tb_i_task_id    <= "000000";
        tb_task_priority<= "00";
        memory_control  <= '1';
        wait for 50 ns;

        -- TC1
        tc_num <= 1;
        report "--- TC1: Reset iniziale (power-on) ---" severity note;
        wait until falling_edge(tb_clk);
        tb_rst <= '1';
        wait for 100 ns;
        wait until falling_edge(tb_clk);
        tb_rst <= '0';
        check_post_init(1);

        -- TC2
        tc_num <= 2;
        report "--- TC2: Reset da stato IDLE ---" severity note;
        wait_cycles(3);
        apply_reset(2);
        check_post_init(2);

        -- TC3
        tc_num <= 3;
        report "--- TC3: Reset durante READ_N ---" severity note;
        load_scenario_3tasks;
        start_op_partial("10", "000001", "01", 1);
        apply_reset(3);
        check_post_init(3);

        -- TC4
        tc_num <= 4;
        report "--- TC4: Reset durante SAVE_N ---" severity note;
        load_scenario_3tasks;
        start_op_partial("10", "000001", "01", 2);
        apply_reset(4);
        check_post_init(4);

        -- TC5
        tc_num <= 5;
        report "--- TC5: Reset durante COUNT_INIT (OP=10) ---" severity note;
        load_scenario_3tasks;
        start_op_partial("10", "000001", "01", 3);
        apply_reset(5);
        check_post_init(5);

        -- TC6
        tc_num <= 6;
        report "--- TC6: Reset durante FINDLESSER (OP=10) ---" severity note;
        load_scenario_3tasks;
        start_op_partial("10", "000001", "01", 4);
        apply_reset(6);
        check_post_init(6);

        -- TC7
        tc_num <= 7;
        report "--- TC7: Reset durante CHECK (OP=10) ---" severity note;
        load_scenario_3tasks;
        start_op_partial("10", "000001", "01", 5);
        apply_reset(7);
        check_post_init(7);

        -- TC8
        tc_num <= 8;
        report "--- TC8: Reset durante SHIFTRIGHT (OP=10) ---" severity note;
        load_scenario_3tasks;
        start_op_partial("10", "000101", "11", 6);
        apply_reset(8);
        check_post_init(8);

        -- TC9
        tc_num <= 9;
        report "--- TC9: Reset durante DONE ---" severity note;
        load_scenario_empty;
        wait until falling_edge(tb_clk);
        tb_op    <= "11";
        tb_start <= '1';
        wait until tb_done = '1'; 
        wait for 5 ns; 
        apply_reset(9);
        check_post_init(9);

        -- TC10
        tc_num <= 10;
        report "--- TC10: Reset durante SHIFTLEFT (OP=01) ---" severity note;
        load_scenario_3tasks;
        start_op_partial("01", "000000", "00", 5);
        apply_reset(10);
        check_post_init(10);

        -- TC11
        tc_num <= 11;
        report "--- TC11: Reset durante UPDATE_PRIOR (OP=00) ---" severity note;
        load_scenario_3tasks;
        start_op_partial("00", "000000", "00", 5);
        apply_reset(11);
        check_post_init(11);

        -- TC12
        tc_num <= 12;
        report "--- TC12: Reset brevissimo (pulse < 1 ciclo) ---" severity note;
        load_scenario_3tasks;
        start_op_partial("10", "000001", "01", 2);
        wait until falling_edge(tb_clk);
        tb_rst   <= '1';
        tb_start <= '0';
        wait for 5 ns;
        assert exc_o_mem_we = '0' report "[TC12] FAIL: WE attivo durante reset brevissimo" severity failure;
        tb_rst <= '0';
        check_post_init(12);

        -- TC13
        tc_num <= 13;
        report "--- TC13: Reset multipli consecutivi ---" severity note;
        load_scenario_3tasks;
        start_op_partial("10", "000001", "01", 3);
        wait until falling_edge(tb_clk);
        tb_rst   <= '1';
        tb_start <= '0';
        wait for CLOCK_PERIOD * 2;
        wait until falling_edge(tb_clk);
        tb_rst <= '0';
        wait for 3 ns;
        tb_rst <= '1';
        wait for CLOCK_PERIOD * 2;
        wait until falling_edge(tb_clk);
        tb_rst <= '0';
        check_post_init(13);

        -- TC14
        tc_num <= 14;
        report "--- TC14: Verifica segnali bus durante reset prolungato ---" severity note;
        load_scenario_3tasks;
        start_op_partial("10", "000001", "01", 2);
        wait until falling_edge(tb_clk);
        tb_rst   <= '1';
        tb_start <= '0';
        for i in 0 to 9 loop
            wait until rising_edge(tb_clk);
            wait for 2 ns; 
            assert exc_o_mem_we = '0' report "[TC14] FAIL: WE attivo" severity failure;
            assert exc_o_mem_en = '0' report "[TC14] FAIL: EN attivo" severity failure;
        end loop;
        wait until falling_edge(tb_clk);
        tb_rst <= '0';
        check_post_init(14);

        -- TC15
        tc_num <= 15;
        report "--- TC15: Operazione completa post-reset (OP=10, insert) ---" severity note;
        apply_reset(15);
        check_post_init(15);

        wait until falling_edge(tb_clk);
        tb_op           <= "10";
        tb_i_task_id    <= "000101"; 
        tb_task_priority<= "10";    
        tb_start        <= '1';

        wait until tb_done = '1';
        wait until falling_edge(tb_clk);
        tb_start <= '0';
        
        wait until tb_done = '0';
        wait until falling_edge(tb_clk);

        assert RAM(0) = "00000001" report "[TC15] FAIL: RAM(0)/=1" severity failure;
        assert RAM(1) = "00010110" report "[TC15] FAIL: RAM(1) errata" severity failure;
        assert exc_o_mem_we = '0' report "[TC15] FAIL: WE ancora alto" severity failure;
        report "[TC15] PASS" severity note;

        report "============================================" severity note;
        report "  TUTTI I TEST SUPERATI IN TIMING (TC1-TC15)" severity note;
        report "============================================" severity note;
        assert false report "Simulazione completata." severity failure;

    end process;
end architecture;