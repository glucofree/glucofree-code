# Design Brief — GlucoFree Redesign

## Objective
Rivedere l'intera esperienza utente di GlucoFree, un'app open-source per il monitoraggio del glucosio (CGM) diretta via BLE ai sensori Dexcom G7 e altri, con focus su:
- Chiarezza critica: il valore della glicemia deve essere leggibile a colpo d'occhio
- Distinzione netta tra fonti dati (cloud Dexcom vs sensore BLE diretto vs simulato)
- Flusso di abbinamento BLE guidato e rassicurante per utenti non tecnici
- Accessibilità (contrast elevato, caratteri grandi, modalità scura)

## Target Audience
Persone con diabete in Italia, età 25-75, livello tecnico variabile, che usano l'app come supporto al monitoraggio (non come dispositivo medico primario senza validazione clinica).

## Aesthetic Direction
- **Mood**: Calmo, clinico ma umano, rassicurante. Nessun allarme visivo invasivo tranne quando necessario.
- **Palette**: Verde principale (già presente `#78e5bf`) per valori nella norma, ambra per attenzione, rosso solo per ipoglicemia urgente. Sfondo scuro di default (dark mode) per ridurre affaticamento notturno.
- **Tipografia**: Inter o Instrument Sans (già usato nel progetto) — tabular figures per i numeri della glicemia.
- **Layout**: Schermata Andamento con valore gigante centrale, trend grafico sottile, barra di stato sensore sempre visibile.

## Content Structure
1. **Home / Andamento**: Valore attuale enorme, unità, trend (su/stabile/giù), timestamp, mini-sparklines 24h, stato sensore (collegato/scartato/segnale perso), pulsante azioni rapide.
2. **Connessioni**: Selezione modello sensore, distinzione visiva tra "Cloud Dexcom" (richiede login browser) e "BLE Diretto" (richiede codice 4 cifre + credenziali ricevitore), stato associazione, diagnostica BLE.
3. **Diario / Report**: Inserimento pasti, eventi, report 90 giorni, esportazione PDF.
4. **Preferenze**: Soglie ipoglicemia/iperglicemia, toni, vibrazione, unità mg/dL vs mmol/L.

## Typography Direction
- Valore glucosio: 56-64px, font-weight 600-700, tabular figures, colore primario su sfondo scuro.
- Titolo schermate: 24-28px, peso 600, letter-spacing -0.3.
- Body: 14-16px, peso 400-500, height 1.5.

## Color Direction
- Primario: #78e5bf (verde GlucoFree già usato)
- Sfondo dark: #0d0f12 / #111316 (già usato)
- Allarme basso: #ff6b6b (rosso)
- Allarme alto: #ffd166 (ambra)
- Normale: #78e5bf (verde)
- Testo su sfondo scuro: #eef0f2

## What Makes It Memorable
Il valore della glicemia occupa il 60% della schermata home, cambia colore in base alla soglia, e il trend è una linea sottile animata sotto il numero.

## Image Needs
Nessuna immagine esterna. Usare icone Material (già disponibili) e il logo GlucoFree esistente (`site/assets/glucofree.png`).

## Output Path
`mockups/glucofree_redesign/` — file HTML standalone per le schermate principali.

## Constraints
- Mantenere la struttura di navigazione esistente (bottom nav + rail desktop)
- Riusare il package `material_ui` già presente
- Non fare riferimento a servizi immagine esterni
- Licenza GPL-3.0
