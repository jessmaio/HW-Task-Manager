----------------------------------------------------------------------------------
-- Progetto Finale - Reti Logiche
-- Politecnico di Milano
-- 2025 / 2026

-- Jessica Maio
-- Matr. 942357
-- Codice persona: 10710595

-- Module Name: project_reti_logiche - project_reti_logiche_arch
-- Project Name: Progetto finale

-- Revision 2.00 - Re-testing before submission

----------------------------------------------------------------------------------

--------------------------------------------------------------------------------
-- Sottomodulo 1: priority_adder - priority_adder_arch
--------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity priority_adder is
    Port(
        i_task         : in  std_logic_vector(7 downto 0);
        o_updated_task : out std_logic_vector(7 downto 0)
    );
end priority_adder;

architecture priority_adder_arch of priority_adder is
begin
    o_updated_task <= i_task  
        when i_task(1 downto 0) = "11" -- Quando la priorità è 11 da in uscita il task invariato (Saturazione)
        else i_task(7 downto 2) & std_logic_vector(unsigned(i_task(1 downto 0)) + 1); -- Altrimenti incrementa la priorità di 1
end priority_adder_arch;

-------------------------------------------------------------------------------
-- Sottomodulo 2: lesser_finder - lesser_finder_arch
-------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity lesser_finder is
    Port(
        i_task_priority : in  std_logic_vector(1 downto 0);
        i_mem_data      : in  std_logic_vector(7 downto 0);
        o_found         : out std_logic
    );
end lesser_finder;

architecture lesser_finder_arch of lesser_finder is
begin
    o_found <= '1' when unsigned(i_task_priority) >= unsigned(i_mem_data(1 downto 0))
                -- Se la priorità del task da inserire è numericamente maggiore o uguale a quella del task letto: found = 1
                -- ES: task da inserire con priorità 2
                    -- lista prima: 0 1 2 3                lista prima: 0 1 3
                    -- lista dopo: 0 1 2 2 3              lista dopo: 0 1 2 3
               else '0'; 
end lesser_finder_arch;

----------------------------------------------------------------------------------
-- Modulo principale: project_reti_logiche - project_reti_logiche_arch
----------------------------------------------------------------------------------

library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity project_reti_logiche is
    Port (
        i_clk : in std_logic;
        i_rst : in std_logic;
        i_start : in std_logic;
        i_task_id : in std_logic_vector(5 downto 0);
        i_task_priority : in std_logic_vector(1 downto 0);
        i_op : in std_logic_vector(1 downto 0);
        o_done : out std_logic;
        o_task_id : out std_logic_vector(5 downto 0);
        o_mem_addr : out std_logic_vector(15 downto 0);
        i_mem_data : in std_logic_vector(7 downto 0);
        o_mem_data : out std_logic_vector(7 downto 0);
        o_mem_we : out std_logic;
        o_mem_en : out std_logic
    );
end project_reti_logiche;

