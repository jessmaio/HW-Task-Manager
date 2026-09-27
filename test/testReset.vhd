----------------------------------------------------------------------------------
-- Progetto Finale - Reti Logiche
-- Politecnico di Milano - 2025/2026
--
-- FILE: test_reset_comprehensive.vhd
-- DESC: Testbench approfondito per la verifica del reset asincrono
--
-- CASI TESTATI:
--   TC1  - Reset iniziale (power-on): FSM → RESET → INIT → IDLE
--   TC2  - Reset da stato IDLE
--   TC3  - Reset durante READ_N (1° ciclo operazione)
--   TC4  - Reset durante SAVE_N (2° ciclo operazione)
--   TC5  - Reset durante COUNT_INIT (OP=10, ricerca slot)
--   TC6  - Reset durante FINDLESSER/CHECK (OP=10, scansione lista)
--   TC7  - Reset durante SHIFTRIGHT (OP=10, spostamento elementi)
--   TC8  - Reset durante ADD_TASK (OP=10, scrittura task)
--   TC9  - Reset durante DONE (o_done = '1')
--   TC10 - Reset durante SHIFTLEFT/REWRITE (OP=01, estrazione)
--   TC11 - Reset durante UPDATE_PRIOR (OP=00, aggiornamento priorità)
--   TC12 - Reset brevissimo (< 1 ciclo di clock, verifica asincronia)
--   TC13 - Reset multipli consecutivi rapidi
--   TC14 - Verifica WE/EN inattivi nello stato RESET
--   TC15 - Operazione completa corretta dopo reset (regression check)
--
-- CONVENZIONE MEMORIA:
--   Indirizzo 0        : numero di task presenti (N)
--   Indirizzi 1..N     : task_id(7..2) & priority(1..0)
--
-- CODIFICA TASK: std_logic_vector(7 downto 0) = task_id(5..0) & priority(1..0)
--   Es. task_id="000001", priority="11" → "00000111" = 0x07
----------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity test_reset_comprehensive is
end test_reset_comprehensive;

