library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity stress_test is
end stress_test;

architecture stress_test_arch of stress_test is

    -- COSTANTI E SEGNALI DEL TESTBENCH
    constant CLOCK_PERIOD : time := 20 ns;   -- periodo di clock (50 MHz)
    constant T : time := CLOCK_PERIOD;       -- alias

    signal tb_clk  : std_logic := '0';
    signal tb_rst, tb_start, tb_done : std_logic;

    signal  tb_o_task_id : std_logic_vector(5 downto 0);
    signal  tb_task_priority, tb_op : std_logic_vector(1 downto 0);
    signal tb_i_task_id : std_logic_vector(5 downto 0);

    signal tb_o_mem_addr, exc_o_mem_addr, init_o_mem_addr : std_logic_vector(15 downto 0);
    signal tb_o_mem_data, exc_o_mem_data, init_o_mem_data : std_logic_vector(7 downto 0);
    signal tb_i_mem_data : std_logic_vector(7 downto 0);
    signal tb_o_mem_we, tb_o_mem_en, exc_o_mem_we, exc_o_mem_en, init_o_mem_we, init_o_mem_en : std_logic;

    -- Memoria simulata (65536 byte, tutti inizializzati a 0)
    type ram_type is array (65535 downto 0) of std_logic_vector(7 downto 0);
    signal RAM : ram_type := (others => "00000000");

    -- DICHIARAZIONE DEL COMPONENTE DA TESTARE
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
    -- ISTANZIAZIONE DEL COMPONENTE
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
            o_mem_addr => exc_o_mem_addr,
            i_mem_data => tb_i_mem_data,
            o_mem_data => exc_o_mem_data,
            o_mem_we   => exc_o_mem_we,
            o_mem_en   => exc_o_mem_en
        );

    tb_clk <= not tb_clk after CLOCK_PERIOD / 2;

    MEM : process(tb_clk)
    begin
        if rising_edge(tb_clk) then
            if exc_o_mem_en = '1' then
                if exc_o_mem_we = '1' then
                    -- SCRITTURA: salva il dato e rimandalo subito in uscita (write-first)
                    RAM(to_integer(unsigned(exc_o_mem_addr))) <= exc_o_mem_data after 1 ns;
                    tb_i_mem_data <= exc_o_mem_data after 1 ns;
                else
                    -- LETTURA: manda in uscita il valore corrente della RAM
                    tb_i_mem_data <= RAM(to_integer(unsigned(exc_o_mem_addr))) after 1 ns;
                end if;
            end if;
        end if;
    end process;