architecture project_reti_logiche_arch of project_reti_logiche is

    type state_type is (IDLE, CLEAR, READ_N, SAVE_N, READ_TASK, SAVE_TASK, UPDATE_PRIOR, 
    EMPTY_LIST, READ_FIRST, SAVE_OUTID, SHIFTLEFT, SAVE_LEFT, REWRITE, DECREMENT, 
    COUNT_INIT, FINDLESSER, CHECK, SHIFTRIGHT, ADD_TASK, INCREMENT, DONE, RESET, INIT);
    signal CURRENT_STATE, NEXT_STATE: state_type;

    signal RegN, RegTask, RegInID : std_logic_vector(7 downto 0);
    signal RegOutID : std_logic_vector(5 downto 0);
    signal Counter: unsigned(15 downto 0);

    signal loadInID, loadN, loadTask, incremN : std_logic;
    signal loadOutID, rstCount, enCount, addrSelect : std_logic_vector(1 downto 0);
    signal dataSelect : std_logic_vector(2 downto 0);

    signal isNull, isEmpty, isFull, allUpdated, allShifted : std_logic;

    signal RegNUpdate : std_logic_vector(7 downto 0);

    component priority_adder is
        Port(
            i_task : in std_logic_vector(7 downto 0);  -- RegTask
            o_updated_task : out std_logic_vector(7 downto 0) -- Task aggiornato
        );
    end component;

    component lesser_finder is
        Port(
                i_task_priority : in std_logic_vector(1 downto 0); -- Task da inserire
                i_mem_data : in std_logic_vector(7 downto 0);
                o_found : out std_logic
            );
    end component;

    signal prior_updated_task : std_logic_vector(7 downto 0);
    signal found : std_logic;

    begin

        -- Modulo Decremento Priorità (OP=00)
        PriorAdder : priority_adder port map (
            i_task => RegTask,
            o_updated_task => prior_updated_task
        );
        -- Modulo ricerca per inserimento (OP=10)
        LesserFinder : lesser_finder port map (
            i_task_priority => i_task_priority,
            i_mem_data => i_mem_data,
            o_found => found
        );
    
        -- Collegamento Registro all'uscita
        o_task_id <= RegOutID;

        -------------------- LOGICA COMBINATORIA--------------------------------

        -- MUX pilotato da addrSelect
        with addrSelect select
            o_mem_addr  <=  std_logic_vector(to_unsigned(0, 16))   when "00", -- zero
                                        std_logic_vector(Counter)                         when "01",
                                        std_logic_vector(Counter - 1)                   when "10",
                                        std_logic_vector(Counter + 1)                   when "11",
                                        (others => 'X')                                             when others;

        -- MUX pilotato da dataSelect
        with dataSelect select
            o_mem_data  <=  std_logic_vector(to_unsigned(0, 8))    when "000", -- zero
                                        prior_updated_task                                    when "001", -- Uscita PriorityAdder (OP=00)
                                        RegTask                                                       when "010", 
                                        RegNUpdate                                                when "011", -- N Task incrementato o decrementato di 1
                                        RegInID                                                        when "100", -- nuovo Task da inserire (OP=10)
                                        (others => 'X')                                            when others;

        -- Modulo per incrementare/decrementare il numero dei Task (indirizzo 0) 
        -- (nel Datapath: Adder)
        with incremN select
            RegNUpdate <= std_logic_vector(unsigned(RegN) + 1)     when '1',
                                        std_logic_vector(unsigned(RegN) - 1)      when '0',
                                        (others => 'X')                                              when others;

        -- Flag di stato
        isNull              <= '1' when i_task_id = "000000" else '0';
        isEmpty          <= '1' when RegN = "00000000" else '0';
        isFull               <= '1' when RegN = "00111111" else '0'; -- Limite 63
        allUpdated     <= '1' when Counter = resize(unsigned(RegN), 16) else '0'; -- Counter = NTask (1 ... -> N)
        allShifted       <= '1' when Counter = to_unsigned(1, 16) else '0'; -- Counter = 1 (N ... -> 1)

        -------------------- PROCESSI --------------------------------------------
        --- PROCESSO 1: transizione di stato (Reset Asincrono)
        seq: process(i_clk, i_rst)
            begin
                if i_rst='1' then
                    CURRENT_STATE <= RESET;
                elsif (i_clk'EVENT and i_clk='1') then
                    CURRENT_STATE <= NEXT_STATE;
                end if;
        end process;

        --- PROCESSO 2: Logica Combinatoria della FSM (stati)
        combin_fsm: process(CURRENT_STATE, i_rst, i_start, i_op, isEmpty, isNull, isFull, allUpdated, allShifted, found)
            begin
                NEXT_STATE <= CURRENT_STATE; -- HOLD CURRENT STATE
                -- Valori di default
                o_done <= '0';
                o_mem_en <= '0';
                o_mem_we <= '0';

                loadInID <= '0';
                loadN <= '0';
                loadTask <= '0';
                incremN <= '0';

                rstCount <= "00";
                enCount <= "00";
                addrSelect <= "00";
                dataSelect <= "000";
                loadOutID <= "00";

                case CURRENT_STATE is
                    when IDLE =>
                        if i_start='1' then -- Solo se start = 1 cambio stato
                            if i_op="11" then -- Se OP = 11 -> CLEAR
                                NEXT_STATE <= CLEAR;
                            else --> OP != 11 -> READ_N (per tutte le altre OP devo prima leggere NTask)
                                NEXT_STATE <= READ_N;
                            end if;
                        end if;
                    -- OP = 11: 1 solo stato: Clear (Inizializza la memoria, sufficiente mettere NTask = 0)
                    when CLEAR => -- all'indirizzo 0 scrivo 0 -> DONE
                        o_mem_en <= '1';
                        o_mem_we <= '1';
                        -- dataSelect <= "000"; (default) 
                        -- addrSelect <= "00"; 
                        NEXT_STATE <= DONE;
                    when READ_N =>
                        o_mem_en <= '1'; -- abilito la lettura da memoria, indirizzo 0
                        -- addrSelect <= "00"; default
                        NEXT_STATE <= SAVE_N;
                    when SAVE_N =>
                                o_mem_en <= '1'; -- lascio il segnale alto per evitare che cambi prima di averlo memorizzato
                                loadN <= '1'; -- memorizzo il N Task in RegN
                                if i_op = "10" then -- se OP inserimento nuovo task
                                    if isNull = '1' then -- se il task non è valido -> DONE
                                        NEXT_STATE <= DONE;
                                    else -- se il task è valido -> COUNT_INIT (cerco dove inserirlo)
                                        NEXT_STATE <= COUNT_INIT;
                                    end if;
                                else --> se OP è 00 o 01 (Diminuisco priorità o leggo primo task)
                                    rstCount <= "01"; -- Inizializzo il Counter a 1
                                    if i_op = "00" then -- Se OP=00 -> Leggo task corrente
                                        NEXT_STATE <= READ_TASK;
                                    else -- Se OP=01 -> Leggo primo task
                                        NEXT_STATE <= READ_FIRST;
                                    end if; -- Volendo si potevano far colassare in 1 unico stato, per poi differenziare in base a OP dopo (meno leggibile)
                                end if;
                    when READ_TASK => -- OP=00
                                if isEmpty = '1' then -- Lista vuota -> non ho task di cui diminuire la priorità 
                                -- faccio qui il controllo poichè ho il dato salvato in RegN pronto
                                    NEXT_STATE <= DONE;
                                else -- Leggo il task da aggiornare
                                    o_mem_en <= '1';
                                    addrSelect <= "01"; -- Indirizzo da leggere = Counter (ancora a 1)
                                    NEXT_STATE <= SAVE_TASK;
                                end if;
                    when SAVE_TASK => -- Memorizzo il task letto
                                o_mem_en <= '1';
                                addrSelect <= "01";
                                loadTask <= '1';
                                NEXT_STATE <= UPDATE_PRIOR; -- Passo al modulo di aggiornamento della priorità (OP=00)
                    when UPDATE_PRIOR =>
                                o_mem_en <= '1';
                                o_mem_we <= '1'; -- abilito scrittura in memoria
                                addrSelect <= "01"; -- Indirizzo corrente
                                dataSelect <= "001"; -- Uscita del PriorityAdder
                                if allUpdated = '1' then -- Tutti i Task aggiornati (Counter = NTask) -> DONE
                                    NEXT_STATE <= DONE;
                                else -- Se non ho finito, passo al prossimo (LOOP)
                                    enCount <= "01"; -- Counter++
                                    NEXT_STATE <= READ_TASK;
                                end if;
                    when READ_FIRST => -- OP = 01 (POP del primo task)
                                if isEmpty = '1' then -- Lista vuota (devo notificare dando 000000 in uscita)
                                    NEXT_STATE <= EMPTY_LIST;
                                else -- Altrimenti leggo il primo task
                                    o_mem_en <= '1'; 
                                    addrSelect <= "01"; -- Leggo da Counter (ancora a 1)
                                    NEXT_STATE <= SAVE_OUTID;
                                end if;
                    when EMPTY_LIST =>   -- Carico 0 -> DONE
                                loadOutID <= "10"; -- Carico 000000 in RegOutID
                                NEXT_STATE <= DONE;
                    when SAVE_OUTID =>  -- Carico in uscita il task letto (Primo task)
                                o_mem_en <= '1'; 
                                addrSelect <= "01"; -- Lascio i valori alti
                                loadOutID <= "01"; -- Carico in RegOutID il task letto (7 downto 2)
                                enCount <= "01"; -- mi preparo per shiftare la lista (Counter ++)
                                if allUpdated = '1' then -- Se c'è un solo task -> decremento NTask (a lista vuota)
                                    NEXT_STATE <= DECREMENT;
                                else -- Se ho altri task (NTask > 1) -> SHIFTLEFT
                                    NEXT_STATE <= SHIFTLEFT;
                                end if;
                    when SHIFTLEFT => -- Leggo il task da spostare (shifto tutti i task di 1 posizione a sinistra, rimpiazzando il 1 task)
                                o_mem_en <= '1';
                                addrSelect <= "01"; -- Indirizzo del task = Counter
                                NEXT_STATE <= SAVE_LEFT;
                    when SAVE_LEFT => -- Salvo il task da spostare
                                o_mem_en <= '1';
                                addrSelect <= "01"; -- Lascio alti
                                loadTask <= '1'; -- Carico il task letto in RegTask
                                NEXT_STATE <= REWRITE;
                    when REWRITE => -- Scrivo il task letto in posizione Counter-1
                                o_mem_en <= '1'; 
                                o_mem_we <= '1'; -- abilito scrittura
                                addrSelect <= "10"; -- Scrivo in Counter-1
                                dataSelect <= "010"; -- Task da scrivere = RegTask
                                if allUpdated = '1' then -- Tutti i task shiftati (Counter = NTask) -> decremento
                                    NEXT_STATE <= DECREMENT;
                                else -- Prossimo task da shiftare -> LOOP
                                    enCount <= "01";
                                    NEXT_STATE <= SHIFTLEFT;
                                end if;
                    when DECREMENT => -- Decremento NTask (indirizzo 0) -> DONE
                                o_mem_en <= '1';
                                o_mem_we <= '1';
                                -- addrSelect <= "00"; Indirizzo 0 (N Task)
                                dataSelect <= "011"; -- uscita di RegNUpdate
                                -- incremN <= '0'; -- N Task - 1 (Valore di default)
                                NEXT_STATE <= DONE;
                    when COUNT_INIT => -- OP = 10 (Inserimento Task)
                                loadInID <= '1'; -- Salvo il task in ingresso nel registro 
                                rstCount <= "10"; -- Inizializzo il Counter = RegN (N Task)
                                if isFull = '1' then -- Lista già piena -> ignoro l'operazione -> DONE
                                    NEXT_STATE <= DONE;
                                elsif isEmpty = '1' then -- Lista vuota -> inserisco direttamente il task
                                    NEXT_STATE <= ADD_TASK;
                                else -- Altrimenti cerco dove inserirlo
                                    NEXT_STATE <= FINDLESSER;
                                end if;
                    when FINDLESSER => -- Leggo i task partendo dalla coda
                                o_mem_en <= '1';
                                addrSelect <= "01"; -- Indirizzo Counter
                                NEXT_STATE <=  CHECK; 
                    when CHECK => -- Controllo priorità task corrente vs task da inserire 
                                if found = '1' then -- Task da inserire alla posizione precedente (Counter+1), il task corrente ha priorità maggiore o uguale 
                                    NEXT_STATE <=  ADD_TASK;
                                else -- priorità Task da inserire > task corrente
                                    o_mem_en <= '1';
                                    addrSelect <= "01";
                                    loadTask <= '1'; -- Carico il task da spostare in RegTask 
                                    NEXT_STATE <=  SHIFTRIGHT;
                                end if;
                    when SHIFTRIGHT => -- Shifto a destra il task corrente (lo salvo in Counter+1), per creare spazio al nuovo task da inserire (eventualmente)
                                o_mem_en <= '1';
                                o_mem_we <= '1';
                                addrSelect <= "11"; -- Indirizzo Counter+1
                                dataSelect <= "010"; -- RegTask
                                enCount <= "10"; -- Counter-- (passo al prossimo) 
                                if allShifted = '1' then -- Se Counter = 1 -> ho già spostato tutti i task, compreso quello in testa
                                -- NOTA: se sono in testa Counter = 1 ma poichè enCount <= "10", nello stato successivo Counter sarà a 0, quindi è corretto in ADD_TASK avere addrSelect <= "11" (Indirizzo Counter+1)
                                    NEXT_STATE <=  ADD_TASK; -- Inserisco il nuovo task in Counter (posizione 1)
                                else -- Altrimenti continuo a shiftare -> LOOP
                                    NEXT_STATE <=  FINDLESSER;
                                end if;
                    when ADD_TASK => -- Inserisco il nuovo task nella posizione individuata
                                o_mem_en <= '1';
                                o_mem_we <= '1';
                                addrSelect <= "11"; -- Indirizzo Counter+1 
                                dataSelect <= "100"; -- RegInID (Task da inserire)
                                NEXT_STATE <=  INCREMENT;
                    when INCREMENT => -- Incremento N di Task
                                o_mem_en <= '1';
                                o_mem_we <= '1';
                                --addrSelect <= "00";
                                dataSelect <= "011"; -- RegNUpdate (N Task + 1)
                                incremN <= '1'; -- N Task + 1
                                NEXT_STATE <=  DONE;
                    when DONE =>
                                o_done <= '1';
                                if i_start = '0' then -- quando arriva il segnale start=0 -> IDLE
                                    NEXT_STATE <=  IDLE;
                                end if;
                    when RESET => 
                                if i_rst = '0' then
                                    NEXT_STATE <=  INIT;
                                end if;
                    when INIT => -- metto 0 all'indirizzo 0 (N Task = 0) 
                                o_done <= '1';
                                o_mem_en <= '1';
                                o_mem_we <= '1';
                                --addrSelect <= "00";
                                --dataSelect <= "000"
                                NEXT_STATE <=  IDLE;
                end case;
            end process;

        --- PROCESSO 3: Aggiornamento Registri (Sincrono)
         reg_seq: process(i_clk, i_rst)
            begin
                if i_rst = '1' then -- Asincrono
                    Counter <= (others => '0');
                    RegOutID <= (others => '0');
                elsif rising_edge(i_clk) then
                    if loadN = '1' then
                        RegN <= i_mem_data;
                    end if;

                    if loadTask = '1' then 
                        RegTask <= i_mem_data;
                    end if;

                    if loadInID = '1' then -- Carico il nuovo task da inserire
                        RegInID <= i_task_id & i_task_priority;
                    end if;

                    if loadOutID = "01" then -- Carico il task in uscita dalla memoria
                        RegOutID <= i_mem_data(7 downto 2);
                    elsif loadOutID = "10" then -- Altrimenti carico 000000 (Lista vuota)
                        RegOutID <= "000000";
                    end if;

                    if rstCount = "01" then --rstCount e enCount in cascata così da dare sempre priorità al reset
                        Counter <= to_unsigned(1, 16); -- Counter <= 1
                    elsif rstCount = "10" then
                        Counter <= resize(unsigned(RegN), 16); -- Counter <= NTask
                    elsif enCount = "01" then
                        Counter <= Counter + 1;
                    elsif enCount = "10" then
                        Counter <= Counter - 1;
                    end if;
                end if;
            end process;

end project_reti_logiche_arch;
