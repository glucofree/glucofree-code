---
name: GlucoFree
description: Monitoraggio glicemico personale, calmo e affidabile.
colors:
  primary: "#78E5BF"
  widget-bg: "#171B1B"
  app-bg: "#111316"
  surface-low: "#181B20"
  surface-mid: "#1D2126"
  surface-high: "#252A30"
  surface-highest: "#30353B"
  text: "#EEF0F2"
  muted: "#AFB7BF"
  outline: "#79838E"
  light-bg: "#F4F3EF"
  light-surface: "#FDFCF9"
  light-text: "#202521"
  light-muted: "#555B56"
typography:
  reading:
    fontFamily: "Roboto, SF Pro, system-ui, sans-serif"
    fontSize: "31sp"
    fontWeight: 600
    lineHeight: 1.0
    fontFeature: "tabular figures"
  body:
    fontFamily: "Roboto, SF Pro, system-ui, sans-serif"
    fontSize: "14sp"
    fontWeight: 400
    lineHeight: 1.4
  label:
    fontFamily: "Roboto, SF Pro, system-ui, sans-serif"
    fontSize: "11sp"
    fontWeight: 500
rounded:
  md: "12px"
spacing:
  xs: "4px"
  sm: "8px"
  md: "12px"
  lg: "16px"
  page: "18px"
components:
  settings-panel:
    backgroundColor: "{colors.surface-low}"
    textColor: "{colors.text}"
    rounded: "{rounded.md}"
    padding: "18px"
  widget-accent:
    backgroundColor: "{colors.widget-bg}"
    textColor: "{colors.primary}"
    padding: "6px"
---

# Design System: GlucoFree

## Overview

**Creative North Star: "Il compagno quotidiano rassicurante"**

GlucoFree rende consultabili le letture glicemiche, le tendenze e le attività quotidiane con un linguaggio visivo calmo e preciso. Le informazioni importanti devono essere riconoscibili in pochi secondi, senza trasformare la home del telefono in un pannello clinico denso.

La gerarchia usa il valore glicemico come dato principale, la tendenza come indicatore immediato e il grafico come contesto temporale. L’accento menta segnala i dati e i controlli scelti; superfici neutre, tipografia di sistema e collegamenti con icone mantengono leggibile il contenuto.

**Key Characteristics:**
- Clinico e rassicurante, secondo la preferenza scelta dall’utente.
- Densità adattiva: i widget mostrano la stessa priorità anche quando cambiano dimensione.
- Icone accompagnate da etichette brevi e da nomi accessibili completi.
- Personalizzazione separata tra tema app e aspetto dei widget.

## Colors

La palette combina un solo accento menta configurabile con superfici neutre chiare o scure. Gli sfondi dei widget sono personalizzabili e mantengono un’opacità minima del 60% per proteggere la leggibilità.

### Primary
- **Menta GlucoFree** (`{colors.primary}`): colore predefinito per valore, tendenza, linea del grafico e icone attive; ogni utente può scegliere un altro accento.

### Neutral
- **Carbone widget** (`{colors.widget-bg}`): superficie di base dei widget.
- **Notte app** (`{colors.app-bg}`): fondo scuro dell’app.
- **Contenitore basso** (`{colors.surface-low}`) e **contenitore medio** (`{colors.surface-mid}`): pannelli e raggruppamenti.
- **Contenitori in evidenza** (`{colors.surface-high}`, `{colors.surface-highest}`): livelli più alti nella gerarchia scura.
- **Testo chiaro** (`{colors.text}`), **testo secondario** (`{colors.muted}`) e **bordo** (`{colors.outline}`): gerarchia e separazione.
- **Fondo chiaro** (`{colors.light-bg}`), **superficie chiara** (`{colors.light-surface}`), **testo scuro** (`{colors.light-text}`) e **testo secondario chiaro** (`{colors.light-muted}`): tema chiaro.

**The Contrast Floor Rule.** Lo sfondo configurabile non scende sotto il 60% di opacità; in ogni stato il testo mantiene una tinta distinta dallo sfondo.

## Typography