test : process
        procedure run_op(
            op       : in std_logic_vector(1 downto 0);
            task_id  : in std_logic_vector(5 downto 0);
            priority : in std_logic_vector(1 downto 0)
        ) is
        begin
            tb_op             <= op;
            tb_i_task_id      <= task_id;
            tb_task_priority  <= priority;
            wait until falling_edge(tb_clk);
            tb_start <= '1';
            wait until rising_edge(tb_done);
            tb_start <= '0';
            wait until falling_edge(tb_done);
            wait until falling_edge(tb_clk);
        end procedure;

        procedure check_ram(
            addr     : in integer;
            expected : in std_logic_vector(7 downto 0);
            msg      : in string
        ) is
        begin
            assert RAM(addr) = expected
                report "FALLITO [" & msg & "] @ RAM(" & integer'image(addr) &
                       ") expected=0x" & integer'image(to_integer(unsigned(expected))) &
                       " actual=0x"   & integer'image(to_integer(unsigned(RAM(addr))))
                severity failure;
        end procedure;

        type expected_ids_type is array (1 to 10) of std_logic_vector(5 downto 0);
        constant expected_ids : expected_ids_type := (
            "000011", -- ID=3 (Prio 01)
            "000111", -- ID=7 (Prio 01)
            "000001", -- ID=1 (Prio 10)
            "000110", -- ID=6 (Prio 10)
            "001000", -- ID=8 (Prio 10)
            "000100", -- ID=4 (Prio 11)
            "001010", -- ID=10 (Prio 11)
            "000010", -- ID=2 (Prio 11)
            "000101", -- ID=5 (Prio 11)
            "001001"  -- ID=9 (Prio 11)
        );

    begin
        -- FASE 0: RESET INIZIALE
        report "--- RESET INIZIALE ---";

        tb_rst   <= '1';           
        wait for 3 * T;            
        tb_rst   <= '0';           

        wait until falling_edge(tb_done);
        wait until falling_edge(tb_clk);

        check_ram(0, "00000000", "RESET: RAM(0) deve essere 0");
        report "Step RESET OK.";

        -- FASE 1: OP=11 su lista già vuota
        report "--- STEP 1: OP=11, svuota lista ---";

        run_op("11", "000000", "00");

        check_ram(0, "00000000", "STEP1: RAM(0) deve essere 0 dopo clear");
        report "Step 1 OK.";

        -- FASE 2: OP=10 inserimento task priorità sparsa
        report "--- STEP 2: OP=10, inserimento task priorità sparsa ---";

        run_op("10", "000001", "01");
        run_op("10", "000010", "11");
        run_op("10", "000011", "00");
        run_op("10", "000100", "10");
        run_op("10", "000101", "11");
        run_op("10", "000110", "01");
        run_op("10", "000111", "00");
        run_op("10", "001000", "01");
        run_op("10", "001001", "11");
        run_op("10", "001010", "10");

        -- Controllo numero totale di task
        check_ram(0, "00001010", "STEP2: RAM(0) deve essere 10 (0x0A)");

        -- Controllo ordinamento: prima priorità 00 (Alta)
        check_ram(1, "00001100", "Pos 1: ID=3, Prio=00");
        check_ram(2, "00011100", "Pos 2: ID=7, Prio=00");

        -- Poi priorità 01
        check_ram(3, "00000101", "Pos 3: ID=1, Prio=01");
        check_ram(4, "00011001", "Pos 4: ID=6, Prio=01");
        check_ram(5, "00100001", "Pos 5: ID=8, Prio=01");

        -- Poi priorità 10
        check_ram(6, "00010010", "Pos 6: ID=4, Prio=10");
        check_ram(7, "00101010", "Pos 7: ID=10, Prio=10");

        -- Infine priorità 11 (Bassa)
        check_ram(8, "00001011", "Pos 8: ID=2, Prio=11");
        check_ram(9, "00010111", "Pos 9: ID=5, Prio=11");
        check_ram(10, "00100111", "Pos 10: ID=9, Prio=11");

        report "Step 2 OK.";

        -- FASE 3: OP=00 decremento priorità (saturazione a 11)
        report "--- STEP 3: OP=00, decremento priorità (saturazione a 11) ---";

        run_op("00","000000", "00");

        -- Controllo numero totale di task
        check_ram(0, "00001010", "STEP3: RAM(0) deve rimanere a 10 (0x0A)");

        -- Controllo: prima priorità 00 (Alta) -> 01
        check_ram(1, "00001101", "Pos 1: ID=3, Prio=01");
        check_ram(2, "00011101", "Pos 2: ID=7, Prio=01");

        -- Poi priorità 01 -> 10
        check_ram(3, "00000110", "Pos 3: ID=1, Prio=10");
        check_ram(4, "00011010", "Pos 4: ID=6, Prio=10");
        check_ram(5, "00100010", "Pos 5: ID=8, Prio=10");

        -- Poi priorità 10 -> 11
        check_ram(6, "00010011", "Pos 6: ID=4, Prio=11");
        check_ram(7, "00101011", "Pos 7: ID=10, Prio=11");

        -- Infine priorità 11 (Bassa) -> 11
        check_ram(8, "00001011", "Pos 8: ID=2, Prio=11");
        check_ram(9, "00010111", "Pos 9: ID=5, Prio=11");
        check_ram(10, "00100111", "Pos 10: ID=9, Prio=11");

        report "--- STEP 3 OK.";

        -- FASE 4: OP=01 Estrazione di tutti i task uno per uno
        report "--- STEP 4: OP=01, estrazione totale sequenziale ---";

        for i in 1 to 10 loop
            tb_op            <= "01";
            tb_i_task_id     <= "000000";
            tb_task_priority <= "00";
            wait until falling_edge(tb_clk);
            tb_start <= '1';

            wait until rising_edge(tb_done);
            
            -- Verifica che l'ID estratto sia quello corretto
            assert tb_o_task_id = expected_ids(i)
                report "FALLITO STEP 4: Estrazione " & integer'image(i) & 
                       " - atteso ID=" & integer'image(to_integer(unsigned(expected_ids(i)))) &
                       " got=" & integer'image(to_integer(unsigned(tb_o_task_id)))
                severity failure;

            tb_start <= '0';
            wait until falling_edge(tb_done);
            wait until falling_edge(tb_clk);
            
            -- Verifica che il numero di task in memoria diminuisca
            check_ram(0, std_logic_vector(to_unsigned(10 - i, 8)), "STEP4: RAM(0) errata durante estrazione");
        end loop;

        report "Step 4 OK.";

        -- FASE 5: TEST DEI CONFLITTI ASINCRONI (START vs RESET)
        report "--- STEP 5: Test START e RESET aggressivi ---";

        -- 5A: Alzo START prima che il reset sia finito
        tb_rst <= '1';
        wait for 2 * T;
        tb_rst <= '0';
        
        -- Non aspetto che DONE scenda! Imposto subito una richiesta di inserimento.
        tb_op <= "10"; tb_i_task_id <= "111111"; tb_task_priority <= "00";
        tb_start <= '1'; 

        -- Ora aspetto che la macchina finisca l'inizializzazione post-reset
        wait until falling_edge(tb_done);
        
        -- A questo punto la macchina entra in IDLE. Vedrà che START è GIA' alto.
        -- Aspettiamo che esegua l'inserimento (DONE salirà)
        wait until rising_edge(tb_done);
        tb_start <= '0';
        wait until falling_edge(tb_done);
        wait until falling_edge(tb_clk);

        check_ram(0, "00000001", "STEP5A: Il task deve essere stato inserito nonostante lo start anticipato");

        -- 5B: Reset a tradimento durante un'operazione
        -- Chiediamo un aggiornamento priorità (che richiede tempo)
        tb_op <= "00"; tb_i_task_id <= "000000"; tb_task_priority <= "00";
        wait until falling_edge(tb_clk);
        tb_start <= '1';

        -- Aspetto solo 2 cicli di clock (operazione in corso...)
        wait for 2 * T;
        
        -- BAM! Reset improvviso mentre START è ancora alto e la macchina lavora
        tb_rst <= '1';
        wait for 2 * T;
        tb_rst <= '0';
        tb_start <= '0'; -- Abbasso anche start per simulare la fine del segnale

        -- Aspetto che finisca la nuova inizializzazione causata dal reset improvviso
        wait until falling_edge(tb_done);
        wait until falling_edge(tb_clk);

        -- La memoria deve essere tornata a 0, il task inserito nel 5A deve essere sparito.
        check_ram(0, "00000000", "STEP5B: RAM(0) deve essere 0 dopo un reset interruttivo");
        
        report "Step 5 OK.";

        -- ===========================================================
        -- FINE DEL TEST DI STRESS
        -- ===========================================================
        report "============================";
        report "TUTTI I TEST DI STRESS SUPERATI OK!";
        report "============================";
        assert false report "Simulazione terminata con successo." severity failure;

        wait;
    end process;
end architecture;