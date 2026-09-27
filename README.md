# Progetto Finale Reti Logiche 💻
Politecnico di Milano  
*Corso di Laurea in Ingegneria Informatica*

**Autore:** Jessica Maio   
**Progetto Finale del corso** Reti Logiche (A.A. 2025-2026)  
**Docente:** Prof. Fabio Salice   
**Valutazione:** 30/30   

## 📝 Descrizione del Progetto
Questo repository contiene l'implementazione in VHDL di un modulo hardware sincrono capace di interfacciarsi con una memoria esterna per gestire una lista ordinata di task. Il sistema comunica con l'esterno tramite un protocollo di handshake rigoroso basato sui segnali START e DONE, e implementa un reset asincrono di sicurezza.

Ogni task è codificato su 8 bit (6 bit per il TASK_ID e 2 bit per la PRIORITY), e il sistema mantiene la memoria costantemente ordinata per priorità e per ordine temporale di inserimento (FIFO a parità di priorità), gestendo fino a un massimo di 63 task.

## ⚙️ Funzionalità Implementate
Il modulo elabora quattro operazioni distinte selezionate tramite un ingresso a 2 bit (i_op):
* **00 - Decrementa Priorità:** Abbassa la priorità di tutti i task in lista, saturando al valore minimo (3) senza alterarne l'ordine.
* **01 - Rimuovi Task:** Estrae il task a priorità massima (in testa alla lista), eseguendo lo shift di tutti i task successivi per compattare la memoria.
* **10 - Aggiungi Task:** Inserisce un nuovo elemento scorrendo la lista a ritroso, allocandolo nella corretta posizione per preservare l'ordinamento.
* **11 - Svuota Lista:** Esegue il clear rapido e azzera il contatore dei task presenti.

## 🏗️ Architettura del Sistema
L'architettura è stata sviluppata seguendo il rigoroso modello a 3 processi per garantire sintesi senza latch indesiderati e un controllo totale sui segnali:
* **Datapath Ottimizzato:** Utilizza registri dedicati per contatori e task, multiplexer per instradare i dati e sottomoduli combinatori esterni (Priority Adder e Lesser Finder) per scaricare la logica sequenziale dai calcoli aritmetici.
* **Macchina a Stati Finiti (FSM):** Una Control Unit da 23 stati centralizzata che orchestra i flussi dati, ottimizzata per minimizzare i cicli di clock necessari, in particolar modo durante le letture e gli shift di memoria.

![Diagramma degli stati della FSM](assets/stati.png)

![Schema a blocchi del Datapath](assets/modulo.png)

## 📊 Sintesi e Risultati (Xilinx Vivado)
Il modulo è stato validato tramite complessi testbench comportamentali (inclusi stress-test su liste sature e interruzioni con reset asincroni) e successivamente sintetizzato per FPGA tramite Xilinx Vivado:
* **Occupazione Area:** Ottimizzazione estrema con utilizzo di LUT e Flip-Flop inferiore allo 0.1% delle risorse fisiche.
* **Analisi Temporale (Timing):** Con un vincolo di clock a 20 ns, il sistema ha registrato un Worst Negative Slack (WNS) di 14.448 ns. Il Critical Path viene attraversato in soli ~5 ns, garantendo stabilità operativa a frequenze quasi 4 volte superiori alle specifiche richieste.

![Waveform Behavioural Simulation | OP = 10](assets/behav_op10_01.png)

## 📂 Struttura della Repository
* `src/`: Contiene il codice sorgente VHDL del modulo e dei sottomoduli combinatori.
* `test/`: Testbench utilizzati per la validazione Behavioral e Post-Implementation.
* `docs/`: Relazione tecnica completa in PDF con schemi RTL e diagrammi degli stati.