**Display Font:** Roboto (Android), SF Pro (iOS), con fallback di sistema.
**Body Font:** tipografia Material di Flutter e tipografia nativa del sistema.
**Label/Mono Font:** nessun font mono dedicato; i numeri glicemici usano cifre tabulari.

**Character:** La tipografia è familiare e neutra; il dato glicemico usa un peso medio e cifre stabili per non saltare quando il valore cambia.

### Hierarchy
- **Reading** (peso 600, 31sp): valore glicemico nei widget con spazio sufficiente; scala in modo adattivo nei formati piccoli.
- **Title** (peso 500, 11sp): nome breve del widget o della sezione.
- **Body** (peso 400, 14sp): impostazioni e contenuti dell’app.
- **Label** (peso 500, 11sp): descrizioni brevi e informazioni secondarie.
- **Navigation label** (peso 500, 7–8sp): etichetta compatta sotto l’icona; il nome completo è esposto all’accessibilità.

**The Stable Number Rule.** I valori glicemici usano cifre tabulari e restano su una sola riga.

## Layout

L’app usa un’area contenuto centrata con larghezza massima di 1080px e margini che crescono sugli schermi ampi. I controlli si dispongono in coppia da 728px; sotto questa larghezza si impilano. Il ritmo osservato usa spazi di 8, 12, 16 e 18px.

I widget seguono le griglie native e conservano le dimensioni base compatte: Android usa 1×1 per glicemia e carboidrati, 2×1 per tendenza, 2×2 per diario, 3×2 per grafico e riepilogo, 3×3 per riepilogo con grafico. Il contenuto si adatta all’area effettiva senza nascondere le informazioni chiave.

## Elevation & Depth

Le superfici sono principalmente piatte, separate da differenze tonali e bordi sottili. Ombre leggere restano un supporto discreto ai contenitori elevati; il widget launcher può fornire parte della profondità esterna.

## Shapes

I pannelli dell’app usano angoli morbidi da 12px e un bordo di separazione sottile. Le forme esterne dei widget seguono il launcher Android o il sistema operativo iOS.

## Components

### Widget di glicemia
- **Carattere:** lettura chiara, rapida e poco ingombrante.
- **Colore:** il dato e la tendenza usano l’accento widget; unità e recenza usano il colore secondario.
- **Adattamento:** freccia e nome della tendenza restano accanto al valore nel formato base 2×1.

### Grafico widget
- **Carattere:** andamento leggibile con fascia target, scala verticale e riferimenti temporali.
- **Adattamento:** la superficie riserva spazio all’asse e mantiene il rapporto dell’immagine per evitare tagli o deformazioni.

### Navigazione widget
- **Carattere:** icona con etichetta breve sotto; descrizione completa per TalkBack e VoiceOver.
- **Destinazioni:** Home, Preferenze, Connessioni, Diario e Carboidrati.

### Personalizzazione widget
- **Colore:** palette rapida e selettore per l’accento degli elementi, indipendente dal tema dell’app.
- **Sfondo:** tre preset e scelta personalizzata; cursore di opacità dal 60% al 100%.
- **Aggiornamento:** le impostazioni salvate vengono pubblicate subito ai widget presenti.

### Pannelli e controlli
- **Carattere:** componenti Material con superfici tonali, bordi sobri e stati selezionati visibili.
- **Forma:** pannelli da 12px; slider e chip mantengono etichette e feedback nativi.

## Do's and Don'ts

### Do:
- **Do** dare priorità a valore, tendenza e stato di aggiornamento.
- **Do** usare icone coerenti con etichette brevi; fornire sempre un nome accessibile completo.
- **Do** mantenere contrasto e leggibilità quando si personalizzano accento o sfondo.
- **Do** adattare grafico, testo e collegamenti alla dimensione reale del widget.

### Don't:
- **Don't** usare lunghi nomi di pagina al posto delle icone nei widget compatti.
- **Don't** comprimere gli assi del grafico o tagliare le etichette temporali.
- **Don't** usare il colore da solo per comunicare direzione o stato della glicemia.
