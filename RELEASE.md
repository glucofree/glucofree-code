# GlucoFree 0.2 · Collegamento Dexcom e pubblicazione

> Versione precedente. Per il flusso AiDEX/LinX attuale, consulta il [README](README.md).

## Uso previsto della versione collegata

Consultazione secondaria e retrospettiva delle letture del cloud Dexcom. Il lettore mantiene la provenienza, l’ora e la data misurate, mostra le interruzioni nello storico e gestisce i valori Dexcom fuori scala. Gli avvisi e le suonerie personalizzate sono provati con eventi simulati. Il monitoraggio primario, l’avvio del sensore e gli avvisi clinici restano nei dispositivi e nelle app ufficiali.

| Ecosistema | Disponibile nel codice | Da validare o ottenere |
| --- | --- | --- |
| Dexcom G6, G7, G7 15 Day, ONE, ONE+ | Selettore, OAuth 2.0, lettura dello storico cloud, modello effettivo secondo i record Dexcom | Accesso sandbox e produzione per l'app, verifica con account e sensori reali nei mercati di rilascio |
| G6, G7 e G7 15 Day | Lettura locale di QR e Data Matrix da fotocamera Android/iOS, istruzioni specifiche per modello | Verifica fisica delle etichette e autorizzazione alla connessione diretta dal produttore. La scansione rileva il codice senza estrarne o salvarne il contenuto. |
| Dexcom Clarity e Follow | Accesso al portale Clarity e istruzioni Share/Follow, senza recuperare né modificare la lista dei follower | Integrazione di scrittura o amministrazione esplicitamente autorizzata da Dexcom. L’API pubblica documenta endpoint di lettura CGM, non la gestione dei follower o dei codici clinica. |
| Abbott Libre e Medtronic | Selettore e accesso ai portali LibreView, LibreLinkUp e CareLink | Contratti e protocolli autorizzati per login, acquisizione o condivisione |
| Altri sensori | Selezione «Altro sensore» | Modelli, paesi, OS, flussi e autorizzazioni da definire per produttore |

