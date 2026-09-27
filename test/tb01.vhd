----------------------------------------------------------------------------------
-- Testbench - Reti Logiche
-- Politecnico di Milano 2025/2026
----------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_custom is
end tb_custom;

architecture tb_custom_arch of tb_custom is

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
            o_mem_addr => exc_o_mem_addr,
            i_mem_data => tb_i_mem_data,
            o_mem_data => exc_o_mem_data,
            o_mem_we   => exc_o_mem_we,
            o_mem_en   => exc_o_mem_en
        );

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

    -- PROCESSO PRINCIPALE DEL TEST
    test : process

        procedure run_op(
            op       : in std_logic_vector(1 downto 0);
            task_id  : in std_logic_vector(5 downto 0);
            priority : in std_logic_vector(1 downto 0)
        ) is
        begin
            -- Imposta gli ingressi PRIMA di alzare START
            tb_op             <= op;
            tb_i_task_id      <= task_id;
            tb_task_priority  <= priority;

            -- Aspetta il fronte di discesa del clock per stabilizzare i segnali
            wait until falling_edge(tb_clk);

            -- Alza START: il modulo inizia l'operazione al prossimo fronte di salita
            tb_start <= '1';

            -- Aspetta che il modulo porti DONE a '1'
            wait until rising_edge(tb_done);

            -- Abbassa START: il modulo può ora abbassare DONE
            tb_start <= '0';

            -- Aspetta che DONE torni a '0' (modulo pronto per la prossima op)
            wait until falling_edge(tb_done);

            -- Piccola pausa per stabilità prima del prossimo step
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

    begin
        -- FASE 0: RESET INIZIALE
        -- Scopo: portare il modulo in uno stato noto.
        -- Dopo il reset il modulo deve:
        --   - Scrivere 0 in RAM(0)
        --   - Portare DONE a '1' durante l'inizializzazione
        --   - Poi abbassare DONE e andare in IDLE

        report "--- RESET INIZIALE ---";

        tb_rst   <= '1';           -- Attiva reset asincrono
        wait for 3 * T;            -- Tieni reset alto per qualche ciclo
        tb_rst   <= '0';           -- Rilascia reset

        -- Aspetta che il modulo finisca l'inizializzazione (DONE scende)
        wait until falling_edge(tb_done);
        wait until falling_edge(tb_clk);

        -- Dopo il reset la lista deve essere vuota: RAM(0) = 0
        check_ram(0, "00000000", "RESET: RAM(0) deve essere 0");
        report "Step RESET OK.";



        -- STEP 1: OP=10 con task_id=000000 (caso invalido)
        -- Scopo: verificare che il modulo ignori task_id=0 e
        --        non modifichi la memoria.
        -- Atteso: RAM(0) rimane 0, nessun task inserito.

        report "--- STEP 1: OP=10, task_id=000000 (invalido) ---";

        run_op("10", "000000", "01");

        check_ram(0, "00000000", "STEP1: lista deve restare vuota");
        report "Step 1 OK.";



        -- STEP 2: OP=01 su lista vuota
        -- Scopo: verificare che su lista vuota venga restituito
        --        o_task_id = 000000 (codice di errore lista vuota).
        -- Nota: non possiamo controllare o_task_id dopo DONE è sceso,
        --       quindi lo leggiamo appena DONE sale.

        report "--- STEP 2: OP=01 su lista vuota ---";

        tb_op            <= "01";
        tb_i_task_id     <= "000000";
        tb_task_priority <= "00";
        wait until falling_edge(tb_clk);
        tb_start <= '1';

        wait until rising_edge(tb_done);
        -- Leggi o_task_id mentre DONE è ancora alto
        assert tb_o_task_id = "000000"
            report "FALLITO STEP2: lista vuota, atteso task_id=0 got=" &
                   integer'image(to_integer(unsigned(tb_o_task_id)))
            severity failure;

        tb_start <= '0';
        wait until falling_edge(tb_done);
        wait until falling_edge(tb_clk);
        report "Step 2 OK.";


        -- STEP 3: OP=00 su lista vuota
        -- Scopo: verificare che su lista vuota l'operazione di
        --        decremento priorità termini senza modificare nulla.

        report "--- STEP 3: OP=00 su lista vuota ---";

        run_op("00", "000000", "00");

        check_ram(0, "00000000", "STEP3: lista vuota, RAM(0) deve restare 0");
        report "Step 3 OK.";


        -- STEP 4: OP=10 - Inserisci task ID=5 con priorità 2
        -- Struttura byte in memoria: ID_TASK(6 bit) & PRIORITY(2 bit)
        --   ID=5 = 000101, PRIORITY=2 = 10  → byte = 00010110 = 0x16
        -- Atteso dopo:
        --   RAM(0) = 1  (un task in lista)
        --   RAM(1) = 0x16
        report "--- STEP 4: OP=10, inserisci task ID=5, PRIORITY=2 ---";

        run_op("10", "000101", "10");

        check_ram(0, "00000001", "STEP4: RAM(0) deve essere 1");
        check_ram(1, "00010110", "STEP4: RAM(1) deve essere ID=5,PRIO=2");
        report "Step 4 OK.";


        -- STEP 5: OP=10 - Inserisci task ID=3 con priorità 0 (alta)
        --   ID=3 = 000011, PRIORITY=0 = 00  → byte = 00001100 = 0x0C
        -- Atteso dopo (lista ordinata per priorità, priorità 0 prima):
        --   RAM(0) = 2
        --   RAM(1) = 0x0C  (ID=3, PRIO=0) ← va davanti al task ID=5
        --   RAM(2) = 0x16  (ID=5, PRIO=2)
        report "--- STEP 5: OP=10, inserisci task ID=3, PRIORITY=0 (alta) ---";

        run_op("10", "000011", "00");

        check_ram(0, "00000010", "STEP5: RAM(0) deve essere 2");
        check_ram(1, "00001100", "STEP5: RAM(1) deve essere ID=3,PRIO=0");
        check_ram(2, "00010110", "STEP5: RAM(2) deve essere ID=5,PRIO=2");
        report "Step 5 OK.";


        -- STEP 6: OP=10 - Inserisci task ID=7 con priorità 2
        --   ID=7 = 000111, PRIORITY=2 = 10  → byte = 00011110 = 0x1E
        -- Atteso: va in coda ai task con PRIO=2 (dopo ID=5)
        --   RAM(0) = 3
        --   RAM(1) = 0x0C  (ID=3, PRIO=0)
        --   RAM(2) = 0x16  (ID=5, PRIO=2)
        --   RAM(3) = 0x1E  (ID=7, PRIO=2)
        report "--- STEP 6: OP=10, inserisci task ID=7, PRIORITY=2 (in coda a PRIO=2) ---";

        run_op("10", "000111", "10");

        check_ram(0, "00000011", "STEP6: RAM(0) deve essere 3");
        check_ram(1, "00001100", "STEP6: RAM(1) ID=3,PRIO=0");
        check_ram(2, "00010110", "STEP6: RAM(2) ID=5,PRIO=2");
        check_ram(3, "00011110", "STEP6: RAM(3) ID=7,PRIO=2");
        report "Step 6 OK.";

        -- STEP 7: OP=00 - Decrementa priorità di tutti i task
        -- Ogni PRIORITY viene incrementata di 1 (satura a 3):
        --   ID=3: PRIO 0→1  → byte = 00001101 = 0x0D
        --   ID=5: PRIO 2→3  → byte = 00010111 = 0x17
        --   ID=7: PRIO 2→3  → byte = 00011111 = 0x1F
        report "--- STEP 7: OP=00, decrementa priorità ---";

        run_op("00", "000000", "00");

        check_ram(0, "00000011", "STEP7: RAM(0) deve restare 3");
        check_ram(1, "00001101", "STEP7: RAM(1) ID=3,PRIO=1");
        check_ram(2, "00010111", "STEP7: RAM(2) ID=5,PRIO=3");
        check_ram(3, "00011111", "STEP7: RAM(3) ID=7,PRIO=3");
        report "Step 7 OK.";

        -- STEP 8: OP=01 - Estrai il primo task (ID=3, PRIO=1)
        -- Tutti i task successivi scorrono di una posizione a sinistra.
        -- Atteso:
        --   o_task_id = 000011 (ID=3)
        --   RAM(0) = 2
        --   RAM(1) = 0x17 (ID=5, PRIO=3)
        --   RAM(2) = 0x1F (ID=7, PRIO=3)
        report "--- STEP 8: OP=01, estrai primo task (ID=3) ---";

        tb_op            <= "01";
        tb_i_task_id     <= "000000";
        tb_task_priority <= "00";
        wait until falling_edge(tb_clk);
        tb_start <= '1';

        wait until rising_edge(tb_done);
        -- Controlla o_task_id mentre DONE è ancora alto
        assert tb_o_task_id = "000011"
            report "FALLITO STEP8: atteso task_id=3 got=" &
                   integer'image(to_integer(unsigned(tb_o_task_id)))
            severity failure;

        tb_start <= '0';
        wait until falling_edge(tb_done);
        wait until falling_edge(tb_clk);

        check_ram(0, "00000010", "STEP8: RAM(0) deve essere 2");
        check_ram(1, "00010111", "STEP8: RAM(1) ID=5,PRIO=3");
        check_ram(2, "00011111", "STEP8: RAM(2) ID=7,PRIO=3");
        report "Step 8 OK.";


        -- STEP 9: OP=11 - Svuota la lista (CLEAR)
        -- Scopo: verificare che RAM(0) venga azzerato.
        report "--- STEP 9: OP=11, svuota lista ---";

        run_op("11", "000000", "00");

        check_ram(0, "00000000", "STEP9: RAM(0) deve essere 0 dopo clear");
        report "Step 9 OK.";


        -- STEP 10: RESET ASINCRONO A MID-OPERAZIONE
        -- Scopo: verificare che un reset durante un'operazione
        --        porti il modulo in uno stato consistente.
        -- Prima inseriamo un task per avere qualcosa in memoria,
        -- poi alziamo START e resettiamo prima che DONE salga.
        report "--- STEP 10: Reset durante operazione ---";

        -- Inserisci un task per avere dati in memoria
        run_op("10", "000001", "01");
        check_ram(0, "00000001", "PRE-RESET: un task in lista");

        -- Inizia una nuova operazione ma resetta subito dopo
        tb_op            <= "00";   -- OP=00 (aggiorna priorità, richiede più cicli)
        tb_i_task_id     <= "000000";
        tb_task_priority <= "00";
        wait until falling_edge(tb_clk);
        tb_start <= '1';

        -- Aspetta solo 1 ciclo di clock prima di resettare
        wait for T;
        tb_rst   <= '1';           -- Reset asincrono!
        wait for 2 * T;
        tb_rst   <= '0';
        tb_start <= '0';

        -- Aspetta che il modulo finisca l'inizializzazione post-reset
        wait until falling_edge(tb_done);
        wait until falling_edge(tb_clk);

        -- Dopo il reset la memoria deve essere azzerata all'indirizzo 0
        check_ram(0, "00000000", "STEP10: dopo reset RAM(0) deve essere 0");
        report "Step 10 OK.";

        -- STEP 11: TEST LISTA PIENA (Limite 63 task)
        -- Scopo: Verificare che il sistema gestisca correttamente il
        --        limite massimo e ignori il 64-esimo task.
        report "--- STEP 11: Riempimento lista fino a 63 task ---";

        -- Svuotiamo prima la lista per sicurezza
        run_op("11", "000000", "00");

        -- Ciclo per inserire 63 task (ID da 1 a 63)
        for i in 1 to 63 loop
            run_op("10", std_logic_vector(to_unsigned(i, 6)), "11"); -- Tutti a priorità bassa (3)
        end loop;

        -- Verifica che la lista sia effettivamente a 63
        check_ram(0, "00111111", "STEP11: RAM(0) deve essere 63 (0x3F)");
        report "Lista riempita con 63 task correttamente.";

        -- TENTATIVO DI INSERIMENTO 64-esimo TASK
        -- Secondo specifica, non possono esserci più di 63 task.
        -- Il modulo deve gestire il caso isFull.
        report "Tentativo inserimento 64-esimo task (deve essere ignorato)...";
        run_op("10", "000001", "00"); -- Prova a inserire ID=1 con priorità alta

        -- Verifica che il contatore sia rimasto a 63
        check_ram(0, "00111111", "STEP11: RAM(0) deve essere ANCORA 63");
        report "64-esimo task ignorato correttamente.";


        -- STEP 12: SVUOTAMENTO LISTA PIENA E RIVERTIFICA
        -- Scopo: Verificare che dopo essere stata piena, la lista
        --        possa essere svuotata (OP=11) o ridotta (OP=01).
        report "--- STEP 12: Estrazione da lista piena e Clear ---";

        -- Estraiamo il primo task (ID=1)
        tb_op            <= "01";
        tb_i_task_id     <= "000000";
        tb_task_priority <= "00";
        wait until falling_edge(tb_clk);
        tb_start <= '1';
        wait until rising_edge(tb_done);

        assert tb_o_task_id = "000001"
            report "FALLITO STEP12: attesa estrazione ID=1 da lista piena"
            severity failure;

        tb_start <= '0';
        wait until falling_edge(tb_done);

        check_ram(0, "00111110", "STEP12: RAM(0) deve essere sceso a 62");

        -- Svuota tutto definitivamente
        run_op("11", "000000", "00");
        check_ram(0, "00000000", "STEP12: RAM(0) deve essere 0 dopo Clear finale");
        report "Step 11 e 12 OK.";


        -- FINE DEL TEST
        report "TUTTI I TEST SUPERATI OK!";
        assert false report "Simulazione terminata con successo." severity failure;

        wait;
    end process;

end architecture;