architecture test_reset_comprehensive_arch of test_reset_comprehensive is

    -------------------------------------------------------------------------
    -- Costanti
    -------------------------------------------------------------------------
    constant CLOCK_PERIOD : time := 20 ns;
    constant RST_HOLD     : time := CLOCK_PERIOD * 3; -- durata reset "standard"

    -------------------------------------------------------------------------
    -- Segnali di interfaccia verso UUT
    -------------------------------------------------------------------------
    signal tb_clk           : std_logic := '0';
    signal tb_rst           : std_logic := '0';
    signal tb_start         : std_logic := '0';
    signal tb_i_task_id     : std_logic_vector(5 downto 0) := (others => '0');
    signal tb_task_priority : std_logic_vector(1 downto 0) := (others => '0');
    signal tb_op            : std_logic_vector(1 downto 0) := (others => '0');
    signal tb_done          : std_logic;
    signal tb_o_task_id     : std_logic_vector(5 downto 0);

    -- Segnali verso RAM (dal UUT tramite mux)
    signal tb_o_mem_addr    : std_logic_vector(15 downto 0);
    signal tb_o_mem_data    : std_logic_vector(7 downto 0);
    signal tb_i_mem_data    : std_logic_vector(7 downto 0);
    signal tb_o_mem_we      : std_logic;
    signal tb_o_mem_en      : std_logic;

    -- Segnali diretti dal UUT (prima del mux)
    signal exc_o_mem_addr   : std_logic_vector(15 downto 0);
    signal exc_o_mem_data   : std_logic_vector(7 downto 0);
    signal exc_o_mem_we     : std_logic;
    signal exc_o_mem_en     : std_logic;

    -- Segnali per inizializzazione RAM dal testbench
    signal init_o_mem_addr  : std_logic_vector(15 downto 0) := (others => '0');
    signal init_o_mem_data  : std_logic_vector(7 downto 0)  := (others => '0');
    signal init_o_mem_we    : std_logic := '0';
    signal init_o_mem_en    : std_logic := '0';

    -- Controllo mux memoria: '0' = TB scrive, '1' = UUT guida
    signal memory_control   : std_logic := '0';

    -------------------------------------------------------------------------
    -- RAM simulata
    -------------------------------------------------------------------------
    type ram_type is array (65535 downto 0) of std_logic_vector(7 downto 0);
    signal RAM : ram_type := (others => "00000000");

    -------------------------------------------------------------------------
    -- Contatore test case per messaggi chiari
    -------------------------------------------------------------------------
    signal tc_num : integer := 0;

    -------------------------------------------------------------------------
    -- Componente UUT
    -------------------------------------------------------------------------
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

    -------------------------------------------------------------------------
    -- Istanziazione UUT
    -------------------------------------------------------------------------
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

    -------------------------------------------------------------------------
    -- Generatore di clock
    -------------------------------------------------------------------------
    tb_clk <= not tb_clk after CLOCK_PERIOD / 2;

    -------------------------------------------------------------------------
    -- Modello RAM
    -------------------------------------------------------------------------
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

    -------------------------------------------------------------------------
    -- Multiplexer segnali memoria (TB vs UUT)
    -------------------------------------------------------------------------
    memory_signal_swapper : process (memory_control,
                                     init_o_mem_addr, init_o_mem_data,
                                     init_o_mem_en,   init_o_mem_we,
                                     exc_o_mem_addr,  exc_o_mem_data,
                                     exc_o_mem_en,    exc_o_mem_we)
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

    -------------------------------------------------------------------------
    -- PROCESSO PRINCIPALE DI TEST
    -------------------------------------------------------------------------
    test_process : process

        -- -----------------------------------------------------------------
        -- Procedure di utilità
        -- -----------------------------------------------------------------

        -- Attende N fronti di salita del clock
        procedure wait_cycles (n : in integer) is
        begin
            for i in 1 to n loop
                wait until rising_edge(tb_clk);
            end loop;
        end procedure;

        -- Scrive un byte in RAM tramite i segnali di init (memory_control='0')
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

        -- Applica il reset per RST_HOLD e verifica le condizioni base
        procedure apply_reset (tc : in integer) is
        begin
            tb_rst   <= '1';
            tb_start <= '0';
            wait for RST_HOLD;

            -- Durante RESET: WE e EN devono essere inattivi (combin. disabilitata)
            assert exc_o_mem_we = '0'
                report "[TC" & integer'image(tc) & "] FAIL: o_mem_we attivo durante RESET"
                severity failure;
            assert exc_o_mem_en = '0'
                report "[TC" & integer'image(tc) & "] FAIL: o_mem_en attivo durante RESET"
                severity failure;
            assert tb_done = '0'
                report "[TC" & integer'image(tc) & "] FAIL: o_done attivo durante RESET"
                severity failure;

            tb_rst <= '0';
        end procedure;

        -- Verifica che dopo INIT la RAM(0) sia 0 e la FSM sia tornata in IDLE
        procedure check_post_init (tc : in integer) is
        begin
            -- Aspetta il fronte di salita di done (stato INIT)
            wait until rising_edge(tb_done);
            -- In INIT: done='1', WE='1', addr=0, data=0
            assert exc_o_mem_we = '1'
                report "[TC" & integer'image(tc) & "] FAIL: WE non attivo in INIT"
                severity failure;
            assert exc_o_mem_addr = x"0000"
                report "[TC" & integer'image(tc) & "] FAIL: addr non 0 in INIT, val="
                       & integer'image(to_integer(unsigned(exc_o_mem_addr)))
                severity failure;
            assert exc_o_mem_data = x"00"
                report "[TC" & integer'image(tc) & "] FAIL: data non 0 in INIT"
                severity failure;

            -- Aspetta che done torni basso (FSM entra in IDLE)
            wait until falling_edge(tb_done);
            wait until falling_edge(tb_clk);

            assert RAM(0) = "00000000"
                report "[TC" & integer'image(tc) & "] FAIL: RAM(0)/=0 dopo INIT, val="
                       & integer'image(to_integer(unsigned(RAM(0))))
                severity failure;
            assert exc_o_mem_we = '0'
                report "[TC" & integer'image(tc) & "] FAIL: WE ancora alto dopo IDLE"
                severity failure;

            report "[TC" & integer'image(tc) & "] PASS" severity note;
        end procedure;

        -- Carica nella RAM uno scenario con 3 task già inseriti:
        --   RAM(0)=3, RAM(1)=0x0F, RAM(2)=0x0A, RAM(3)=0x05
        --   (task_id=3,prior=3) (task_id=2,prior=2) (task_id=1,prior=1)
        procedure load_scenario_3tasks is
        begin
            memory_control <= '0';
            write_ram(0, "00000011"); -- N = 3
            write_ram(1, "00001111"); -- task_id=3, priority=3
            write_ram(2, "00001010"); -- task_id=2, priority=2
            write_ram(3, "00000101"); -- task_id=1, priority=1
            memory_control <= '1';
        end procedure;

        -- Carica scenario con lista vuota
        procedure load_scenario_empty is
        begin
            memory_control <= '0';
            write_ram(0, "00000000"); -- N = 0
            memory_control <= '1';
        end procedure;

        -- Avvia una operazione e lascia la FSM avanzare di n cicli
        procedure start_op_partial (op : in std_logic_vector(1 downto 0);
                                    tid: in std_logic_vector(5 downto 0);
                                    pri: in std_logic_vector(1 downto 0);
                                    n  : in integer) is
        begin
            tb_op           <= op;
            tb_i_task_id    <= tid;
            tb_task_priority<= pri;
            tb_start        <= '1';
            wait_cycles(n);
        end procedure;

    begin

        -----------------------------------------------------------------------
        -- SETUP INIZIALE
        -----------------------------------------------------------------------
        tb_start        <= '0';
        tb_rst          <= '0';
        tb_op           <= "00";
        tb_i_task_id    <= "000000";
        tb_task_priority<= "00";
        memory_control  <= '1'; -- UUT guida la memoria (default)
        wait for 50 ns;

        -----------------------------------------------------------------------
        -- TC1: Reset iniziale (power-on) - FSM: RESET -> INIT -> IDLE
        -----------------------------------------------------------------------
        tc_num <= 1;
        report "--- TC1: Reset iniziale (power-on) ---" severity note;

        tb_rst <= '1';
        wait for 100 ns;

        -- Verifica: durante il reset i segnali devono essere a riposo
        assert exc_o_mem_we = '0'
            report "[TC1] FAIL: WE attivo durante reset iniziale" severity failure;
        assert exc_o_mem_en = '0'
            report "[TC1] FAIL: EN attivo durante reset iniziale" severity failure;

        tb_rst <= '0';
        check_post_init(1);

        -----------------------------------------------------------------------
        -- TC2: Reset applicato mentre si è in IDLE (nessuna operazione in corso)
        -----------------------------------------------------------------------
        tc_num <= 2;
        report "--- TC2: Reset da stato IDLE ---" severity note;

        wait_cycles(3); -- Stare in IDLE qualche ciclo
        apply_reset(2);
        check_post_init(2);

        -----------------------------------------------------------------------
        -- TC3: Reset durante READ_N (1° ciclo dopo start)
        -----------------------------------------------------------------------
        tc_num <= 3;
        report "--- TC3: Reset durante READ_N ---" severity note;

        load_scenario_3tasks;
        start_op_partial("10", "000001", "01", 1); -- avanza solo 1 ciclo (READ_N)
        apply_reset(3);
        check_post_init(3);

        -----------------------------------------------------------------------
        -- TC4: Reset durante SAVE_N (2° ciclo dell'operazione)
        -----------------------------------------------------------------------
        tc_num <= 4;
        report "--- TC4: Reset durante SAVE_N ---" severity note;

        load_scenario_3tasks;
        start_op_partial("10", "000001", "01", 2); -- READ_N -> SAVE_N
        apply_reset(4);
        check_post_init(4);

        -----------------------------------------------------------------------
        -- TC5: Reset durante COUNT_INIT (OP=10, valutazione lista)
        -----------------------------------------------------------------------
        tc_num <= 5;
        report "--- TC5: Reset durante COUNT_INIT (OP=10) ---" severity note;

        load_scenario_3tasks;
        start_op_partial("10", "000001", "01", 3); -- READ_N->SAVE_N->COUNT_INIT
        apply_reset(5);
        check_post_init(5);

        -----------------------------------------------------------------------
        -- TC6: Reset durante FINDLESSER (OP=10, scansione lista)
        -----------------------------------------------------------------------
        tc_num <= 6;
        report "--- TC6: Reset durante FINDLESSER (OP=10) ---" severity note;

        load_scenario_3tasks;
        start_op_partial("10", "000001", "01", 4); -- ..->FINDLESSER
        apply_reset(6);
        check_post_init(6);

        -----------------------------------------------------------------------
        -- TC7: Reset durante CHECK (OP=10, dopo lettura elemento)
        -----------------------------------------------------------------------
        tc_num <= 7;
        report "--- TC7: Reset durante CHECK (OP=10) ---" severity note;

        load_scenario_3tasks;
        start_op_partial("10", "000001", "01", 5); -- ..->CHECK
        apply_reset(7);
        check_post_init(7);

        -----------------------------------------------------------------------
        -- TC8: Reset durante SHIFTRIGHT (OP=10, spostamento elementi)
        -----------------------------------------------------------------------
        tc_num <= 8;
        report "--- TC8: Reset durante SHIFTRIGHT (OP=10) ---" severity note;

        load_scenario_3tasks;
        -- Inserisco un task con priorità alta (3) così trova subito un elemento
        -- con priorità inferiore e inizia lo shift
        start_op_partial("10", "000101", "11", 6);
        apply_reset(8);
        check_post_init(8);

        -----------------------------------------------------------------------
        -- TC9: Reset durante DONE (o_done = '1')
        -----------------------------------------------------------------------
        tc_num <= 9;
        report "--- TC9: Reset durante DONE ---" severity note;

        load_scenario_empty;
        -- OP=11 (CLEAR): va subito in DONE dopo un ciclo
        tb_op    <= "11";
        tb_start <= '1';
        wait until rising_edge(tb_done); -- FSM è in DONE
        wait for 2 ns;

        assert tb_done = '1'
            report "[TC9] FAIL: done non alto prima di applicare reset" severity failure;

        apply_reset(9);
        check_post_init(9);

        -----------------------------------------------------------------------
        -- TC10: Reset durante SHIFTLEFT/REWRITE (OP=01, estrazione primo elemento)
        -----------------------------------------------------------------------
        tc_num <= 10;
        report "--- TC10: Reset durante SHIFTLEFT (OP=01) ---" severity note;

        load_scenario_3tasks;
        -- OP=01: READ_N -> SAVE_N -> READ_FIRST -> SAVE_OUTID -> SHIFTLEFT
        start_op_partial("01", "000000", "00", 5);
        apply_reset(10);
        check_post_init(10);

        -----------------------------------------------------------------------
        -- TC11: Reset durante UPDATE_PRIOR (OP=00, aggiornamento priorità)
        -----------------------------------------------------------------------
        tc_num <= 11;
        report "--- TC11: Reset durante UPDATE_PRIOR (OP=00) ---" severity note;

        load_scenario_3tasks;
        -- OP=00: READ_N -> SAVE_N -> READ_TASK -> SAVE_TASK -> UPDATE_PRIOR
        start_op_partial("00", "000000", "00", 5);
        apply_reset(11);
        check_post_init(11);

        -----------------------------------------------------------------------
        -- TC12: Reset brevissimo (< 1 ciclo) - verifica comportamento asincrono
        --       La FSM deve comunque catturare il reset e tornare allo stato RESET
        -----------------------------------------------------------------------
        tc_num <= 12;
        report "--- TC12: Reset brevissimo (pulse < 1 ciclo) ---" severity note;

        load_scenario_3tasks;
        start_op_partial("10", "000001", "01", 2);

        -- Applica reset per soli 5 ns (molto meno di un periodo)
        tb_rst   <= '1';
        tb_start <= '0';
        wait for 5 ns;

        -- Durante il breve reset, la FSM deve essere in RESET (asincrono)
        assert exc_o_mem_we = '0'
            report "[TC12] FAIL: WE attivo durante reset brevissimo" severity failure;

        tb_rst <= '0';

        -- Anche con un reset brevissimo, la FSM deve completare INIT
        check_post_init(12);

        -----------------------------------------------------------------------
        -- TC13: Reset multipli consecutivi rapidi (2 reset back-to-back)
        -----------------------------------------------------------------------
        tc_num <= 13;
        report "--- TC13: Reset multipli consecutivi ---" severity note;

        load_scenario_3tasks;
        start_op_partial("10", "000001", "01", 3);

        -- Primo reset
        tb_rst   <= '1';
        tb_start <= '0';
        wait for CLOCK_PERIOD * 2;
        tb_rst <= '0';

        -- Senza aspettare INIT, secondo reset immediato
        wait for 3 ns;
        tb_rst <= '1';
        wait for CLOCK_PERIOD * 2;
        tb_rst <= '0';

        -- Dopo il secondo reset deve comunque completare INIT correttamente
        check_post_init(13);

        -----------------------------------------------------------------------
        -- TC14: Verifica WE/EN inattivi nello stato RESET (reset prolungato)
        -----------------------------------------------------------------------
        tc_num <= 14;
        report "--- TC14: Verifica segnali bus durante reset prolungato ---" severity note;

        load_scenario_3tasks;
        start_op_partial("10", "000001", "01", 2);

        tb_rst   <= '1';
        tb_start <= '0';

        -- Monitoro più cicli di clock mentre il reset è attivo
        for i in 0 to 9 loop
            wait until rising_edge(tb_clk);
            assert exc_o_mem_we = '0'
                report "[TC14] FAIL al ciclo " & integer'image(i) &
                       ": WE attivo durante reset prolungato"
                severity failure;
            assert exc_o_mem_en = '0'
                report "[TC14] FAIL al ciclo " & integer'image(i) &
                       ": EN attivo durante reset prolungato"
                severity failure;
            assert tb_done = '0'
                report "[TC14] FAIL al ciclo " & integer'image(i) &
                       ": DONE attivo durante reset prolungato"
                severity failure;
        end loop;

        tb_rst <= '0';
        check_post_init(14);

        -----------------------------------------------------------------------
        -- TC15: Operazione completa corretta post-reset (regression check)
        --       Dopo il reset deve essere possibile eseguire una OP=10 completa
        --       e il risultato deve essere consistente.
        -----------------------------------------------------------------------
        tc_num <= 15;
        report "--- TC15: Operazione completa post-reset (OP=10, insert) ---" severity note;

        -- Reset pulito
        tb_rst   <= '1';
        tb_start <= '0';
        wait for RST_HOLD;
        tb_rst <= '0';

        -- Aspetta INIT
        wait until rising_edge(tb_done);
        wait until falling_edge(tb_done);
        wait until falling_edge(tb_clk);

        -- Ora la FSM è in IDLE e RAM(0)=0 (lista vuota dopo INIT)
        -- Eseguo OP=10 per inserire task_id=5, priority=2
        tb_op           <= "10";
        tb_i_task_id    <= "000101"; -- task_id = 5
        tb_task_priority<= "10";    -- priority = 2
        tb_start        <= '1';

        -- Aspetto il completamento
        wait until rising_edge(tb_done);
        tb_start <= '0';
        wait until falling_edge(tb_done);
        wait until falling_edge(tb_clk);

        -- Verifica: RAM(0) deve essere 1 (un task inserito)
        assert RAM(0) = "00000001"
            report "[TC15] FAIL: RAM(0)/=1 dopo inserimento, val="
                   & integer'image(to_integer(unsigned(RAM(0))))
            severity failure;

        -- Verifica: RAM(1) deve contenere il task inserito: "000101" & "10" = 0x16
        assert RAM(1) = "00010110"
            report "[TC15] FAIL: RAM(1) non contiene il task corretto, val=0x"
                   & integer'image(to_integer(unsigned(RAM(1))))
            severity failure;

        -- Verifica: WE inattivo dopo DONE
        assert exc_o_mem_we = '0'
            report "[TC15] FAIL: WE attivo dopo completamento operazione"
            severity failure;

        report "[TC15] PASS" severity note;

        -----------------------------------------------------------------------
        -- TUTTI I TEST SUPERATI
        -----------------------------------------------------------------------
        report "============================================" severity note;
        report "  TUTTI I TEST DI RESET SUPERATI (TC1-TC15)" severity note;
        report "============================================" severity note;
        assert false
            report "Simulazione completata con successo - tutti i TC passati"
            severity failure; -- severity failure usata per fermare la simulazione

    end process;

end architecture;