[Dexcom OAuth](https://developer.dexcom.com/docs/dexcom/authentication) · [Dexcom API e disponibilità](https://developer.dexcom.com/docs/dexcomv3/endpoint-overview) · [Accesso partner](https://developer.dexcom.com/docs/dexcom/scopes-access) · [Dexcom Italia](https://www.dexcom.com/it-IT/5-apps-desktop) · [Abbott Connected Care](https://www.freestyle.abbott/it-it/products/connected-care.html)

## Configurazione sandbox

1. Registra l’app in Dexcom Developer. Nel portale imposta il redirect esatto **/api/cgm/dexcom/callback** sul dominio HTTPS pubblico. Usa l’accesso sandbox e gli utenti di test Dexcom prima di chiedere accesso ai dati di utenti reali.
2. Installa Node.js 24. Configura **CGM_PUBLIC_ORIGIN** con l’origine HTTPS senza slash finale, **CGM_APP_PATH** con **/traccia-cgm/**, **DEXCOM_ENV** con **sandbox**, **DEXCOM_CLIENT_ID** e **DEXCOM_CLIENT_SECRET** nel gestore dei segreti dell’hosting. Avvia **node server/index.mjs**. Il servizio ascolta su **127.0.0.1:8080** per impostazione predefinita.
3. Configura il proxy HTTPS sullo stesso host del frontend. Inoltra **/api/cgm/** al servizio Node e pubblica i file della build web sotto **/traccia-cgm/**. Escludi dalle cache e dai log dei proxy e dei sistemi di osservabilità i callback OAuth, le loro query, le intestazioni di autenticazione e ogni risposta con letture. Usa HTTPS e applica limiti operativi al login e alle API sul proxy prima dell’apertura a utenti esterni. Questa implementazione usa un’unica istanza con sessioni temporanee in RAM. Un riavvio chiede nuovamente l’accesso.
4. Su Android e iOS passa alla build **--dart-define=CGM_BACKEND_URL=https://dominio-reale**. Passa lo stesso parametro alla build web con il dominio del frontend. Nel browser gli utenti accedono con un reindirizzamento sulla stessa scheda. Su mobile l’accesso avviene nel browser di sistema e l’utente torna a GlucoFree per confermarne il completamento.
5. Usa **DEXCOM_ENV=eu** solo quando Dexcom ha abilitato l’app per l’ambiente europeo. Verifica il flusso con account di prova autorizzati G6 e G7, la scadenza e revoca dell’accesso, gli errori di rete, la cronologia vuota e il ritardo effettivo. L’API pubblica indica tre ore per le letture caricate dalle app Dexcom fuori dagli USA.

## Build e verifica

    node --test server/index.test.mjs
    flutter analyze
    flutter test
    flutter build web --release --dart-define=CGM_CONNECTED=true --base-href /traccia-cgm/ --output build/connected-web/traccia-cgm --no-web-resources-cdn

Le build senza **CGM_CONNECTED=true** partono in modalità demo. Per Google Play usa **flutter build appbundle --release** con i parametri della build collegata e configura la firma come indicato nel README. Per Apple usa **flutter build ipa --release** su Mac con Xcode, il team e il profilo di distribuzione.

## Dati trattati

- Le credenziali vengono inserite nel sito Dexcom. Il codice OAuth arriva al backend, che lo scambia sul server. Token e segreto Dexcom restano sul server. I token sono in RAM per la durata della sessione, al massimo otto ore. Il browser usa un cookie di sessione sicuro e HttpOnly e l’app mobile salva il proprio identificativo di sessione nello storage sicuro della piattaforma e lo riconvalida al successivo avvio.
- Il servizio riceve dallo storico Dexcom i valori, le date e gli altri campi della risposta. Immette nell’app solo data, valore, tendenza e modello quando disponibile. Le letture vengono caricate per la sessione e non vengono scritte su disco dal codice. La disconnessione chiude la sessione del servizio. La revoca dell’autorizzazione avviene nell’account Dexcom.
- Le preferenze di interfaccia, modello e avvisi sono salvate sul dispositivo. La scansione del codice non carica immagini su un servizio remoto e non memorizza il contenuto del codice. Verificare la configurazione effettiva di hosting, strumenti di diagnostica, backup e log prima di redigere l’informativa definitiva.

## Condizioni per la pubblicazione con dati reali

- **Produttori** · Ottenere la licenza e l’accesso di produzione pertinenti. Se l’obiettivo include l’abbinamento diretto, il tempo reale, gli avvisi clinici o la condivisione con altri utenti, confermare separatamente la loro disponibilità con ciascun produttore.
- **Dati personali e sanitari** · Identificare il titolare, le finalità, le basi giuridiche, la condizione applicabile ai dati sanitari, i fornitori dell’hosting, le misure di sicurezza e i tempi effettivi di conservazione. Completare l’informativa, i canali per esercitare i diritti, e valutare obbligo e perimetro della DPIA. La pagina privacy della demo non è l’informativa per l’uso con dati reali. [GDPR, artt. 6, 9, 13, 28, 32 e 35](https://eur-lex.europa.eu/eli/reg/2016/679/oj/eng)
- **Dispositivo medico nell’UE** · Fare accertare destinazione d’uso e classificazione della versione che si intende pubblicare, incluse le dichiarazioni commerciali. Se il software rientra nel MDR, completare il percorso di conformità applicabile prima della distribuzione. Per un CGM primario serve validare letture, abbinamento, offline, interruzioni, avvisi, permessi e scenari di guasto con hardware reale. [Linee guida MDCG sulla classificazione del software](https://health.ec.europa.eu/system/files/2025-06/mdcg_2019_11_en.pdf)
- **Store** · Allineare schede, descrizione, privacy, dichiarazione Salute e sicurezza dei dati alle funzioni effettive. Fornire al revisore account di prova e l’eventuale documentazione per le funzioni sanitarie applicabili. [Apple App Review](https://developer.apple.com/app-store/review/guidelines/) · [Google Play Health Content and Services](https://support.google.com/googleplay/android-developer/answer/16679511)

